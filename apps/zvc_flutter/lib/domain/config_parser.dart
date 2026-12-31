import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'config_candidate.dart';

/// Parses public subscription formats without executing downloaded content.
/// Full URI values are retained only in memory for later engine integration.
class ConfigParser {
  static final _uriPattern = RegExp(
    r"""(?:vless|vmess|trojan|ss|hysteria2|hy2|socks|socks5|http|https|wireguard|wg|masque|tuic)://[^\s"'<>]+""",
    caseSensitive: false,
  );

  List<ConfigCandidate> parseText(String text, {required String sourceId}) {
    final normalized = _decodeSubscription(text);
    final seen = <String>{};
    final result = <ConfigCandidate>[];
    for (final candidate in _parseWireGuardText(normalized, sourceId)) {
      if (seen.add(candidate.id)) result.add(candidate);
    }
    final matches = _uriPattern.allMatches(normalized);
    for (final match in matches) {
      var raw = match.group(0)!.trim().replaceAll(RegExp(r'[),;]+$'), '');
      final candidate = parseUri(raw, sourceId: sourceId);
      if (candidate == null || !seen.add(candidate.id)) continue;
      result.add(candidate);
    }
    return result;
  }

  List<ConfigCandidate> _parseWireGuardText(String text, String sourceId) {
    if (!RegExp(r'^\s*\[Interface\]', caseSensitive: false, multiLine: true)
        .hasMatch(text)) {
      return const [];
    }
    final sections = text.split(
      RegExp(r'(?=^\s*\[(?:Interface|Peer)\]\s*$)', multiLine: true),
    );
    Map<String, String> fields(String body) {
      final values = <String, String>{};
      for (final line in body.split(RegExp(r'\r?\n'))) {
        final cleaned = line.split('#').first.split(';').first.trim();
        final separator = cleaned.indexOf('=');
        if (separator < 1) continue;
        values[cleaned.substring(0, separator).trim().toLowerCase()] =
            cleaned.substring(separator + 1).trim();
      }
      return values;
    }

    Map<String, String>? interface;
    final peers = <Map<String, String>>[];
    for (final section in sections) {
      final lines = section.trim().split(RegExp(r'\r?\n'));
      if (lines.isEmpty) continue;
      final header = RegExp(r'^\s*\[(Interface|Peer)\]',
          caseSensitive: false).firstMatch(lines.first);
      if (header == null) continue;
      final kind = header.group(1)!.toLowerCase();
      final values = fields(lines.skip(1).join('\n'));
      if (kind == 'interface') {
        interface ??= values;
      } else {
        peers.add(values);
      }
    }
    final privateKey = interface?['privatekey'];
    if (privateKey == null || privateKey.isEmpty) return const [];
    final result = <ConfigCandidate>[];
    for (final peer in peers) {
      final endpointValue = peer['endpoint'];
      final publicKey = peer['publickey'];
      if (endpointValue == null || publicKey == null) continue;
      try {
        final endpoint = Uri.parse('wireguard://endpoint@$endpointValue');
        if (endpoint.host.isEmpty || endpoint.port < 1 || endpoint.port > 65535) continue;
        final query = <String, String>{
          'publickey': publicKey,
          if ((interface['address'] ?? '').isNotEmpty)
            'address': interface['address']!,
          if ((peer['allowedips'] ?? '').isNotEmpty)
            'allowedips': peer['allowedips']!,
          if ((peer['presharedkey'] ?? '').isNotEmpty)
            'presharedkey': peer['presharedkey']!,
          if ((peer['persistentkeepalive'] ?? '').isNotEmpty)
            'keepalive': peer['persistentkeepalive']!,
          if ((interface['dns'] ?? '').isNotEmpty) 'dns': interface['dns']!,
        };
        final queryString = Uri(queryParameters: query).query;
        final raw = 'wireguard://${Uri.encodeComponent(privateKey)}@'
            '${endpoint.authority}?$queryString';
        final candidate = parseUri(raw, sourceId: sourceId);
        if (candidate != null) result.add(candidate);
      } catch (_) {
        continue;
      }
    }
    return result;
  }

