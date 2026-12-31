# ZVC 1.0 platform capability and release gates

This matrix is intentionally evidence-based. A feature is not marked complete because a control or screen exists; it must have a working platform adapter and an automated or reproducible integration test.

## Current implementation

- Manual profile import and collection management are wired into the Flutter UI. Subscription metadata, URLs and raw profile material are stored through the encrypted platform secure-storage plugin. HTTPS subscriptions support bounded downloads (2 MiB), timeouts, redirect revalidation, refresh, enable/disable and deletion.
- Standard WireGuard text configs and URI links are parsed into Xray WireGuard outbound profiles.
- Desktop users can start an Xray process using a generated TUN inbound configuration. Startup validates the configuration with the pinned core, checks the local listener, and attempts end-to-end system-route exit-IP verification. This path is implemented in code but remains subject to CI/runtime validation on each OS and appropriate TUN privileges; it is not yet a verified production-ready tunnel on every desktop OS.

| Capability | Windows 10/11 | macOS | Linux | Android |
|---|---|---|---|---|
| Public HTTPS feed collection | Implemented | Implemented | Implemented | Implemented |
| URI parsing and deduplication | Implemented (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, SOCKS, HTTP, WireGuard, MASQUE) | Same | Same | Same |
| Bounded endpoint TCP preflight | Implemented | Implemented | Implemented | Implemented |
| Xray process bootstrap with pinned SHA-256 | Implemented in code; CI/runtime validation pending | Same | Same | Not supported |
| Real HTTPS request through a local Xray proxy | Implemented in code; CI/runtime validation pending | Same | Same | Not supported |
| OS-wide VPN/TUN connection | Implemented in code; runtime validation pending | Implemented in code; DNS rollback and runtime validation pending | Implemented in code; systemd-resolved/TUN permission validation pending | Not implemented |
| Auto-connect and persistent profiles | Not implemented | Not implemented | Not implemented | Not implemented |
| Per-app routing / split tunnelling | Not implemented | Not implemented | Not implemented | Not implemented |

The desktop tunnel path now generates and validates an Xray TUN configuration, launches the core, and compares the direct system exit IP with the selected proxy exit IP before reporting connected. These checks are implemented but have not yet been confirmed by successful platform CI/runtime tests in this release candidate; do not treat the feature as production-verified until all OS-specific permission, route rollback, DNS restoration and leak tests pass. Android currently performs endpoint reachability checks only; it must never present those checks as a verified tunnel. WireGuard outbound JSON generation is implemented against the Xray schema, but live handshake verification remains pending.

## Version 1.0 release gates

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
