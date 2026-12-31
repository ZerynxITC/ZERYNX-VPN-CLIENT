# Changelog

## 1.0.0 release candidate

- Added encrypted local storage for subscription sources and profile material.
- Added bounded HTTPS subscription download, refresh, enable/disable and deletion.
- Added URI and WireGuard INI import, deduplication and collection export.
- Added subscription quota and expiry parsing from standard response headers.
- Added Xray outbound generation for VLESS, VMess, Trojan, Shadowsocks, Hysteria2, AnyTLS, SOCKS, HTTP, WireGuard and MASQUE.
- Added desktop Xray-backed HTTPS probes and a guarded desktop TUN session with route/DNS verification and cleanup.
- Added Android endpoint preflight only. Android full-device VPN service is not included in this release candidate.
- Added GPL-3.0 license and third-party notices.

### Known release limitations

This version is not feature-complete parity with ArasClient, PattNG or PattN. Android does not yet provide a native VpnService/TUN connection. Desktop TUN requires elevated permissions and platform runtime validation. Per-app routing, protected .arasc backups, QR scanner/generator, provider announcements, Aether WARP registration, Psiphon/Tor carriers, AmneziaWG and sing-box/TUIC support are not implemented yet. Do not advertise these as supported.
