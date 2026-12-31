import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/config_candidate.dart';
import 'xray_config_builder.dart';

class XrayBenchmarkResult {
  const XrayBenchmarkResult({
    required this.candidate,
    required this.success,
    required this.latencyMs,
    this.downloadMbps,
    this.probeFailurePercent,
    this.successRate,
    this.stability,
    this.exitIp,
    this.countryCode,
    this.exitColo,
    this.error,
  });

  final ConfigCandidate candidate;
  final bool success;
  final double? latencyMs;
  final double? downloadMbps;
  final double? probeFailurePercent;
  final double? successRate;
  final double? stability;
  final String? exitIp;
  final String? countryCode;
  final String? exitColo;
  final String? error;
}

/// Downloads a pinned Xray release, verifies the ZIP digest, and tests a
/// candidate by sending HTTPS requests through Xray's local HTTP proxy.
/// Android needs a native VpnService + TUN adapter and is intentionally not
/// reported as supported by this desktop process runner.
class XrayBenchmarkEngine {
  static const _version = 'v26.12.22';
  static const _releaseBase =
      'https://github.com/patterniha/Xray-core/releases/download/$_version/';
  static const _assets = <String, (String, String)>{
    'windows-x64': (
      'Xray-windows-64.zip',
      'e617de4ecf7710c641fed0e403cf32585ffc40e7e701dc863a5694a92262f0e7'
    ),
    'windows-arm64': (
      'Xray-windows-arm64-v8a.zip',
      '705cc368f1d8d4f9ba1310c97b0afc8898d4bae68ea97f6ce4bafbc62c15b354'
    ),
    'macos-x64': (
      'Xray-macos-64.zip',
      '5596fb0044f89e596fb2224c779b2d8c9f8c7793820a74b8db52150dcd71a3db'
    ),
    'macos-arm64': (
      'Xray-macos-arm64-v8a.zip',
      'c38e7491dd3c00f2331c314f992458695c3d119733ef8696282360969626cbb6'
    ),
    'linux-x64': (
      'Xray-linux-64.zip',
      'd3fdb2ba71e73b478f8e22e04c208ec61f4b095c6b18abfdbd06b9f897f79b77'
    ),
    'linux-arm64': (
      'Xray-linux-arm64-v8a.zip',
      'd6d3a36eff16af11d2acaf268659d7d5a1611e0e3ad2a68f5ae94ff4a1129d3c'
    ),
  };

  final _builder = XrayConfigBuilder();
  HttpClient? _downloadClient;

  String get _platformKey {
    final arch = Abi.current().toString().toLowerCase().contains('arm64')
        ? 'arm64'
        : 'x64';
    if (Platform.isWindows) return 'windows-$arch';
    if (Platform.isMacOS) return 'macos-$arch';
    if (Platform.isLinux) return 'linux-$arch';
    throw UnsupportedError('Desktop Xray runner is not available on this platform');
  }

