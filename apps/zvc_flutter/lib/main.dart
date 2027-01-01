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
      title: 'ZVC',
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
  int _selectedTab = 0;
  bool _busy = false;
  bool _stopScanRequested = false;
  bool _androidConnected = false;
  String _status = 'Ready to discover public sources';
  int _sourcesOk = 0;
  int _sourcesFailed = 0;
  int _discovered = 0;
  int _tested = 0;
  List<RankedCandidate> _ranked = const [];
  XrayTunSession? _tunSession;
  SourceManager? _activeSourceManager;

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

  void _stopScan() {
    if (!_busy) return;
    _stopScanRequested = true;
    _activeSourceManager?.close();
    setState(() => _status = 'Stopping scan · keeping every configuration found so far…');
  }

  Future<void> _discoverAndPreflight() async {
    if (_busy) return;
    _stopScanRequested = false;
    setState(() {
      _busy = true;
      _status = 'Collecting public feeds on this network…';
      _ranked = const [];
      _tested = 0;
    });

    final manager = SourceManager();
    _activeSourceManager = manager;
    final engine = XrayBenchmarkEngine();
    final ranker = const CandidateRanker();
    final discoveredById = <String, ConfigCandidate>{};
    try {
      final result = await manager.collect(
        shouldStop: () => _stopScanRequested,
        onCandidates: (batch, total) {
          for (final candidate in batch) {
            discoveredById.putIfAbsent(candidate.id, () => candidate);
          }
          if (mounted) {
            setState(() {
              _discovered = total;
              _ranked = ranker.rank(discoveredById.values).take(20).toList(growable: false);
              _status = _stopScanRequested
                  ? 'Stopping source discovery · $total configurations kept'
                  : 'Found $total configurations · displaying results while sources load…';
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _sourcesOk = result.sourcesSucceeded;
        _sourcesFailed = result.sourcesFailed;
        _discovered = result.candidates.length;
        _status = result.candidates.isEmpty
            ? 'No configurations could be extracted. Sources: ${result.sourcesSucceeded} succeeded, ${result.sourcesFailed} failed. ${result.failureReasons.take(3).join(' | ')}'
            : Platform.isAndroid
                ? 'Testing ${result.candidates.length} candidates through the native Android Xray core…'
                : 'Starting the local Xray engine to verify ${result.candidates.length} candidates…';
      });

      if (result.candidates.isEmpty) {
        return;
      }

      if (_stopScanRequested) {
        if (mounted) {
          setState(() {
            _status = 'Scan stopped · ${result.candidates.length} discovered configurations kept; no new probes started.';
          });
        }
        return;
      }

      // Test a source-balanced sample; discovery results remain visible while probes run.
      final candidates = _balancedProbeBatch(result.candidates, limit: 500);
      final queue = List<ConfigCandidate>.from(candidates);
      final measured = <ConfigCandidate>[];
      const targetHealthy = 8;
      bool enoughHealthy = false;
      Future<void> worker() async {
        while (queue.isNotEmpty && !enoughHealthy && !_stopScanRequested) {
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
          discoveredById[tested.id] = tested;
          if (tested.protocolVerified == true &&
              measured.where((item) => item.protocolVerified == true).length >= targetHealthy) {
            enoughHealthy = true;
            queue.clear();
          }
          if (mounted) {
            setState(() {
              _tested = measured.length;
              _ranked = ranker.rank(discoveredById.values).take(20).toList(growable: false);
              _status = _stopScanRequested
                  ? 'Stopping scan · ${measured.length} results kept'
                  : enoughHealthy
                      ? 'Found $targetHealthy working routes. Ranking the best matches for this network…'
                      : 'Tested ${measured.length}/${candidates.length} candidates · ${measured.where((item) => item.protocolVerified == true).length}/$targetHealthy good routes';
            });
          }
        }
      }

      // Bounded parallel probes remove Android's previous one-by-one bottleneck.
      // Keep concurrency conservative to avoid saturating mobile radios or Xray.
      final parallelism = Platform.isAndroid ? 4 : 3;
      await Future.wait(List.generate(parallelism, (_) => worker()));
      final historyEnriched = await NetworkQualityHistory(
        store: FlutterSecretStore(),
      ).applyAndRecord(measured);
      final shortlist = ranker.bestVerified(historyEnriched, limit: 8);
      if (!mounted) return;
      final verifiedCount = historyEnriched.where((item) => item.protocolVerified == true).length;
      final rejectedCount = historyEnriched.length - verifiedCount;
      setState(() {
        _ranked = ranker.rank(discoveredById.values).take(20).toList(growable: false);
        _status = _stopScanRequested
            ? 'Scan stopped. Kept ${measured.length} results ($verifiedCount verified, $rejectedCount checked/rejected).'
            : 'Quick scan complete: showing the best ${shortlist.length} routes for this network ($verifiedCount verified, $rejectedCount checked/rejected).';
      });
    } catch (error) {
      if (mounted) setState(() => _status = 'Discovery failed: $error');
    } finally {
      manager.close();
      if (identical(_activeSourceManager, manager)) _activeSourceManager = null;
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


  Future<void> _powerAction() async {
    if (_busy) return;
    if (_tunSession?.isConnected == true || _androidConnected) {
      await _disconnectTunnel();
      return;
    }
    if (_ranked.any((item) => item.candidate.protocolVerified == true &&
        item.candidate.protocol != CandidateProtocol.http)) {
      await _smartConnect();
      return;
    }
    await _discoverAndPreflight();
    if (!mounted) return;
    if (_ranked.any((item) => item.candidate.protocolVerified == true &&
        item.candidate.protocol != CandidateProtocol.http)) {
      await _smartConnect();
    }
  }

  bool get _isConnected => _androidConnected || (_tunSession?.isConnected == true);


  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final connected = _isConnected;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        title: Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: const LinearGradient(
                colors: [Color(0xFF55E6D0), Color(0xFF8277FF)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
            ),
            child: const Icon(Icons.bolt_rounded, color: Color(0xFF071016), size: 23),
          ),
          const SizedBox(width: 10),
          const Text('ZVC', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2.4)),
          const Spacer(),
          IconButton(
            tooltip: zvcText(context, 'Settings'),
            onPressed: () => setState(() => _selectedTab = 2),
            icon: const Icon(Icons.tune_rounded),
          ),
        ]),
      ),
      body: SafeArea(
        top: false,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: switch (_selectedTab) {
            0 => _buildDerafshStyleHome(context, connected, colors),
            1 => _buildDiagnostics(context, colors),
            _ => _buildSettingsTab(context, colors),
          },
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_rounded),
            label: zvcText(context, 'Home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.dns_rounded),
            label: zvcText(context, 'Servers'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_rounded),
            label: zvcText(context, 'Settings'),
          ),
        ],
      ),
    );
  }

  Widget _buildDerafshStyleHome(BuildContext context, bool connected, ColorScheme colors) {
    final accent = connected ? const Color(0xFF55E6D0) : const Color(0xFF9A8CFF);
    final first = _ranked.where((e) => e.candidate.protocolVerified == true).firstOrNull;
    final serverLabel = first?.candidate.name ?? first?.candidate.host ?? 'Automatic · Best route';
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxHeight < 690;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Text('ZVC', style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w900,
                    letterSpacing: 4, color: colors.onSurfaceVariant)),
                  const Spacer(),
                  _Pill(connected ? (Platform.isAndroid ? 'TUNNEL ACTIVE' : 'PROTECTED') : 'READY'),
                ]),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    height: compact ? 142 : 178,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color(0xFF17243A), Color(0xFF243E59), Color(0xFF111827)],
                      ),
                    ),
                    child: Stack(children: [
                      Positioned(right: -28, top: -54,
                        child: Container(width: 210, height: 210,
                          decoration: BoxDecoration(shape: BoxShape.circle,
                            border: Border.all(color: accent.withValues(alpha: .12), width: 22)))),
                      Positioned(left: -30, bottom: -100,
                        child: Container(width: 220, height: 220,
                          decoration: BoxDecoration(shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF8277FF).withValues(alpha: .13), width: 30)))),
                      Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.public_rounded, color: accent.withValues(alpha: .85), size: 42),
                        const SizedBox(height: 8),
                        Text(connected ? zvcText(context, 'Connected') : zvcText(context, 'Your route to the open internet'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text(connected ? zvcText(context, Platform.isAndroid ? 'VPN service active • route verification pending' : 'VPN tunnel is active') : zvcText(context, 'One tap to find your best server'),
                          style: const TextStyle(fontSize: 11, color: Color(0xFFB7C4D7))),
                      ])),
                    ]),
                  ),
                ),
                SizedBox(height: compact ? 18 : 26),
                Center(child: Stack(alignment: Alignment.center, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    width: compact ? 148 : 170, height: compact ? 148 : 170,
                    decoration: BoxDecoration(shape: BoxShape.circle,
                      border: Border.all(color: accent.withValues(alpha: .18), width: 1.4),
                      boxShadow: [BoxShadow(color: accent.withValues(alpha: .10), blurRadius: 35, spreadRadius: 8)]),
                  ),
                  Container(
                    width: compact ? 124 : 142, height: compact ? 124 : 142,
                    decoration: BoxDecoration(shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: connected
                          ? const [Color(0xFF55E6D0), Color(0xFF168D83)]
                          : const [Color(0xFF9A8CFF), Color(0xFF5C50C8)]),
                      boxShadow: [BoxShadow(color: accent.withValues(alpha: .26), blurRadius: 28, offset: const Offset(0, 9))]),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _busy ? null : _powerAction,
                        child: Center(child: _busy
                          ? const SizedBox(width: 38, height: 38, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                          : Icon(Icons.power_settings_new_rounded, size: compact ? 58 : 66, color: const Color(0xFF071016))),
                      ),
                    ),
                  ),
                ])),
                const SizedBox(height: 12),
                Center(child: Text(
                  _busy ? zvcText(context, 'CONNECTING…') :
                    connected ? zvcText(context, 'CONNECTED') : zvcText(context, 'TAP TO CONNECT'),
                  style: TextStyle(fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900, color: accent))),
                const SizedBox(height: 18),
                Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() => _selectedTab = 1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                      child: Row(children: [
                        Icon(Icons.location_on_outlined, color: colors.primary),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(zvcText(context, 'Server location'), style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
                          const SizedBox(height: 3),
                          Text(serverLabel, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        ])),
                        Icon(Icons.chevron_left_rounded, color: colors.onSurfaceVariant),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_busy) const LinearProgressIndicator(minHeight: 2),
                UpdateStatusBanner(),
                const SizedBox(height: 8),
                if (connected)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _disconnectTunnel,
                    icon: const Icon(Icons.power_settings_new_rounded),
                    label: Text(zvcText(context, 'Disconnect')),
                  ),
                if (!connected && !_busy)
                  Center(child: Text(zvcText(context, 'Choose a location or let ZVC find the fastest server'),
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant))),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildSettingsTab(BuildContext context, ColorScheme colors) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        Text(zvcText(context, 'Settings'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        Card(child: ListTile(
          leading: const Icon(Icons.tune_rounded),
          title: Text(zvcText(context, 'Appearance and language')),
          subtitle: Text(zvcText(context, 'Theme and interface language')),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ZvcPreferencesPage(preferences: widget.preferences))),
        )),
        Card(child: ListTile(
          leading: const Icon(Icons.inventory_2_outlined),
          title: Text(zvcText(context, 'Profiles and subscriptions')),
          subtitle: Text(zvcText(context, 'Import and manage VPN profiles')),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => SubscriptionPage(
              repository: SubscriptionRepository(store: FlutterSecretStore()),
              onProfileSelected: _connectCandidate))),
        )),
        Card(child: ListTile(
          leading: const Icon(Icons.radar_rounded),
          title: Text(zvcText(context, 'Scan and test servers')),
          subtitle: Text(zvcText(context, 'Discover sources and verify routes')),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => setState(() => _selectedTab = 1),
        )),
      ],
    );
  }

  Widget _buildDiagnostics(BuildContext context, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(zvcText(context, 'Servers'),
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text(_status, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _busy ? _stopScan : _discoverAndPreflight,
          icon: _busy
              ? const Icon(Icons.stop_circle_outlined)
              : const Icon(Icons.radar_rounded),
          label: Text(_busy ? zvcText(context, 'STOP SCAN · KEEP RESULTS') : zvcText(context, 'SCAN & TEST CONFIGS')),
        )),
        const SizedBox(height: 14),
        GridView.count(
          shrinkWrap: true, crossAxisCount: 2, childAspectRatio: 2.65,
          crossAxisSpacing: 10, mainAxisSpacing: 10,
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
          Text(zvcText(context, 'BEST AVAILABLE ROUTES'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: .6)),
          const Spacer(),
          _Pill('XRAY'),
        ]),
        const SizedBox(height: 8),
        Expanded(child: _ranked.isEmpty
          ? Center(child: Text(zvcText(context, 'No results yet. Start a scan.'),
              style: TextStyle(color: colors.onSurfaceVariant)))
          : ListView.separated(
              itemCount: _ranked.length.clamp(0, 20),
              separatorBuilder: (_, __) => Divider(color: colors.outlineVariant),
              itemBuilder: (context, index) {
                final item = _ranked[index];
                final candidate = item.candidate;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(candidate.protocolVerified == true
                      ? Icons.wifi_tethering : candidate.lastTestedAt == null
                          ? Icons.hourglass_top_rounded : Icons.portable_wifi_off,
                    color: candidate.protocolVerified == true ? colors.primary : colors.onSurfaceVariant),
                  title: Text(candidate.name ?? candidate.host ?? 'Unknown endpoint',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${candidate.protocol.name.toUpperCase()} • ${candidate.host}:${candidate.port}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 10)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(candidate.lastTestedAt == null ? 'FOUND' : candidate.protocolVerified != true ? 'FAILED' : '${candidate.latencyMs?.toStringAsFixed(0) ?? '—'} ms',
                      style: TextStyle(fontSize: 10, color: colors.primary, fontWeight: FontWeight.w700)),
                    IconButton(
                      onPressed: _busy || candidate.protocolVerified != true ||
                          candidate.protocol == CandidateProtocol.http
                          ? null : () => _connectCandidate(candidate),
                      icon: const Icon(Icons.play_circle_outline)),
                  ]),
                );
              },
            )),
        if (_isConnected)
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: _busy ? null : _disconnectTunnel,
            icon: const Icon(Icons.stop_circle_outlined),
            label: Text(zvcText(context, 'DISCONNECT')),
          )),
      ]),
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
