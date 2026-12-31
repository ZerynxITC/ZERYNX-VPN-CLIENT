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

  test('builds Android VpnService TUN config with explicit interface addresses', () {
    final config = builder.buildTunnel(
      'vless://00000000-0000-0000-0000-000000000001@edge.example:443',
      localPort: 10824,
      platform: 'android',
    );
    final tun = (config['inbounds'] as List).first as Map;
    expect(tun['protocol'], 'tun');
    final settings = tun['settings'] as Map;
    expect(settings['gateway'], ['10.111.0.1/30', 'fd00:7a76:63::1/126']);
    expect(settings.containsKey('autoSystemRoutingTable'), isFalse);
    expect(settings.containsKey('autoOutboundsInterface'), isFalse);
  });

  test('builds VLESS TLS over WebSocket with host and path', () {
    final config = builder.build(
      'vless://00000000-0000-0000-0000-000000000001@edge.example:443'
      '?encryption=none&security=tls&sni=cdn.example&fp=chrome'
      '&type=ws&host=cdn.example&path=%2Fgateway#edge',
      localPort: 10808,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final stream = outbound['streamSettings'] as Map;
    expect(outbound['protocol'], 'vless');
    expect((outbound['settings'] as Map)['address'], 'edge.example');
    expect(stream['method'], 'websocket');
    expect(stream['security'], 'tls');
    expect((stream['tlsSettings'] as Map)['serverName'], 'cdn.example');
    expect((stream['wsSettings'] as Map)['path'], '/gateway');
    expect(config['inbounds'], isNotEmpty);
  });

  test('builds VLESS REALITY over gRPC', () {
    final config = builder.build(
      'vless://00000000-0000-0000-0000-000000000001@edge.example:443'
      '?encryption=none&security=reality&sni=cdn.example&fp=chrome'
      '&pbk=public-key&sid=abcd&type=grpc&serviceName=gateway#edge',
      localPort: 10825,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    final stream = outbound['streamSettings'] as Map;
    expect(stream['method'], 'grpc');
    expect(stream['security'], 'reality');
    expect((stream['realitySettings'] as Map)['publicKey'], 'public-key');
    expect((stream['grpcSettings'] as Map)['serviceName'], 'gateway');
  });

  test('rejects REALITY without a public key', () {
    expect(
      () => builder.build(
        'vless://00000000-0000-0000-0000-000000000001@edge.example:443'
        '?security=reality&type=tcp',
        localPort: 10829,
      ),
      throwsFormatException,
    );
  });

  test('rejects REALITY over WebSocket', () {
    expect(
      () => builder.build(
        'vless://00000000-0000-0000-0000-000000000001@edge.example:443'
        '?security=reality&pbk=public-key&type=ws',
        localPort: 10826,
      ),
      throwsFormatException,
    );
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

  test('builds unauthenticated SOCKS5 and rejects malformed credentials', () {
    final unauthenticated = builder.build(
      'socks5://socks.example:1080',
      localPort: 10832,
    );
    final outbound = ((unauthenticated['outbounds'] as List).first as Map);
    final server = (((outbound['settings'] as Map)['servers'] as List).first as Map);
    expect(outbound['protocol'], 'socks');
    expect(server.containsKey('users'), isFalse);

    expect(
      () => builder.build('socks5://username-only@socks.example:1080', localPort: 10833),
      throwsFormatException,
    );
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

  test('builds AnyTLS outbound with password and TLS server name', () {
    final config = builder.build(
      'anytls://secret@anytls.example:443?sni=cdn.example&fp=chrome',
      localPort: 10831,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    expect(outbound['protocol'], 'anytls');
    final settings = outbound['settings'] as Map;
    expect(settings['password'], 'secret');
    expect(settings['address'], 'anytls.example');
    final stream = outbound['streamSettings'] as Map;
    expect(stream['security'], 'tls');
    expect((stream['tlsSettings'] as Map)['serverName'], 'cdn.example');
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

  test('preserves WireGuard MTU, PSK, keepalive, reserved bytes and routes', () {
    final config = builder.build(
      'wireguard://private-key@wg.example:51820'
      '?publickey=server-key&presharedkey=peer-psk&keepalive=25'
      '&mtu=1380&reserved=1,2,3&address=10.0.0.2%2F32'
      '&allowedips=0.0.0.0%2F0&dns=1.1.1.1',
      localPort: 10828,
    );
    final settings = ((config['outbounds'] as List).first as Map)['settings'] as Map;
    expect(settings['mtu'], 1380);
    expect(settings['reserved'], [1, 2, 3]);
    expect(settings['address'], ['10.0.0.2/32']);
    expect(settings['remoteDNS'], ['1.1.1.1']);
    expect(settings['noKernelTun'], isTrue);
    final peer = (settings['peers'] as List).first as Map;
    expect(peer['preSharedKey'], 'peer-psk');
    expect(peer['keepAlive'], 25);
    expect(peer['allowedIPs'], ['0.0.0.0/0']);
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

  test('builds Hysteria2 with transport auth and Salamander obfuscation', () {
    final config = builder.build(
      'hysteria2://secret@hy2.example:443?sni=hy2.example&obfs=salamander&obfs-password=mask-secret&upmbps=50&downmbps=100&hop_ports=20000-30000&hop_interval=10',
      localPort: 10827,
    );
    final outbound = (config['outbounds'] as List).first as Map;
    expect(outbound['protocol'], 'hysteria');
    final settings = outbound['settings'] as Map;
    expect(settings['version'], 2);
    expect(settings.containsKey('auth'), isFalse);
    final stream = outbound['streamSettings'] as Map;
    expect(stream['method'], 'hysteria');
    expect((stream['hysteriaSettings'] as Map)['auth'], 'secret');
    final finalMask = stream['finalmask'] as Map;
    expect((((finalMask['udp'] as List).first as Map)['type']), 'salamander');
    final quic = finalMask['quicParams'] as Map;
    expect(quic['brutalUp'], '50 mbps');
    expect(quic['brutalDown'], '100 mbps');
    expect((quic['udpHop'] as Map)['ports'], '20000-30000');
    expect((quic['udpHop'] as Map)['interval'], 10);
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

  test('builds a desktop full-device TUN configuration with DNS routing', () {
    final config = builder.buildTunnel(
      'vless://user-id@proxy.example:443?security=tls&type=ws&host=cdn.example&path=%2Fedge',
      localPort: 10830,
      platform: 'linux',
    );
    final inbounds = config['inbounds'] as List;
    final tun = inbounds.firstWhere((item) => (item as Map)['tag'] == 'zvc-tun-in') as Map;
    expect(tun['protocol'], 'tun');
    final tunSettings = tun['settings'] as Map;
    expect(tunSettings['mtu'], 1420);
    expect(tunSettings['autoSystemRoutingTable'], ['0.0.0.0/0', '::/0']);
    expect(tunSettings['autoSystemDnsToGateway'], isTrue);
    final rules = ((config['routing'] as Map)['rules'] as List).cast<Map>();
    expect(rules.any((rule) { final tags = rule['inboundTag']; return tags is List && tags.contains('zvc-tun-in') && rule['outboundTag'] == 'proxy'; }), isTrue);
    expect((config['dns'] as Map)['servers'], isNotEmpty);
  });

  test('routes Android TUN inbound traffic through the proxy outbound', () {
    final config = builder.buildTunnel(
      'vless://user-id@proxy.example:443',
      localPort: 10831,
      platform: 'android',
    );
    final rules = ((config['routing'] as Map)['rules'] as List).cast<Map>();
    expect(
      rules.any((rule) {
        final tags = rule['inboundTag'];
        return tags is List &&
            tags.contains('zvc-tun-in') &&
            rule['outboundTag'] == 'proxy';
      }),
      isTrue,
    );
  });
}
