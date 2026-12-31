import 'dart:io';

import 'config_candidate.dart';

class RankedCandidate {
  const RankedCandidate(this.candidate, this.score);
  final ConfigCandidate candidate;
  final double score;
}

/// Network-aware ranking. Only real protocol-level verification can earn
/// a positive score; TCP reachability alone is never VPN quality.
class CandidateRanker {
  const CandidateRanker();

  List<RankedCandidate> rank(Iterable<ConfigCandidate> candidates,
      {DateTime? now}) {
    final results = candidates
        .map((c) => RankedCandidate(c, score(c, now: now)))
        .toList()
      ..sort((a, b) {
        final order = b.score.compareTo(a.score);
        return order == 0 ? a.candidate.id.compareTo(b.candidate.id) : order;
      });
    return results;
  }

  /// Compact, diverse shortlist. Failed and TCP-only candidates are excluded.
  List<RankedCandidate> bestVerified(
    Iterable<ConfigCandidate> candidates, {
    int limit = 20,
    DateTime? now,
  }) {
    if (limit <= 0) return const [];
    final ranked = rank(candidates, now: now).where((item) =>
        item.candidate.protocolVerified == true &&
        (item.candidate.successRate ?? 0) > 0 &&
        item.candidate.rawUri != null);
    final selected = <RankedCandidate>[];
    final seenEndpoints = <String>{};
    final perProtocol = <String, int>{};
    final perExit = <String, int>{};
    final perExitGroup = <String, int>{};
    final perCountry = <String, int>{};
    for (final item in ranked) {
      final c = item.candidate;
      final endpoint = c.protocol.name + '|' +
          (c.host?.toLowerCase() ?? '') + ':' + (c.port ?? 0).toString();
      if (endpoint.endsWith(':0') || !seenEndpoints.add(endpoint)) continue;
      final protocol = c.protocol.name;
      if ((perProtocol[protocol] ?? 0) >= 8) continue;
      final exit = c.exitIp ?? endpoint;
      if ((perExit[exit] ?? 0) >= 2) continue;
      final exitGroup = _exitGroup(exit);
      if (exitGroup != null && (perExitGroup[exitGroup] ?? 0) >= 3) continue;
      final country = c.countryCode ?? '';
      if (country.isNotEmpty && (perCountry[country] ?? 0) >= 6) continue;
      perProtocol[protocol] = (perProtocol[protocol] ?? 0) + 1;
      perExit[exit] = (perExit[exit] ?? 0) + 1;
      if (exitGroup != null) perExitGroup[exitGroup] = (perExitGroup[exitGroup] ?? 0) + 1;
      if (country.isNotEmpty) perCountry[country] = (perCountry[country] ?? 0) + 1;
      selected.add(item);
      if (selected.length >= limit) break;
    }
    return selected;
  }

  double score(ConfigCandidate c, {DateTime? now}) {
    if (c.protocolVerified != true) return 0;
    final latency = c.latencyMs == null ? 0.0 : _inverse(c.latencyMs!, 40, 1500);
    final speed = c.downloadMbps == null ? 0.0 : _linear(c.downloadMbps!, 0, 30);
    final lossValue = c.probeFailurePercent ?? c.packetLossPercent;
    final loss = lossValue == null
        ? 0.0
        : 1 - _linear(lossValue, 0, 100);
    final success = c.successRate == null ? 0.0 : _linear(c.successRate!, 0, 1);
    final stability = c.stability == null ? 0.0 : _linear(c.stability!, 0, 1);
    var value = latency * .22 +
        speed * .20 +
        loss * .13 +
        success * .30 +
        stability * .15;
    if (c.lastTestedAt != null) {
      final ageHours =
          (now ?? DateTime.now()).difference(c.lastTestedAt!).inHours;
      if (ageHours > 6) {
        value *= 1 - (ageHours - 6).clamp(0, 168) / 168 * .70;
      }
    }
    return (value * 100).clamp(0, 100).toDouble();
  }

  String? _exitGroup(String address) {
    final parsed = InternetAddress.tryParse(address);
    if (parsed == null) return null;
    final bytes = parsed.rawAddress;
    if (parsed.type == InternetAddressType.IPv4) {
      return 'v4:' + bytes.take(3).join('.');
    }
    return 'v6:' + bytes.take(6).map((value) => value.toRadixString(16)).join(':');
  }

  double _linear(double v, double min, double max) =>
      ((v - min) / (max - min)).clamp(0, 1).toDouble();
  double _inverse(double v, double best, double worst) =>
      (1 - _linear(v, best, worst)).clamp(0, 1).toDouble();
}
