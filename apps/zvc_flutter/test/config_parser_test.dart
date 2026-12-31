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

  test('imports standard WireGuard configuration text', () {
    const config = '''
[Interface]
PrivateKey = client-private
Address = 10.9.0.2/32
DNS = 1.1.1.1

[Peer]
PublicKey = server-public
PresharedKey = shared-secret
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = wg.example:51820
PersistentKeepalive = 25
''';
    final candidates = parser.parseText(config, sourceId: 'wireguard-file');
    expect(candidates, hasLength(1));
    expect(candidates.single.protocol, CandidateProtocol.wireguard);
    expect(candidates.single.host, 'wg.example');
    expect(candidates.single.port, 51820);
    expect(candidates.single.rawUri, contains('server-public'));
  });

  test('parses AnyTLS share links', () {
    final candidate = parser.parseUri(
      'anytls://secret@anytls.example:443?sni=cdn.example',
      sourceId: 'fixture',
    );
    expect(candidate, isNotNull);
    expect(candidate!.protocol, CandidateProtocol.anytls);
    expect(candidate.host, 'anytls.example');
    expect(candidate.port, 443);
  });

  test('parses MASQUE share links', () {
    final candidate = parser.parseUri(
      'masque://user:pass@masque.example:443',
      sourceId: 'fixture',
    );
    expect(candidate, isNotNull);
    expect(candidate!.protocol, CandidateProtocol.masque);
    expect(candidate.host, 'masque.example');
    expect(candidate.port, 443);
  });

  test('parses WireGuard endpoint share links', () {
    final candidate = parser.parseUri(
      'wireguard://private-key@wg.example:51820?publickey=server-public',
      sourceId: 'fixture',
    );
    expect(candidate, isNotNull);
    expect(candidate!.protocol, CandidateProtocol.wireguard);
    expect(candidate.host, 'wg.example');
    expect(candidate.port, 51820);
  });

  test('parses SOCKS5 and HTTP proxy profiles', () {
    final socks = parser.parseUri(
      'socks5://user:pass@socks.example:1080#SOCKS',
      sourceId: 'fixture',
    );
    expect(socks, isNotNull);
    expect(socks!.protocol, CandidateProtocol.socks);
    expect(socks.host, 'socks.example');
    expect(socks.port, 1080);

    final http = parser.parseUri(
      'http://proxy.example:8080#HTTP',
      sourceId: 'fixture',
    );
    expect(http, isNotNull);
    expect(http!.protocol, CandidateProtocol.http);
    expect(http.port, 8080);
  });

  test('rejects malformed and unsupported links', () {
    expect(parser.parseUri('vless://not-a-valid-endpoint', sourceId: 'x'), isNull);
    expect(parser.parseUri('ftp://example.com:21', sourceId: 'x'), isNull);
  });
}
