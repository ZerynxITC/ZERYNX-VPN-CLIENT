import 'package:flutter_test/flutter_test.dart';
import 'package:zvc/domain/config_candidate.dart';
import 'package:zvc/engine/xray_tun_session.dart';

void main() {
  test('refuses to treat a TCP-only HTTP proxy as a full-device VPN', () async {
    final session = XrayTunSession();
    const candidate = ConfigCandidate(
      id: 'http-profile',
      protocol: CandidateProtocol.http,
      sourceId: 'test',
      rawUri: 'http://proxy.example:8080',
      host: 'proxy.example',
      port: 8080,
    );

    await expectLater(
      session.connect(candidate),
      throwsUnsupportedError,
    );
    await session.dispose();
  });
}
