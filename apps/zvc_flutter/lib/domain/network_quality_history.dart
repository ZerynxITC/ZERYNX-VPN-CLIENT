import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../domain/config_candidate.dart';
import '../subscriptions/subscription_repository.dart';

/// Keeps a small, encrypted, device-local quality history per network
/// fingerprint. It stores only hashed profile IDs and numeric measurements;
/// never raw share URIs, credentials, traffic contents or browsing history.
class NetworkQualityHistory {
  NetworkQualityHistory({
    required SecretStore store,
    Future<String> Function()? networkKeyProvider,
  })  : _store = store,
        _networkKeyProvider = networkKeyProvider;

  final SecretStore _store;
  final Future<String> Function()? _networkKeyProvider;
  static const _maxProfiles = 300;
  static const _maxSamplesPerProfile = 8;

  Future<String> _networkKey() async {
    final provider = _networkKeyProvider;
    if (provider != null) return provider();
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
        type: InternetAddressType.any,
      );
      final parts = <String>[];
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          parts.add(interface.name +
              ':' +
              address.type.name +
              ':' +
              address.address);
        }
      }
      parts.sort();
      if (parts.isEmpty) return 'unknown';
      return sha256.convert(utf8.encode(
        Platform.operatingSystem + '|' + parts.join('|'),
      )).toString();
    } catch (_) {
      return 'unknown';
    }
  }

  Future<List<ConfigCandidate>> applyAndRecord(
    Iterable<ConfigCandidate> candidates,
  ) async {
    final key = await _networkKey();
    final storageKey = 'zvc.quality.v1.$key';
    final raw = await _store.read(storageKey);
    Map<String, dynamic> profiles = {};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final value = decoded['profiles'];
          if (value is Map) {
            profiles = Map<String, dynamic>.from(value);
          }
        }
      } catch (_) {
        profiles = {};
      }
    }

    final result = <ConfigCandidate>[];
    final now = DateTime.now().toUtc();
    for (final candidate in candidates) {
      final previous = profiles[candidate.id];
      final samples = previous is List
          ? previous.whereType<Map>().map((item) =>
              Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      final enriched = _blend(candidate, samples);
      result.add(enriched);

      // Store metrics only; candidate.id is a SHA-256 digest of its input URI.
      samples.add({
        'at': now.millisecondsSinceEpoch,
        'ok': candidate.protocolVerified == true ? 1 : 0,
        'latency': candidate.latencyMs,
        'speed': candidate.downloadMbps,
        'probeFailure': candidate.probeFailurePercent,
        'packetLoss': candidate.packetLossPercent,
        'success': candidate.successRate,
        'stability': candidate.stability,
      });
      if (samples.length > _maxSamplesPerProfile) {
        samples.removeRange(0, samples.length - _maxSamplesPerProfile);
      }
      profiles[candidate.id] = samples;
    }

    if (profiles.length > _maxProfiles) {
      final entries = profiles.entries.toList()
        ..sort((a, b) {
          final aSamples = a.value is List ? a.value as List : const [];
          final bSamples = b.value is List ? b.value as List : const [];
          final aTime = aSamples.isEmpty ? 0 : (aSamples.last['at'] as int? ?? 0);
          final bTime = bSamples.isEmpty ? 0 : (bSamples.last['at'] as int? ?? 0);
          return bTime.compareTo(aTime);
        });
      profiles = Map<String, dynamic>.fromEntries(
        entries.take(_maxProfiles),
      );
    }

    await _store.write(storageKey, jsonEncode({
      'schema': 1,
      'updatedAt': now.millisecondsSinceEpoch,
      'profiles': profiles,
    }));
    return result;
  }

  ConfigCandidate _blend(
    ConfigCandidate current,
    List<Map<String, dynamic>> samples,
  ) {
    final previous = samples.where((sample) {
      final at = sample['at'];
      if (at is! int) return false;
      return DateTime.now().toUtc().difference(
            DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
          ) <= const Duration(days: 7);
    }).toList();
    if (previous.isEmpty) return current;

    double? average(String field) {
      final values = previous
          .map((sample) => sample[field])
          .whereType<num>()
          .map((value) => value.toDouble())
          .toList();
      if (values.isEmpty) return null;
      return values.reduce((a, b) => a + b) / values.length;
    }

    double? medianWithCurrent(String field, double? value) {
      final values = previous
          .map((sample) => sample[field])
          .whereType<num>()
          .map((item) => item.toDouble())
          .toList();
      if (value != null) values.add(value);
      if (values.isEmpty) return null;
      values.sort();
      final middle = values.length ~/ 2;
      return values.length.isOdd
          ? values[middle]
          : (values[middle - 1] + values[middle]) / 2;
    }

    final historicSuccess = average('success');
    final historicStability = average('stability');
    final historicProbeFailure = average('probeFailure');
    final currentSuccess = current.successRate;
    final currentStability = current.stability;
    final blendedSuccess = currentSuccess == null
        ? historicSuccess
        : historicSuccess == null
            ? currentSuccess
            : currentSuccess * .7 + historicSuccess * .3;
    final blendedStability = currentStability == null
        ? historicStability
        : historicStability == null
            ? currentStability
            : currentStability * .7 + historicStability * .3;
    final blendedProbeFailure = current.probeFailurePercent == null
        ? historicProbeFailure
        : historicProbeFailure == null
            ? current.probeFailurePercent
            : current.probeFailurePercent! * .7 + historicProbeFailure * .3;

    return current.copyWith(
      latencyMs: medianWithCurrent('latency', current.latencyMs),
      downloadMbps: medianWithCurrent('speed', current.downloadMbps),
      probeFailurePercent: blendedProbeFailure,
      successRate: blendedSuccess,
      stability: blendedStability,
    );
  }
}
