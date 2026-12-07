// NodeProvider — Riverpod StateNotifier managing the NeuroNode lifecycle.
//
// Headscale-only MVP: WireGuardService replaced by MeshService. The node no
// longer manages wg0 tunnels or 3proxy configs via external binaries — it joins
// the Headscale mesh via `tailscale up` and serves traffic through the in-process
// ProxyService (pure Dart, no external binary required).
//
// State machine: idle → connecting → connected → disconnecting → idle / error

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../core/constants.dart';
import '../core/env.dart';
import '../models/node_model.dart';
import '../models/proxy_config.dart';
import '../services/api_service.dart';
import '../services/mesh_service.dart';
import '../services/proxy_service.dart';

// ---------------------------------------------------------------------------
// NodeStatus enum
// ---------------------------------------------------------------------------

enum NodeStatus {
  idle,
  connecting,
  connected,
  disconnecting,
  error,
  /// Reserved for a future "Tailscale interface conflict" UX flow.
  /// Currently unreachable — maps to the same behaviour as [error].
  interfaceConflict,
}

// ---------------------------------------------------------------------------
// NodeState — immutable value object
// ---------------------------------------------------------------------------

class NodeState {
  final NodeStatus status;
  final NodeModel? node;
  final String? machineId;
  final String? errorMessage;
  final bool isLoading;

  /// True while the Tailscale installer is being downloaded and run.
  final bool isTailscaleInstalling;

  /// Download progress 0.0–1.0 while [isTailscaleInstalling] is true.
  final double? tailscaleInstallProgress;

  /// Connection duration in seconds. Reset to 0 when disconnected.
  final int sessionDuration;

  /// Headscale-assigned 100.64.x.x IP. Null until the node joins the mesh.
  final String? tailscaleIp;

  /// Hostname this node registered with Headscale.
  final String? headscaleMachineName;

  /// Running local proxy config (SOCKS5 + HTTP ports). Null when proxy is not up.
  final ProxyConfig? proxyConfig;

  /// Receive / transmit bytes-per-second. Reserved for future bandwidth UI.
  final double? rxSpeed;
  final double? txSpeed;

  const NodeState({
    required this.status,
    this.node,
    this.machineId,
    this.errorMessage,
    required this.isLoading,
    this.isTailscaleInstalling = false,
    this.tailscaleInstallProgress,
    this.sessionDuration = 0,
    this.tailscaleIp,
    this.headscaleMachineName,
    this.proxyConfig,
    this.rxSpeed,
    this.txSpeed,
  });

  factory NodeState.initial() => const NodeState(
        status: NodeStatus.idle,
        isLoading: false,
      );

  NodeState copyWith({
    NodeStatus? status,
    NodeModel? node,
    String? machineId,
    String? errorMessage,
    bool? isLoading,
    bool? isTailscaleInstalling,
    double? tailscaleInstallProgress,
    int? sessionDuration,
    // Pass clearTailscaleIp: true to explicitly set to null.
    // Passing tailscaleIp: null alone is a no-op (keeps existing value).
    String? tailscaleIp,
    bool clearTailscaleIp = false,
    String? headscaleMachineName,
    bool clearHeadscaleMachineName = false,
    ProxyConfig? proxyConfig,
    double? rxSpeed,
    double? txSpeed,
  }) {
    return NodeState(
      status: status ?? this.status,
      node: node ?? this.node,
      machineId: machineId ?? this.machineId,
      errorMessage: errorMessage ?? this.errorMessage,
      isLoading: isLoading ?? this.isLoading,
      isTailscaleInstalling:
          isTailscaleInstalling ?? this.isTailscaleInstalling,
      tailscaleInstallProgress:
          tailscaleInstallProgress ?? this.tailscaleInstallProgress,
      sessionDuration: sessionDuration ?? this.sessionDuration,
      tailscaleIp: clearTailscaleIp ? null : (tailscaleIp ?? this.tailscaleIp),
      headscaleMachineName: clearHeadscaleMachineName
          ? null
          : (headscaleMachineName ?? this.headscaleMachineName),
      proxyConfig: proxyConfig ?? this.proxyConfig,
      rxSpeed: rxSpeed ?? this.rxSpeed,
      txSpeed: txSpeed ?? this.txSpeed,
    );
  }
}

