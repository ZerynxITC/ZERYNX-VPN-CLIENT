import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/engine/xray_config_builder.dart';

void main() {
  final builder = XrayConfigBuilder();

  test('builds VLESS Reality with WebSocket transport and TLS fingerprint', () {
    final config = builder.build(
      'vless://00000000-0000-0000-0000-000000000001@edge.example:443'
      '?encryption=none&security=reality&sni=cdn.example&fp=chrome'
      '&pbk=public-key&sid=abcd&type=ws&host=cdn.example&path=%2Fgateway#edge',
      localPort: 10808,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final stream = outbound['streamSettings'] as Map;
    expect(outbound['protocol'], 'vless');
    expect((outbound['settings'] as Map)['address'], 'edge.example');
    expect(stream['network'], 'ws');
    expect(stream['security'], 'reality');
    expect((stream['realitySettings'] as Map)['publicKey'], 'public-key');
    expect((stream['wsSettings'] as Map)['path'], '/gateway');
    expect(config['inbounds'], isNotEmpty);
  });

  test('builds VMess JSON share links', () {
    final payload = base64.encode(utf8.encode(jsonEncode({
      'add': 'vmess.example',
      'port': '8443',
      'id': '00000000-0000-0000-0000-000000000002',
      'aid': '0',
      'net': 'grpc',
      'tls': 'tls',
      'sni': 'vmess.example',
      'path': '/svc',
    })));
    final config = builder.build('vmess://$payload', localPort: 10809);
    final outbound = (config['outbounds'] as List).first as Map;
    expect(outbound['protocol'], 'vmess');
    expect((outbound['settings'] as Map)['port'], 8443);
    expect((outbound['streamSettings'] as Map)['network'], 'grpc');
  });

  test('builds Trojan TLS and Shadowsocks SIP002 links', () {
    final trojan = builder.build(
      'trojan://password@trojan.example:443?security=tls&sni=trojan.example',
      localPort: 10810,
    );
    expect(((trojan['outbounds'] as List).first as Map)['protocol'], 'trojan');

    final shadowsocks = builder.build(
      'ss://YWVzLTI1Ni1nY206cGFzc3dvcmQ@ss.example:8388#test',
      localPort: 10811,
    );
    final outbound = (shadowsocks['outbounds'] as List).first as Map;
    expect(outbound['protocol'], 'shadowsocks');
    expect((outbound['settings'] as Map)['method'], 'aes-256-gcm');
  });

  test('builds authenticated SOCKS5 and HTTP proxy outbounds', () {
    final socks = builder.build(
      'socks5://user:pass@socks.example:1080',
      localPort: 10813,
    );
    final socksOutbound = (socks['outbounds'] as List).first as Map;
    expect(socksOutbound['protocol'], 'socks');
    final socksServer = ((socksOutbound['settings'] as Map)['servers'] as List).first as Map;
    expect(socksServer['address'], 'socks.example');
    expect((socksServer['users'] as List).first['user'], 'user');

    final http = builder.build(
      'http://proxy-user:proxy-pass@http.example:8080',
      localPort: 10814,
    );
    final httpOutbound = (http['outbounds'] as List).first as Map;
    expect(httpOutbound['protocol'], 'http');
    final httpServer = ((httpOutbound['settings'] as Map)['servers'] as List).first as Map;
    expect((httpServer['users'] as List).first['pass'], 'proxy-pass');
  });

  test('rejects protocols without an implemented outbound adapter', () {
    expect(
      () => builder.build('tuic://secret@node.example:443', localPort: 10812),
      throwsFormatException,
    );
  });
}
