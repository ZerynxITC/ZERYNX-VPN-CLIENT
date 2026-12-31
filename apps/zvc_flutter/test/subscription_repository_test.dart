import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/subscriptions/subscription_repository.dart';
import 'package:zvc/subscriptions/subscription_downloader.dart';

class FakeDownloader implements SubscriptionDownloader {
  FakeDownloader(this.content);
  final String content;

  @override
  Future<String> download(Uri uri) async => content;
}

class MemorySecretStore implements SecretStore {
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

void main() {
  late MemorySecretStore store;
  late SubscriptionRepository repository;

  setUp(() {
    store = MemorySecretStore();
    repository = SubscriptionRepository(
      store: store,
      clock: () => DateTime.utc(2026, 12, 31),
    );
  });

  test('HTTPS downloader rejects cleartext URLs before network access', () async {
    final downloader = HttpsSubscriptionDownloader();
    addTearDown(downloader.close);
    await expectLater(
      downloader.download(Uri.parse('http://127.0.0.1:8080/sub')),
      throwsFormatException,
    );
  });

  test('imports profile text into encrypted storage and reloads it', () async {
    const text = 'vless://00000000-0000-0000-0000-000000000001@edge.example:443#DE-Berlin';
    final entry = await repository.importText(name: 'Personal', text: text);

    expect(entry.kind, 'local');
    expect(entry.profileCount, 1);
    expect(store.values.values, contains(text));

    final profiles = await repository.profiles(entry.id);
    expect(profiles, hasLength(1));
    expect(profiles.single.host, 'edge.example');
  });

  test('validates remote URLs and stores remote subscription metadata', () async {
    await expectLater(
      repository.addRemote(name: 'Bad', url: 'http://example.com/sub'),
      throwsFormatException,
    );
    final entry = await repository.addRemote(
      name: 'Remote',
      url: 'https://example.com/subscription',
    );
    expect(entry.kind, 'remote');
    expect(entry.profileCount, 0);

    await repository.storeDownloadedContent(
      entry.id,
      'trojan://secret@node.example:443#NL',
    );
    final refreshed = (await repository.list()).single;
    expect(refreshed.profileCount, 1);
    expect(refreshed.updatedAt, DateTime.utc(2026, 12, 31));
  });

  test('refreshes remote subscription through an injected downloader', () async {
    final entry = await repository.addRemote(
      name: 'Refresh me',
      url: 'https://example.com/sub',
    );
    await repository.refreshRemote(
      entry.id,
      downloader: FakeDownloader('vless://00000000-0000-0000-0000-000000000001@edge.example:443'),
    );
    expect((await repository.profiles(entry.id)), hasLength(1));
    expect((await repository.list()).single.profileCount, 1);
  });

  test('supports enable/disable and complete removal', () async {
    final entry = await repository.importText(
      name: 'Temporary',
      text: 'socks5://user:pass@proxy.example:1080',
    );
    await repository.setEnabled(entry.id, false);
    expect((await repository.list()).single.enabled, isFalse);

    await repository.remove(entry.id);
    expect(await repository.list(), isEmpty);
    expect(store.values.keys.any((key) => key.endsWith(entry.id)), isFalse);
  });

  test('rejects unsupported content and oversized imports', () async {
    await expectLater(
      repository.importText(name: 'Invalid', text: 'not a config'),
      throwsFormatException,
    );
    await expectLater(
      repository.importText(name: 'Large', text: 'x' * (2 * 1024 * 1024 + 1)),
      throwsFormatException,
    );
  });

  test('parses standard subscription usage and expiry headers', () {
    final usage = SubscriptionUsage.fromHeader(
      'upload=1048576; download=2097152; total=10485760; expire=1893456000',
    );
    expect(usage.uploadBytes, 1048576);
    expect(usage.downloadBytes, 2097152);
    expect(usage.totalBytes, 10485760);
    expect(usage.expiresAt, DateTime.fromMillisecondsSinceEpoch(1893456000000, isUtc: true));
  });

  test('persists subscription usage and exports original content', () async {
    const text = 'vless://00000000-0000-0000-0000-000000000001@edge.example:443';
    final entry = await repository.addRemote(
      name: 'Usage',
      url: 'https://example.com/sub',
    );
    await repository.storeDownloadedContent(
      entry.id,
      text,
      usage: const SubscriptionUsage(
        uploadBytes: 100,
        downloadBytes: 900,
        totalBytes: 5000,
      ),
    );
    final saved = (await repository.list()).single;
    expect(saved.uploadBytes, 100);
    expect(saved.downloadBytes, 900);
    expect(saved.totalBytes, 5000);
    expect(await repository.exportText(entry.id), text);
  });
}
