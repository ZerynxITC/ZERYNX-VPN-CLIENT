# ZVC 1.1.1 Android + Windows preview capability matrix

The current release scope is **Android and Windows 10/11**. macOS and Linux are intentionally deferred; they are not built or packaged in this milestone.

This matrix is intentionally evidence-based. A feature is not marked complete because a control or screen exists; it must have a working platform adapter and an automated or reproducible integration test.

## Current implementation

- Curated source discovery now includes the Derafsh tested aggregate subscription feed, Derafsh's public Telegram preview channels and dynamically refreshed accepted community sources (rejected/pending submissions are excluded), plus PattNG's public channel. Telegram HTML entities are decoded before URI extraction. The app still treats all returned configs as untrusted and re-tests candidates on the current network. Manual profile import, local profile collection and HTTPS subscription management are wired into the Flutter UI. Collections can be exported back to the clipboard; exported content contains connection credentials and must be handled as a secret. Subscription metadata, URLs and raw profile material are stored through encrypted platform secure storage. HTTPS downloads are bounded (2 MiB), time-limited, redirect-revalidated and support refresh, enable/disable and deletion.
- Parsers and Xray outbound adapters cover VLESS, VMess, Trojan, Shadowsocks, Hysteria2, AnyTLS, SOCKS, HTTP, WireGuard and MASQUE. WireGuard text/URI import preserves interface addresses, DNS, MTU, peer keys, keepalive, allowed IPs and reserved bytes.
- Desktop Smart Connect now samples candidates fairly across source/protocol groups, runs three independent HTTPS egress probes through Xray, measures median response latency and a bounded download, captures proxy-side exit IP/country/colo when available, and blends results with encrypted device-local history scoped to a one-way network fingerprint. It displays at most 20 protocol-verified routes, with diversity caps across exit IP, subnet, country and protocol. The HTTPS probe failure ratio is not represented as ICMP packet loss. A successful probe is explicitly distinct from a live system tunnel.
- Desktop connect now generates a native Xray TUN config, validates it with the pinned core before launch, configures IPv4/IPv6 routing, DoH DNS routing and private-LAN bypass, bootstraps the proxy endpoint through DoH, and compares system-route egress IP against the selected proxy egress before reporting connected. Windows uses WFP DNS leak protection; Linux uses systemd-resolved; macOS DNS settings are backed up, changed for the tunnel and restored on disconnect/recovery. These paths remain subject to CI and real-device validation, including elevated permissions and rollback tests.

| Capability | Windows 10/11 | macOS | Linux | Android |
|---|---|---|---|---|
| Public HTTPS feed collection | Implemented | Implemented | Implemented | Implemented |
| URI parsing and deduplication | Implemented (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, AnyTLS, SOCKS, HTTP, WireGuard, MASQUE) | Same | Same | Same |
| Bounded endpoint TCP preflight | Implemented | Implemented | Implemented | Implemented |
| Xray process bootstrap with pinned SHA-256 | Implemented in code; CI/runtime validation pending | Same | Same | Not supported |
| Real HTTPS request through a local Xray proxy | Implemented in code; CI/runtime validation pending | Same | Same | Not supported |
| OS-wide VPN/TUN connection | Implemented in code; Windows elevation, Wintun, WFP/DNS and route rollback validation pending | Deferred | Deferred | Native VpnService/TUN implemented in code; route/DNS/IPv6 leak and physical-device validation pending |
| Smart Connect | Xray HTTPS probes and TUN connection implemented in code; runtime validation pending | Deferred | Deferred | Native Xray candidate probes and VpnService/TUN connection implemented in code; system-route exit verification pending |
| Persistent profiles/subscriptions | Implemented; import/refresh/enable/delete; advanced groups and encrypted backup pending | Same | Same | Same |
| Per-app routing / split tunnelling | Not implemented | Not implemented | Not implemented | Not implemented |