  Future<Directory> _engineDirectory() async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/zvc/xray-$_version');
    await directory.create(recursive: true);
    return directory;
  }

  Future<String> ensureEngine() async {
    final platform = _platformKey;
    final (asset, expectedHash) = _assets[platform]!;
    final directory = await _engineDirectory();
    final executable = File('${directory.path}/${Platform.isWindows ? 'xray.exe' : 'xray'}');
    if (await executable.exists()) return executable.path;

    final client = _downloadClient ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    final uri = Uri.parse('$_releaseBase$asset');
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 25));
    request.followRedirects = true;
    request.maxRedirects = 4;
    request.headers.set(HttpHeaders.userAgentHeader, 'ZVC-engine-bootstrap');
    final response = await request.close().timeout(const Duration(seconds: 60));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Xray download failed: HTTP ${response.statusCode}');
    }
    final bytes = await response.fold<List<int>>(<int>[], (buffer, chunk) {
      if (buffer.length + chunk.length > 30 * 1024 * 1024) {
        throw const HttpException('Xray archive exceeded size limit');
      }
      return buffer..addAll(chunk);
    }).timeout(const Duration(seconds: 90));
    final actualHash = sha256.convert(bytes).toString();
    if (actualHash != expectedHash) {
      throw const FormatException('Xray archive SHA-256 verification failed');
    }

    final archive = ZipDecoder().decodeBytes(bytes);
    var executableWritten = false;
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final name = entry.name.split('/').last;
      if (!{'xray', 'xray.exe', 'geoip.dat', 'geosite.dat', 'LICENSE', 'wintun.dll'}.contains(name)) {
        continue;
      }
      final outputName = name == 'xray' || name == 'xray.exe'
          ? executable.path.split(Platform.pathSeparator).last
          : name;
      final output = File('${directory.path}/$outputName');
      await output.writeAsBytes(entry.content as List<int>, flush: true);
      if (output.path == executable.path) executableWritten = true;
    }
    if (!executableWritten) throw const FormatException('Xray executable missing from verified archive');
    if (Platform.isWindows && !await File('${directory.path}/wintun.dll').exists()) {
      throw const FormatException('wintun.dll missing from verified Xray archive; Windows TUN cannot start');
    }
    if (!Platform.isWindows) {
      final chmod = await Process.run('chmod', ['700', executable.path]);
      if (chmod.exitCode != 0) throw ProcessException('chmod', ['700', executable.path], 'chmod failed');
    }
    return executable.path;
  }

  Future<XrayBenchmarkResult> testCandidate(ConfigCandidate candidate) async {
    if (candidate.rawUri == null) {
      return XrayBenchmarkResult(
        candidate: candidate,
        success: false,
        latencyMs: null,
        error: 'No connection URI',
      );
    }
    Process? process;
    File? configFile;
    HttpClient? probeClient;
    try {
      final executable = await ensureEngine();
      final directory = await _engineDirectory();
      final reservation = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = reservation.port;
      await reservation.close();
      final config = _builder.build(candidate.rawUri!, localPort: port);
      configFile = File('${directory.path}/probe-$port.json');
      await configFile.writeAsString(jsonEncode(config), flush: true);
      if (!Platform.isWindows) {
        final chmod = await Process.run('chmod', ['600', configFile.path]);
        if (chmod.exitCode != 0) {
          throw ProcessException('chmod', ['600', configFile.path], 'secure probe config permissions failed');
        }
      }
      final validation = await Process.run(
        executable,
        ['run', '-test', '-c', configFile.path],
        workingDirectory: directory.path,
      );
      if (validation.exitCode != 0) {
        throw const FormatException('Xray rejected the generated protocol configuration');
      }
      process = await Process.start(
        executable,
        ['run', '-c', configFile.path],
        workingDirectory: directory.path,
        runInShell: false,
      );
      process.stdout.listen((_) {});
      process.stderr.listen((_) {});

      final ready = await _waitForPort(port, const Duration(seconds: 8));
      if (!ready) throw const SocketException('Xray local proxy did not start');

      probeClient = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8)
        ..findProxy = (_) => 'PROXY 127.0.0.1:$port';

      // Repeat independent HTTPS egress probes instead of trusting one lucky response.
      // These are end-to-end measurements through Xray, not a bare TCP port ping.
      const probeUrls = [
        'https://www.gstatic.com/generate_204',
        'https://www.cloudflare.com/cdn-cgi/trace',
        'https://www.google.com/generate_204',
      ];
      final probeLatencies = <double>[];
      var probeSuccesses = 0;
      String? observedExitIp;
      String? observedCountry;
      String? observedColo;
      for (final url in probeUrls) {
        final probeWatch = Stopwatch()..start();
        try {
          final request = await probeClient.getUrl(Uri.parse(url))
              .timeout(const Duration(seconds: 12));
          final response = await request.close().timeout(const Duration(seconds: 12));
          final body = await response.transform(utf8.decoder).join()
              .timeout(const Duration(seconds: 8));
          if (url.contains('/cdn-cgi/trace') && response.statusCode == HttpStatus.ok) {
            final fields = <String, String>{};
            for (final line in body.split(RegExp(r'\r?\n'))) {
              final separator = line.indexOf('=');
              if (separator > 0) {
                fields[line.substring(0, separator)] =
                    line.substring(separator + 1);
              }
            }
            final ip = fields['ip'];
            if (ip != null && InternetAddress.tryParse(ip) != null) {
              observedExitIp = ip;
            }
            final country = fields['loc'];
            if (country != null && RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
              observedCountry = country;
            }
            observedColo = fields['colo'];
          }
          if (response.statusCode == HttpStatus.noContent ||
              response.statusCode == HttpStatus.ok) {
            probeSuccesses++;
            probeLatencies.add(probeWatch.elapsedMicroseconds / 1000);
          }
        } catch (_) {
          // A single blocked probe endpoint does not invalidate other successful probes.
        }
      }
      if (probeSuccesses == 0) {
        throw const HttpException('All HTTPS egress probes failed through the tested proxy');
      }

      probeLatencies.sort();
      final medianLatency = probeLatencies[probeLatencies.length ~/ 2];
      final successRate = probeSuccesses / probeUrls.length;
      final probeFailure = (1 - successRate) * 100;
      final spread = probeLatencies.last - probeLatencies.first;
      final stability = probeLatencies.length == 1
          ? .35
          : (1 - spread / (medianLatency + 500)).clamp(0, 1).toDouble();

      final speed = await _measureDownload(probeClient);
      return XrayBenchmarkResult(
        candidate: candidate,
        success: true,
        latencyMs: medianLatency,
        downloadMbps: speed,
        probeFailurePercent: probeFailure,
        successRate: successRate,
        stability: stability,
        exitIp: observedExitIp,
        countryCode: observedCountry,
        exitColo: observedColo,
      );
    } catch (error) {
      return XrayBenchmarkResult(
        candidate: candidate,
        success: false,
        latencyMs: null,
        probeFailurePercent: 100,
        successRate: 0,
        stability: 0,
        error: error.runtimeType.toString(),
      );
    } finally {
      probeClient?.close(force: true);
      if (process != null) {
        process.kill();
        try {
          await process.exitCode.timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
      if (configFile != null) {
        try {
          await configFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<bool> _waitForPort(int port, Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 300),
        );
        socket.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }
    return false;
  }

  Future<double?> _measureDownload(HttpClient client) async {
    final watch = Stopwatch()..start();
    try {
      final request = await client.getUrl(Uri.parse(
          'https://speed.cloudflare.com/__down?bytes=524288'));
      final response = await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) return null;
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 12))) {
        received += chunk.length;
        if (received >= 524288) break;
      }
      watch.stop();
      if (received == 0 || watch.elapsedMilliseconds == 0) return null;
      return received * 8 / watch.elapsedMilliseconds / 1000;
    } catch (_) {
      watch.stop();
      return null;
    }
  }

  void dispose() => _downloadClient?.close(force: true);
}
).hasMatch(country)) observedCountry = country;
            observedColo = fields['colo'];
          }
          if (response.statusCode == 204 || response.statusCode == 200) {
            probeSuccesses++;
            probeLatencies.add(probeWatch.elapsedMicroseconds / 1000);
          }
        } catch (_) {
          // A single blocked probe endpoint does not invalidate other successful probes.
        }
      }
      if (probeSuccesses == 0) {
        throw const HttpException('All HTTPS egress probes failed through the tested proxy');
      }

      probeLatencies.sort();
      final medianLatency = probeLatencies[probeLatencies.length ~/ 2];
      final successRate = probeSuccesses / probeUrls.length;
      final probeFailure = (1 - successRate) * 100;
      final spread = probeLatencies.last - probeLatencies.first;
      final stability = probeLatencies.length == 1
          ? .35
          : (1 - spread / (medianLatency + 500)).clamp(0, 1).toDouble();

      final speed = await _measureDownload(probeClient);
      return XrayBenchmarkResult(
        candidate: candidate,
        success: true,
        latencyMs: medianLatency,
        downloadMbps: speed,
        probeFailurePercent: probeFailure,
        successRate: successRate,
        stability: stability,
        exitIp: observedExitIp,
        countryCode: observedCountry,
        exitColo: observedColo,
      );
    } catch (error) {
      return XrayBenchmarkResult(
        candidate: candidate,
        success: false,
        latencyMs: null,
        probeFailurePercent: 100,
        successRate: 0,
        stability: 0,
        error: error.runtimeType.toString(),
      );
    } finally {
      probeClient?.close(force: true);
      if (process != null) {
        process.kill();
        try {
          await process.exitCode.timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
      if (configFile != null) {
        try {
          await configFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<bool> _waitForPort(int port, Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 300),
        );
        socket.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }
    return false;
  }

  Future<double?> _measureDownload(HttpClient client) async {
    final watch = Stopwatch()..start();
    try {
      final request = await client.getUrl(Uri.parse(
          'https://speed.cloudflare.com/__down?bytes=524288'));
      final response = await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) return null;
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 12))) {
        received += chunk.length;
        if (received >= 524288) break;
      }
      watch.stop();
      if (received == 0 || watch.elapsedMilliseconds == 0) return null;
      return received * 8 / watch.elapsedMilliseconds / 1000;
    } catch (_) {
      watch.stop();
      return null;
    }
  }

  void dispose() => _downloadClient?.close(force: true);
}
