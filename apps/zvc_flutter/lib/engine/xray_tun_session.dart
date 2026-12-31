import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/config_candidate.dart';
import 'xray_benchmark_engine.dart';
import 'xray_config_builder.dart';

enum XrayTunnelState { disconnected, starting, connected, stopping, failed }

/// Full-device desktop tunnel powered by Xray's native TUN inbound.
/// Windows may require an elevated process; Linux needs TUN/NET_ADMIN
/// permissions; macOS may require administrator authorization.
class XrayTunSession {
  XrayTunSession({
    XrayBenchmarkEngine? engine,
    XrayConfigBuilder? builder,
  })  : _engine = engine ?? XrayBenchmarkEngine(),
        _builder = builder ?? XrayConfigBuilder();

  final XrayBenchmarkEngine _engine;
  final XrayConfigBuilder _builder;

  Process? _process;
  File? _configFile;
  Map<String, List<String>>? _originalMacDns;
  XrayTunnelState state = XrayTunnelState.disconnected;
  String? lastError;
  String? verifiedExitIp;

  bool get isConnected =>
      state == XrayTunnelState.connected && _process != null;

  Future<void> connect(ConfigCandidate candidate) async {
    if (candidate.rawUri == null) {
      throw const FormatException('Profile has no connection URI');
    }
    if (candidate.protocol == CandidateProtocol.http) {
      throw UnsupportedError(
        'HTTP proxy profiles cannot carry full-device UDP traffic; use a TCP-only local proxy mode instead.',
      );
    }
    if (!const {'windows', 'linux', 'macos'}.contains(Platform.operatingSystem)) {
      throw UnsupportedError('Native Xray TUN is not available on this platform');
    }
    await recoverPreviousSystemDns();
    await disconnect();
    if (_originalMacDns != null) {
      throw StateError('Could not restore previous macOS DNS settings; refusing to start another tunnel.');
    }
    state = XrayTunnelState.starting;
    lastError = null;
    try {
      if (Platform.isLinux) {
        final resolver = await Process.run('resolvectl', ['status']);
        if (resolver.exitCode != 0) {
          throw StateError(
            'Linux TUN DNS routing requires systemd-resolved and resolvectl. '
            'The current network resolver was not changed.',
          );
        }
      }

      final executable = await _engine.ensureEngine();
      final root = await getApplicationSupportDirectory();
      final directory = Directory('${root.path}/zvc/tunnel');
      await directory.create(recursive: true);
      final reservation = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = reservation.port;
      await reservation.close();

      final config = _builder.buildTunnel(
        candidate.rawUri!,
        localPort: port,
        platform: Platform.operatingSystem,
      );
      final endpointHost = candidate.host ?? Uri.parse(candidate.rawUri!).host;
      if (InternetAddress.tryParse(endpointHost) == null) {
        final addresses = await _bootstrapResolve(endpointHost);
        if (addresses.isEmpty) {
          throw SocketException('Could not bootstrap DNS for proxy endpoint $endpointHost');
        }
        final dns = config['dns'] as Map<String, dynamic>;
        dns['hosts'] = {endpointHost: addresses};
      }
      final file = File('${directory.path}/tunnel-$port.json');
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(config),
        flush: true,
      );
      _configFile = file;
      if (!Platform.isWindows) {
        final chmod = await Process.run('chmod', ['600', file.path]);
        if (chmod.exitCode != 0) {
          throw ProcessException('chmod', ['600', file.path], 'secure config permissions failed');
        }
      }
      final validation = await Process.run(
        executable,
        ['run', '-test', '-c', file.path],
        workingDirectory: directory.path,
      );
      if (validation.exitCode != 0) {
        throw const FormatException('Xray rejected the generated TUN configuration');
      }

      final process = await Process.start(
        executable,
        ['run', '-c', file.path],
        workingDirectory: directory.path,
        runInShell: false,
      );
      _process = process;
      process.stdout.listen((_) {});
      process.stderr.listen((_) {});
      unawaited(process.exitCode.then((code) async {
        if (!identical(_process, process)) return;
        _process = null;
        await _restoreMacDns();
        await _deleteConfig();
        if (state != XrayTunnelState.stopping) {
          state = XrayTunnelState.failed;
          final restoreWarning = lastError;
          lastError = 'Xray TUN process exited (code $code). Check administrator/TUN permissions.'
              '${restoreWarning == null ? '' : ' $restoreWarning'}';
        } else {
          state = XrayTunnelState.disconnected;
        }
      }));

      if (!await _waitForPort(port, const Duration(seconds: 15))) {
        throw const SocketException(
          'Xray TUN did not start. Check administrator/root and TUN adapter permissions.',
        );
      }
      if (Platform.isMacOS) await _applyMacDns();
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!identical(_process, process)) {
        throw StateError('Xray exited while establishing the TUN interface');
      }