Windows currently requests administrator elevation for TUN and generates WFP DNS leak filters; real-machine Wintun, route/DNS rollback, IPv4/IPv6 leak, sleep/wake and network-handover validation remain release gates. Android has a native VpnService/TUN bridge, foreground notification and Xray core integration; Always-on/boot recovery and per-app routing are not implemented, and a running core is not proof of working system-wide traffic. Both platforms remain preview-quality until real-device route, DNS and leak tests pass. The Smart Connect quality history is encrypted in platform secure storage and contains only hashed profile IDs and numeric test results; it does not store raw share URIs or credentials. WireGuard and MASQUE outbound generation exists, but live handshake verification remains pending.

## Four-client parity release gates

See [FOUR_CLIENT_PARITY.md](FOUR_CLIENT_PARITY.md) for the complete capability inventory and acceptance criteria across Derafsh, ArasClient, PattNG and PattN.



### Shared product layer
- Multi-subscription management with bounded downloads, update scheduling, cache/ETag handling and per-source status.
- Manual import (URI, clipboard, QR, text, subscription URL) and export (URI, QR, text, encrypted backup).
- Profiles, groups, tags, favourites, search, batch actions, duplicate identity detection and invalid-profile cleanup.
- Protected profiles and secure credential storage; secrets must not appear in logs, crash reports or exported plaintext by default.
- Real delay, real tunnel verification, throughput, packet-loss sampling, stability history and explainable Smart Connect ranking.
- DNS, routing rules, geoip/geosite assets, diagnostics and safe core updates.

### Windows 10/11
- Xray and sing-box core adapters, system proxy lifecycle/rollback, optional TUN/Wintun integration, startup/reconnect and tray controls.
- Installer/package, code signing, upgrade/uninstall cleanup and Windows firewall/driver tests.

### macOS
- Xray and sing-box adapters, system proxy lifecycle, Network Extension / packet-tunnel entitlement path where applicable, signed/notarized app and Apple Silicon + Intel builds.
- Verify permissions, launch-at-login, sleep/wake and network handover behaviour.

### Linux
- Xray and sing-box adapters, system proxy and TUN/WireGuard integration, distro packages (deb/rpm/Arch), desktop integration and permission/Polkit handling.
- Test Ubuntu/Debian and at least one Arch-based environment, including systemd lifecycle.

### Android
- Native VpnService/TUN adapter, foreground service and notification lifecycle, boot/reconnect, always-on VPN compatibility, per-app allow/deny routing and Android 7+ ABI coverage.
- Bundle and verify native cores per ABI; test 32-bit and 64-bit devices, process death, permission denial and network handovers.
- Quick Settings tile, app picker, QR scanner, backup/restore and subscription workflows.

## Feature parity principles

The requested ArasClient v2.0.0 release (published 2026-12-30) is the baseline, not the older 1.9.x feature set. Its release notes add Liquid Glass 2.0, halo connection-state control, pre-tunnel DNS bootstrap (DoH/system resolver race with wire validation and bounded cache), Aether WARP-key registration before profile save, independent Real Delay and Smart Connect lanes, concurrent per-card probes, foreground-service throughput updates, complete core/session teardown, network handover handling, hardened import/ZIP limits, and expanded test coverage. The broader feature set includes multi-subscription workflows, protected profiles, encrypted .arasc backups, traffic/expiry parsing, provider notices, per-app routing, DNS/routing rules, geo assets, Aether protocols (WG/MASQUE/GOOL/MIM), Psiphon/Tor carriers, AmneziaWG and AnyTLS integration.

PattNG contributes the Android VpnService/TUN foundation, Xray/v2fly core integration, native tunnel lifecycle, and its Aether/hev-socks tunnel integrations. PattN is the desktop v2rayN-derived client; its current release line publishes Windows, macOS and Linux targets and includes desktop core, proxy, routing, tray and packaging workflows. ZVC's current Flutter shell does not yet implement those complete native networking stacks.

ZVC will implement equivalent user outcomes through platform-native adapters and a consistent ZERYNX product model. Platform-specific features will only appear where that platform can actually provide them.

## Licensing and notices

ArasClient, PattNG and PattN publish GPL-3.0 licensing. Any copied or adapted GPL-covered implementation distributed as part of ZVC must retain required notices, mark modifications, provide corresponding source under GPL-3.0 terms and include the license text. Separate written permission does not silently remove those license conditions. ZVC may keep its own product identity and UI branding, while its legal notices remain accurate.
