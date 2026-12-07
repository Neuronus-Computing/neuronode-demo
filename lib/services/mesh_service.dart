// MeshService — thin wrapper around the Tailscale CLI.
//
// Replaces the old 1000+ line WireGuardService. The MVP collapsed to a
// Headscale-only data plane, so the volunteer node no longer runs its own
// WireGuard tunnel. The only mesh is Tailscale via the user's installed
// Tailscale client, joined to our self-hosted Headscale coordinator.
//
// Responsibilities:
//   - Derive a stable machine ID
//   - Install Tailscale on Windows if missing (opt-in)
//   - Run `tailscale up --login-server=<url> --authkey=<key>`
//   - Poll `tailscale ip -4` until a 100.64.x.x address is assigned
//   - Surface that address for heartbeat
//
// Does NOT manage WireGuard configs, interfaces, keys, or peer assignments —
// Headscale owns all of that.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';

// ---------------------------------------------------------------------------
// Exception
// ---------------------------------------------------------------------------

class MeshException implements Exception {
  final String message;
  final String? command;
  final int? exitCode;

  const MeshException({required this.message, this.command, this.exitCode});

  @override
  String toString() => 'MeshException: $message'
      '${command != null ? " (cmd: $command)" : ""}'
      '${exitCode != null ? " (exit: $exitCode)" : ""}';
}

// ---------------------------------------------------------------------------
// MeshService
// ---------------------------------------------------------------------------

/// Manages the Tailscale mesh join for this NeuroNode.
///
/// All platforms: shells out to the `tailscale` CLI. The Tailscale daemon is
/// expected to be managed by the OS (Windows service, systemd on Linux).
class MeshService {
  final Logger _logger = Logger();

  // -------------------------------------------------------------------------
  // Machine ID
  // -------------------------------------------------------------------------

  /// Return a stable per-machine identifier.
  ///
  /// Windows: MachineGuid from HKLM\SOFTWARE\Microsoft\Cryptography
  /// Linux:   contents of /etc/machine-id
  /// Other:   SHA-256 of the hostname + fallback marker (last resort)
  Future<String> getMachineId() async {
    try {
      if (Platform.isWindows) return await _getMachineIdWindows();
      if (Platform.isLinux) return await _getMachineIdLinux();
    } catch (e) {
      _logger.w('getMachineId platform path failed, falling back: $e');
    }
    // Fallback: hostname hash. Not unique across reinstalls on the same host
    // but deterministic enough for MVP.
    final host = Platform.localHostname;
    final digest = sha256.convert(utf8.encode('neuronode:$host'));
    return digest.toString().substring(0, 32);
  }

  Future<String> _getMachineIdWindows() async {
    final result = await Process.run(
      'reg',
      [
        'query',
        r'HKLM\SOFTWARE\Microsoft\Cryptography',
        '/v',
        'MachineGuid',
        '/reg:64',
      ],
      runInShell: true,
    );
    if (result.exitCode != 0) {
      throw MeshException(
        message: 'reg query failed: ${result.stderr}',
        exitCode: result.exitCode,
      );
    }
    final stdout = result.stdout as String;
    // Line looks like: "    MachineGuid    REG_SZ    abcd-1234-..."
    for (final line in stdout.split('\n')) {
      if (line.contains('MachineGuid')) {
        final parts = line.trim().split(RegExp(r'\s+'));
        if (parts.length >= 3) return parts.last.trim();
      }
    }
    throw const MeshException(message: 'MachineGuid not found in reg output');
  }

  Future<String> _getMachineIdLinux() async {
    final file = File('/etc/machine-id');
    if (await file.exists()) return (await file.readAsString()).trim();
    throw const MeshException(message: '/etc/machine-id not readable');
  }

  // -------------------------------------------------------------------------
  // Tailscale install check
  // -------------------------------------------------------------------------

