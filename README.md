# ZERYNX VPN CLIENT (ZVC)

**A network-aware, multi-platform proxy/VPN client.** Target platforms: Windows 10/11, macOS, Linux and Android.

> **Status: v1.1.1 preview; not yet a production VPN client.** The current code includes encrypted profile/subscription storage with quota/expiry metadata and collection export, curated GitHub and Telegram public-feed discovery, including Derafsh's tested aggregate feed, measured candidate ranking, Xray protocol adapters and a native desktop TUN connection path for Windows, macOS and Linux. Protocol adapters cover VLESS, VMess, Trojan, Shadowsocks, Hysteria2, AnyTLS, SOCKS, HTTP, WireGuard and MASQUE. Desktop TUN, DNS rollback and route verification still require successful CI and real-device validation. Android includes a native VpnService/TUN bridge and Xray core integration, plus profile management and endpoint preflight. The service's running state is not yet end-to-end proof of routed traffic: physical-device route, DNS/IPv6 leak and disconnect/rollback tests remain mandatory.

Desktop Connect launches a current-schema Xray TUN configuration, applies OS routing and DNS safeguards, bootstraps the selected endpoint through DoH, and checks that system egress matches the selected proxy egress before showing connected. Windows uses WFP DNS leak protection, Linux uses systemd-resolved, and macOS DNS settings are backed up and restored. TUN permissions may require Administrator/root access. These capabilities are implemented in code but must not be considered production-verified until platform builds, real tunnel, DNS leak, route rollback and network-handover tests pass. Android TCP reachability is never labelled as a VPN tunnel. Unsupported protocol/platform combinations are rejected rather than shown as connected.

See [the platform capability matrix](docs/PLATFORM_MATRIX.md) and [four-client parity plan](docs/FOUR_CLIENT_PARITY.md) for exact per-device support and what remains before a production release.

## Product goals
- Discover curated public feeds and manage local imports and HTTPS subscriptions with encrypted storage.
- Parse, validate, deduplicate and quarantine untrusted configuration data.
- Benchmark a balanced candidate sample on the user's current network with bounded, rate-limited, repeated HTTPS egress probes.
- Rank only protocol-verified candidates by response latency, download throughput, probe success/failure ratio, stability and local network history; diversify the shortlist by observed proxy exit.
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
A successful `ZVC Build` run on `main` publishes a preview release only when its commit message explicitly contains `[release-ready]`. Beta publication is separately gated by `[beta]`. Android emulator smoke tests and both platform builds must pass before release automation runs. The hosted Android emulator boot allowance is 300 seconds to accommodate slower runners. Signing/notarization credentials are not assumed; unsigned previews must be labelled as such.

## Licensing
See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Xray-core is GPL-3.0-only; corresponding source and all required notices must accompany distributed binaries. ZVC keeps its own product identity and does not claim ownership of third-party code or trademarks.

## Security
Public configurations are untrusted third-party endpoints, not verified VPN providers. A successful benchmark cannot prove operator trust, privacy or safety. See [docs/SECURITY.md](docs/SECURITY.md).
