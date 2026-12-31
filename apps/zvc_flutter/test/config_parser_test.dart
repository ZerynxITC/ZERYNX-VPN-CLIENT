import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/domain/config_parser.dart';
import 'package:zvc/domain/config_candidate.dart';

void main() {
  final parser = ConfigParser();

  test('parses VLESS endpoint and preserves URI only in memory', () {
    const raw = 'vless://00000000-0000-0000-0000-000000000001@example.com:443?security=tls#DE-Berlin';
    final result = parser.parseText(raw, sourceId: 'fixture');
    expect(result, hasLength(1));
    expect(result.single.protocol, CandidateProtocol.vless);
    expect(result.single.host, 'example.com');
    expect(result.single.port, 443);
    expect(result.single.countryCode, 'DE');
    expect(result.single.rawUri, raw);
  });

  test('parses base64 VMess subscription lines', () {
    final json = jsonEncode({'add': 'node.example', 'port': '8443', 'ps': 'NL Amsterdam'});
    final encoded = base64.encode(utf8.encode(json));
    final result = parser.parseText('vmess://$encoded', sourceId: 'fixture');
    expect(result, hasLength(1));
    expect(result.single.protocol, CandidateProtocol.vmess);
    expect(result.single.host, 'node.example');
    expect(result.single.port, 8443);
  });

  test('deduplicates repeated connection URIs', () {
    const raw = 'trojan://secret@host.example:443#NL';
    final result = parser.parseText('$raw\n$raw', sourceId: 'fixture');
    expect(result, hasLength(1));
  });

  test('rejects malformed and unsupported links', () {
    expect(parser.parseUri('vless://not-a-valid-endpoint', sourceId: 'x'), isNull);
    expect(parser.parseUri('ftp://example.com:21', sourceId: 'x'), isNull);
  });
}
