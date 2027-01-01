import 'dart:async';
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
    this.failureReasons = const [],
  });
  final List<ConfigCandidate> candidates;
  final int sourcesSucceeded;
  final int sourcesFailed;
  /// Sanitized source-level failure summaries; never includes feed URLs or config secrets.
  final List<String> failureReasons;
}

class SourceManager {
  SourceManager({HttpClient? client, ConfigParser? parser})
      : _client = client ?? HttpClient(),
        _parser = parser ?? ConfigParser();

  final HttpClient _client;
  final ConfigParser _parser;
  static const int _maxBytes = 2 * 1024 * 1024;
  // Bound total discovery traffic on metered/mobile connections. A single
  // large or malicious feed must not consume the entire scan budget.
  static const int _maxTotalBytes = 24 * 1024 * 1024;
  static const String _derafshChannelManifest =
      'https://raw.githubusercontent.com/Mehinator/Derafsh/main/derafsh_channels.json';
  static const Set<String> _allowedHosts = {
    'raw.githubusercontent.com',
    'github.com',
    't.me',
    'telegram.me',
    'cdn.jsdelivr.net',
    // GitHub raw/release download redirects. Exact host matching is retained;
    // arbitrary subdomains and user-controlled redirect targets remain blocked.
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  Future<SourceResult> collect({
    List<SourceDefinition> sources = publicSources,
    void Function(List<ConfigCandidate> batch, int total)? onCandidates,
    bool Function()? shouldStop,
  }) async {
    final all = <String, ConfigCandidate>{};
    final budget = _ByteBudget(_maxTotalBytes);
    var ok = 0;
    var failed = 0;
    final failureReasons = <String>[];
    final expandedSources = List<SourceDefinition>.from(sources);
    try {
      if (shouldStop?.call() != true) {
        final manifestText = await _download(_derafshChannelManifest, budget);
      final dynamicChannels = parseDerafshChannelManifest(manifestText);
      final knownUrls = expandedSources.map((source) => source.url.toLowerCase()).toSet();
        expandedSources.addAll(
          dynamicChannels.where((source) => knownUrls.add(source.url.toLowerCase())),
        );
      }
    } catch (error) {
      // Keep the curated built-in catalog usable if the optional manifest is unavailable.
      failed++;
      failureReasons.add('Derafsh manifest: ${_safeFailure(error)}');
    }
    final queue = List<SourceDefinition>.from(expandedSources);
    Future<void> worker() async {
      while (queue.isNotEmpty && !budget.exhausted && shouldStop?.call() != true) {
        final source = queue.removeAt(0);
        try {
          final body = await _download(source.url, budget);
          final parsed = _parser.parseText(body, sourceId: source.id);
          final fresh = <ConfigCandidate>[];
          for (final item in parsed) {
            if (!all.containsKey(item.id)) {
              all[item.id] = item;
              fresh.add(item);
            }
          }
          if (fresh.isNotEmpty) onCandidates?.call(fresh, all.length);
          ok++;
        } catch (error) {
          failed++;
          failureReasons.add('${source.id}: ${_safeFailure(error)}');
        }
      }
    }
    await Future.wait(List.generate(6, (_) => worker()));
    return SourceResult(
      candidates: all.values.toList(growable: false),
      sourcesSucceeded: ok,
      sourcesFailed: failed,
      failureReasons: failureReasons.take(8).toList(growable: false),
    );
  }

  Future<String> _download(String value, _ByteBudget budget) async {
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
            throw const HttpException('Source response exceeds per-feed size limit');
          }
          budget.consume(chunk.length);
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

  String _safeFailure(Object error) {
    if (error is SocketException) return 'network unavailable or connection refused';
    if (error is HandshakeException) return 'TLS handshake failed';
    if (error is HttpException) return 'HTTP source request failed';
    if (error is FormatException) return 'invalid response encoding or format';
    if (error is TimeoutException) return 'source timed out';
    return error.runtimeType.toString();
  }

  void close() => _client.close(force: true);
}


/// Shared, synchronous byte counter for concurrent feed workers. Dart's event
/// loop serializes consume() calls, so the budget cannot be over-allocated.
class _ByteBudget {
  _ByteBudget(this.limit);
  final int limit;
  int used = 0;
  bool get exhausted => used >= limit;

  void consume(int count) {
    if (count < 0 || used + count > limit) {
      used = limit;
      throw const HttpException('Discovery reached its total network-data budget');
    }
    used += count;
  }
}
