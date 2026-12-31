import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/domain/config_candidate.dart';
import 'package:zvc/domain/candidate_ranker.dart';

void main() {
  const ranker = CandidateRanker();
  test('ranks a fast stable candidate above a slow unstable candidate', () {
    const fast = ConfigCandidate(
      id: 'fast', protocol: CandidateProtocol.vless, sourceId: 'curated',
      latencyMs: 40, downloadMbps: 75, packetLossPercent: 0,
      successRate: 1, stability: .98,
    );
    const slow = ConfigCandidate(
      id: 'slow', protocol: CandidateProtocol.vless, sourceId: 'public',
      latencyMs: 900, downloadMbps: 1, packetLossPercent: 20,
      successRate: .4, stability: .3,
    );
    final ranked = ranker.rank([slow, fast]);
    expect(ranked.first.candidate.id, 'fast');
    expect(ranked.first.score, greaterThan(ranked.last.score));
  });
  test('uses stable ID ordering for equal unknown scores', () {
    const a = ConfigCandidate(id: 'a', protocol: CandidateProtocol.unknown, sourceId: 'x');
    const b = ConfigCandidate(id: 'b', protocol: CandidateProtocol.unknown, sourceId: 'x');
    expect(ranker.rank([b, a]).first.candidate.id, 'a');
  });
}
