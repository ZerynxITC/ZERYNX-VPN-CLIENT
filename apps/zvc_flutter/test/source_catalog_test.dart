import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/sources/source_catalog.dart';

void main() {
  group('public source catalog', () {
    test('contains the Derafsh public subscription feed', () {
      final derafsh = publicSources.where(
        (source) => source.id == 'derafsh-public-feed',
      );

      expect(derafsh, hasLength(1));
      expect(
        derafsh.single.url,
        'https://cdn.jsdelivr.net/gh/Mehinator/Derafsh@main/derafsh_sub.txt',
      );
    });

    test('source identifiers are unique and all sources use HTTPS', () {
      final ids = publicSources.map((source) => source.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      for (final source in publicSources) {
        expect(Uri.parse(source.url).scheme, 'https', reason: source.id);
      }
    });
  });
}