      final proxyIp = await _readPublicIp(port: port);
      final routedIp = await _readPublicIp();
      if (proxyIp == null || routedIp == null || proxyIp != routedIp) {
        throw StateError(
          'System-route verification failed. The device exit IP did not match the selected proxy exit.',
        );
      }
      verifiedExitIp = routedIp;
      state = XrayTunnelState.connected;
    } catch (error) {
      lastError = error.toString();
      state = XrayTunnelState.failed;
      await _stopProcess();
      rethrow;
    }
  }

  Future<List<String>> _bootstrapResolve(String host) async {
    final results = <String>{};
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..findProxy = (_) => 'DIRECT';
    try {
      for (final type in ['A', 'AAAA']) {
        for (final resolver in ['1.1.1.1', '8.8.8.8']) {
          try {
            final uri = Uri.https(
              resolver,
              '/dns-query',
              {'name': host, 'type': type},
            );
            final request = await client.getUrl(uri).timeout(
                  const Duration(seconds: 6),
                );
            request.headers
              ..set(HttpHeaders.acceptHeader, 'application/dns-json')
              ..set(HttpHeaders.hostHeader, resolver == '1.1.1.1'
                  ? 'cloudflare-dns.com'
                  : 'dns.google');
            final response = await request.close().timeout(
                  const Duration(seconds: 6),
                );
            if (response.statusCode != HttpStatus.ok) {
              await response.drain<void>();
              continue;
            }
            final payload = jsonDecode(
              await response.transform(utf8.decoder).join(),
            ) as Map<String, dynamic>;
            final answers = payload['Answer'];
            if (answers is! List) continue;
            for (final answer in answers.whereType<Map>()) {
              final address = answer['data']?.toString() ?? '';
              if (InternetAddress.tryParse(address) != null) {
                results.add(address);
              }
            }
            if (results.isNotEmpty) return results.toList(growable: false);
          } catch (_) {
            continue;
          }
        }
      }
    } finally {
      client.close(force: true);
    }
    try {
      final system = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      for (final address in system) {
        results.add(address.address);
      }
    } catch (_) {}
    return results.toList(growable: false);
  }

  Future<String?> _readPublicIp({int? port}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..findProxy = (_) => port == null ? 'DIRECT' : 'PROXY 127.0.0.1:$port';
    try {
      final request = await client
          .getUrl(Uri.parse('https://api.ipify.org'))
          .timeout(const Duration(seconds: 12));
      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != HttpStatus.ok) return null;
      final value = (await response.transform(utf8.decoder).join())
          .trim();
      return InternetAddress.tryParse(value)?.address;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _waitForPort(int port, Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      if (_process == null) return false;
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 300),
        );
        socket.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
    return false;
  }

  Future<void> disconnect() async {
    if (_process == null && _configFile == null && _originalMacDns == null) {
      state = XrayTunnelState.disconnected;
      return;
    }
    state = XrayTunnelState.stopping;
    // Clear stale errors before teardown; _restoreMacDns may set a new,
    // actionable warning that must survive the disconnect operation.
    lastError = null;
    await _stopProcess();
    state = XrayTunnelState.disconnected;
    verifiedExitIp = null;
  }

  Future<void> _stopProcess() async {
    await _restoreMacDns();
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    await _deleteConfig();
  }

  Future<void> _applyMacDns() async {
    if (!Platform.isMacOS || _originalMacDns != null) return;
    final listed = await Process.run('networksetup', ['-listallnetworkservices']);
    if (listed.exitCode != 0) {
      throw StateError('Could not list macOS network services for DNS routing');
    }
    final lines = listed.stdout.toString().split(RegExp(r'\r?\n'));
    final services = lines.skip(1).map((line) => line.trim()).where(
          (line) => line.isNotEmpty && !line.startsWith('*'),
        ).toList(growable: false);
    if (services.isEmpty) {
      throw StateError('No active macOS network services were found');
    }
    final original = <String, List<String>>{};
    _originalMacDns = original;
    final backup = await _macDnsBackupFile();
    await backup.parent.create(recursive: true);
    await backup.writeAsString(jsonEncode(original), flush: true);
    try {
      for (final service in services) {
        final current = await Process.run(
          'networksetup',
          ['-getdnsservers', service],
        );
        if (current.exitCode != 0) {
          throw StateError('Could not read DNS settings for $service');
        }
        final values = current.stdout
            .toString()
            .split(RegExp(r'\r?\n'))
            .map((line) => line.trim())
            .where((line) =>
                line.isNotEmpty && !line.toLowerCase().contains("there aren't any dns servers"))
            .toList(growable: false);
        original[service] = values;
        // Persist each service's original DNS before mutating it so a crash or
        // forced process exit can still recover the partially-applied changes.
        await backup.writeAsString(jsonEncode(original), flush: true);
        final applied = await Process.run(
          'networksetup',
          ['-setdnsservers', service, '1.1.1.1', '1.0.0.1'],
        );
        if (applied.exitCode != 0) {
          throw StateError('Could not route DNS through TUN for $service');
        }
      }
      await Process.run('dscacheutil', ['-flushcache']);
      await Process.run('killall', ['-HUP', 'mDNSResponder']);
    } catch (_) {
      await _restoreMacDns();
      rethrow;
    }
  }

  Future<void> _restoreMacDns() async {
    if (!Platform.isMacOS) return;
    var original = _originalMacDns;
    final backup = await _macDnsBackupFile();
    if (original == null && await backup.exists()) {
      try {
        final decoded = jsonDecode(await backup.readAsString()) as Map<String, dynamic>;
        original = decoded.map(
          (key, value) => MapEntry(
            key,
            (value as List).map((item) => item.toString()).toList(),
          ),
        );
      } catch (_) {}
    }
    if (original == null) return;
    var failed = false;
    for (final entry in original.entries) {
      final args = [
        '-setdnsservers',
        entry.key,
        if (entry.value.isEmpty) 'Empty' else ...entry.value,
      ];
      try {
        final result = await Process.run('networksetup', args);
        if (result.exitCode != 0) failed = true;
      } catch (_) {
        failed = true;
      }
    }
    _originalMacDns = failed ? original : null;
    if (!failed) {
      try {
        if (await backup.exists()) await backup.delete();
      } catch (_) {}
    }
    await Process.run('dscacheutil', ['-flushcache']);
    await Process.run('killall', ['-HUP', 'mDNSResponder']);
    if (failed) {
      lastError = 'The tunnel stopped, but macOS DNS settings could not be fully restored. Set DNS back to Automatic in Network Settings.';
    } else {
      lastError = null;
    }
  }

  Future<File> _macDnsBackupFile() async {
    final root = await getApplicationSupportDirectory();
    return File('${root.path}/zvc/mac-dns-backup.json');
  }

  Future<void> recoverPreviousSystemDns() => _restoreMacDns();

  Future<void> _deleteConfig() async {
    final file = _configFile;
    _configFile = null;
    if (file != null) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    await disconnect();
    _engine.dispose();
  }
}
