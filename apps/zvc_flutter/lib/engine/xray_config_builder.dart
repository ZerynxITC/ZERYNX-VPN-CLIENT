import 'dart:convert';
import 'dart:io';

/// Produces Xray-core JSON from common share-link formats. The connection URI
/// contains credentials; callers must not log or persist it in diagnostics.
class XrayConfigBuilder {
  Map<String, dynamic> build(String rawUri, {required int localPort}) {
    final outbound = _outbound(rawUri);
    return {
      'log': {'loglevel': 'warning'},
      'inbounds': [_httpInbound(localPort)],
      'outbounds': [
        outbound,
        {'tag': 'direct', 'protocol': 'freedom'},
        {'tag': 'block', 'protocol': 'blackhole'},
      ],
      'routing': {
        'domainStrategy': 'AsIs',
        'rules': [
          {'type': 'field', 'inboundTag': ['zvc-http-in'], 'outboundTag': 'proxy'}
        ],
      },
    };
  }

  /// Builds a full-device Xray TUN configuration for desktop operating systems.
  /// Linux DNS is redirected through systemd-resolved; Windows DNS leak filters
  /// are enabled. macOS routes DNS traffic through the TUN but leaves resolver
  /// selection to the OS.
  Map<String, dynamic> buildTunnel(
    String rawUri, {
    required int localPort,
    required String platform,
  }) {
    if (!const {'windows', 'linux', 'macos', 'android'}.contains(platform)) {
      throw UnsupportedError('Xray TUN is unavailable on $platform');
    }
    final outbound = _outbound(rawUri);
    final tunSettings = <String, dynamic>{
      'mtu': 1420,
      'gateway': platform == 'android'
          ? ['10.111.0.1/30', 'fd00:7a76:63::1/126']
          : ['198.18.0.1/30', 'fd00:7a76:63::1/126'],
      if (platform != 'android') ...{
        'autoSystemRoutingTable': ['0.0.0.0/0', '::/0'],
        'autoOutboundsInterface': 'auto',
      },
      if (platform == 'linux') 'autoSystemDnsToGateway': true,
      if (platform == 'windows') ...{
        'dns': ['1.1.1.1', '1.0.0.1'],
        'autoSystemWfpBlockLeak': ['dns', 'misconfigtun'],
      },
    };
    return {
      'log': {'loglevel': 'warning'},
      'dns': {
        'servers': [
          'https://1.1.1.1/dns-query',
          'https://8.8.8.8/dns-query',
        ],
        'tag': 'zvc-dns-in',
        'queryStrategy': 'UseIP',
        'enableParallelQuery': true,
        'serveStale': true,
        'serveExpiredTTL': 300,
      },
      'inbounds': [
        {
          'tag': 'zvc-tun-in',
          'protocol': 'tun',
          'settings': tunSettings,
        },
        _httpInbound(localPort),
      ],
      'outbounds': [
        outbound,
        {'tag': 'direct', 'protocol': 'freedom'},
        {'tag': 'block', 'protocol': 'blackhole'},
        {'tag': 'dns-out', 'protocol': 'dns', 'settings': {}},
      ],
      'routing': {
        'domainStrategy': 'IPIfNonMatch',
        'rules': [
          {
            'type': 'field',
            'inboundTag': ['zvc-tun-in'],
            'port': '53',
            'network': 'tcp,udp',
            'outboundTag': 'dns-out',
          },
          {
            'type': 'field',
            'inboundTag': ['zvc-dns-in'],
            'outboundTag': 'proxy',
          },
          {
            'type': 'field',
            'ip': ['geoip:private'],
            'outboundTag': 'direct',
          },
          {
            'type': 'field',
            'inboundTag': ['zvc-tun-in'],
            'outboundTag': 'proxy',
          },
          {
            'type': 'field',
            'inboundTag': ['zvc-http-in'],
            'outboundTag': 'proxy',
          },
        ],
      },
    };
  }

