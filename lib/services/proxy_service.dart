// ProxyService — pure-Dart SOCKS5 + HTTP CONNECT proxy server.
//
// Replaces the 3proxy subprocess entirely. No external binary is needed, so
// there are no Windows Defender / antivirus false-positives, no per-platform
// binary names to resolve, and no assets to bundle or download.
//
// Protocol support:
//   • SOCKS5  (RFC 1928) — CONNECT command, no authentication, IPv4 / domain / IPv6
//   • HTTP    — CONNECT method only (used for HTTPS tunnelling)
//
// Both servers bind 0.0.0.0 so SPN clients on the same network can connect.
// Never called from widgets — always goes through NodeNotifier.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:logger/logger.dart';

import '../core/constants.dart';
import '../models/proxy_config.dart';

// ---------------------------------------------------------------------------
// Exception
// ---------------------------------------------------------------------------

/// Thrown by [ProxyService] when a server socket cannot be bound.
class ProxyException implements Exception {
  final String message;

  const ProxyException({required this.message});

  @override
  String toString() => 'ProxyException: $message';
}

// ---------------------------------------------------------------------------
// ProxyService
// ---------------------------------------------------------------------------

/// Pure-Dart SOCKS5 + HTTP CONNECT proxy server.
///
/// Starts listening on [kDefaultSocks5Port] (SOCKS5) and [kDefaultHttpPort]
/// (HTTP CONNECT) when [startProxy] is called. Both servers stop together
/// when [stopProxy] is called.
///
/// Each accepted connection is handled concurrently. The proxy forwards
/// traffic between the client and the requested target host, then tears down
/// both sockets when either side closes the connection.
class ProxyService {
  final Logger _logger = Logger();

  ServerSocket? _socks5Server;
  ServerSocket? _httpServer;

  int _rxBytes = 0;
  int _txBytes = 0;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Starts the SOCKS5 and HTTP proxy servers.
  ///
  /// Returns a [ProxyConfig] describing the bound ports.
  ///
  /// Tries [preferred] first, then scans up to [kPortScanRange] successive
  /// ports. If all candidates are busy, falls back to port 0 (OS picks a
  /// free ephemeral port). Never throws for "address already in use" — only
  /// throws [ProxyException] on a hard OS error (e.g. permission denied).
  Future<ProxyConfig> startProxy() async {
    _socks5Server = await _bindWithFallback(
      preferred: kDefaultSocks5Port,
      label: 'SOCKS5',
    );

    try {
      _httpServer = await _bindWithFallback(
        preferred: kDefaultHttpPort,
        label: 'HTTP',
      );
    } catch (e) {
      await _socks5Server?.close();
      _socks5Server = null;
      rethrow;
    }

    _socks5Server!.listen(
      _handleSocks5,
      onError: (Object e) => _logger.e('SOCKS5 server error: $e'),
    );
    _httpServer!.listen(
      _handleHttp,
      onError: (Object e) => _logger.e('HTTP proxy server error: $e'),
    );

    final socks5Port = _socks5Server!.port;
    final httpPort = _httpServer!.port;

    _logger.i('Proxy started — SOCKS5: $socks5Port, HTTP: $httpPort');

    return ProxyConfig(
      socks5Port: socks5Port,
      httpPort: httpPort,
      isRunning: true,
    );
  }

  /// Attempt to bind [InternetAddress.anyIPv4] to [preferred], then to
  /// [preferred + 1 .. preferred + kPortScanRange], then to port 0.
  ///
  /// Throws [ProxyException] only on non-EADDRINUSE socket errors.
  Future<ServerSocket> _bindWithFallback({
    required int preferred,
    required String label,
  }) async {
    final candidates = [
      ...List.generate(kPortScanRange, (i) => preferred + i),
      0, // let the OS pick if everything else is busy
    ];

    for (final port in candidates) {
      try {
        return await ServerSocket.bind(InternetAddress.anyIPv4, port);
      } on SocketException catch (e) {
        if (e.osError?.errorCode == 98 /* EADDRINUSE */) {
          if (port != 0) {
            _logger.d('$label port $port busy — trying next');
            continue;
          }
          // port 0 busy is extremely rare; treat as hard error.
        }
        throw ProxyException(message: 'Cannot bind $label port $port: $e');
      }
    }

    // Should be unreachable — port 0 is always available.
    throw ProxyException(message: 'No available port found for $label proxy');
  }

  /// Stops both proxy servers.  Never throws.
  Future<void> stopProxy() async {
    try {
      await _socks5Server?.close();
    } catch (e) {
      _logger.w('Error closing SOCKS5 server: $e');
    }
    try {
      await _httpServer?.close();
    } catch (e) {
      _logger.w('Error closing HTTP proxy server: $e');
    }
    _socks5Server = null;
    _httpServer = null;
    _rxBytes = 0;
    _txBytes = 0;
    _logger.i('Proxy stopped');
  }

