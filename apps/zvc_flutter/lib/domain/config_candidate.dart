enum CandidateProtocol { vless, vmess, trojan, shadowsocks, hysteria2, anytls, socks, http, wireguard, masque, tuic, unknown }

class ConfigCandidate {
  const ConfigCandidate({
    required this.id,
    required this.protocol,
    required this.sourceId,
    this.rawUri,
    this.host,
    this.port,
    this.name,
    this.countryCode,
    this.exitIp,
    this.exitColo,
    this.latencyMs,
    this.downloadMbps,
    this.packetLossPercent,
    this.probeFailurePercent,
    this.successRate,
    this.stability,
    this.lastTestedAt,
    this.protocolVerified,
  });

  final String id;
  final CandidateProtocol protocol;
  final String sourceId;
  /// Secret-bearing connection URI. Never include this value in logs or analytics.
  final String? rawUri;
  final String? host;
  final int? port;
  final String? name;
  final String? countryCode;
  /// Exit address observed through the proxy, never the user's local address.
  final String? exitIp;
  final String? exitColo;
  final double? latencyMs;
  final double? downloadMbps;
  final double? packetLossPercent;
  /// Fraction of independent HTTPS probe endpoints that failed (not ICMP packet loss).
  final double? probeFailurePercent;
  final double? successRate;
  final double? stability;
  final DateTime? lastTestedAt;
  final bool? protocolVerified;

  ConfigCandidate copyWith({
    String? rawUri,
    String? countryCode,
    String? exitIp,
    String? exitColo,
    double? latencyMs,
    double? downloadMbps,
    double? packetLossPercent,
    double? probeFailurePercent,
    double? successRate,
    double? stability,
    DateTime? lastTestedAt,
    bool? protocolVerified,
  }) =>
      ConfigCandidate(
        id: id,
        protocol: protocol,
        sourceId: sourceId,
        rawUri: rawUri ?? this.rawUri,
        host: host,
        port: port,
        name: name,
        countryCode: countryCode ?? this.countryCode,
        exitIp: exitIp ?? this.exitIp,
        exitColo: exitColo ?? this.exitColo,
        latencyMs: latencyMs ?? this.latencyMs,
        downloadMbps: downloadMbps ?? this.downloadMbps,
        packetLossPercent: packetLossPercent ?? this.packetLossPercent,
        probeFailurePercent: probeFailurePercent ?? this.probeFailurePercent,
        successRate: successRate ?? this.successRate,
        stability: stability ?? this.stability,
        lastTestedAt: lastTestedAt ?? this.lastTestedAt,
        protocolVerified: protocolVerified ?? this.protocolVerified,
      );
}
