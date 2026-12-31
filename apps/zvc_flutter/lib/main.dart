import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'app_preferences.dart';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'domain/candidate_ranker.dart';
import 'domain/config_candidate.dart';
import 'domain/network_quality_history.dart';
import 'sources/source_manager.dart';
import 'engine/xray_benchmark_engine.dart';
import 'engine/xray_config_builder.dart';
import 'engine/xray_tun_session.dart';
import 'subscriptions/subscription_page.dart';
import 'subscriptions/subscription_repository.dart';
import 'updates/update_status_banner.dart';

const _androidVpnChannel = MethodChannel('com.zerynx.zvc/vpn');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = ZvcPreferences();
  await preferences.load();
  runApp(ZvcApp(preferences: preferences));
}

class ZvcApp extends StatelessWidget {
  const ZvcApp({super.key, required this.preferences});
  final ZvcPreferences preferences;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) => MaterialApp(
      title: 'ZERYNX VPN CLIENT',
      debugShowCheckedModeBanner: false,
      locale: preferences.locale,
      supportedLocales: const [Locale('fa'), Locale('en'), Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF4F6FA),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF087F73), brightness: Brightness.light, surface: Colors.white),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF080B12),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF55E6D0), secondary: Color(0xFF8A7CFF), surface: Color(0xFF111827)),
        useMaterial3: true,
      ),
      themeMode: preferences.themeMode,
      home: preferences.configured
        ? DashboardPage(preferences: preferences)
        : ZvcPreferencesPage(preferences: preferences, firstRun: true),
    ),
  );
}

