import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'config_candidate.dart';

/// Parses share links and standard WireGuard INI profiles without executing
/// downloaded content. Credential-bearing raw URIs must never be logged.
class ConfigParser {
  static final _uriPattern = RegExp(
    r"""(?:vless|vmess|trojan|ss|hysteria2|hy2|anytls|socks|socks5|http|https|wireguard|wg|masque|tuic)://[^\s"'<>]+""",
    caseSensitive: false,
  );

  List<ConfigCandidate> parseText(String text, {required String sourceId}) {
    final normalized = _decodeSubscription(text);
    final seen = <String>{};
    final result = <ConfigCandidate>[];
    for (final item in _parseWireGuardText(normalized, sourceId)) {
      if (seen.add(item.id)) result.add(item);
    }
    for (final match in _uriPattern.allMatches(normalized)) {
      final raw = match.group(0)!.trim().replaceAll(RegExp(r'[),;]+$'), '');
      final item = parseUri(raw, sourceId: sourceId);
      if (item != null && seen.add(item.id)) result.add(item);
    }
    return result;
  }

  List<ConfigCandidate> _parseWireGuardText(String text, String sourceId) {
    Map<String, String>? interface;
    final peers = <Map<String, String>>[];
    Map<String, String>? current;
    String? section;
    for (final rawLine in text.split(RegExp(r'\r?\n'))) {
      final line = rawLine.split('#').first.split(';').first.trim();
      if (line.isEmpty) continue;
      final header = RegExp(r'^\[(Interface|Peer)\]$', caseSensitive: false)
          .firstMatch(line);
      if (header != null) {
        section = header.group(1)!.toLowerCase();
        current = <String, String>{};
        if (section == 'interface') {
          interface ??= current;
        } else {
          peers.add(current);
        }
        continue;
      }
      if (section == null || current == null) continue;
      final separator = line.indexOf('=');
      if (separator < 1) continue;
      current[line.substring(0, separator).trim().toLowerCase()] =
          line.substring(separator + 1).trim();
    }
    final local = interface;
    final privateKey = local?['privatekey'];
    if (local == null || privateKey == null || privateKey.isEmpty) return const [];

    final result = <ConfigCandidate>[];
    for (final peer in peers) {
      final endpointValue = peer['endpoint'];
      final publicKey = peer['publickey'];
      if (endpointValue == null || publicKey == null) continue;
      try {
        final endpoint = Uri.parse('udp://$endpointValue');
        if (endpoint.host.isEmpty || endpoint.port < 1 || endpoint.port > 65535) continue;
        final query = <String, String>{
          'publickey': publicKey,
          if ((local['address'] ?? '').isNotEmpty) 'address': local['address']!,
          if ((peer['allowedips'] ?? '').isNotEmpty) 'allowedips': peer['allowedips']!,
          if ((peer['presharedkey'] ?? '').isNotEmpty) 'presharedkey': peer['presharedkey']!,
          if ((peer['persistentkeepalive'] ?? '').isNotEmpty) 'keepalive': peer['persistentkeepalive']!,
          if ((local['dns'] ?? '').isNotEmpty) 'dns': local['dns']!,
          if ((local['mtu'] ?? '').isNotEmpty) 'mtu': local['mtu']!,
          if ((peer['reserved'] ?? '').isNotEmpty) 'reserved': peer['reserved']!,
        };
        final raw = 'wireguard://${Uri.encodeComponent(privateKey)}@'
            '${endpoint.authority}?${Uri(queryParameters: query).query}';
        // Build the candidate from the already-validated endpoint instead
        // of reparsing the generated URI. This keeps INI imports robust for
        // endpoint forms accepted by WireGuard itself.
        result.add(ConfigCandidate(
          id: sha256.convert(utf8.encode(raw)).toString(),
          protocol: CandidateProtocol.wireguard,
          sourceId: sourceId,
          rawUri: raw,
          host: endpoint.host,
          port: endpoint.port,
          name: peer['name'] ?? endpoint.host,
          countryCode: _countryFromName(peer['name'] ?? endpoint.host),
        ));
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
      if (!uri.hasAuthority || uri.host.isEmpty || uri.port < 1 || uri.port > 65535) return null;
      final protocol = switch (scheme) {
        'vless' => CandidateProtocol.vless,
        'trojan' => CandidateProtocol.trojan,
        'hy2' || 'hysteria2' => CandidateProtocol.hysteria2,
        'anytls' => CandidateProtocol.anytls,
        'socks' || 'socks5' => CandidateProtocol.socks,
        'http' || 'https' => CandidateProtocol.http,
        'wireguard' || 'wg' => CandidateProtocol.wireguard,
        'masque' => CandidateProtocol.masque,
        _ => CandidateProtocol.unknown,
      };
      if (protocol == CandidateProtocol.unknown) return null;
      final name = uri.fragment.isEmpty ? uri.host : Uri.decodeComponent(uri.fragment);
      return ConfigCandidate(
        id: sha256.convert(utf8.encode(raw)).toString(),
        protocol: protocol,
        sourceId: sourceId,
        rawUri: raw,
        host: uri.host,
        port: uri.port,
        name: name,
        countryCode: _countryFromName(name),
      );
    } catch (_) {
      return null;
    }
  }

  ConfigCandidate? _parseVmess(String raw, String sourceId) {
    try {
      final payload = raw.substring(raw.indexOf('://') + 3).split('#').first;
      final data = jsonDecode(utf8.decode(base64.decode(base64.normalize(payload))))
          as Map<String, dynamic>;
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
    } catch (_) {
      return null;
    }
  }

  ConfigCandidate? _parseShadowsocks(String raw, String sourceId) {
    try {
      final body = raw.substring(raw.indexOf('://') + 3).split('#').first;
      final authority = body.contains('@')
          ? body
          : utf8.decode(base64.decode(base64.normalize(body)));
      final at = authority.lastIndexOf('@');
      if (at < 1) return null;
      final endpoint = Uri.parse('ss://${authority.substring(at + 1)}');
      if (endpoint.host.isEmpty || endpoint.port < 1 || endpoint.port > 65535) return null;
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
    } catch (_) {
      return null;
    }
  }

  String _decodeSubscription(String input) {
    final trimmed = _decodeHtmlEntities(input.trim());
    if (trimmed.contains('://')) return trimmed;
    try {
      final decoded = utf8.decode(base64.decode(base64.normalize(trimmed)));
      if (decoded.contains('://')) return decoded;
    } catch (_) {}
    return trimmed;
  }

  String _decodeHtmlEntities(String value) {
    var decoded = value
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
    decoded = decoded.replaceAllMapped(
      RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);'),
      (match) {
        final token = match.group(1)!;
        final codePoint = token.startsWith('x')
            ? int.tryParse(token.substring(1), radix: 16)
            : int.tryParse(token);
        if (codePoint == null ||
            codePoint < 0 ||
            codePoint > 0x10ffff ||
            (codePoint >= 0xd800 && codePoint <= 0xdfff)) {
          return match.group(0)!;
        }
        return String.fromCharCode(codePoint);
      },
    );
    return decoded;
  }

  String? _countryFromName(String name) {
    return RegExp(r'(?:^|[^A-Z])([A-Z]{2})(?:[^A-Z]|$)')
        .firstMatch(name.toUpperCase())?.group(1);
  }
}
