// ProxyConfig — immutable value object representing the running proxy state.
// Returned by ProxyService.startProxy(). Null in NodeState when proxy is stopped.

/// Immutable snapshot of the local 3proxy instance configuration.
class ProxyConfig {
  /// SOCKS5 proxy port (default 1080).
  final int socks5Port;

  /// HTTP CONNECT proxy port (default 8888).
  final int httpPort;

  /// Whether the proxy subprocess is currently alive.
  final bool isRunning;

  const ProxyConfig({
    required this.socks5Port,
    required this.httpPort,
    required this.isRunning,
  });

  /// Returns a copy with the specified fields replaced.
  ProxyConfig copyWith({
    int? socks5Port,
    int? httpPort,
    bool? isRunning,
  }) {
    return ProxyConfig(
      socks5Port: socks5Port ?? this.socks5Port,
      httpPort: httpPort ?? this.httpPort,
      isRunning: isRunning ?? this.isRunning,
    );
  }

  @override
  String toString() =>
      'ProxyConfig(socks5=$socks5Port, http=$httpPort, running=$isRunning)';
}