  /// Returns total RX and TX bytes since the proxy started.
  Map<String, int> getBandwidthStats() => {
        'rx': _rxBytes,
        'tx': _txBytes,
      };

  /// Returns true when both server sockets are open.
  Future<bool> isRunning() async =>
      _socks5Server != null && _httpServer != null;

  // -------------------------------------------------------------------------
  // SOCKS5 handler — RFC 1928, CONNECT only, no authentication
  // -------------------------------------------------------------------------

  void _handleSocks5(Socket client) {
    final reader = _ByteReader();
    Socket? remote;
    var piping = false;

    final sub = client.listen(
      (data) {
        if (piping) {
          _txBytes += data.length;
          remote?.add(data);
        } else {
          reader.feed(data);
        }
      },
      onDone: () {
        reader.close();
        remote?.destroy();
      },
      onError: (Object e) {
        reader.close(e);
        remote?.destroy();
      },
      cancelOnError: false,
    );

    _socks5Handshake(client, reader).then((r) {
      remote = r;
      // Flush any bytes the reader buffered after we sent the success reply.
      final leftover = reader.flush();
      if (leftover.isNotEmpty) remote!.add(leftover);
      piping = true;
      remote!.listen(
        (data) {
          _rxBytes += data.length;
          client.add(data);
        },
        onDone: () {
          sub.cancel();
          client.destroy();
        },
        onError: (Object _) {
          sub.cancel();
          client.destroy();
        },
        cancelOnError: false,
      );
    }).catchError((Object e) {
      _logger.w('SOCKS5 handshake failed: $e');
      sub.cancel();
      client.destroy();
    });
  }

  Future<Socket> _socks5Handshake(Socket client, _ByteReader reader) async {
    // ── Greeting ─────────────────────────────────────────────────────────────
    final ver = (await reader.read(1))[0];
    if (ver != 0x05) throw const SocketException('Not a SOCKS5 client');

    final nMethods = (await reader.read(1))[0];
    await reader.read(nMethods); // discard — we always choose NO AUTH

    // Method selection: VER=5, METHOD=0x00 (no authentication)
    client.add(const [0x05, 0x00]);

    // ── Request ──────────────────────────────────────────────────────────────
    final reqHdr = await reader.read(4);
    if (reqHdr[0] != 0x05) throw const SocketException('Bad SOCKS5 version in request');

    if (reqHdr[1] != 0x01) {
      // CMD != CONNECT (0x01) — reply "command not supported"
      client.add(const [0x05, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0]);
      throw const SocketException('Only CONNECT is supported');
    }

    // reqHdr[2] is RSV — always 0x00, ignored.
    final atyp = reqHdr[3];

    final String host;
    if (atyp == 0x01) {
      // IPv4 — 4 bytes
      final b = await reader.read(4);
      host = '${b[0]}.${b[1]}.${b[2]}.${b[3]}';
    } else if (atyp == 0x03) {
      // Domain name — 1 length byte + N bytes
      final len = (await reader.read(1))[0];
      final b = await reader.read(len);
      host = String.fromCharCodes(b);
    } else if (atyp == 0x04) {
      // IPv6 — 16 bytes
      final b = await reader.read(16);
      final parts = <String>[];
      for (var i = 0; i < 16; i += 2) {
        parts.add(((b[i] << 8) | b[i + 1]).toRadixString(16));
      }
      host = parts.join(':');
    } else {
      client.add(const [0x05, 0x08, 0x00, 0x01, 0, 0, 0, 0, 0, 0]);
      throw SocketException('Unsupported ATYP: $atyp');
    }

    final portBytes = await reader.read(2);
    final port = (portBytes[0] << 8) | portBytes[1];

    // ── Connect to target ────────────────────────────────────────────────────
    final Socket remote;
    try {
      remote = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 10),
      );
    } catch (e) {
      _logger.w('SOCKS5: cannot connect to $host:$port — $e');
      // Reply: connection refused (0x05)
      client.add(const [0x05, 0x05, 0x00, 0x01, 0, 0, 0, 0, 0, 0]);
      throw SocketException('Target unreachable: $e');
    }

    // ── Success reply — BND.ADDR=0.0.0.0, BND.PORT=0 (widely accepted) ──────
    client.add(const [0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0]);
    _logger.d('SOCKS5: tunnel open → $host:$port');
    return remote;
  }

  // -------------------------------------------------------------------------
  // HTTP CONNECT handler
  // -------------------------------------------------------------------------

  void _handleHttp(Socket client) {
    final reader = _ByteReader();
    Socket? remote;
    var piping = false;

    final sub = client.listen(
      (data) {
        if (piping) {
          _txBytes += data.length;
          remote?.add(data);
        } else {
          reader.feed(data);
        }
      },
      onDone: () {
        reader.close();
        remote?.destroy();
      },
      onError: (Object e) {
        reader.close(e);
        remote?.destroy();
      },
      cancelOnError: false,
    );

    _httpHandshake(client, reader).then((r) {
      remote = r;
      final leftover = reader.flush();
      if (leftover.isNotEmpty) remote!.add(leftover);
      piping = true;
      remote!.listen(
        (data) {
          _rxBytes += data.length;
          client.add(data);
        },
        onDone: () {
          sub.cancel();
          client.destroy();
        },
        onError: (Object _) {
          sub.cancel();
          client.destroy();
        },
        cancelOnError: false,
      );
    }).catchError((Object e) {
      _logger.w('HTTP proxy handshake failed: $e');
      sub.cancel();
      client.destroy();
    });
  }

  Future<Socket> _httpHandshake(Socket client, _ByteReader reader) async {
    // Read until the blank line that terminates the HTTP request headers.
    final headerBytes = await reader.readUntil(
      const [0x0D, 0x0A, 0x0D, 0x0A], // \r\n\r\n
    );
    final request = String.fromCharCodes(headerBytes);
    final firstLine = request.split('\r\n').first.trim();
    final parts = firstLine.split(' ');

    if (parts.isEmpty || parts[0] != 'CONNECT') {
      client.add(
        'HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\n\r\n'
            .codeUnits,
      );
      throw const SocketException('HTTP proxy only supports CONNECT');
    }

    final hostPort = parts[1].split(':');
    final host = hostPort[0];
    final port = hostPort.length > 1 ? (int.tryParse(hostPort[1]) ?? 443) : 443;

    final Socket remote;
    try {
      remote = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 10),
      );
    } catch (e) {
      _logger.w('HTTP proxy: cannot connect to $host:$port — $e');
      client.add(
        'HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n'.codeUnits,
      );
      throw SocketException('Target unreachable: $e');
    }

    client.add('HTTP/1.1 200 Connection Established\r\n\r\n'.codeUnits);
    _logger.d('HTTP CONNECT: tunnel open → $host:$port');
    return remote;
  }
}