  Map<String, dynamic> _httpInbound(int localPort) => {
        'tag': 'zvc-http-in',
        'listen': '127.0.0.1',
        'port': localPort,
        'protocol': 'http',
        'settings': {'allowTransparent': false},
      };

  Map<String, dynamic> _outbound(String rawUri) {
    final scheme = rawUri.split('://').first.toLowerCase();
    return switch (scheme) {
      'vless' => _vless(rawUri),
      'vmess' => _vmess(rawUri),
      'trojan' => _trojan(rawUri),
      'ss' => _shadowsocks(rawUri),
      'hy2' || 'hysteria2' => _hysteria2(rawUri),
      'anytls' => _anytls(rawUri),
      'socks' || 'socks5' => _socks(rawUri),
      'http' || 'https' => _httpProxy(rawUri),
      'wireguard' || 'wg' => _wireguard(rawUri),
      'masque' => _masque(rawUri),
      _ => throw FormatException('Unsupported Xray protocol: $scheme'),
    };
  }

  Map<String, dynamic> _vless(String raw) {
    final uri = _uriWithoutFragment(raw);
    final q = uri.queryParameters;
    final settings = <String, dynamic>{
      'address': uri.host,
      'port': _port(uri),
      'id': Uri.decodeComponent(uri.userInfo),
      'encryption': q['encryption'] ?? 'none',
      'level': 0,
    };
    if ((q['flow'] ?? '').isNotEmpty) settings['flow'] = q['flow'];
    return {
      'tag': 'proxy',
      'protocol': 'vless',
      'settings': settings,
      'streamSettings': _stream(q, uri.host, 'none'),
    };
  }

  Map<String, dynamic> _vmess(String raw) {
    final payload = raw.substring(raw.indexOf('://') + 3).split('#').first;
    final jsonText = utf8.decode(base64.decode(base64.normalize(payload)));
    final v = jsonDecode(jsonText) as Map<String, dynamic>;
    final address = (v['add'] ?? '').toString();
    final port = int.tryParse((v['port'] ?? '').toString());
    final id = (v['id'] ?? '').toString();
    if (address.isEmpty || port == null || port < 1 || port > 65535 || id.isEmpty) {
      throw const FormatException('Invalid VMess endpoint');
    }
    final host = (v['host'] ?? v['sni'] ?? address).toString();
    final network = (v['net'] ?? 'tcp').toString();
    final path = (v['path'] ?? '/').toString();
    final stream = _transport(network, host, path, v['type']?.toString(),
        mode: v['mode']?.toString(), extra: v['extra']?.toString());
    _secure(
      stream,
      (v['tls'] == 'tls') ? 'tls' : 'none',
      (v['sni'] ?? host).toString(),
      v['fp']?.toString(),
      null,
      null,
      null,
      v['alpn']?.toString(),
      echConfigList: v['ech']?.toString() ?? v['echConfigList']?.toString(),
    );
    return {
      'tag': 'proxy',
      'protocol': 'vmess',
      'settings': {
        'address': address,
        'port': port,
        'id': id,
        'alterId': int.tryParse((v['aid'] ?? '0').toString()) ?? 0,
        'security': (v['scy'] ?? 'auto').toString(),
      },
      'streamSettings': stream,
    };
  }

  Map<String, dynamic> _trojan(String raw) {
    final uri = _uriWithoutFragment(raw);
    final q = uri.queryParameters;
    return {
      'tag': 'proxy',
      'protocol': 'trojan',
      'settings': {
        'address': uri.host,
        'port': _port(uri),
        'password': Uri.decodeComponent(uri.userInfo),
      },
      'streamSettings': _stream(q, uri.host, 'tls'),
    };
  }