// ---------------------------------------------------------------------------
// NodeNotifier
// ---------------------------------------------------------------------------

class NodeNotifier extends StateNotifier<NodeState> {
  final ApiService _api;
  final MeshService _mesh;
  final ProxyService _proxy;
  final Logger _logger = Logger();

  Timer? _heartbeatTimer;
  Timer? _sessionTimer;
  Timer? _tailscaleIpPoller;

  int _lastRxBytes = 0;
  int _lastTxBytes = 0;

  NodeNotifier({
    required ApiService apiService,
    required MeshService meshService,
    ProxyService? proxyService,
  })  : _api = apiService,
        _mesh = meshService,
        _proxy = proxyService ?? ProxyService(),
        super(NodeState.initial());

  // -------------------------------------------------------------------------
  // Initialization
  // -------------------------------------------------------------------------

  /// Read the machine ID. Called once from HomeScreen on first frame.
  Future<void> initialize() async {
    try {
      final machineId = await _mesh.getMachineId();
      state = state.copyWith(machineId: machineId);
      _logger.i('NodeNotifier initialised — machineId: $machineId');
    } catch (e) {
      state = state.copyWith(
        status: NodeStatus.error,
        errorMessage: 'Cannot read machine ID: $e',
      );
    }
  }

  // -------------------------------------------------------------------------
  // Connect
  // -------------------------------------------------------------------------

  Future<void> connect() async {
    if (state.status != NodeStatus.idle) return;
    if (state.machineId == null) {
      state = state.copyWith(
        status: NodeStatus.error,
        errorMessage: 'Not initialised — restart the app.',
      );
      return;
    }

    state = state.copyWith(
      status: NodeStatus.connecting,
      isLoading: true,
      errorMessage: null,
    );

    try {
      // 1. Register with the API — returns Headscale preauth key.
      // public_key is kept for API compatibility; any non-empty string works.
      final result = await _api.registerNode(
        machineId: state.machineId!,
        publicKey: 'placeholder-${state.machineId}',
        version: Env.nodeVersion,
      );

      state = state.copyWith(node: result.node);

      // 2. Start local proxy (pure-Dart, non-fatal if it fails).
      await _startProxyAsync();

      // 3. Move to connected so heartbeats start and the UI updates.
      state = state.copyWith(
        status: NodeStatus.connected,
        isLoading: false,
      );

      _startHeartbeat();
      _startSessionTimer();
      _logger.i('Node connected — id: ${result.node.id}');

      // 4. Join Headscale mesh in the background (non-blocking).
      if (result.hasHeadscale) {
        _joinHeadscaleAsync(
          authKey: result.headscaleAuthKey!,
          serverUrl: result.headscaleServerUrl!,
        );
      }
    } catch (e) {
      // Cleanup order matters:
      // 1. timers first (no I/O)
      // 2. proxy (in-process socket close)
      // 3. mesh (tailscale logout; local to tailscaled, <1s even offline)
      // 4. API deregister last (only network call; can block on timeout
      //    when the API is unreachable — which is often WHY we're here)
      // Each in its own try/catch so one failure does not mask the others.

      _stopHeartbeat();
      _stopSessionTimer();
      _stopTailscaleIpPoller();

      try {
        await _proxy.stopProxy();
      } catch (e) {
        _logger.w('stopProxy failed during error cleanup: $e');
      }

      try {
        await _mesh.leaveMesh();
      } catch (e) {
        _logger.w('leaveMesh failed during error cleanup: $e');
      }

      // Deregister only if registration succeeded — avoids a noisy 404
      // when we're cleaning up before the node was ever registered.
      if (state.node != null) {
        try {
          await _api.deregisterNode(state.node!.id);
        } catch (e) {
          _logger.w('deregisterNode failed during error cleanup: $e');
        }
      }

      final message = switch (e) {
        ApiException(:final message) => message,
        MeshException(:final message) => message,
        _ => e.toString(),
      };

      state = state.copyWith(
        status: NodeStatus.error,
        errorMessage: message,
        isLoading: false,
      );
      _logger.e('connect() failed: $message');
    }
  }

