// NodeModel — immutable data class representing a registered NeuroNode.
// Maps directly to the API response from POST /api/v1/nodes/register.
// Headscale-only: wireguardIp was dropped in favour of tailscaleIp.

class NodeModel {
  /// UUID assigned by the server on registration.
  final String id;

  /// Unique identifier for this machine (Windows MachineGuid or Linux UUID).
  final String machineId;

  /// Reserved for future use. Stored as-is by the API.
  final String publicKey;

  /// External IP address of the node (optional, observational only).
  final String? ipAddress;

  /// Headscale-assigned Tailscale IP, e.g. "100.64.0.1".
  /// Populated once the node joins the mesh and sends its first heartbeat
  /// with this field set.
  final String? tailscaleIp;

  /// Port the local SOCKS5 / HTTP CONNECT proxy is listening on. Reported via
  /// heartbeat once [ProxyService] is up.
  final int? proxyPort;

  /// Node status: "online" or "offline".
  final String status;

  /// Timestamp of the last heartbeat received by the server.
  final DateTime? lastSeen;

  /// NeuroNode app version string reported on registration.
  final String? version;

  /// When this node record was first created on the server.
  final DateTime createdAt;

  /// When this node record was last updated on the server.
  final DateTime updatedAt;

  const NodeModel({
    required this.id,
    required this.machineId,
    required this.publicKey,
    this.ipAddress,
    this.tailscaleIp,
    this.proxyPort,
    required this.status,
    this.lastSeen,
    this.version,
    required this.createdAt,
    required this.updatedAt,
  });

  /// True when the server considers this node online.
  bool get isOnline => status == 'online';

  /// True when this node has joined the Headscale mesh.
  bool get isInMesh => tailscaleIp != null;

  /// Deserialise from the snake_case JSON returned by the API.
  factory NodeModel.fromJson(Map<String, dynamic> json) {
    return NodeModel(
      id: json['id'] as String,
      machineId: json['machine_id'] as String,
      publicKey: json['public_key'] as String,
      ipAddress: json['ip_address'] as String?,
      tailscaleIp: json['tailscale_ip'] as String?,
      proxyPort: json['proxy_port'] as int?,
      status: json['status'] as String,
      lastSeen: json['last_seen'] != null
          ? DateTime.parse(json['last_seen'] as String)
          : null,
      version: json['version'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  /// Serialise to snake_case JSON (for debug / logging only).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'machine_id': machineId,
      'public_key': publicKey,
      'ip_address': ipAddress,
      'tailscale_ip': tailscaleIp,
      'proxy_port': proxyPort,
      'status': status,
      'last_seen': lastSeen?.toIso8601String(),
      'version': version,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  NodeModel copyWith({
    String? id,
    String? machineId,
    String? publicKey,
    String? ipAddress,
    String? tailscaleIp,
    int? proxyPort,
    String? status,
    DateTime? lastSeen,
    String? version,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return NodeModel(
      id: id ?? this.id,
      machineId: machineId ?? this.machineId,
      publicKey: publicKey ?? this.publicKey,
      ipAddress: ipAddress ?? this.ipAddress,
      tailscaleIp: tailscaleIp ?? this.tailscaleIp,
      proxyPort: proxyPort ?? this.proxyPort,
      status: status ?? this.status,
      lastSeen: lastSeen ?? this.lastSeen,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() =>
      'NodeModel(id: ${id.substring(0, 8)}..., machineId: $machineId, '
      'status: $status, tailscaleIp: $tailscaleIp, proxyPort: $proxyPort)';
}
