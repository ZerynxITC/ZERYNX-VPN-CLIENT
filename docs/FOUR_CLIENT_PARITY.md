# ZVC Four-Client Parity Program

ZVC's differentiator is the integration of four distinct client lineages in one product:
- **Derafsh** — public-feed collection, scheduled refresh, local-network-aware server testing, country/city selection, automatic failover, clean-IP workflows and community source discovery.
- **ArasClient** — Android-first profile/subscription UX, Smart Connect, persistent measurements, protected profiles, encrypted .arasc backup, provider announcements, per-app routing and Aether integrations.
- **PattNG** — Android VpnService/TUN lifecycle, Xray/v2fly core lineage, Android networking integration and Aether/hev-socks integration.
- **PattN** — desktop v2rayN workflows, multi-core/proxy/routing integration, system tray and desktop packaging.

ZVC must deliver these as one coherent, cross-platform product with a shared profile model and platform-native tunnel adapters. This is a capability target, not a claim that the features are already implemented.

## Non-negotiable engineering rules

1. Never show a feature as available unless its platform adapter works.
2. A TCP port check is not a VPN test. A proxy benchmark is not a system-wide tunnel test.
3. Never report connected until tunnel traffic, DNS behavior and system egress are verified.
4. Preserve user-selected servers; automatic failover applies only in Auto mode.
5. Public endpoints and feed sources are untrusted. Bound downloads, redirects, concurrency, archive expansion and test bandwidth.
6. Never upload raw configuration URIs, credentials, browsing history or traffic content in telemetry.
7. Make telemetry opt-in, anonymous, documented, revocable and minimal.
8. Preserve upstream license notices and corresponding-source obligations. Keep ZERYNX branding without misrepresenting upstream ownership.
9. Keep existing features and settings; migrations must be backward compatible.
10. Every feature has a platform matrix, automated tests and a reproducible device-level validation procedure.

## Capability backlog and acceptance criteria

### A. Derafsh source intelligence
- Scheduled public feed collector with source health and freshness metadata.
- Source adapters for public GitHub feeds and permitted public Telegram channel pages.
- Community-submitted source suggestions with abuse controls and source quarantine.
- Parse, normalize, deduplicate and validate candidates; preserve provenance.
- Server country/city enrichment with confidence and lookup timestamp.
- Publish a signed/versioned feed manifest and bounded subscription endpoint.
- On-device re-test on the user's current network; global collector results never imply local reachability.
- Country/city filters, online/personal/saved lists, favorites and source labels.
- Clean-IP scanning only for compatible CDN-fronted transports; never rewrite Reality or unrelated endpoints.
- Gemini/service reachability checks as optional, separately-labelled capability probes.

Acceptance: collector fixture tests, parser fuzz/size tests, source timeout/redirect tests, deduplication tests, feed signature/version tests and local-network integration tests.

### B. Derafsh connection intelligence
- Smart Connect pipeline: test -> measure -> rank -> select -> connect.
- Measure real protocol handshake, HTTPS transfer, sustained throughput, packet loss and stability.
- Store test history per profile and per network fingerprint locally.
- Bounded background standby probes; avoid saturating user bandwidth.
- Auto failover and recovery only in Auto mode; preserve manual selection.
- Detect loss of the device's underlying internet separately from proxy failure.
- Reconnect after network handover, sleep/wake and core restart.
- Optional TLS fragmentation and compatible Clean-IP override with clear warnings and per-network settings.

Acceptance: deterministic ranker tests, failover simulation, network-handover tests, bandwidth caps and real-device leak/rollback tests.

### C. ArasClient profile and subscription workflows
- Multi-subscription manager, refresh-all, cache/ETag support and source status.
- Batch import from URI, text, clipboard, QR and supported archives.
- Multi-field search, groups, tags, favorites, duplicate identity detection and bulk cleanup.
- Persist measurements and sort by latency, throughput, success and stability.
- Traffic upload/download/total and expiry parsing.
- Protected profiles enforced in data/export/share layers, not just hidden UI.
- Password-protected .arasc-compatible encrypted backup with authenticated encryption, versioning and migration.
- Provider announcements with explicit trust/source attribution.
- QR/TXT/share/export workflows and import validation.

Acceptance: migration tests, archive bomb/path traversal tests, cryptographic test vectors, protected-profile authorization tests and round-trip export/import tests.

### D. PattNG Android foundation
- Native Android VpnService/TUN file-descriptor integration.
- Foreground service, persistent notification, stop/revoke handling and full teardown.
- Boot/reconnect, always-on VPN compatibility and process-death recovery.
- Per-app allow/deny routing and split tunneling.
- ABI-specific native core packaging and signature/hash verification.
- Quick Settings tile, app picker, QR scanner and background subscription refresh.
- Android DNS, IPv4/IPv6 routing, MTU and network handover validation.

Acceptance: Android 7+ ABI matrix, emulator plus physical-device tests, permission-denial tests, process-death tests, leak tests and handover tests.

### E. PattN desktop foundation
- Windows/macOS/Linux native tunnel and system-proxy lifecycle adapters.
- Xray and sing-box core adapters with verified downloads and safe upgrades.
- System tray, single-instance behavior, startup/reconnect and clean uninstall.
- Windows Wintun/WFP/firewall handling; macOS Network Extension/signing path; Linux TUN/Polkit/systemd integration.
- Per-platform installers/packages, signing/notarization and upgrade rollback.
- Desktop routing rules, DNS policy and split tunneling where supported.

Acceptance: OS-version matrix, elevated/non-elevated tests, route/DNS rollback, sleep/wake, network handover, uninstall cleanup and signed-package validation.

### F. Cross-client protocol and advanced networking
- VLESS, VMess, Trojan, Shadowsocks, Hysteria/Hysteria2, WireGuard, AnyTLS, SOCKS, HTTP and supported MASQUE workflows.
- AmneziaWG, TUIC and protocol-specific adapters only where the selected core actually supports them.
- Aether WARP gateway profiles: endpoint scan, identity lifecycle, WG/MASQUE/GOOL/MIM carriers and explicit capability constraints.
- Psiphon and Tor integrations with clear mode and routing semantics.
- ECH, fragmentation, ALPN, fingerprint and transport parameters with compatibility validation.
- Proxy chains and policy groups where supported by the core.
- GeoIP/GeoSite assets, routing rules, DNS-over-HTTPS and safe core/asset updates.

Acceptance: protocol fixture suite, core config validation, live handshake tests, unsupported-combination rejection and cross-platform parity tests.

## Delivery order

1. **Foundation and security:** shared data model, migrations, source trust model, profile identity, telemetry/privacy controls and test harness.
2. **Source intelligence:** scheduled collector, signed feed manifest, source health, country/city metadata and local-network revalidation.
3. **Profile intelligence:** full import/export, groups, cleanup, history, provider metadata and encrypted backup.
4. **Desktop parity:** complete PattN-style desktop lifecycle and real-device verification.
5. **Android parity:** native PattNG VpnService/TUN and per-app routing.
6. **Advanced cores:** Aether, AmneziaWG, Psiphon/Tor, ECH/fragmentation and remaining protocol integrations.
7. **Release hardening:** signed packages, upgrade/rollback, security review, accessibility and platform certification.

## Status labels

- Implemented: code exists and automated tests pass.
- Device-verified: validated on a real supported device/OS with recorded test evidence.
- Partial: only a subset or a non-production adapter exists.
- Planned: not implemented.
- Unsupported: deliberately rejected with an explicit explanation.

A release may not claim full four-client parity until every required capability is implemented or explicitly documented as platform-specific, and all device verification gates for the advertised platforms pass.
