import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/config_candidate.dart';
import '../domain/config_parser.dart';
import 'subscription_downloader.dart';

abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecretStore implements SecretStore {
  FlutterSecretStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class SubscriptionEntry {
  const SubscriptionEntry({
    required this.id,
    required this.name,
    required this.kind,
    required this.createdAt,
    this.url,
    this.updatedAt,
    this.profileCount = 0,
    this.enabled = true,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expiresAt,
  });

  final String id;
  final String name;
  final String kind;
  final String? url;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final int profileCount;
  final bool enabled;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final DateTime? expiresAt;

  SubscriptionEntry copyWith({
    String? name,
    String? url,
    DateTime? updatedAt,
    int? profileCount,
    bool? enabled,
    int? uploadBytes,
    int? downloadBytes,
    int? totalBytes,
    DateTime? expiresAt,
    bool clearUsage = false,
  }) =>
      SubscriptionEntry(
        id: id,
        name: name ?? this.name,
        kind: kind,
        url: url ?? this.url,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        profileCount: profileCount ?? this.profileCount,
        enabled: enabled ?? this.enabled,
        uploadBytes: clearUsage ? uploadBytes : uploadBytes ?? this.uploadBytes,
        downloadBytes: clearUsage ? downloadBytes : downloadBytes ?? this.downloadBytes,
        totalBytes: clearUsage ? totalBytes : totalBytes ?? this.totalBytes,
        expiresAt: clearUsage ? expiresAt : expiresAt ?? this.expiresAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'url': url,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
        'profileCount': profileCount,
        'enabled': enabled,
        'uploadBytes': uploadBytes,
        'downloadBytes': downloadBytes,
        'totalBytes': totalBytes,
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
      };

  factory SubscriptionEntry.fromJson(Map<String, dynamic> json) =>
      SubscriptionEntry(
        id: json['id'] as String,
        name: json['name'] as String,
        kind: json['kind'] as String,
        url: json['url'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: json['updatedAt'] == null
            ? null
            : DateTime.parse(json['updatedAt'] as String),
        profileCount: (json['profileCount'] as num?)?.toInt() ?? 0,
        enabled: json['enabled'] as bool? ?? true,
        uploadBytes: (json['uploadBytes'] as num?)?.toInt(),
        downloadBytes: (json['downloadBytes'] as num?)?.toInt(),
        totalBytes: (json['totalBytes'] as num?)?.toInt(),
        expiresAt: json['expiresAt'] == null ? null : DateTime.parse(json['expiresAt'] as String),
      );
}

class RefreshAllResult {
  const RefreshAllResult({
    required this.refreshedIds,
    required this.failedIds,
    required this.skippedCount,
  });

  final List<String> refreshedIds;
  final List<String> failedIds;
  final int skippedCount;
}

/// Stores subscription URLs and raw profile material only in encrypted storage.
class SubscriptionRepository {
  SubscriptionRepository({
    required SecretStore store,
    ConfigParser? parser,
    DateTime Function()? clock,
  })  : _store = store,
        _parser = parser ?? ConfigParser(),
        _clock = clock ?? DateTime.now;

  static const _indexKey = 'zvc.subscriptions.v1.index';
  static const _maxContentBytes = 2 * 1024 * 1024;
  static const _maxProfiles = 10000;

  final SecretStore _store;
  final ConfigParser _parser;
  final DateTime Function() _clock;

  Future<List<SubscriptionEntry>> list() async {
    final encoded = await _store.read(_indexKey);
    if (encoded == null || encoded.isEmpty) return const [];
    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      throw const FormatException('Invalid encrypted subscription index');
    }
    return decoded
        .whereType<Map>()
        .map((item) => SubscriptionEntry.fromJson(
            Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }

  Future<SubscriptionEntry> addRemote({
    required String name,
    required String url,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (name.trim().isEmpty ||
        uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('A name and public HTTPS subscription URL are required');
    }
    final id = sha256.convert(utf8.encode('remote:${uri.toString()}')).toString();
    final entries = (await list()).toList();
    final existing = entries.indexWhere((entry) => entry.id == id);
    final entry = SubscriptionEntry(
      id: id,
      name: name.trim(),
      kind: 'remote',
      url: uri.toString(),
      createdAt: existing < 0 ? _clock().toUtc() : entries[existing].createdAt,
      updatedAt: existing < 0 ? null : entries[existing].updatedAt,
      profileCount: existing < 0 ? 0 : entries[existing].profileCount,
      enabled: existing < 0 ? true : entries[existing].enabled,
    );
    if (existing < 0) {
      entries.add(entry);
    } else {
      entries[existing] = entry;
    }
    await _writeIndex(entries);
    return entry;
  }

  Future<SubscriptionEntry> importText({
    required String name,
    required String text,
  }) async {
    if (name.trim().isEmpty || utf8.encode(text).length > _maxContentBytes) {
      throw const FormatException('Invalid import name or content exceeds 2 MiB');
    }
    final parsed = _parser.parseText(text, sourceId: 'local-import');
    if (parsed.isEmpty || parsed.length > _maxProfiles) {
      throw const FormatException('No supported profiles found or profile limit exceeded');
    }
    final digest = sha256.convert(utf8.encode(text)).toString();
    final id = sha256.convert(utf8.encode('local:$digest')).toString();
    final now = _clock().toUtc();
    final entry = SubscriptionEntry(
      id: id,
      name: name.trim(),
      kind: 'local',
      createdAt: now,
      updatedAt: now,
      profileCount: parsed.length,
    );
    await _store.write(_contentKey(id), text);
    final entries = (await list()).toList();
    final index = entries.indexWhere((item) => item.id == id);
    if (index < 0) {
      entries.add(entry);
    } else {
      entries[index] = entry;
    }
    await _writeIndex(entries);
    return entry;
  }

  /// Refreshes every enabled remote subscription independently. A failed
  /// provider does not prevent the remaining subscriptions from updating.
  /// Disabled and local collections are never contacted.
  Future<RefreshAllResult> refreshAll({
    SubscriptionDownloader? downloader,
  }) async {
    final entries = await list();
    final targets = entries
        .where((entry) => entry.kind == 'remote' && entry.enabled)
        .toList(growable: false);
    final skipped = entries.length - targets.length;
    final refreshed = <String>[];
    final failed = <String>[];
    for (final entry in targets) {
      try {
        await refreshRemote(entry.id, downloader: downloader);
        refreshed.add(entry.id);
      } catch (_) {
        // Do not retain provider response bodies, URLs or credentials in the
        // batch result. The caller receives only opaque local entry IDs.
        failed.add(entry.id);
      }
    }
    return RefreshAllResult(
      refreshedIds: List.unmodifiable(refreshed),
      failedIds: List.unmodifiable(failed),
      skippedCount: skipped,
    );
  }

  Future<void> refreshRemote(
    String id, {
    SubscriptionDownloader? downloader,
  }) async {
    final entries = await list();
    final matches = entries.where((entry) => entry.id == id);
    if (matches.isEmpty || matches.first.kind != 'remote') {
      throw StateError('Unknown remote subscription');
    }
    final uri = Uri.parse(matches.first.url!);
    final client = downloader ?? HttpsSubscriptionDownloader();
    try {
      final result = client is HttpsSubscriptionDownloader
          ? await client.downloadWithMetadata(uri)
          : SubscriptionDownloadResult(body: await client.download(uri));
      await storeDownloadedContent(id, result.body, usage: result.usage);
    } finally {
      if (client is HttpsSubscriptionDownloader && downloader == null) {
        client.close();
      }
    }
  }

  Future<void> storeDownloadedContent(String id, String text, {SubscriptionUsage? usage}) async {
    final entries = (await list()).toList();
    final index = entries.indexWhere((entry) => entry.id == id);
    if (index < 0 || entries[index].kind != 'remote') {
      throw StateError('Unknown remote subscription');
    }
    if (utf8.encode(text).length > _maxContentBytes) {
      throw const FormatException('Subscription exceeds 2 MiB');
    }
    final parsed = _parser.parseText(text, sourceId: id);
    if (parsed.length > _maxProfiles) {
      throw const FormatException('Subscription profile limit exceeded');
    }
    await _store.write(_contentKey(id), text);
    entries[index] = entries[index].copyWith(
      updatedAt: _clock().toUtc(),
      profileCount: parsed.length,
      uploadBytes: usage?.uploadBytes,
      downloadBytes: usage?.downloadBytes,
      totalBytes: usage?.totalBytes,
      expiresAt: usage?.expiresAt,
      clearUsage: usage != null,
    );
    await _writeIndex(entries);
  }

  Future<List<ConfigCandidate>> profiles(String id) async {
    final content = await _store.read(_contentKey(id));
    if (content == null) return const [];
    return _parser.parseText(content, sourceId: id);
  }

  Future<String> exportText(String id) async {
    final entries = await list();
    if (!entries.any((entry) => entry.id == id)) {
      throw StateError('Unknown subscription');
    }
    final content = await _store.read(_contentKey(id));
    if (content == null || content.isEmpty) {
      throw StateError('No cached profile content is available to export');
    }
    if (utf8.encode(content).length > _maxContentBytes) {
      throw const FormatException('Export exceeds the 2 MiB safety limit');
    }
    return content;
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final entries = (await list()).toList();
    final index = entries.indexWhere((entry) => entry.id == id);
    if (index < 0) throw StateError('Unknown subscription');
    entries[index] = entries[index].copyWith(enabled: enabled);
    await _writeIndex(entries);
  }

  Future<void> remove(String id) async {
    final entries = (await list()).where((entry) => entry.id != id).toList();
    await _store.delete(_contentKey(id));
    await _writeIndex(entries);
  }

  Future<void> _writeIndex(List<SubscriptionEntry> entries) =>
      _store.write(_indexKey, jsonEncode(entries.map((e) => e.toJson()).toList()));

  String _contentKey(String id) => 'zvc.subscriptions.v1.content.$id';
}
