import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/domain/config_candidate.dart';
import 'package:zvc/domain/network_quality_history.dart';
import 'package:zvc/subscriptions/subscription_repository.dart';

class MemoryStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

ConfigCandidate sample({
  double success = .2,
  double latency = 180,
}) =>
    ConfigCandidate(
      id: 'sha256-profile-id',
      protocol: CandidateProtocol.vless,
      sourceId: 'test',
      rawUri: 'vless://secret@example.com:443',
      host: 'example.com',
      port: 443,
      latencyMs: latency,
      downloadMbps: 12,
      packetLossPercent: 10,
      successRate: success,
      stability: .5,
      protocolVerified: true,
      lastTestedAt: DateTime.now(),
    );

void main() {
  test('stores only numeric quality data and blends prior runs for same network', () async {
    final store = MemoryStore();
    final history = NetworkQualityHistory(
      store: store,
      networkKeyProvider: () async => 'test-network',
    );

    await history.applyAndRecord([sample(success: .2, latency: 180)]);
    final next = await history.applyAndRecord([
      sample(success: .9, latency: 90),
    ]);

    expect(next.single.successRate, closeTo(.69, .001));
    expect(next.single.latencyMs, 135);

    final saved = store.values['zvc.quality.v1.test-network']!;
    expect(saved, contains('sha256-profile-id'));
    expect(saved, isNot(contains('vless://')));
    expect(saved, isNot(contains('secret')));
  });

  test('does not mix history between different network fingerprints', () async {
    final store = MemoryStore();
    final firstNetwork = NetworkQualityHistory(
      store: store,
      networkKeyProvider: () async => 'network-a',
    );
    final secondNetwork = NetworkQualityHistory(
      store: store,
      networkKeyProvider: () async => 'network-b',
    );

    await firstNetwork.applyAndRecord([sample(success: .1)]);
    final fresh = await secondNetwork.applyAndRecord([
      sample(success: .9),
    ]);

    expect(fresh.single.successRate, .9);
    expect(store.values.keys, contains('zvc.quality.v1.network-a'));
    expect(store.values.keys, contains('zvc.quality.v1.network-b'));
  });
}
