import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/sources/source_catalog.dart';

void main() {
  group('public source catalog', () {
    test('includes Derafsh aggregate feed and tracked Telegram sources', () {
      final ids = publicSources.map((source) => source.id).toSet();
      expect(ids, contains('derafsh-tested-feed'));
      expect(ids, contains('telegram-daily-configs'));
      expect(ids, contains('telegram-patt-channel'));
      expect(ids, contains('telegram-aras-updates'));
      expect(ids.length, greaterThanOrEqualTo(40));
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