class ZvcPreferencesPage extends StatefulWidget {
  const ZvcPreferencesPage({super.key, required this.preferences, this.firstRun = false});
  final ZvcPreferences preferences;
  final bool firstRun;
  @override
  State<ZvcPreferencesPage> createState() => _ZvcPreferencesPageState();
}
class _ZvcPreferencesPageState extends State<ZvcPreferencesPage> {
  late String _language;
  late ThemeMode _theme;
  @override
  void initState() {
    super.initState();
    _language = widget.preferences.locale.languageCode;
    _theme = widget.preferences.themeMode;
  }
  Future<void> _save() async {
    await widget.preferences.update(language: _language, theme: _theme);
    if (!mounted) return;
    if (widget.firstRun) {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => DashboardPage(preferences: widget.preferences),
      ));
    } else {
      Navigator.of(context).pop();
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.firstRun ? null : AppBar(title: Text(zvcText(context, 'Settings'))),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(padding: const EdgeInsets.all(24), child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, size: 54),
          const SizedBox(height: 18),
          Text(zvcText(context, 'Choose your experience'), textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 28),
          Text(zvcText(context, 'Language'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _language,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [
              DropdownMenuItem(value: 'fa', child: Text(zvcText(context, 'Persian'))),
              DropdownMenuItem(value: 'en', child: Text(zvcText(context, 'English'))),
              DropdownMenuItem(value: 'ru', child: Text(zvcText(context, 'Russian'))),
            ],
            onChanged: (value) => setState(() => _language = value ?? 'en'),
          ),
          const SizedBox(height: 22),
          Text(zvcText(context, 'Appearance'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(value: ThemeMode.dark, label: Text(zvcText(context, 'Dark')), icon: const Icon(Icons.dark_mode_outlined)),
              ButtonSegment(value: ThemeMode.light, label: Text(zvcText(context, 'Light')), icon: const Icon(Icons.light_mode_outlined)),
            ],
            selected: {_theme},
            onSelectionChanged: (value) => setState(() => _theme = value.first),
          ),
          const SizedBox(height: 28),
          FilledButton(onPressed: _save, child: Text(zvcText(context, widget.firstRun ? 'Continue' : 'Save changes'))),
        ],
      )),
    ))),
  );
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.preferences});
  final ZvcPreferences preferences;
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _busy = false;
  bool _androidConnected = false;
  String _status = 'Ready to discover public sources';
  int _sourcesOk = 0;
  int _sourcesFailed = 0;
  int _discovered = 0;
  int _tested = 0;
  List<RankedCandidate> _ranked = const [];
  XrayTunSession? _tunSession;

  @override
  void initState() {
    super.initState();
    _tunSession = XrayTunSession();
    unawaited(_recoverPreviousDns());
  }

  Future<void> _recoverPreviousDns() async {
    final session = _tunSession!;
    await session.recoverPreviousSystemDns();
    if (mounted && session.lastError != null) {
      setState(() => _status = 'Recovery warning: ${session.lastError}');
    }
  }

  Future<void> _smartConnect() async {
    final eligible = _ranked
        .where((item) =>
            item.candidate.protocolVerified == true &&
            item.candidate.rawUri != null &&
            item.candidate.protocol != CandidateProtocol.http)
        .toList(growable: false);
    if (eligible.isEmpty) {
      setState(() => _status =
          'Smart Connect needs at least one successful protocol-level HTTPS verification.');
      return;
    }
    await _connectCandidate(eligible.first.candidate);
  }

  Future<void> _connectCandidate(ConfigCandidate candidate) async {
    setState(() {
      _busy = true;
      _status = Platform.isAndroid
          ? 'Requesting Android VPN permission and starting Xray TUN…'
          : 'Starting native Xray TUN and verifying system routing…';
    });
    try {
      if (Platform.isAndroid) {
        final config = XrayConfigBuilder().buildTunnel(
          candidate.rawUri!,
          localPort: 10808,
          platform: 'android',
        );
        await _androidVpnChannel.invokeMethod<void>('connect', {
          'config': jsonEncode(config),
        });
        Map<String, dynamic>? status;
        final deadline = DateTime.now().add(const Duration(seconds: 25));
        do {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          status = await _androidVpnChannel.invokeMapMethod<String, dynamic>('status');
          if (status?['state'] == 'connected') break;
          if (status?['state'] == 'disconnected' || status?['state'] == 'failed') {
            throw StateError(status?['error']?.toString() ?? 'Android TUN failed to start');
          }
        } while (DateTime.now().isBefore(deadline));
        if (status?['state'] != 'connected') {
          throw StateError(status?['error']?.toString() ?? 'Android TUN startup timed out');
        }
        if (!mounted) return;
        setState(() {
          _androidConnected = true;
          _status = 'Android VPN service active • Xray core running; system-route verification pending';
        });
      } else {
        final session = _tunSession ??= XrayTunSession();
        await session.connect(candidate);
        if (!mounted) return;
        setState(() {
          _status = 'VPN TUN connected • verified exit IP ${session.verifiedExitIp}';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _androidConnected = false;
          _status = 'Tunnel failed: ${error.toString()}';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnectTunnel() async {
    setState(() {
      _busy = true;
      _status = 'Stopping VPN tunnel…';
    });
    try {
      if (Platform.isAndroid) {
        await _androidVpnChannel.invokeMethod<void>('disconnect');
        if (mounted) {
          setState(() {
            _androidConnected = false;
            _status = 'Android VPN tunnel disconnected.';
          });
        }
      } else {
        final session = _tunSession;
        if (session == null) return;
        await session.disconnect();
        if (mounted) {
          setState(() => _status = session.lastError == null
              ? 'VPN tunnel disconnected.'
              : 'VPN disconnected • ${session.lastError}');
        }
      }
    } catch (error) {
      if (mounted) setState(() => _status = 'Disconnect failed: ${error.runtimeType}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discoverAndPreflight() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = 'Collecting public feeds on this network…';
      _ranked = const [];
      _tested = 0;
    });

    final manager = SourceManager();
    final engine = XrayBenchmarkEngine();
    try {
      final result = await manager.collect();
      if (!mounted) return;
      setState(() {
        _sourcesOk = result.sourcesSucceeded;
        _sourcesFailed = result.sourcesFailed;
        _discovered = result.candidates.length;
        _status = Platform.isAndroid
            ? 'Testing candidates through the native Android Xray core…'
            : 'Starting the local Xray engine for protocol-level HTTPS probes…';
      });

      final candidates = _balancedProbeBatch(result.candidates, limit: 300);
      final queue = List<ConfigCandidate>.from(candidates);
      final measured = <ConfigCandidate>[];

      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final candidate = queue.removeAt(0);
          ConfigCandidate tested;
          try {
            if (Platform.isAndroid) {
              final config = XrayConfigBuilder().build(
                candidate.rawUri!,
                localPort: 10809,
              );
              final probe = await _androidVpnChannel.invokeMapMethod<String, dynamic>(
                'testCandidate',
                {'config': jsonEncode(config)},
              );
              final latency = (probe?['latencyMs'] as num?)?.toDouble();
              final verified = latency != null && latency > 0;
              tested = candidate.copyWith(
                latencyMs: verified ? latency : null,
                successRate: verified ? 1 : 0,
                stability: verified ? .4 : 0,
                protocolVerified: verified,
                lastTestedAt: DateTime.now(),
              );
            } else {
              final probe = await engine.testCandidate(candidate);
              tested = candidate.copyWith(
                countryCode: probe.countryCode ?? candidate.countryCode,
                exitIp: probe.exitIp,
                exitColo: probe.exitColo,
                latencyMs: probe.latencyMs,
                downloadMbps: probe.downloadMbps,
                probeFailurePercent: probe.probeFailurePercent,
                stability: probe.stability,
                successRate: probe.successRate,
                protocolVerified: probe.success,
                lastTestedAt: DateTime.now(),
              );
            }
          } catch (_) {
            // A malformed or unsupported candidate must not abort the entire scan.
            // Keep the candidate as an explicitly failed result; never log its URI.
            tested = candidate.copyWith(
              latencyMs: null,
              successRate: 0,
              stability: 0,
              probeFailurePercent: 100,
              protocolVerified: false,
              lastTestedAt: DateTime.now(),
            );
          }
          measured.add(tested);
          if (mounted) {
            setState(() {
              _tested = measured.length;
              _status = 'Tested ${measured.length}/${candidates.length} candidates';
            });
          }
        }
      }

      final parallelism = Platform.isAndroid ? 1 : 3;
      await Future.wait(List.generate(parallelism, (_) => worker()));
      final historyEnriched = await NetworkQualityHistory(
        store: FlutterSecretStore(),
      ).applyAndRecord(measured);
      final ranker = const CandidateRanker();
      final shortlist = Platform.isAndroid
          ? ranker.rank(historyEnriched)
              .where((item) => item.candidate.latencyMs != null)
              .take(20)
              .toList(growable: false)
          : ranker.bestVerified(historyEnriched, limit: 20);
      if (!mounted) return;
      final verifiedCount = historyEnriched.where((item) => item.protocolVerified == true).length;
      final rejectedCount = historyEnriched.length - verifiedCount;
      setState(() {
        _ranked = shortlist;
        _status = Platform.isAndroid
            ? 'Endpoint probes complete: $verifiedCount verified, $rejectedCount rejected. Use Smart Connect or Connect on a verified candidate to start the Android VPN tunnel.'
            : 'Protocol-level HTTPS verification complete: $verifiedCount verified, $rejectedCount rejected.';
      });
    } catch (error) {
      if (mounted) setState(() => _status = 'Discovery failed: $error');
    } finally {
      manager.close();
      engine.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  List<ConfigCandidate> _balancedProbeBatch(
    List<ConfigCandidate> candidates, {
    required int limit,
  }) {
    final buckets = <String, List<ConfigCandidate>>{};
    for (final candidate in candidates) {
      if (candidate.host == null ||
          candidate.port == null ||
          candidate.rawUri == null) {
        continue;
      }
      final key = candidate.sourceId + ':' + candidate.protocol.name;
      (buckets[key] ??= <ConfigCandidate>[]).add(candidate);
    }
    final keys = buckets.keys.toList()..sort();
    final selected = <ConfigCandidate>[];
    var cursor = 0;
    while (selected.length < limit && keys.isNotEmpty) {
      if (cursor >= keys.length) cursor = 0;
      final key = keys[cursor];
      final bucket = buckets[key]!;
      if (bucket.isEmpty) {
        keys.removeAt(cursor);
        continue;
      }
      selected.add(bucket.removeAt(0));
      cursor++;
    }
    return selected;
  }

  @override
  void dispose() {
    final session = _tunSession;
    if (session != null) unawaited(session.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 780;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF55E6D0), Color(0xFF8277FF)],
                        ),
                      ),
                      child: const Icon(Icons.bolt_rounded,
                          color: Color(0xFF071016), size: 28),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ZERYNX',
                            style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2.5)),
                        Text('VPN CLIENT  /  ZVC',
                            style: TextStyle(
                                fontSize: 10,
                                color: colors.onSurfaceVariant,
                                letterSpacing: 2)),
                      ],
                    ),
                    const Spacer(),
                    _Pill(zvcText(context, 'NETWORK DISCOVERY')),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: zvcText(context, 'Settings'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ZvcPreferencesPage(preferences: widget.preferences),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded),
                    ),
                    IconButton(
                      tooltip: zvcText(context, 'Profiles and subscriptions'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SubscriptionPage(
                            repository: SubscriptionRepository(
                              store: FlutterSecretStore(),
                            ),
                            onProfileSelected: _connectCandidate,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.inventory_2_outlined),
                    ),
                  ]),
                  const UpdateStatusBanner(),
                  const SizedBox(height: 34),
                  Text(zvcText(context, 'FIND YOUR BEST ROUTE.'),
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0)),
                  const SizedBox(height: 8),
                  Text(
                    zvcText(context, 'Collect feeds, deduplicate profiles, probe endpoints through Xray and rank measured candidates for Smart Connect.'),
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
                  ),
                  const SizedBox(height: 22),
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _discoverAndPreflight,
                        icon: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.radar_rounded),
                        label: Text(_busy ? 'SCANNING…' : 'DISCOVER & TEST'),
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: colors.onPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 17),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ||
                                !_ranked.any((item) =>
                                    item.candidate.protocolVerified == true &&
                                    item.candidate.protocol != CandidateProtocol.http)
                            ? null
                            : _smartConnect,
                        icon: const Icon(Icons.auto_awesome),
                        label: Text(zvcText(context, 'SMART CONNECT')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 17),
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Text(_status,
                      style: TextStyle(
                          color: colors.primary, fontSize: 12)),
                  if (_tunSession?.isConnected == true || _androidConnected)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _busy ? null : _disconnectTunnel,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: Text(zvcText(context, 'DISCONNECT VPN TUNNEL')),
                      ),
                    ),
                  if (_busy) ...[
                    const SizedBox(height: 10),
                    const LinearProgressIndicator(minHeight: 3),
                  ],
                  const SizedBox(height: 18),
                  GridView.count(
                    shrinkWrap: true,
                    crossAxisCount: wide ? 4 : 2,
                    childAspectRatio: wide ? 2.5 : 2.2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _Metric(zvcText(context, 'SOURCES OK'), '$_sourcesOk'),
                      _Metric(zvcText(context, 'SOURCES FAILED'), '$_sourcesFailed'),
                      _Metric(zvcText(context, 'CONFIGS FOUND'), '$_discovered'),
                      _Metric(zvcText(context, 'ENDPOINTS CHECKED'), '$_tested'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Text(zvcText(context, 'BEST REACHABLE CANDIDATES'),
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            fontSize: 12)),
                    const Spacer(),
                    _Pill(zvcText(context, 'XRAY HTTPS PROBE')),
                  ]),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _ranked.isEmpty
                        ? Center(
                            child: Text(
                              zvcText(context, 'No results yet. Start discovery to scan public feeds.'),
                              style: TextStyle(color: colors.onSurfaceVariant),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.separated(
                            itemCount: _ranked.length.clamp(0, 20),
                            separatorBuilder: (_, __) =>
                                Divider(color: colors.outlineVariant),
                            itemBuilder: (context, index) {
                              final item = _ranked[index];
                              final c = item.candidate;
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  c.latencyMs == null
                                      ? Icons.portable_wifi_off
                                      : Icons.wifi_tethering,
                                  color: c.latencyMs == null
                                      ? colors.onSurfaceVariant
                                      : colors.primary,
                                ),
                                title: Text(c.name ?? c.host ?? 'Unknown endpoint',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                  '${c.protocol.name.toUpperCase()}  •  ${c.host}:${c.port}  •  ${c.sourceId}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: colors.onSurfaceVariant, fontSize: 10),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      c.latencyMs == null
                                          ? 'OFFLINE'
                                          : '${c.latencyMs!.toStringAsFixed(0)} ms',
                                      style: TextStyle(
                                        color: c.latencyMs == null
                                            ? colors.onSurfaceVariant
                                            : colors.primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Connect full-device VPN tunnel',
                                      onPressed: _busy ||
                                              c.protocol == CandidateProtocol.http ||
                                              c.protocolVerified != true
                                          ? null
                                          : () => _connectCandidate(c),
                                      icon: const Icon(Icons.play_circle_outline),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Safety note: Android and Windows candidates are probed through Xray. Connect starts the platform TUN; Android system-route egress verification is still pending, so a running core alone does not prove end-to-end traffic.',
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label);
  final String label;
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: .08),
        border: Border.all(color: primary.withValues(alpha: .3)),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(label,
          style: TextStyle(
              color: primary,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 1)),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: colors.primary)),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 9,
                  letterSpacing: .8)),
        ],
      ),
    );
  }
}