  Map<String, dynamic> _shadowsocks(String raw) {
    final uri = _uriWithoutFragment(raw);
    var userInfo = Uri.decodeComponent(uri.userInfo);
    if (!userInfo.contains(':')) {
      userInfo = utf8.decode(base64.decode(base64.normalize(userInfo)));
    }
    final separator = userInfo.indexOf(':');
    if (separator < 1 || separator == userInfo.length - 1) {
      throw const FormatException('Invalid Shadowsocks credentials');
    }
    return {
      'tag': 'proxy',
      'protocol': 'shadowsocks',
      'settings': {
        'address': uri.host,
        'port': _port(uri),
        'method': userInfo.substring(0, separator),
        'password': userInfo.substring(separator + 1),
      },
    };
  }

  Map<String, dynamic> _socks(String raw) {
    final uri = _uriWithoutFragment(raw);
    final userInfo = Uri.decodeComponent(uri.userInfo);
    final users = <Map<String, dynamic>>[];
    if (userInfo.isNotEmpty) {
      final separator = userInfo.indexOf(':');
      if (separator < 1) {
        throw const FormatException('Invalid SOCKS credentials');
      }
      users.add({
        'user': userInfo.substring(0, separator),
        'pass': userInfo.substring(separator + 1),
      });
    }
    return {
      'tag': 'proxy',
      'protocol': 'socks',
      'settings': {
        'servers': [
          {
            'address': uri.host,
            'port': _port(uri),
            if (users.isNotEmpty) 'users': users,
          }
        ],
      },
    };
  }

  Map<String, dynamic> _httpProxy(String raw) {
    final uri = _uriWithoutFragment(raw);
    final userInfo = Uri.decodeComponent(uri.userInfo);
    final users = <Map<String, dynamic>>[];
    if (userInfo.isNotEmpty) {
      final separator = userInfo.indexOf(':');
      if (separator < 1) {
        throw const FormatException('Invalid HTTP proxy credentials');
      }
      users.add({
        'user': userInfo.substring(0, separator),
        'pass': userInfo.substring(separator + 1),
      });
    }
    final outbound = <String, dynamic>{
      'tag': 'proxy',
      'protocol': 'http',
      'settings': {
        'servers': [
          {
            'address': uri.host,
            'port': _port(uri),
            if (users.isNotEmpty) 'users': users,
          }
        ],
      },
    };
    if (uri.scheme.toLowerCase() == 'https') {
      final stream = <String, dynamic>{'method': 'raw'};
      _secure(stream, 'tls', uri.host, null, null, null, null, null);
      outbound['streamSettings'] = stream;
    }
    return outbound;
  }

  Map<String, dynamic> _wireguard(String raw) {
    final uri = _uriWithoutFragment(raw);
    final q = uri.queryParameters;
    final privateKey = Uri.decodeComponent(uri.userInfo);
    final publicKey = q['publickey'] ?? q['publicKey'] ?? '';
    if (privateKey.isEmpty || publicKey.isEmpty) {
      throw const FormatException('WireGuard requires private and peer public keys');
    }
    final endpointHost = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    final allowedIPs = (q['allowedips'] ?? q['allowedIPs'] ?? '0.0.0.0/0,::/0')
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    final dns = (q['dns'] ?? '1.1.1.1,1.0.0.1,2606:4700:4700::1111,2606:4700:4700::1001')
        .split(',')
        .map((value) => value.trim())
        .where((value) => InternetAddress.tryParse(value) != null)
        .toList();
    final address = (q['address'] ?? '10.0.0.1,fd59:7153:2388:b5fd::1')
        .split(',')
        .map((value) => value.trim())
        .where((value) => InternetAddress.tryParse(value.split('/').first) != null)
        .toList();
    final reservedRaw = q['reserved'];
    List<int>? reserved;
    if (reservedRaw != null && reservedRaw.isNotEmpty) {
      reserved = reservedRaw.split(',').map((value) => int.parse(value.trim())).toList();
      if (reserved.length != 3 || reserved.any((value) => value < 0 || value > 255)) {
        throw const FormatException('WireGuard reserved must contain three bytes');
      }
    }
    final mtu = int.tryParse(q['mtu'] ?? '') ?? 1420;
    if (mtu < 576 || mtu > 9000) {
      throw const FormatException('WireGuard MTU is outside the supported range');
    }
    final peer = <String, dynamic>{
      'endpoint': '$endpointHost:${_port(uri)}',
      'publicKey': publicKey,
      'allowedIPs': allowedIPs,
      if ((q['presharedkey'] ?? q['preSharedKey'] ?? '').isNotEmpty)
        'preSharedKey': q['presharedkey'] ?? q['preSharedKey'],
      if ((int.tryParse(q['keepalive'] ?? q['persistentKeepalive'] ?? '') ?? 0) > 0)
        'keepAlive': int.parse(q['keepalive'] ?? q['persistentKeepalive']!),
    };
    return {
      'tag': 'proxy',
      'protocol': 'wireguard',
      'settings': {
        'secretKey': privateKey,
        'address': address.isEmpty ? ['10.0.0.1'] : address,
        'peers': [peer],
        'mtu': mtu,
        if (reserved != null) 'reserved': reserved,
        'remoteDNS': dns.isEmpty ? ['1.1.1.1', '1.0.0.1'] : dns,
        'noKernelTun': true,
      },
    };
  }

