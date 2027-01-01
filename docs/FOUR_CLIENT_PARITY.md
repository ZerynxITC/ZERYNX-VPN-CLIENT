# ZVC Four-Client Parity Program

ZVC combines four client lineages into one cross-platform product:
- **Derafsh:** public source collection, Telegram/GitHub discovery, tested aggregate feeds, local-network-aware validation, country/city enrichment, automatic failover and network intelligence.
- **ArasClient:** Smart Connect, subscription/profile workflows, persistent test data, protected configurations, encrypted .arasc container, provider announcements, per-app routing and Aether integrations.
- **PattNG:** Android VpnService/TUN lifecycle, native core integration, process/UID routing and mobile networking workflows.
- **PattN:** desktop core orchestration, Xray/sing-box, DNS and routing policy, system proxy/TUN lifecycle, tray and packaging.

This document is an implementation and verification contract. A feature is not complete merely because it appears in a menu or its configuration can be parsed.

## Engineering requirements

1. Do not advertise a feature as available unless its platform adapter works.
2. TCP reachability is not a VPN test. A local proxy benchmark is not a system-wide tunnel test.
3. Report connected only after tunnel traffic, DNS and system egress are verified.
4. Preserve manual server selection; automatic failover is only for Auto mode.
5. Treat all public feeds, Telegram posts and imported configurations as untrusted input.
6. Bound response sizes, redirects, concurrency, test bandwidth and archive expansion.
7. Never upload raw config URIs, credentials, browsing history or traffic content.
8. Telemetry must be opt-in, anonymous, documented and revocable.
9. Keep GPL and third-party notices, modification notices and corresponding source obligations.
10. Preserve user settings and existing profiles with backward-compatible migrations.
11. Every capability needs automated tests and a device-level validation plan.

## Derafsh source intelligence

- [x] Curated public GitHub feeds and the Derafsh tested aggregate subscription feed.
- [x] Public Telegram preview-page discovery for Derafsh built-in channels.
- [x] Additional public Telegram sources accepted by Derafsh's community moderation data.
- [x] Dynamic refresh of the accepted/active Telegram channel manifest; rejected and pending submissions are excluded.
- [x] PattNG and Aras public update/community channels included as discovery inputs.
- [x] HTML entity decoding before URI extraction from Telegram preview pages.
- [ ] Scheduled source-health refresh and source quarantine.
- [ ] Community channel submission workflow with moderation and abuse controls.
- [ ] Country/city metadata enrichment with confidence and freshness timestamps.
- [ ] Signed/versioned aggregate manifests and cache invalidation.
- [ ] Local-network revalidation of every endpoint; upstream "tested" status is not trusted as local reachability.
- [ ] Clean-IP scanning restricted to compatible transports and explicit user opt-in.
- [ ] Service-specific reachability checks, labelled separately from VPN connection status.

Acceptance: fixture-based parser tests, redirect/size/timeout tests, source health tests, duplicate tests and local-network integration tests.

## Derafsh connection intelligence

- [x] Candidate normalization, exact-URI de-duplication and measured ranking foundation.
- [x] Balanced source/protocol probe batching so the first feed cannot consume the entire test budget.
- [x] Repeated HTTPS egress probes with median response latency, probe success ratio, loss estimate and jitter-derived stability score.
- [x] Compact top-20 verified shortlist; TCP-only and failed candidates cannot enter desktop Smart Connect.
- [x] Encrypted local quality history keyed by a one-way hash of local network-interface identity; no raw profile URIs or credentials are stored.
- [ ] Validate the history fingerprint and scoring against Wi-Fi/mobile transitions on physical devices.
- [ ] Canonical server identity across renamed/reordered share links and multi-source backend deduplication.
- [ ] Longitudinal stability history and per-network learning; current measurements are still session-local.
- [ ] Real protocol handshake, sustained throughput, packet-loss and stability measurements on every supported platform.
- [ ] Persistent test history per profile and network fingerprint.
- [ ] Bounded standby probes and bandwidth budget controls.
- [ ] Auto failover/recovery only when Auto mode is enabled.
- [ ] Network handover, sleep/wake and core-crash recovery.
- [ ] Detect underlying internet loss separately from proxy failure.
- [ ] Optional TLS fragmentation and compatible Clean-IP override with compatibility validation.

Acceptance: deterministic ranker tests, failover simulation, network handover, bandwidth caps and device-level leak/rollback tests.

## ArasClient profile and subscription workflows

Reference baseline: `ArasTey/ArasClient` v2.0.0, GPL-3.0. Its handbook/README documents Smart Connect, batch import, subscription metadata, protected profiles, `.arasc`, WebDAV, Aether, AmneziaWG and helper-process lifecycle.

