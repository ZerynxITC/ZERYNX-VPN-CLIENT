enum CandidateProtocol { vless, vmess, trojan, shadowsocks, hysteria2, tuic, unknown }

class ConfigCandidate {
  const ConfigCandidate({
    required this.id,
    required this.protocol,
    required this.sourceId,
    this.latencyMs,
    this.downloadMbps,
    this.packetLossPercent,
    this.successRate,
    this.stability,
    this.lastTestedAt,
  });
  final String id;
  final CandidateProtocol protocol;
  final String sourceId;
  final double? latencyMs;
  final double? downloadMbps;
  final double? packetLossPercent;
  final double? successRate;
  final double? stability;
  final DateTime? lastTestedAt;
}