  Map<String, dynamic> _masque(String raw) {
    final uri = _uriWithoutFragment(raw);
    final q = uri.queryParameters;
    final credentials = Uri.decodeComponent(uri.userInfo);
    String? user;
    String? password;
    if (credentials.isNotEmpty) {
      final separator = credentials.indexOf(':');
      if (separator < 1) {
        throw const FormatException('MASQUE credentials must be username:password');
      }
      user = credentials.substring(0, separator);
      password = credentials.substring(separator + 1);
    }
    Map<String, dynamic>? warp;
    if ((q['warp'] ?? '').isNotEmpty) {
      final decoded = jsonDecode(q['warp']!) as Map<String, dynamic>;
      final addresses = decoded['address'];
      if ((decoded['privateKey'] ?? '').toString().isEmpty ||
          (decoded['publicKey'] ?? '').toString().isEmpty ||
          addresses is! List ||
          addresses.isEmpty ||
          addresses.any((value) => value is! String)) {
        throw const FormatException('WARP MASQUE identity requires privateKey, publicKey and address list');
      }
      if (user != null || password != null) {
        throw const FormatException('WARP identity cannot be combined with MASQUE basic auth');
      }
      if ((q['ech'] ?? q['echConfigList'] ?? '').isNotEmpty) {
        throw const FormatException('ECH is not supported by the Cloudflare WARP MASQUE edge');
      }
      warp = {
        'privateKey': decoded['privateKey'],
        'publicKey': decoded['publicKey'],
        'address': addresses,
      };
    }
    final alpn = (q['alpn'] ?? (warp == null ? 'h3' : 'h2')).split(',');
    final stream = <String, dynamic>{
      'method': 'masque',
      'masqueSettings': {
        'host': q['host'] ??
            (warp == null ? (q['sni'] ?? uri.host) : 'cloudflareaccess.com'),
        'path': q['path'] ??
            (warp == null ? '/.well-known/masque/ip/{target}/{ipproto}/' : '/'),
        if (user != null) 'user': user,
        if (password != null) 'pass': password,
        if (warp != null) 'warp': warp,
      },
    };
    _secure(
      stream,
      'tls',
      q['sni'] ?? (warp == null ? uri.host : 'consumer-masque.cloudflareclient.com'),
      q['fp'],
      null,
      null,
      q['spx'] ?? q['spiderX'],
      alpn.join(','),
      network: 'masque',
      echConfigList: q['ech'] ?? q['echConfigList'],
    );
    _applyFinalMask(stream, q);
    return {
      'tag': 'proxy',
      'protocol': 'masque',
      'settings': {
        'address': uri.host,
        'port': _port(uri),
        'remoteDNS': (q['dns'] ?? '1.1.1.1,1.0.0.1')
            .split(',')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList(),
      },
      'streamSettings': stream,
    };
  }