// ---------------------------------------------------------------------------
// _ByteReader — accumulates socket chunks for sequential protocol parsing
// ---------------------------------------------------------------------------

/// Buffers raw bytes fed from a [Socket] listener and supports awaitable
/// sequential reads during SOCKS5 / HTTP header parsing.
///
/// Usage pattern:
/// ```dart
/// final reader = _ByteReader();
/// socket.listen(reader.feed, onDone: reader.close, onError: reader.close);
/// final twoBytes = await reader.read(2);
/// ```
///
/// Once the protocol header is fully parsed, call [flush] to drain any bytes
/// that arrived early, then switch the socket listener to passthrough mode.
class _ByteReader {
  final _buf = <int>[];
  Completer<void>? _pending;
  bool _eof = false;
  Object? _error;

  /// Appends [data] to the internal buffer and wakes any waiting [read] call.
  void feed(List<int> data) {
    _buf.addAll(data);
    _pending?.complete();
    _pending = null;
  }

  /// Signals EOF (or an error) so pending [read] calls complete with an error.
  void close([Object? error]) {
    _eof = true;
    _error = error;
    _pending?.completeError(error ?? const SocketException('connection closed'));
    _pending = null;
  }

  /// Drains and returns all bytes currently in the buffer.
  Uint8List flush() {
    final out = Uint8List.fromList(_buf);
    _buf.clear();
    return out;
  }

  /// Waits until at least [n] bytes are buffered, then returns and removes
  /// exactly [n] bytes from the front of the buffer.
  Future<Uint8List> read(int n) async {
    while (_buf.length < n) {
      if (_eof) throw _error ?? const SocketException('connection closed');
      _pending = Completer<void>();
      await _pending!.future;
    }
    final out = Uint8List.fromList(_buf.sublist(0, n));
    _buf.removeRange(0, n);
    return out;
  }

  /// Reads bytes until [delimiter] is found in the buffer, then returns all
  /// bytes up to and including the delimiter.
  Future<Uint8List> readUntil(List<int> delimiter) async {
    while (true) {
      final idx = _indexOfSequence(_buf, delimiter);
      if (idx != -1) {
        final end = idx + delimiter.length;
        final out = Uint8List.fromList(_buf.sublist(0, end));
        _buf.removeRange(0, end);
        return out;
      }
      if (_eof) throw _error ?? const SocketException('connection closed before delimiter');
      _pending = Completer<void>();
      await _pending!.future;
    }
  }

  /// Returns the index of the first occurrence of [needle] in [haystack],
  /// or -1 if not found.
  static int _indexOfSequence(List<int> haystack, List<int> needle) {
    if (needle.isEmpty || haystack.length < needle.length) return -1;
    outer:
    for (var i = 0; i <= haystack.length - needle.length; i++) {
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) continue outer;
      }
      return i;
    }
    return -1;
  }
}
