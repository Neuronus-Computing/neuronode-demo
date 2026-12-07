// ApiService — local JSON fixture client for the NeuroNode public UI demo.
// No remote HTTP. Register / heartbeat / deregister / status read from assets/mock/.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:logger/logger.dart';

import '../models/node_model.dart';

// ---------------------------------------------------------------------------
// Exceptions
// ---------------------------------------------------------------------------

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetworkError;

  const ApiException({
    required this.message,
    this.statusCode,
    this.isNetworkError = false,
  });

  @override
  String toString() => 'ApiException($statusCode): $message';
}

// ---------------------------------------------------------------------------
// Result types
// ---------------------------------------------------------------------------

/// Returned by [ApiService.registerNode].
///
/// Demo build: Headscale keys are always null — no mesh join is attempted.
class NodeRegistrationResult {
  final NodeModel node;

  /// Always null in the public demo (no Headscale backend).
  final String? headscaleAuthKey;

  /// Always null in the public demo (no Headscale backend).
  final String? headscaleServerUrl;

  const NodeRegistrationResult({
    required this.node,
    this.headscaleAuthKey,
    this.headscaleServerUrl,
  });

  /// True when the server returned Headscale credentials we can use.
  bool get hasHeadscale =>
      headscaleAuthKey != null &&
      headscaleServerUrl != null &&
      headscaleAuthKey!.isNotEmpty &&
      headscaleServerUrl!.isNotEmpty;
}

// ---------------------------------------------------------------------------
// ApiService
// ---------------------------------------------------------------------------

class ApiService {
  static final ApiService _instance = ApiService._internal();

  factory ApiService() => _instance;
  static ApiService get instance => _instance;

  final Logger _logger = Logger();

  static const String _registerAsset = 'assets/mock/register.json';
  static const String _statusAsset = 'assets/mock/status.json';

  ApiService._internal();

  /// Register this machine using a local mock fixture (no network).
  Future<NodeRegistrationResult> registerNode({
    required String machineId,
    required String publicKey,
    String? version,
  }) async {
    _logger.d('Demo API → registerNode ($machineId)');
    await Future<void>.delayed(const Duration(milliseconds: 80));

    final body = await _loadJson(_registerAsset);
    final nodeJson = Map<String, dynamic>.from(body['node'] as Map);
    nodeJson['machine_id'] = machineId;
    nodeJson['public_key'] = publicKey;
    if (version != null) {
      nodeJson['version'] = version;
    }
    nodeJson['updated_at'] = DateTime.now().toUtc().toIso8601String();

    return NodeRegistrationResult(
      node: NodeModel.fromJson(nodeJson),
      headscaleAuthKey: body['headscale_auth_key'] as String?,
      headscaleServerUrl: body['headscale_server_url'] as String?,
    );
  }

  /// Demo no-op heartbeat — keeps the UI session alive without a backend.
  Future<void> sendHeartbeat({
    required String nodeId,
    String? ipAddress,
    String? tailscaleIp,
    String? headscaleMachineName,
    int? proxyPort,
  }) async {
    _logger.d(
      'Demo API → heartbeat node=$nodeId '
      'tailscaleIp=$tailscaleIp proxyPort=$proxyPort',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// Demo no-op deregister.
  Future<void> deregisterNode(String nodeId) async {
    _logger.d('Demo API → deregisterNode ($nodeId)');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// Returns demo server status from fixtures.
  Future<Map<String, dynamic>> getServerStatus() async {
    try {
      return await _loadJson(_statusAsset);
    } catch (e) {
      _logger.w('getServerStatus failed: $e');
      return {'status': 'error', 'database': 'unreachable'};
    }
  }

  Future<Map<String, dynamic>> _loadJson(String assetPath) async {
    final raw = await rootBundle.loadString(assetPath);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(message: 'Invalid fixture at $assetPath');
    }
    return decoded;
  }
}