  // -------------------------------------------------------------------------
  // Disconnect
  // -------------------------------------------------------------------------

  Future<void> disconnect() async {
    if (state.status != NodeStatus.connected) return;

    state = state.copyWith(status: NodeStatus.disconnecting, isLoading: true);

    _stopHeartbeat();
    _stopSessionTimer();
    _stopTailscaleIpPoller();

    try {
      await _proxy.stopProxy();
    } catch (e) {
      _logger.w('stopProxy failed (continuing): $e');
    }

    if (state.node != null) {
      try {
        await _api.deregisterNode(state.node!.id);
      } catch (e) {
        _logger.w('deregisterNode failed (continuing): $e');
      }
    }

    await _mesh.leaveMesh();

    state = NodeState.initial().copyWith(machineId: state.machineId);
    _logger.i('Node disconnected');
  }

  void clearError() {
    if (state.status != NodeStatus.error) return;
    state = NodeState.initial().copyWith(machineId: state.machineId);
  }

  /// Force-connect: clears any error / interfaceConflict state and retries.
  Future<void> connectForce() async {
    if (state.status == NodeStatus.error ||
        state.status == NodeStatus.interfaceConflict) {
      state = NodeState.initial().copyWith(machineId: state.machineId);
    }
    await connect();
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

  Future<void> _startProxyAsync() async {
    try {
      final config = await _proxy.startProxy();
      state = state.copyWith(proxyConfig: config);
      _logger.i(
        'Proxy started — SOCKS5: ${config.socks5Port}, HTTP: ${config.httpPort}',
      );
    } on ProxyException catch (e) {
      _logger.w('Proxy start failed (non-fatal): $e');
      state = state.copyWith(
        errorMessage: 'Proxy not running: ${e.message}\n'
            'SPN clients cannot route through this node.',
      );
    } catch (e) {
      _logger.w('Proxy start failed (non-fatal): $e');
      state = state.copyWith(errorMessage: 'Proxy not running: $e');
    }
  }

  Future<void> _joinHeadscaleAsync({
    required String authKey,
    required String serverUrl,
  }) async {
    try {
      final tsInstalled = await _mesh.isTailscaleInstalled();
      if (!tsInstalled) {
        state = state.copyWith(
          isTailscaleInstalling: true,
          tailscaleInstallProgress: 0,
        );
        try {
          await _mesh.downloadAndInstallTailscale(
            onProgress: (p) => state = state.copyWith(tailscaleInstallProgress: p),
          );
        } on MeshException catch (e) {
          state = state.copyWith(
            isTailscaleInstalling: false,
            tailscaleInstallProgress: null,
          );
          _logger.w('Tailscale install failed (non-fatal): $e');
          return;
        }
        state = state.copyWith(
          isTailscaleInstalling: false,
          tailscaleInstallProgress: null,
        );
      }

      await _mesh.joinMesh(
        authKey: authKey,
        serverUrl: serverUrl,
        hostname: state.machineId!,
      );

      // Clear any stale IP from a previous session immediately after
      // rejoining, so heartbeats cannot re-send the old address while
      // waitForMeshIp() waits for the daemon to sync the new assignment.
      state = state.copyWith(
        clearTailscaleIp: true,
        clearHeadscaleMachineName: true,
      );

      final tailscaleIp = await _mesh.waitForMeshIp();
      _logger.d('Tailscale up initiated, waiting for IP (60s timeout)...');
      final hostname = await _mesh.getHostname();

      if (tailscaleIp != null) {
        state = state.copyWith(
          tailscaleIp: tailscaleIp,
          headscaleMachineName: hostname,
        );
        _logger.i('Joined Headscale — tailscaleIp: $tailscaleIp, host: $hostname');
        // Flush the new IP to the DB immediately instead of waiting for
        // the next scheduled heartbeat tick.
        await _sendHeartbeatNow();
      } else {
        _logger.w('Joined Headscale but no IP yet after 60s — starting background poller');
        _startTailscaleIpPoller();
      }
    } catch (e) {
      _logger.w('Headscale join failed (non-fatal): $e');
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: kHeartbeatIntervalSeconds),
      (_) async {
        if (state.status != NodeStatus.connected) {
          _stopHeartbeat();
          return;
        }
        try {
          await _api.sendHeartbeat(
            nodeId: state.node!.id,
            tailscaleIp: state.tailscaleIp,
            headscaleMachineName: state.headscaleMachineName,
            proxyPort: state.proxyConfig?.socks5Port,
          );
          _logger.d('Heartbeat sent');
        } catch (e) {
          _logger.w('Heartbeat failed (will retry): $e');
        }
      },
    );
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _startSessionTimer() {
    _sessionTimer?.cancel();
    _lastRxBytes = 0;
    _lastTxBytes = 0;
    state = state.copyWith(
      sessionDuration: 0,
      rxSpeed: 0,
      txSpeed: 0,
    );

    _sessionTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        final stats = _proxy.getBandwidthStats();
        final currentRx = stats['rx'] ?? 0;
        final currentTx = stats['tx'] ?? 0;

        final rxSpeed = (currentRx - _lastRxBytes).toDouble();
        final txSpeed = (currentTx - _lastTxBytes).toDouble();

        _lastRxBytes = currentRx;
        _lastTxBytes = currentTx;

        state = state.copyWith(
          sessionDuration: state.sessionDuration + 1,
          rxSpeed: rxSpeed,
          txSpeed: txSpeed,
        );
      },
    );
  }

  void _stopSessionTimer() {
    _sessionTimer?.cancel();
    _sessionTimer = null;
  }

  void _startTailscaleIpPoller() {
    _tailscaleIpPoller?.cancel();
    _tailscaleIpPoller = Timer.periodic(
      const Duration(seconds: 30),
      (_) async {
        if (state.status != NodeStatus.connected) {
          _stopTailscaleIpPoller();
          return;
        }
        final ip = await _mesh.getTailscaleIp();
        if (ip != null) {
          final hostname = await _mesh.getHostname();
          state = state.copyWith(
            tailscaleIp: ip,
            headscaleMachineName: hostname,
          );
          _logger.i('Background Tailscale IP obtained: $ip');
          _stopTailscaleIpPoller();
          // Flush the discovered IP to the DB immediately.
          await _sendHeartbeatNow();
        }
      },
    );
  }

  void _stopTailscaleIpPoller() {
    _tailscaleIpPoller?.cancel();
    _tailscaleIpPoller = null;
  }

  /// Send a single heartbeat right now, outside the periodic timer.
  /// Used to immediately persist a newly discovered tailscale IP.
  /// Never throws — mirrors the periodic heartbeat's error handling.
  Future<void> _sendHeartbeatNow() async {
    if (state.node == null || state.status != NodeStatus.connected) return;
    try {
      await _api.sendHeartbeat(
        nodeId: state.node!.id,
        tailscaleIp: state.tailscaleIp,
        headscaleMachineName: state.headscaleMachineName,
        proxyPort: state.proxyConfig?.socks5Port,
      );
      _logger.d('Immediate heartbeat sent (tailscaleIp flush)');
    } catch (e) {
      _logger.w('Immediate heartbeat failed (will retry on next tick): $e');
    }
  }

  @override
  void dispose() {
    _stopHeartbeat();
    _stopSessionTimer();
    _stopTailscaleIpPoller();
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

final nodeProvider = StateNotifierProvider<NodeNotifier, NodeState>((ref) {
  return NodeNotifier(
    apiService: ApiService.instance,
    meshService: MeshService(),
  );
});
