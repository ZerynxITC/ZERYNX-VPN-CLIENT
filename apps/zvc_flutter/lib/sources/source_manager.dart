import 'dart:convert';
import 'dart:io';

import '../domain/config_candidate.dart';
import '../domain/config_parser.dart';
import 'source_catalog.dart';

class SourceResult {
  const SourceResult({
    required this.candidates,
    required this.sourcesSucceeded,
    required this.sourcesFailed,
  });
  final List<ConfigCandidate> candidates;
  final int sourcesSucceeded;
  final int sourcesFailed;
}

class SourceManager {
  SourceManager({HttpClient? client, ConfigParser? parser})
      : _client = client ?? HttpClient(),
        _parser = parser ?? ConfigParser();

  final HttpClient _client;
  final ConfigParser _parser;
  static const int _maxBytes = 2 * 1024 * 1024;
  static const Set<String> _allowedHosts = {
    'raw.githubusercontent.com',
    'github.com',
    't.me',
    'telegram.me',
    'cdn.jsdelivr.net',
  };

  Future<SourceResult> collect({List<SourceDefinition> sources = publicSources}) async {
    final all = <String, ConfigCandidate>{};
    var ok = 0;
    var failed = 0;
    final queue = List<SourceDefinition>.from(sources);
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final source = queue.removeAt(0);
        try {
          final body = await _download(source.url);
          final parsed = _parser.parseText(body, sourceId: source.id);
          for (final item in parsed) {
            all.putIfAbsent(item.id, () => item);
          }
          ok++;
        } catch (_) {
          failed++;
        }
      }
    }
    await Future.wait(List.generate(6, (_) => worker()));
    return SourceResult(
      candidates: all.values.toList(growable: false),
      sourcesSucceeded: ok,
      sourcesFailed: failed,
    );
  }

  Future<String> _download(String value) async {
    var uri = Uri.parse(value);
    for (var redirect = 0; redirect <= 3; redirect++) {
      _validateUri(uri);
      final request = await _client.getUrl(uri).timeout(const Duration(seconds: 12));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'ZVC/0.1 (+https://github.com/ZerynxITC/ZERYNX-VPN-CLIENT)');
      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null || redirect == 3) throw const HttpException('Too many redirects');
        uri = uri.resolve(location);
        continue;
      }
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Source returned HTTP ${response.statusCode}');
      }
      final bytes = await response.fold<List<int>>(
        <int>[],
        (buffer, chunk) {
          if (buffer.length + chunk.length > _maxBytes) {
            throw const HttpException('Source response exceeds size limit');
          }
          return buffer..addAll(chunk);
        },
      ).timeout(const Duration(seconds: 15));
      return utf8.decode(bytes, allowMalformed: true);
    }
    throw const HttpException('Source redirect failed');
  }

  void _validateUri(Uri uri) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty || uri.host.isEmpty) {
      throw const HttpException('Only public HTTPS sources are accepted');
    }
    if (!_allowedHosts.contains(uri.host.toLowerCase())) {
      throw const HttpException('Source host is not in the public-source allowlist');
    }
  }

  void close() => _client.close(force: true);
}
