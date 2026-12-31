import 'dart:convert';
import 'dart:io';

abstract interface class SubscriptionDownloader {
  Future<String> download(Uri uri);
}

class SubscriptionUsage {
  const SubscriptionUsage({this.uploadBytes, this.downloadBytes, this.totalBytes, this.expiresAt});
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final DateTime? expiresAt;

  factory SubscriptionUsage.fromHeader(String? value) {
    if (value == null || value.trim().isEmpty) return const SubscriptionUsage();
    final values = <String, int>{};
    for (final part in value.split(RegExp(r'[;,]'))) {
      final pair = part.trim().split('=');
      if (pair.length != 2) continue;
      final number = int.tryParse(pair[1].trim());
      if (number != null && number >= 0) values[pair[0].trim().toLowerCase()] = number;
    }
    final expire = values['expire'];
    return SubscriptionUsage(
      uploadBytes: values['upload'],
      downloadBytes: values['download'],
      totalBytes: values['total'],
      expiresAt: expire == null || expire == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expire * 1000, isUtc: true),
    );
  }
}

class SubscriptionDownloadResult {
  const SubscriptionDownloadResult({required this.body, this.usage = const SubscriptionUsage()});
  final String body;
  final SubscriptionUsage usage;
}

/// Bounded HTTPS-only subscription downloader. Redirects are revalidated and
/// response bodies are size-limited before decoding.
class HttpsSubscriptionDownloader implements SubscriptionDownloader {
  HttpsSubscriptionDownloader({HttpClient? client}) : _client = client ?? HttpClient();

  static const _maxBytes = 2 * 1024 * 1024;
  final HttpClient _client;

  @override
  Future<String> download(Uri uri) async => (await downloadWithMetadata(uri)).body;

  Future<SubscriptionDownloadResult> downloadWithMetadata(Uri uri) async {
    var current = uri;
    for (var redirect = 0; redirect <= 3; redirect++) {
      _validate(current);
      final request = await _client.getUrl(current).timeout(const Duration(seconds: 12));
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.userAgentHeader, 'ZVC/1.0')
        ..set(HttpHeaders.acceptHeader, 'text/plain, application/octet-stream, */*');
      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null || redirect == 3) {
          await response.drain<void>();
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
      final usage = SubscriptionUsage.fromHeader(
        response.headers.value('subscription-userinfo'),
      );
      final bytes = await response.fold<List<int>>(<int>[], (buffer, chunk) {
        if (buffer.length + chunk.length > _maxBytes) {
          throw const HttpException('Subscription exceeds 2 MiB');
        }
        return buffer..addAll(chunk);
      }).timeout(const Duration(seconds: 15));
      return SubscriptionDownloadResult(
        body: utf8.decode(bytes, allowMalformed: true),
        usage: usage,
      );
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
