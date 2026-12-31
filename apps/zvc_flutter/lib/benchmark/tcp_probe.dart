import 'dart:io';
import 'dart:math';

class TcpProbeResult {
  const TcpProbeResult({
    required this.host,
    required this.port,
    required this.latencyMs,
    required this.reachable,
  });
  final String host;
  final int port;
  final double? latencyMs;
  final bool reachable;
}

/// Network preflight only. A TCP handshake is not a VPN/protocol handshake and
/// must never be presented as proof that a configuration works.
class TcpReachabilityProbe {
  Future<TcpProbeResult> test(String host, int port,
      {Duration timeout = const Duration(seconds: 4)}) async {
    final watch = Stopwatch()..start();
    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      watch.stop();
      socket.destroy();
      return TcpProbeResult(
        host: host,
        port: port,
        latencyMs: max(0, watch.elapsedMicroseconds / 1000),
        reachable: true,
      );
    } catch (_) {
      return TcpProbeResult(
        host: host,
        port: port,
        latencyMs: null,
        reachable: false,
      );
    }
  }
}