  ConfigCandidate? parseUri(String raw, {required String sourceId}) {
    try {
      final scheme = raw.split('://').first.toLowerCase();
      if (scheme == 'vmess') return _parseVmess(raw, sourceId);
      if (scheme == 'ss') return _parseShadowsocks(raw, sourceId);
      final uri = Uri.parse(raw);
      if (!uri.hasAuthority || uri.host.isEmpty || uri.port < 1 || uri.port > 65535) {
        return null;
      }
      final protocol = switch (scheme) {
        'vless' => CandidateProtocol.vless,
        'trojan' => CandidateProtocol.trojan,
        'hy2' || 'hysteria2' => CandidateProtocol.hysteria2,
        'socks' || 'socks5' => CandidateProtocol.socks,
        'http' || 'https' => CandidateProtocol.http,
        'wireguard' || 'wg' => CandidateProtocol.wireguard,
        'masque' => CandidateProtocol.masque,
        _ => CandidateProtocol.unknown,
      };
      if (protocol == CandidateProtocol.unknown) return null;
      final name = uri.fragment.isEmpty ? uri.host : Uri.decodeComponent(uri.fragment);
      final country = _countryFromName(name);
      return ConfigCandidate(
        id: sha256.convert(utf8.encode(raw)).toString(),
        protocol: protocol,
        sourceId: sourceId,
        rawUri: raw,
        host: uri.host,
        port: uri.port,
        name: name,
        countryCode: country,
      );
    } catch (_) {
      return null;
    }
  }

  ConfigCandidate? _parseVmess(String raw, String sourceId) {
    final payload = raw.substring(raw.indexOf('://') + 3).split('#').first;
    final decoded = utf8.decode(base64.decode(base64.normalize(payload)));
    final data = jsonDecode(decoded) as Map<String, dynamic>;
    final host = (data['add'] ?? '').toString();
    final port = int.tryParse((data['port'] ?? '').toString());
    if (host.isEmpty || port == null || port < 1 || port > 65535) return null;
    final name = (data['ps'] ?? host).toString();
    return ConfigCandidate(
      id: sha256.convert(utf8.encode(raw)).toString(),
      protocol: CandidateProtocol.vmess,
      sourceId: sourceId,
      rawUri: raw,
      host: host,
      port: port,
      name: name,
      countryCode: _countryFromName(name),
    );
  }

  ConfigCandidate? _parseShadowsocks(String raw, String sourceId) {
    final body = raw.substring(raw.indexOf('://') + 3).split('#').first;
    var authority = body;
    if (!body.contains('@')) {
      final decoded = utf8.decode(base64.decode(base64.normalize(body)));
      authority = decoded;
    }
    final at = authority.lastIndexOf('@');
    if (at < 1) return null;
    final endpoint = Uri.parse('ss://${authority.substring(at + 1)}');
    if (endpoint.host.isEmpty || endpoint.port < 1) return null;
    final name = raw.contains('#')
        ? Uri.decodeComponent(raw.substring(raw.indexOf('#') + 1))
        : endpoint.host;
    return ConfigCandidate(
      id: sha256.convert(utf8.encode(raw)).toString(),
      protocol: CandidateProtocol.shadowsocks,
      sourceId: sourceId,
      rawUri: raw,
      host: endpoint.host,
      port: endpoint.port,
      name: name,
      countryCode: _countryFromName(name),
    );
  }

  String _decodeSubscription(String input) {
    final trimmed = input.trim();
    if (trimmed.contains('://')) return trimmed;
    try {
      final decoded = utf8.decode(base64.decode(base64.normalize(trimmed)));
      if (decoded.contains('://')) return decoded;
    } catch (_) {}
    return trimmed;
  }

