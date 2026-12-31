import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/config_candidate.dart';
import 'xray_benchmark_engine.dart';
import 'xray_config_builder.dart';

enum LocalProxyState { disconnected, starting, connected, stopping, failed }

/// Runs a persistent Xray HTTP proxy for the selected profile. This is an
/// application-local proxy session, not an OS-wide VPN/TUN connection.
class XrayLocalProxySession {
  XrayLocalProxySession({
    XrayBenchmarkEngine? engine,
    XrayConfigBuilder? builder,
  })  : _engine = engine ?? XrayBenchmarkEngine(),
        _builder = builder ?? XrayConfigBuilder();

  final XrayBenchmarkEngine _engine;
  final XrayConfigBuilder _builder;

  Process? _process;
  File? _configFile;
  HttpClient? _probeClient;
  int? _port;
  LocalProxyState state = LocalProxyState.disconnected;
  String? lastError;

  String? get proxyAddress => _port == null ? null : '127.0.0.1:$_port';
  bool get isConnected => state == LocalProxyState.connected && _process != null;

  Future<void> connect(ConfigCandidate candidate) async {
    if (candidate.rawUri == null) {
      throw const FormatException('Profile has no connection URI');
    }
    await disconnect();
    state = LocalProxyState.starting;
    lastError = null;
    try {
      final executable = await _engine.ensureEngine();
      final root = await getApplicationSupportDirectory();
      final directory = Directory('${root.path}/zvc/session');
      await directory.create(recursive: true);
      final reservation = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = reservation.port;
      await reservation.close();

      final config = _builder.build(candidate.rawUri!, localPort: port);
      final file = File('${directory.path}/session-$port.json');
      await file.writeAsString(_encodeConfig(config), flush: true);
      _configFile = file;
      if (!Platform.isWindows) {
        final chmod = await Process.run('chmod', ['600', file.path]);
        if (chmod.exitCode != 0) {
          throw ProcessException('chmod', ['600', file.path], 'secure config permissions failed');
        }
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
      _port = port;
      process.exitCode.then((code) async {
        if (!identical(_process, process)) return;
        _process = null;
        _port = null;
        _probeClient?.close(force: true);
        _probeClient = null;
        await _deleteConfig();
        if (state != LocalProxyState.stopping) {
          state = LocalProxyState.failed;
          lastError = 'Xray process exited unexpectedly (code $code)';
        } else {
          state = LocalProxyState.disconnected;
        }
      });

      if (!await _waitForPort(port, const Duration(seconds: 10))) {
        throw const SocketException('Local proxy did not start');
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10)
        ..findProxy = (_) => 'PROXY 127.0.0.1:$port';
      _probeClient = client;
      var verified = false;
      for (final target in [
        'https://www.gstatic.com/generate_204',
        'https://www.cloudflare.com/cdn-cgi/trace',
      ]) {
        try {
          final request = await client.getUrl(Uri.parse(target))
              .timeout(const Duration(seconds: 12));
          final response = await request.close().timeout(const Duration(seconds: 12));
          await response.drain<void>().timeout(const Duration(seconds: 8));
          if (response.statusCode == 200 || response.statusCode == 204) {
            verified = true;
            break;
          }
        } catch (_) {}
      }
      if (!verified) {
        throw const HttpException('HTTPS verification through the local proxy failed');
      }
      client.close(force: true);
      _probeClient = null;
      state = LocalProxyState.connected;
    } catch (error) {
      lastError = error.runtimeType.toString();
      state = LocalProxyState.failed;
      await _stopProcess();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    if (_process == null && _configFile == null) {
      state = LocalProxyState.disconnected;
      _port = null;
      return;
    }
    state = LocalProxyState.stopping;
    await _stopProcess();
    state = LocalProxyState.disconnected;
    lastError = null;
  }

  Future<void> _stopProcess() async {
    _probeClient?.close(force: true);
    _probeClient = null;
    final process = _process;
    _process = null;
    _port = null;
    if (process != null) {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    await _deleteConfig();
  }

  Future<void> _deleteConfig() async {
    final file = _configFile;
    _configFile = null;
    if (file != null) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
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

  String _encodeConfig(Map<String, dynamic> config) =>
      const JsonEncoder.withIndent('  ').convert(config);

  Future<void> dispose() async {
    await disconnect();
    _engine.dispose();
  }
}
