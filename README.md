# ZERYNX VPN CLIENT (ZVC)

**A network-aware, multi-platform proxy/VPN client.** Target platforms: Windows 10/11, macOS, Linux and Android.

> **Status: foundation preview, not a working VPN client yet.** This initial commit establishes the visual shell, a deterministic ranking primitive and CI build matrix. Public-source collection, protocol-core integration, system tunnelling, platform-specific permissions, leak tests and signed production releases are still under development.

Current desktop builds now include a local Xray-backed HTTPS preflight path for supported share links. This is a benchmark path only: it does not yet install an OS-wide proxy or TUN/VPN session. Android currently reports TCP endpoint reachability only.

See [the platform capability matrix and v1.0 release gates](docs/PLATFORM_MATRIX.md) for exact per-device support and what remains before a production release.

## Product goals
- Discover curated public feeds and user-managed sources.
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
