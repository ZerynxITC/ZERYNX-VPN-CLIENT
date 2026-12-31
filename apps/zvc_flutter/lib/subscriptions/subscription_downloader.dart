import 'dart:convert';
import 'dart:io';

abstract interface class SubscriptionDownloader {
  Future<String> download(Uri uri);
}

/// Bounded HTTPS-only subscription downloader. Redirects are revalidated and
/// response bodies are size-limited before decoding.
class HttpsSubscriptionDownloader implements SubscriptionDownloader {
  HttpsSubscriptionDownloader({HttpClient? client})
      : _client = client ?? HttpClient();

  static const _maxBytes = 2 * 1024 * 1024;
  final HttpClient _client;

  @override
  Future<String> download(Uri uri) async {
    var current = uri;
    for (var redirect = 0; redirect <= 3; redirect++) {
      _validate(current);
      final request = await _client.getUrl(current).timeout(
            const Duration(seconds: 12),
          );
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.userAgentHeader, 'ZVC/1.0')
        ..set(HttpHeaders.acceptHeader, 'text/plain, application/octet-stream, */*');
      final response = await request.close().timeout(
            const Duration(seconds: 12),
          );
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null || redirect == 3) {
          throw const HttpException('Subscription redirect limit exceeded');
        }
        await response.drain<void>();
        current = current.resolve(location);
        continue;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('Subscription returned HTTP ${response.statusCode}');
      }
      final bytes = await response.fold<List<int>>(
        <int>[],
        (buffer, chunk) {
          if (buffer.length + chunk.length > _maxBytes) {
            throw const HttpException('Subscription exceeds 2 MiB');
          }
          return buffer..addAll(chunk);
        },
      ).timeout(const Duration(seconds: 15));
      return utf8.decode(bytes, allowMalformed: true);
    }
    throw const HttpException('Subscription download failed');
  }

  void _validate(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Only public HTTPS subscription URLs are accepted');
    }
  }

  void close() => _client.close(force: true);
}