  Map<String, dynamic> _anytls(String raw) {
    final uri = _uriWithoutFragment(raw);
    final password = Uri.decodeComponent(uri.userInfo);
    if (password.isEmpty) {
      throw const FormatException('AnyTLS requires a password');
    }
    final q = uri.queryParameters;
    final stream = <String, dynamic>{'method': 'raw'};
    _secure(
      stream,
      'tls',
      q['sni'] ?? uri.host,
      q['fp'],
      null,
      null,
      null,
      q['alpn'] ?? 'h2,http/1.1',
      echConfigList: q['ech'] ?? q['echConfigList'],
    );
    return {
      'tag': 'proxy',
      'protocol': 'anytls',
      'settings': {
        'address': uri.host,
        'port': _port(uri),
        'password': password,
      },
      'streamSettings': stream,
    };
  }

  Map<String, dynamic> _hysteria2(String raw) {
    final uri = _uriWithoutFragment(raw);
    final q = uri.queryParameters;
    final obfs = q['obfs'] ?? '';
    final obfsPassword = q['obfs-password'] ?? q['obfsPassword'] ?? '';
    if (obfs.isNotEmpty && obfs != 'salamander') {
      throw FormatException('Unsupported Hysteria2 obfuscation: $obfs');
    }
    if (obfs == 'salamander' && obfsPassword.isEmpty) {
      throw const FormatException('Hysteria2 Salamander requires obfs-password');
    }
    final stream = <String, dynamic>{
      'method': 'hysteria',
      'hysteriaSettings': {
        'version': 2,
        'auth': Uri.decodeComponent(uri.userInfo),
        'udpIdleTimeout': int.tryParse(q['udpIdleTimeout'] ?? '') ?? 60,
      },
      'security': 'tls',
      'tlsSettings': {
        'serverName': q['sni'] ?? uri.host,
        'alpn': (q['alpn'] ?? 'h3').split(','),
        if ((q['fp'] ?? '').isNotEmpty) 'fingerprint': q['fp'],
      },
    };
    if (obfs == 'salamander') {
      stream['finalmask'] = {
        'udp': [
          {'type': 'salamander', 'settings': {'password': obfsPassword}}
        ],
      };
    }
    final quicParams = <String, dynamic>{};
    final up = q['upmbps'] ?? q['upMbps'];
    final down = q['downmbps'] ?? q['downMbps'];
    if (up != null && up.isNotEmpty && up != '0') {
      quicParams['brutalUp'] =
          up.toLowerCase().contains('bps') ? up : '$up mbps';
      quicParams['congestion'] = q['congestion'] ?? 'brutal';
    }
    if (down != null && down.isNotEmpty && down != '0') {
      quicParams['brutalDown'] =
          down.toLowerCase().contains('bps') ? down : '$down mbps';
      quicParams['congestion'] = q['congestion'] ?? 'brutal';
    }
    final hopPorts = q['hopPorts'] ?? q['hop_ports'] ?? q['ports'] ?? q['mport'];
    if (hopPorts != null && hopPorts.isNotEmpty) {
      quicParams['udpHop'] = {
        'ports': hopPorts,
        'interval': int.tryParse(q['hopInterval'] ?? q['hop_interval'] ?? '') ?? 30,
      };
    }
    if (quicParams.isNotEmpty) {
      final current = stream['finalmask'] as Map?;
      stream['finalmask'] = {
        if (current != null) ...Map<String, dynamic>.from(current),
        'quicParams': quicParams,
      };
    }
    _applyFinalMask(stream, q);
    return {
      'tag': 'proxy',
      'protocol': 'hysteria',
      'settings': {
        'version': 2,
        'address': uri.host,
        'port': _port(uri),
      },
      'streamSettings': stream,
    };
  }