  /// Return true when the `tailscale` CLI is callable on this machine.
  Future<bool> isTailscaleInstalled() async {
    try {
      final exe = await _tailscaleExePath();
      final result = await Process.run(exe, ['version']);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Download and install the Tailscale client on Windows.
  /// Silent install supported via NSIS `/S` flag.
  Future<void> downloadAndInstallTailscale({
    void Function(double)? onProgress,
  }) async {
    if (!Platform.isWindows) {
      throw const MeshException(
        message: 'Auto-install is only supported on Windows. '
            'On Linux run: sudo apt install tailscale && sudo systemctl enable --now tailscaled',
      );
    }

    final dir = await getTemporaryDirectory();
    final installerPath = path.join(dir.path, 'tailscale-setup.exe');
    final file = File(installerPath);

    _logger.i('Downloading Tailscale installer to $installerPath');

    final request = http.Request('GET', Uri.parse(kTailscaleInstallerUrl));
    final streamed = await http.Client().send(request);
    final total = streamed.contentLength ?? 0;
    var downloaded = 0;
    final sink = file.openWrite();
    await streamed.stream.map((chunk) {
      downloaded += chunk.length;
      if (total > 0) onProgress?.call(downloaded / total);
      return chunk;
    }).pipe(sink);
    await sink.close();

    _logger.i('Running Tailscale installer (silent)');
    final result = await Process.run(installerPath, ['/S']);
    if (result.exitCode != 0) {
      throw MeshException(
        message: 'Tailscale installer exited ${result.exitCode}: ${result.stderr}',
        exitCode: result.exitCode,
      );
    }
    _logger.i('Tailscale installed');
  }

  // -------------------------------------------------------------------------
  // Join the mesh
  // -------------------------------------------------------------------------

  /// Run `tailscale up` with the provided Headscale credentials.
  ///
  /// Uses `--accept-routes=false --accept-dns=false` so joining the mesh does
  /// not hijack the volunteer's routing table or DNS.
  ///
  /// On Windows: runs `tailscale logout` first (best-effort) to clear any
  /// stale login-server stored by the Windows service. Without this, the
  /// service stays in "starting" indefinitely if it was previously connected
  /// to tailscale.com or a different Headscale URL — `--reset` alone does not
  /// clear the stored login-server. (Confirmed by upstream fix in 8d9c32e.)
  ///
  /// Throws [MeshException] if the command fails.
  Future<void> joinMesh({
    required String authKey,
    required String serverUrl,
    required String hostname,
  }) async {
    final exe = await _tailscaleExePath();

    // 1. Ensure the Tailscale daemon is reachable before we send commands.
    await _waitForDaemon();

    // 2. Windows Tailscale service persists the previous login-server; logout
    // forces an immediate transition to NeedsLogin so `tailscale up` can
    // target our Headscale URL without fighting a stale reconnect.
    if (Platform.isWindows) {
      _logger.d('tailscale logout (clearing stale login-server, best-effort)');
      await Process.run(exe, ['logout']);
      // Give the service a moment to settle into the LoggedOut state.
      await Future<void>.delayed(const Duration(seconds: 2));
    }

    final args = [
      'up',
      '--login-server=$serverUrl',
      '--authkey=$authKey',
      '--hostname=$hostname',
      '--accept-routes=false',
      '--accept-dns=false',
      '--reset',
      '--timeout=30s', // CLI side timeout for the daemon to enter Running state
    ];

    _logger.i(
      'Running: $exe ${args.where((a) => !a.startsWith("--authkey")).join(" ")} --authkey=***',
    );

    final result = await Process.run(exe, args);
    if (result.exitCode != 0) {
      final stderr = result.stderr.toString();
      _logger.e('tailscale up failed (exit: ${result.exitCode}): $stderr');

      // On Linux, tailscale up requires the current user to be set as the
      // operator, otherwise the daemon rejects the request with "checkprefs
      // access denied". Detect this and attempt a one-time fix via pkexec
      // (polkit), then retry the original command.
      if (Platform.isLinux && stderr.contains('checkprefs')) {
        final user =
            Platform.environment['USER'] ?? Platform.environment['LOGNAME'];
        if (user != null && user.isNotEmpty) {
          _logger.i(
            'tailscale checkprefs denied — attempting one-time operator grant via pkexec',
          );
          final setResult =
              await Process.run('pkexec', [exe, 'set', '--operator=$user']);
          if (setResult.exitCode == 0) {
            _logger.i('Operator set — retrying tailscale up');
            final retryResult = await Process.run(exe, args);
            if (retryResult.exitCode == 0) return;
            throw MeshException(
              message:
                  'tailscale up failed after operator grant: ${retryResult.stderr}',
              command: 'tailscale up',
              exitCode: retryResult.exitCode,
            );
          } else {
            _logger.w(
              'pkexec tailscale set --operator failed (exit ${setResult.exitCode}): ${setResult.stderr}',
            );
          }
        }

        // pkexec unavailable or cancelled — surface a helpful message.
        throw MeshException(
          message: 'tailscale up failed: $stderr\n\n'
              'Fix: run  sudo tailscale set --operator=\$USER  once, then reconnect.',
          command: 'tailscale up',
          exitCode: result.exitCode,
        );
      }

      throw MeshException(
        message: 'tailscale up failed: $stderr',
        command: 'tailscale up',
        exitCode: result.exitCode,
      );
    }
  }

  /// Wait for the Tailscale daemon to be responsive.
  /// 
  /// On Windows, the "Tailscale" service might be running but the backend
  /// engine (tailscaled) can be in a persistent "Starting" state if it is
  /// struggling with a previous configuration.
  Future<void> _waitForDaemon({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final exe = await _tailscaleExePath();
    final deadline = DateTime.now().add(timeout);

    _logger.d('Waiting for Tailscale daemon to be ready...');

    while (DateTime.now().isBefore(deadline)) {
      try {
        final result = await Process.run(exe, ['status', '--json']);
        if (result.exitCode == 0) {
          final data = jsonDecode(result.stdout as String) as Map<String, dynamic>;
          final state = data['BackendState'] as String?;
          // We don't need it to be "Running", just not "Starting" or empty.
          // "NoState", "NeedsLogin", etc. are all valid responsive states.
          if (state != null && state != 'Starting' && state.isNotEmpty) {
            _logger.d('Tailscale daemon ready (state: $state)');
            return;
          }
        }
      } catch (e) {
        // Process.run failed or JSON parse failed; daemon likely not reachable yet.
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    _logger.w('Tailscale daemon wait timed out — proceeding anyway, but commands may fail.');
  }

  /// Leave the mesh. Best-effort; never throws.
  Future<void> leaveMesh() async {
    try {
      final exe = await _tailscaleExePath();
      await Process.run(exe, ['logout']);
    } catch (e) {
      _logger.w('leaveMesh failed (non-fatal): $e');
    }
  }

  // -------------------------------------------------------------------------
  // Status
  // -------------------------------------------------------------------------

  /// Return the 100.64.x.x address assigned by Headscale, or null if none.
  Future<String?> getTailscaleIp() async {
    try {
      final exe = await _tailscaleExePath();
      final result = await Process.run(exe, ['ip', '-4']);
      if (result.exitCode != 0) return null;
      for (final line in (result.stdout as String).split('\n')) {
        final trimmed = line.trim();
        if (trimmed.startsWith('100.')) return trimmed;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Poll `tailscale ip -4` until a 100.64.x.x address is returned.
  ///
  /// Returns the address on success, or null on timeout.
  ///
  /// [initialDelay] lets the Tailscale daemon finish syncing the newly
  /// assigned IP from Headscale before the first poll. Without this,
  /// polling immediately after `tailscale up` exits may return the old
  /// session's IP that the daemon still has cached in memory.
  Future<String?> waitForMeshIp({
    Duration timeout = const Duration(seconds: 30),
    Duration interval = const Duration(seconds: 1),
    Duration initialDelay = const Duration(seconds: 3),
  }) async {
    await Future<void>.delayed(initialDelay);
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final ip = await getTailscaleIp();
      if (ip != null) return ip;
      await Future<void>.delayed(interval);
    }
    return null;
  }

  /// Return the hostname Tailscale registered with Headscale, or null.
  Future<String?> getHostname() async {
    try {
      final exe = await _tailscaleExePath();
      final result = await Process.run(exe, ['status', '--json']);
      if (result.exitCode != 0) return null;
      final data = jsonDecode(result.stdout as String) as Map<String, dynamic>;
      final self = data['Self'] as Map<String, dynamic>?;
      return (self?['HostName'] ?? self?['DNSName']) as String?;
    } catch (_) {
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // Paths
  // -------------------------------------------------------------------------

  /// Return the absolute path of the tailscale CLI for this platform.
  Future<String> _tailscaleExePath() async {
    if (Platform.isWindows) {
      if (await File(kTailscaleExePath).exists()) return kTailscaleExePath;
      // Fall back to PATH lookup.
    }
    return 'tailscale';
  }
}