- [x] Encrypted local profile/subscription storage.
- [x] HTTPS subscription fetch and traffic/expiry metadata parsing.
- [x] Basic subscription add, enable/disable, refresh and export workflows.
- [x] Refresh-all for enabled remote subscriptions, with per-provider failure isolation and disabled/local collection skipping.
- [ ] ETag/cache-aware updates and persistent provider status.
- [ ] Batch import from QR, clipboard, files and supported archives.
- [ ] Multi-field search, groups, tags, favorites and bulk cleanup.
- [ ] Persistent test history and cross-subscription Smart Connect.
- [ ] Protected profiles enforced in data, copy, share and export layers.
- [ ] Password-protected .arasc-compatible container with authenticated encryption, versioning and migration.
- [ ] Provider announcements with explicit trust/source attribution.
- [ ] QR/TXT/share/export round-trip workflows.

Acceptance: migration, archive-bomb/path-traversal, cryptographic-vector, authorization and import/export round-trip tests.

## PattNG Android foundation

Reference baseline: `patterniha/PattNG` (`my-releases`, release line 2.4.9-P88), GPL-3.0.

- [x] Native Android VpnService and TUN file-descriptor integration (code implemented; device validation pending).
- [x] Foreground service, persistent notification, revoke/stop handling and native Xray core lifecycle (code implemented; process-death validation pending).
- [ ] Boot/reconnect, always-on VPN and process-death recovery.
- [ ] Per-app allow/deny routing and split tunneling.
- [x] ABI-split APK packaging and pinned native core integrity verification in CI.
- [ ] Quick Settings tile, app picker, QR scanner and safe background refresh.
- [ ] IPv4/IPv6, DNS, MTU and network-handover validation on physical devices.

Acceptance: supported Android API/ABI matrix, emulator and physical-device tests, permission-denial/process-death tests, leak tests and handover tests.

## PattN desktop foundation

Reference baseline: `patterniha/PattN` (`my-releases`, release line 8.0.7-P57), GPL-3.0.

- [x] Xray configuration generation and Windows desktop TUN session implementation (Windows elevation/Wintun/WFP runtime validation pending).
- [ ] Real-machine verification of Windows Wintun, WFP, DNS/route rollback, sleep/wake and network handover.
- [ ] Xray and sing-box core adapters with verified upgrades and rollback.
- [ ] System tray, single-instance behavior, startup/reconnect and clean uninstall.
- [ ] Windows installer and portable package; production code signing and upgrade rollback remain pending.
- [ ] Routing rules, DNS policy and split tunneling where supported.

macOS and Linux are deferred from the current Android + Windows release milestone.

Acceptance: OS-version matrix, elevated/non-elevated tests, route/DNS rollback, sleep/wake, network handover, uninstall cleanup and signed-package validation.

## Cross-client protocols and advanced networking

- [x] Current adapters: VLESS, VMess, Trojan, Shadowsocks, Hysteria2, AnyTLS, SOCKS, HTTP and WireGuard.
- [ ] Full Hysteria, AmneziaWG 3.1/UAPI and MASQUE runtime integration (MASQUE import/parser support alone is not a working tunnel).
- [ ] TUIC and protocol-specific adapters only when the selected core supports them.
- [ ] Aether/WARP profiles: WG/MASQUE/GOOL/MIM carriers, endpoint scan, identity lifecycle, obfuscation and supported ECH/fragmentation.
- [ ] Psiphon and Tor integrations with explicit routing semantics.
- [ ] ECH, fragmentation, ALPN, fingerprint and transport parameters with compatibility validation.
- [ ] Proxy chains and policy groups where supported by the selected core.
- [ ] GeoIP/GeoSite assets, DNS-over-HTTPS, fake-IP and advanced routing policy.

Acceptance: protocol fixture suite, core config validation, live handshake tests, unsupported-combination rejection and cross-platform parity tests.

## Delivery order

1. Complete and validate the Windows 10/11 tunnel lifecycle, elevation, Wintun, WFP leak protection and rollback.
2. Complete and validate Android VpnService/TUN lifecycle, IPv4/IPv6, DNS and network handover.
3. Harden source discovery, subscription/profile workflows and secure import/export.
4. Add missing Android recovery and per-app routing; add Windows tray, recovery and split-routing capabilities.
5. Implement Aether, AmneziaWG, Psiphon/Tor and advanced core capabilities where supported.
6. Release hardening, signing, upgrade/rollback and security review.
7. Revisit macOS and Linux as a separate milestone.

## Status definitions

- **Implemented:** code exists and automated tests pass.
- **Device-verified:** validated on a real supported device/OS with reproducible evidence.
- **Partial:** only a subset or non-production adapter exists.
- **Planned:** not implemented.
- **Unsupported:** deliberately rejected with an explicit explanation.

Do not claim four-client parity until required capabilities are implemented or clearly documented as platform-specific, and all device verification gates for advertised platforms pass.
