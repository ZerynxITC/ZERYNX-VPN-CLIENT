import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/sources/source_catalog.dart';

void main() {
  group('public source catalog', () {
    test('includes Derafsh, Telegram, and expanded collector feeds', () {
      final ids = publicSources.map((source) => source.id).toSet();
      expect(ids, contains('derafsh-tested-feed'));
      expect(ids, contains('telegram-daily-configs'));
      expect(ids, contains('telegram-patt-channel'));
      expect(ids, contains('idolvpn-mix'));
      expect(ids, contains('3inker-all-not-ru'));
      expect(ids, contains('mohamadfg-wireguard'));
      expect(ids, contains('v2hive-vless'));
      expect(ids, contains('milad-config-collector-iran'));
      expect(ids.length, greaterThanOrEqualTo(50));
    });

    test('Derafsh manifest contributes only accepted, active, safe channel handles', () {
      const manifest = '''
        {
          "accepted": {
            "FastKanfig": {"name": "FastKanfig"},
            "DailyCFG": {"name": "DailyCfg"}
          },
          "sources": ["privatevpns", "new_channel_01", "../invalid", "bad-name"],
          "rejected": {"fastkanfig": {"ok": 0}},
          "pending": {"pending_channel": {"name": "pending_channel"}}
        }
      ''';
      final dynamicSources = parseDerafshChannelManifest(manifest);
      final urls = dynamicSources.map((source) => source.url).toSet();
      expect(urls, contains('https://t.me/s/dailycfg'));
      expect(urls, contains('https://t.me/s/privatevpns'));
      expect(urls, contains('https://t.me/s/new_channel_01'));
      expect(urls, isNot(contains('https://t.me/s/fastkanfig')));
      expect(urls, isNot(contains('https://t.me/s/pending_channel')));
      expect(dynamicSources.any((source) => source.url.contains('..')), isFalse);
    });

    test('malformed Derafsh manifests return an empty source list', () {
      expect(parseDerafshChannelManifest('{broken'), isEmpty);
    });

    test('source identifiers are unique and all source URLs use HTTPS', () {
      final ids = publicSources.map((source) => source.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final source in publicSources) {
        final uri = Uri.parse(source.url);
        expect(uri.scheme, 'https', reason: source.id);
        expect(uri.userInfo, isEmpty, reason: source.id);
        expect(uri.host, isNotEmpty, reason: source.id);
      }
    });
  });
}
