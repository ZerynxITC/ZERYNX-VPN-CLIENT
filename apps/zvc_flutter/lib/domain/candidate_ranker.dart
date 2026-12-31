import 'config_candidate.dart';

class RankedCandidate {
  const RankedCandidate(this.candidate, this.score);
  final ConfigCandidate candidate;
  final double score;
}

/// Explainable baseline ranker. Unknown measurements earn no points.
/// A score ranks performance only; it does not certify endpoint trust.
class CandidateRanker {
  const CandidateRanker();

  List<RankedCandidate> rank(Iterable<ConfigCandidate> candidates,
      {DateTime? now}) {
    final results = candidates
        .map((c) => RankedCandidate(c, score(c, now: now)))
        .toList()
      ..sort((a, b) {
        final order = b.score.compareTo(a.score);
        return order == 0 ? a.candidate.id.compareTo(b.candidate.id) : order;
      });
    return results;
  }

  double score(ConfigCandidate c, {DateTime? now}) {
    final latency = c.latencyMs == null ? 0.0 : _inverse(c.latencyMs!, 50, 1200);
    final speed = c.downloadMbps == null ? 0.0 : _linear(c.downloadMbps!, 0, 100);
    final loss = c.packetLossPercent == null
        ? 0.0
        : 1 - _linear(c.packetLossPercent!, 0, 100);
    final success = c.successRate == null ? 0.0 : _linear(c.successRate!, 0, 1);
    final stability = c.stability == null ? 0.0 : _linear(c.stability!, 0, 1);
    var value = latency * .20 +
        speed * .25 +
        loss * .10 +
        success * .30 +
        stability * .15;
    if (c.lastTestedAt != null) {
      final ageHours =
          (now ?? DateTime.now()).difference(c.lastTestedAt!).inHours;
      if (ageHours > 24) {
        value *= 1 - (ageHours - 24).clamp(0, 168) / 168 * .65;
      }
    }
    return (value * 100).clamp(0, 100).toDouble();
  }

  double _linear(double v, double min, double max) =>
      ((v - min) / (max - min)).clamp(0, 1).toDouble();
  double _inverse(double v, double best, double worst) =>
      (1 - _linear(v, best, worst)).clamp(0, 1).toDouble();
}