  Map<String, dynamic> _stream(
      Map<String, String> q, String address, String defaultSecurity) {
    final host = q['host'] ?? q['sni'] ?? address;
    final network = q['type'] ?? 'tcp';
    final security = q['security'] ?? defaultSecurity;
    if (security == 'reality' &&
        !const {'tcp', 'raw', 'xhttp', 'splithttp', 'grpc'}.contains(network)) {
      throw const FormatException('REALITY is only compatible with RAW, XHTTP and gRPC');
    }
    final stream = _transport(network, host, q['path'] ?? q['serviceName'] ?? '/', q['headerType'],
        mode: q['mode'], extra: q['extra']);
    _secure(
      stream,
      security,
      q['sni'] ?? host,
      q['fp'],
      q['pbk'],
      q['sid'],
      q['spx'],
      q['alpn'],
      cipherSuites: q['cs'],
      pinnedCert: q['pcs'],
      verifyName: q['vcn'],
      network: q['type'] ?? 'tcp',
      echConfigList: q['ech'] ?? q['echConfigList'],
    );
    _applyFinalMask(stream, q);
    return stream;
  }

  Map<String, dynamic> _transport(
    String network,
    String host,
    String path,
    String? headerType, {
    String? mode,
    String? extra,
  }) {
    final method = switch (network) {
      'tcp' || 'raw' => 'raw',
      'ws' || 'websocket' => 'websocket',
      'grpc' => 'grpc',
      'xhttp' || 'splithttp' => 'xhttp',
      'httpupgrade' => 'httpupgrade',
      'kcp' || 'mkcp' => 'mkcp',
      'hysteria' => 'hysteria',
      'masque' => 'masque',
      _ => throw FormatException('Unsupported Xray transport: $network'),
    };
    final stream = <String, dynamic>{'method': method};
    switch (method) {
      case 'raw':
        stream['rawSettings'] = {
          'header': headerType == 'http'
              ? {
                  'type': 'http',
                  'request': {
                    'version': '1.1',
                    'method': 'GET',
                    'path': [path],
                    'headers': {
                      'Host': [host],
                      'User-Agent': ['Mozilla/5.0'],
                    },
                  },
                }
              : {'type': 'none'},
        };
        break;
      case 'websocket':
        stream['wsSettings'] = {
          'path': path,
          'headers': {'Host': host},
        };
        break;
      case 'grpc':
        stream['grpcSettings'] = {
          'serviceName': path.replaceFirst(RegExp(r'^/'), ''),
          'multiMode': false,
        };
        break;
      case 'xhttp':
        final xhttp = <String, dynamic>{
          'path': path,
          'host': host,
          'mode': (mode == null || mode.isEmpty) ? 'auto' : mode,
        };
        if (extra != null && extra.isNotEmpty) {
          final decoded = jsonDecode(extra);
          if (decoded is! Map<String, dynamic>) {
            throw const FormatException('XHTTP extra must be a JSON object');
          }
          xhttp['extra'] = decoded;
        }
        stream['xhttpSettings'] = xhttp;
        break;
      case 'httpupgrade':
        stream['httpupgradeSettings'] = {'path': path, 'host': host};
        break;
      case 'mkcp':
        stream['kcpSettings'] = {
          'header': {'type': (headerType == null || headerType.isEmpty) ? 'none' : headerType},
        };
        break;
      default:
        break;
    }
    return stream;
  }

