import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/domain/config_candidate.dart';
import 'package:zvc/domain/candidate_ranker.dart';

ConfigCandidate candidate(
  String id, {
  String host = 'edge.example',
  int port = 443,
  CandidateProtocol protocol = CandidateProtocol.vless,
  bool verified = true,
  double latency = 80,
  double speed = 18,
  double loss = 0,
  double success = 1,
  double stability = .95,
  String? exitIp,
  String? countryCode,
}) =>
    ConfigCandidate(
      id: id,
      protocol: protocol,
      sourceId: 'feed',
      rawUri: 'vless://$id@$host:$port',
      host: host,
      port: port,
      exitIp: exitIp,
      countryCode: countryCode,
      latencyMs: latency,
      downloadMbps: speed,
      packetLossPercent: loss,
      successRate: success,
      stability: stability,
      protocolVerified: verified,
      lastTestedAt: DateTime.utc(2026, 12, 31),
    );

void main() {
  const ranker = CandidateRanker();

  test('ranks a fast stable candidate above a slow unstable candidate', () {
    final fast = candidate('fast', host: 'fast.example', latency: 40, speed: 28);
    final slow = candidate(
      'slow',
      host: 'slow.example',
      latency: 900,
      speed: 1,
      loss: 20,
      success: .4,
      stability: .3,
    );
    final ranked = ranker.rank([slow, fast], now: DateTime.utc(2026, 12, 31));
    expect(ranked.first.candidate.id, 'fast');
    expect(ranked.first.score, greaterThan(ranked.last.score));
  });

  test('TCP-only and unverified candidates never earn a positive score', () {
    final tcpOnly = candidate('tcp', host: 'tcp.example', verified: false);
    final verified = candidate('verified', host: 'verified.example');
    expect(ranker.score(tcpOnly), 0);
    expect(ranker.score(verified), greaterThan(0));
  });

  test('best shortlist removes duplicate endpoints and caps each protocol', () {
    final candidates = <ConfigCandidate>[
      candidate('one', host: 'one.example', exitIp: '203.0.113.10', countryCode: 'DE', latency: 40),
      candidate('duplicate', host: 'one.example', exitIp: '203.0.113.10', countryCode: 'DE', latency: 200),
      candidate('two', host: 'two.example', exitIp: '203.0.113.20', countryCode: 'DE', latency: 50),
      candidate('three', host: 'three.example', exitIp: '203.0.114.10', countryCode: 'NL'),
      candidate('four', host: 'four.example', exitIp: '203.0.113.30', countryCode: 'DE', latency: 60),
      candidate('five', host: 'five.example', exitIp: '203.0.113.40', countryCode: 'DE', latency: 70),
      candidate('tcp', host: 'tcp.example', verified: false),
    ];
    final best = ranker.bestVerified(
      candidates,
      limit: 10,
      now: DateTime.utc(2026, 12, 31),
    );
    expect(best.map((item) => item.candidate.id), contains('one'));
    expect(best.map((item) => item.candidate.id), contains('two'));
    expect(best, hasLength(4));
    expect(best.any((item) => item.candidate.id == 'five'), isFalse);
    expect(best.any((item) => item.candidate.id == 'duplicate'), isFalse);
    expect(best.any((item) => item.candidate.id == 'tcp'), isFalse);
  });

  test('shortlist honors limit and empty limits', () {
    final candidates = List.generate(
      30,
      (i) => candidate('id-$i', host: 'edge-$i.example'),
    );
    expect(ranker.bestVerified(candidates, limit: 5), hasLength(5));
    expect(ranker.bestVerified(candidates, limit: 0), isEmpty);
  });

  test('uses stable ID ordering for equal unknown scores', () {
    const a = ConfigCandidate(
      id: 'a',
      protocol: CandidateProtocol.unknown,
      sourceId: 'x',
      protocolVerified: true,
      successRate: 1,
    );
    const b = ConfigCandidate(
      id: 'b',
      protocol: CandidateProtocol.unknown,
      sourceId: 'x',
      protocolVerified: true,
      successRate: 1,
    );
    expect(ranker.rank([b, a]).first.candidate.id, 'a');
  });
}
