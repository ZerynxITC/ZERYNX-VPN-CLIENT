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
    this.latencyMs,
    this.downloadMbps,
    this.packetLossPercent,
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
  final double? latencyMs;
  final double? downloadMbps;
  final double? packetLossPercent;
  final double? successRate;
  final double? stability;
  final DateTime? lastTestedAt;
  final bool? protocolVerified;
}
