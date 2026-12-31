import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/engine/xray_config_builder.dart';

void main() {
  final builder = XrayConfigBuilder();

  test('builds Linux full-device TUN with DNS gateway and leak-safe routing', () {
    final config = builder.buildTunnel(
      'vless://00000000-0000-0000-0000-000000000001@edge.example:443?security=tls&sni=edge.example',
      localPort: 10822,
      platform: 'linux',
    );
    final tun = (config['inbounds'] as List).first as Map;
    expect(tun['protocol'], 'tun');
    final settings = tun['settings'] as Map;
    expect(settings['autoSystemDnsToGateway'], isTrue);
    expect(settings['autoSystemRoutingTable'], ['0.0.0.0/0', '::/0']);
    final rules = (config['routing'] as Map)['rules'] as List;
    expect((rules.first as Map)['outboundTag'], 'dns-out');
    expect((config['dns'] as Map)['tag'], 'zvc-dns-in');
  });

  test('builds Windows TUN with WFP DNS leak protection', () {
    final config = builder.buildTunnel(
      'trojan://password@edge.example:443',
      localPort: 10823,
      platform: 'windows',
    );
    final tun = (config['inbounds'] as List).first as Map;
    final settings = tun['settings'] as Map;
    expect(settings['autoSystemWfpBlockLeak'], ['dns', 'misconfigtun']);
    expect(settings['dns'], ['1.1.1.1', '1.0.0.1']);
  });

  test('rejects desktop TUN on Android until VpnService FD adapter exists', () {
    expect(
      () => builder.buildTunnel(
        'vless://00000000-0000-0000-0000-000000000001@edge.example:443',
        localPort: 10824,
        platform: 'android',
      ),
      throwsUnsupportedError,
    );
  });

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
    expect(stream['method'], 'websocket');
    expect(stream['security'], 'reality');
    expect((stream['realitySettings'] as Map)['publicKey'], 'public-key');
    expect((stream['wsSettings'] as Map)['path'], '/gateway');
    expect(config['inbounds'], isNotEmpty);
  });

  test('applies TCP fragmentation and UDP noise final masks', () {
    final fragment = Uri.encodeComponent(jsonEncode({
      'packets': 'tlshello',
      'lengths': ['10-20'],
      'delays': ['10-20'],
    }));
    final noise = Uri.encodeComponent(jsonEncode({
      'type': 'rand',
      'packet': '10-20',
      'delay': '5-10',
    }));
    final config = builder.build(
      'vless://00000000-0000-0000-0000-000000000001@mask.example:443'
      '?security=tls&sni=mask.example&fragment=$fragment&noise=$noise',
      localPort: 10821,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final stream = outbound['streamSettings'] as Map;
    final masks = stream['finalmask'] as Map;
    expect(((masks['tcp'] as List).first as Map)['type'], 'fragment');
    expect(((masks['udp'] as List).first as Map)['type'], 'noise');
  });

  test('configures Encrypted Client Hello from share-link metadata', () {
    const ech = 'AAECAwQFBgcICQ==';
    final config = builder.build(
      'vless://00000000-0000-0000-0000-000000000001@ech.example:443'
      '?type=tcp&security=tls&sni=ech.example&ech=$ech',
      localPort: 10819,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final tls = ((outbound['streamSettings'] as Map)['tlsSettings'] as Map);
    expect(tls['echConfigList'], ech);
  });

  test('preserves XHTTP mode and structured extra settings', () {
    final config = builder.build(
      'vless://00000000-0000-0000-0000-000000000001@xhttp.example:443'
      '?type=xhttp&security=tls&sni=xhttp.example&mode=packet-up'
      '&extra=%7B%22scMaxEachPostBytes%22%3A1000000%7D',
      localPort: 10818,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final stream = outbound['streamSettings'] as Map;
    expect(stream['method'], 'xhttp');
    final settings = stream['xhttpSettings'] as Map;
    expect(settings['mode'], 'packet-up');
    expect((settings['extra'] as Map)['scMaxEachPostBytes'], 1000000);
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
    expect((outbound['streamSettings'] as Map)['method'], 'grpc');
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

  test('builds WireGuard peer settings with route, DNS and keepalive', () {
    final config = builder.build(
      'wireguard://private-key@wg.example:51820'
      '?publickey=server-public&address=10.7.0.2%2F32'
      '&allowedips=0.0.0.0%2F0%2C%3A%3A%2F0&keepalive=25',
      localPort: 10815,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    expect(outbound['protocol'], 'wireguard');
    final settings = outbound['settings'] as Map;
    expect(settings['secretKey'], 'private-key');
    expect(settings['address'], ['10.7.0.2/32']);
    final peer = (settings['peers'] as List).first as Map;
    expect(peer['publicKey'], 'server-public');
    expect(peer['keepAlive'], 25);
    expect(peer['allowedIPs'], ['0.0.0.0/0', '::/0']);
  });

  test('builds MASQUE with an imported WARP device identity', () {
    final identity = Uri.encodeComponent(jsonEncode({
      'privateKey': 'p256-private-key',
      'publicKey': 'p256-public-key',
      'address': ['172.16.0.2/32', '2606:4700:110::2/128'],
    }));
    final config = builder.build(
      'masque://162.159.198.2:443?warp=$identity',
      localPort: 10820,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final stream = outbound['streamSettings'] as Map;
    final masque = stream['masqueSettings'] as Map;
    expect(masque['host'], 'cloudflareaccess.com');
    expect(masque['path'], '/');
    expect((masque['warp'] as Map)['privateKey'], 'p256-private-key');
    expect((stream['tlsSettings'] as Map)['alpn'], ['h2']);
  });

  test('formats IPv6 WireGuard peer endpoints correctly', () {
    final config = builder.build(
      'wireguard://private-key@[2001:db8::1]:51820?publickey=server-public',
      localPort: 10817,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final peer = (((outbound['settings'] as Map)['peers'] as List).first as Map);
    expect(peer['endpoint'], '[2001:db8::1]:51820');
  });

  test('builds MASQUE CONNECT-IP outbound with TLS and HTTP/3', () {
    final config = builder.build(
      'masque://user:pass@masque.example:443?sni=masque.example&alpn=h3',
      localPort: 10816,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    expect(outbound['protocol'], 'masque');
    final stream = outbound['streamSettings'] as Map;
    expect(stream['method'], 'masque');
    expect(stream['security'], 'tls');
    expect((stream['tlsSettings'] as Map)['alpn'], ['h3']);
    final settings = stream['masqueSettings'] as Map;
    expect(settings['user'], 'user');
    expect(settings['pass'], 'pass');
  });

  test('rejects protocols without an implemented outbound adapter', () {
    expect(
      () => builder.build('tuic://secret@node.example:443', localPort: 10812),
      throwsFormatException,
    );
  });
}
