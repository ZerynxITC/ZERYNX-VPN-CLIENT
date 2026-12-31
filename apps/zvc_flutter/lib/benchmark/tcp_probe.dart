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

/// A bounded public-endpoint TCP preflight. Private, loopback, link-local,
/// multicast and documentation ranges are rejected to prevent feed-driven LAN
/// or metadata-service probing. This is not a VPN protocol handshake.
class TcpReachabilityProbe {
  Future<TcpProbeResult> test(String host, int port,
      {Duration timeout = const Duration(seconds: 4)}) async {
    final watch = Stopwatch()..start();
    try {
      if (port < 1 || port > 65535) throw const SocketException('Invalid port');
      final addresses = await InternetAddress.lookup(host).timeout(timeout);
      InternetAddress? address;
      for (final candidate in addresses) {
        if (_isPublicAddress(candidate)) {
          address = candidate;
          break;
        }
      }
      if (address == null) throw const SocketException('No public address');
      final socket = await Socket.connect(address, port, timeout: timeout);
      watch.stop();
      socket.destroy();
      return TcpProbeResult(
        host: host,
        port: port,
        latencyMs: max(0.0, watch.elapsedMicroseconds / 1000),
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

  bool _isPublicAddress(InternetAddress address) {
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      final a = bytes[0], b = bytes[1], c = bytes[2];
      if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
      if (a == 169 && b == 254) return false;
      if (a == 172 && b >= 16 && b <= 31) return false;
      if (a == 192 && b == 168) return false;
      if (a == 100 && b >= 64 && b <= 127) return false;
      if (a == 192 && b == 0 && c == 0) return false;
      if (a == 192 && b == 0 && c == 2) return false;
      if (a == 198 && (b == 18 || b == 19)) return false;
      if (a == 198 && b == 51 && c == 100) return false;
      if (a == 203 && b == 0 && c == 113) return false;
      return true;
    }
    if (address.type == InternetAddressType.IPv6) {
      final allZero = bytes.every((b) => b == 0);
      if (allZero || (bytes.take(15).every((b) => b == 0) && bytes.last == 1)) {
        return false;
      }
      if ((bytes[0] & 0xfe) == 0xfc) return false; // unique-local fc00::/7
      if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return false;
      if (bytes[0] == 0xff) return false;
      if (bytes.take(10).every((b) => b == 0) &&
          bytes[10] == 0xff && bytes[11] == 0xff) {
        return false; // IPv4-mapped IPv6; never bypass the IPv4 checks.
      }
      return true;
    }
    return false;
  }
}
