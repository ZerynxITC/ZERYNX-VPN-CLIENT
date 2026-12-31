# ZERYNX VPN CLIENT (ZVC)

**A network-aware, multi-platform proxy/VPN client.** Target platforms: Windows 10/11, macOS, Linux and Android.

> **Status: development preview; not yet a production VPN client.** The current foundation collects curated public feeds, parses and deduplicates connection links, ranks measured candidates, and runs a desktop Xray-backed HTTPS benchmark. Protocol JSON adapters currently cover VLESS, VMess, Trojan, Shadowsocks, Hysteria2, SOCKS, HTTP and WireGuard. Cross-platform system tunnelling, Android VpnService, subscription/profile management, leak tests, signing and production validation remain unfinished.

Desktop can start a persistent Xray-backed local HTTP proxy for a selected profile after an HTTPS verification request succeeds. The app displays its loopback address and can stop the process and remove the temporary credential-bearing config. It does not automatically change OS proxy settings or route all device traffic. Android currently reports TCP endpoint reachability only. WireGuard and MASQUE config generation plus standard WireGuard text import are implemented, but live tunnel handshakes and device-wide routing are not yet verified. Unsupported protocols must be rejected rather than shown as connected.

See [the platform capability matrix and v1.0 release gates](docs/PLATFORM_MATRIX.md) for exact per-device support and what remains before a production release.

## Product goals
- Discover curated public feeds and manage local imports and HTTPS subscriptions with encrypted storage.
- Parse, validate, deduplicate and quarantine untrusted configuration data.
- Benchmark candidates on the user's current network with bounded, rate-limited tests.
- Rank by connection success, handshake latency, sustained throughput, packet loss and stability.
- Keep platform tunnel integration behind narrow adapters.
- Never silently upload configs, credentials, traffic content or browsing history.

## Build
Install Flutter stable and the platform toolchains:
```sh
cd apps/zvc_flutter
flutter pub get
flutter run -d windows # or macos, linux, android
```

## Releases
Pushing a version tag such as `v0.1.0` triggers the multi-platform release workflow. Artifacts are published only after all platform build jobs succeed. Signing/notarization credentials are not assumed; unsigned previews must be labelled as such.

## Derafsh and licensing
The upstream Derafsh repository currently declares MIT licensing. Any reused code must retain the upstream copyright and license notice, plus all third-party notices. The separate written permission mentioned by the project owner will be reviewed and recorded before importing upstream code or assets. ZVC's current foundation is independently authored.

## Security
Public configurations are untrusted third-party endpoints, not verified VPN providers. A successful benchmark cannot prove operator trust, privacy or safety. See [docs/SECURITY.md](docs/SECURITY.md).