  String? _countryFromName(String name) {
    final match = RegExp(r'(?:^|[^A-Z])([A-Z]{2})(?:[^A-Z]|$)').firstMatch(name.toUpperCase());
    return match?.group(1);
  }
}
,
          caseSensitive: false).firstMatch(lines.first);
      if (header == null) continue;
      final kind = header.group(1)!.toLowerCase();
      final values = fields(lines.skip(1).join('\n'));
      if (kind == 'interface') {
        interface ??= values;
      } else {
        peers.add(values);
      }
    }
    final privateKey = interface?['privatekey'];
    if (privateKey == null || privateKey.isEmpty) return const [];
    final result = <ConfigCandidate>[];
    for (final peer in peers) {
      final endpointValue = peer['endpoint'];
      final publicKey = peer['publickey'];
      if (endpointValue == null || publicKey == null) continue;
      try {
        final endpoint = Uri.parse('wireguard://endpoint@$endpointValue');
        if (endpoint.host.isEmpty || endpoint.port < 1 || endpoint.port > 65535) continue;
        final query = <String, String>{
          'publickey': publicKey,
          if ((interface['address'] ?? '').isNotEmpty)
            'address': interface['address']!,
          if ((peer['allowedips'] ?? '').isNotEmpty)
            'allowedips': peer['allowedips']!,
          if ((peer['presharedkey'] ?? '').isNotEmpty)
            'presharedkey': peer['presharedkey']!,
          if ((peer['persistentkeepalive'] ?? '').isNotEmpty)
            'keepalive': peer['persistentkeepalive']!,
          if ((interface['dns'] ?? '').isNotEmpty) 'dns': interface['dns']!,
        };
        final queryString = Uri(queryParameters: query).query;
        final raw = 'wireguard://${Uri.encodeComponent(privateKey)}@'
            '${endpoint.authority}?$queryString';
        final candidate = parseUri(raw, sourceId: sourceId);
        if (candidate != null) result.add(candidate);
      } catch (_) {
        continue;
      }
    }
    return result;
  }

  ConfigCandidate? parseUri(String raw, {required String sourceId}) {
    try {
      final scheme = raw.split('://').first.toLowerCase();
      if (scheme == 'vmess') return _parseVmess(raw, sourceId);
      if (scheme == 'ss') return _parseShadowsocks(raw, sourceId);
      final uri = Uri.parse(raw);
      if (!uri.hasAuthority || uri.host.isEmpty || uri.port < 1 || uri.port > 65535) {
        return null;
      }
      final protocol = switch (scheme) {
        'vless' => CandidateProtocol.vless,
        'trojan' => CandidateProtocol.trojan,
        'hy2' || 'hysteria2' => CandidateProtocol.hysteria2,
        'socks' || 'socks5' => CandidateProtocol.socks,
        'http' || 'https' => CandidateProtocol.http,
        'wireguard' || 'wg' => CandidateProtocol.wireguard,
        _ => CandidateProtocol.unknown,
      };
      if (protocol == CandidateProtocol.unknown) return null;
      final name = uri.fragment.isEmpty ? uri.host : Uri.decodeComponent(uri.fragment);
      final country = _countryFromName(name);
      return ConfigCandidate(
        id: sha256.convert(utf8.encode(raw)).toString(),
        protocol: protocol,
        sourceId: sourceId,
        rawUri: raw,
        host: uri.host,
        port: uri.port,
        name: name,
        countryCode: country,
      );
    } catch (_) {
      return null;
    }
  }

  ConfigCandidate? _parseVmess(String raw, String sourceId) {
    final payload = raw.substring(raw.indexOf('://') + 3).split('#').first;
    final decoded = utf8.decode(base64.decode(base64.normalize(payload)));
    final data = jsonDecode(decoded) as Map<String, dynamic>;
    final host = (data['add'] ?? '').toString();
    final port = int.tryParse((data['port'] ?? '').toString());
    if (host.isEmpty || port == null || port < 1 || port > 65535) return null;
    final name = (data['ps'] ?? host).toString();
    return ConfigCandidate(
      id: sha256.convert(utf8.encode(raw)).toString(),
      protocol: CandidateProtocol.vmess,
      sourceId: sourceId,
      rawUri: raw,
      host: host,
      port: port,
      name: name,
      countryCode: _countryFromName(name),
    );
  }

  ConfigCandidate? _parseShadowsocks(String raw, String sourceId) {
    final body = raw.substring(raw.indexOf('://') + 3).split('#').first;
    var authority = body;
    if (!body.contains('@')) {
      final decoded = utf8.decode(base64.decode(base64.normalize(body)));
      authority = decoded;
    }
    final at = authority.lastIndexOf('@');
    if (at < 1) return null;
    final endpoint = Uri.parse('ss://${authority.substring(at + 1)}');
    if (endpoint.host.isEmpty || endpoint.port < 1) return null;
    final name = raw.contains('#')
        ? Uri.decodeComponent(raw.substring(raw.indexOf('#') + 1))
        : endpoint.host;
    return ConfigCandidate(
      id: sha256.convert(utf8.encode(raw)).toString(),
      protocol: CandidateProtocol.shadowsocks,
      sourceId: sourceId,
      rawUri: raw,
      host: endpoint.host,
      port: endpoint.port,
      name: name,
      countryCode: _countryFromName(name),
    );
  }

  String _decodeSubscription(String input) {
    final trimmed = input.trim();
    if (trimmed.contains('://')) return trimmed;
    try {
      final decoded = utf8.decode(base64.decode(base64.normalize(trimmed)));
      if (decoded.contains('://')) return decoded;
    } catch (_) {}
    return trimmed;
  }

  String? _countryFromName(String name) {
    final match = RegExp(r'(?:^|[^A-Z])([A-Z]{2})(?:[^A-Z]|$)').firstMatch(name.toUpperCase());
    return match?.group(1);
  }
}