  void _secure(
    Map<String, dynamic> stream,
    String security,
    String serverName,
    String? fingerprint,
    String? publicKey,
    String? shortId,
    String? spiderX,
    String? alpn, {
    String? cipherSuites,
    String? pinnedCert,
    String? verifyName,
    String? network,
    String? echConfigList,
  }) {
    if (security == 'tls') {
      final tls = <String, dynamic>{'serverName': serverName};
      tls['fingerprint'] = (fingerprint == null || fingerprint.isEmpty) ? 'chrome' : fingerprint;
      if ((cipherSuites ?? '').isNotEmpty) tls['cipherSuites'] = cipherSuites;
      if ((echConfigList ?? '').isNotEmpty) tls['echConfigList'] = echConfigList;
      if ((pinnedCert ?? '').isNotEmpty) tls['pinnedPeerCertSha256'] = pinnedCert;
      if ((verifyName ?? '').isNotEmpty) tls['verifyPeerCertByName'] = verifyName;
      if ((alpn ?? '').isNotEmpty) {
        var names = alpn!.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        if ((network == 'ws' || network == 'websocket' || network == 'httpupgrade') && (names.length != 1 || names.first != 'http/1.1')) names = ['http/1.1'];
        if (names.isNotEmpty) tls['alpn'] = names;
      }
      stream['security'] = 'tls';
      stream['tlsSettings'] = tls;
    } else if (security == 'reality') {
      if ((publicKey ?? '').isEmpty || serverName.isEmpty) {
        throw const FormatException('REALITY requires a public key and server name');
      }
      final reality = <String, dynamic>{
        'show': false,
        'serverName': serverName,
        'fingerprint': (fingerprint == null || fingerprint.isEmpty) ? 'chrome' : fingerprint,
        'publicKey': publicKey ?? '',
        'shortId': shortId ?? '',
      };
      if ((spiderX ?? '').isNotEmpty) reality['spiderX'] = spiderX;
      stream['security'] = 'reality';
      stream['realitySettings'] = reality;
    } else if (security == 'none' || security.isEmpty) {
      stream['security'] = 'none';
    } else {
      throw FormatException('Unsupported Xray security mode: $security');
    }
  }

  void _applyFinalMask(
    Map<String, dynamic> stream,
    Map<String, String> query,
  ) {
    final current = stream['finalmask'];
    final finalMask = current is Map
        ? Map<String, dynamic>.from(current)
        : <String, dynamic>{};
    final rawMask = query['finalmask'];
    if (rawMask != null && rawMask.isNotEmpty) {
      final decoded = jsonDecode(rawMask);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('finalmask must be a JSON object');
      }
      decoded.forEach((key, value) {
        if (value is List) {
          final existing = finalMask[key];
          finalMask[key] = [
            if (existing is List) ...existing,
            ...value,
          ];
        } else {
          finalMask[key] = value;
        }
      });
    }
    final rawQuic = query['quicParams'];
    if (rawQuic != null && rawQuic.isNotEmpty) {
      final decoded = jsonDecode(rawQuic);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('quicParams must be a JSON object');
      }
      final existing = finalMask['quicParams'];
      final quic = existing is Map
          ? Map<String, dynamic>.from(existing)
          : <String, dynamic>{};
      quic.addAll(decoded);
      finalMask['quicParams'] = quic;
    }
    final fragment = query['fragment'];
    if (fragment != null && fragment.isNotEmpty) {
      final settings = jsonDecode(fragment);
      if (settings is! Map<String, dynamic>) {
        throw const FormatException('fragment must be a JSON object');
      }
      final tcp = (finalMask['tcp'] as List?)?.toList() ?? <dynamic>[];
      tcp.add({'type': 'fragment', 'settings': settings});
      finalMask['tcp'] = tcp;
    }
    final noise = query['noise'];
    if (noise != null && noise.isNotEmpty) {
      final decoded = jsonDecode(noise);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('noise must be a JSON object');
      }
      final settings = decoded.containsKey('noise')
          ? decoded
          : {
              'reset': query['noiseReset'] ?? '0',
              'noise': [decoded],
            };
      final udp = (finalMask['udp'] as List?)?.toList() ?? <dynamic>[];
      udp.add({'type': 'noise', 'settings': settings});
      finalMask['udp'] = udp;
    }
    if (finalMask.isNotEmpty) stream['finalmask'] = finalMask;
  }

  Uri _uriWithoutFragment(String raw) {
    final uri = Uri.parse(raw);
    return uri.replace(fragment: '');
  }

  int _port(Uri uri) {
    final port = uri.port;
    if (port < 1 || port > 65535) throw const FormatException('Invalid port');
    return port;
  }
}
