# Changelog

## 1.1.1 preview

- Fix Android VPN service startup/stop race handling: in-flight starts are invalidated on revoke, disconnect and service destruction; stale TUN/core resources are closed before they can be committed as active.
- Run Flutter analyze and unit tests on both Android and Windows CI jobs.
- Make Android emulator install/launch smoke testing a required CI gate instead of allowing failures to pass silently.
- Align Android TUN documentation with the implemented native VpnService/Xray bridge while keeping physical-device route, DNS/IPv6 leak and lifecycle validation explicitly pending.
- Correct release automation so stable and beta publication are separately gated by explicit commit markers and use the 1.1.1 version consistently.
- Keep the release labelled preview until physical-device tunnel routing, DNS/IPv6 leak, disconnect/rollback and network-handover tests pass.

### Known limitations

This is a preview, not full four-client parity or a production-verified VPN release. Android native VpnService/TUN and Windows Xray TUN/Wintun integration exist in code, but real-device traffic routing, DNS/IPv6 leak protection, route rollback, sleep/wake and network-handover validation remain outstanding. Android Always-on/boot recovery and per-app routing are not implemented. Aether/WARP, Psiphon/Tor, AmneziaWG, sing-box, TUIC, encrypted .arasc containers, protected profiles, provider announcements and advanced routing remain incomplete. Public feed results are untrusted candidates and must be tested on the user's own network.

## 1.1.0 preview

- Expanded source discovery with Derafsh's periodically tested aggregate feed.
- Added public Telegram preview sources tracked by Derafsh, including its built-in and community-accepted channel set, plus PattNG's public channel.
- Added 16 additional live-checked collector feeds from IdolVPN, 3inker, Telegram-V2ray-Configs-Collector, V2Hive and Config-Collector, including protocol-specific, mixed, regional, WireGuard and Iran-focused outputs.
- Added dynamic discovery of newly accepted Derafsh Telegram channels from its public moderation manifest; rejected and pending submissions are excluded.
- Fixed the Derafsh channel-manifest handle-validation expression.
- Added HTML entity decoding so Telegram preview posts with escaped query parameters are parsed correctly.
- Added balanced source/protocol probe batching to avoid spending the entire test budget on the first feed.
- Added repeated HTTPS egress probes through Xray and calculate median response latency, success ratio, HTTPS-probe failure ratio and stability.
- Smart Connect shortlist is capped at 20 verified, de-duplicated endpoints; TCP-only reachability and failed protocol probes are excluded. Selection also limits repeated exit IPs, address ranges, countries and protocols to avoid a list dominated by one provider or datacenter.
- Xray probe results now capture proxy-side exit IP, country and Cloudflare colo metadata when available; this is distinct from the user's local IP and is used only for local diversity ranking.
- Added encrypted, device-local, per-network quality history using hashed network-interface identity and numeric measurements only; raw configuration URIs and credentials are never persisted in the history store.
- Added tests for network-scoped history isolation and historical measurement blending.
- Added ranker tests for unverified candidates, duplicate endpoints, shortlist limits and measured quality ordering.
- Added parser tests for Telegram HTML posts and base64 subscription feeds.
- Expanded source-catalog tests to cover the additional collectors, HTTPS-only endpoints and unique source identifiers.
- Added the four-client parity roadmap and explicit acceptance gates for Derafsh, ArasClient, PattNG and PattN.
- Enabled CI builds on main and versioned 1.1.0 artifacts.

### Known limitations

This is a preview, not full four-client parity or a production-ready VPN release. Android native VpnService/TUN and per-app routing are not implemented. Desktop TUN still needs real-device DNS/route rollback, leak, sleep/wake and network-handover verification. Aether/WARP, Psiphon/Tor, AmneziaWG, sing-box, TUIC, encrypted .arasc containers, protected profiles, provider announcements and advanced routing remain incomplete. Current connection quality measurements are session-local and do not yet learn from longitudinal per-network history. Public feed results are untrusted candidates and must be tested on the user's own network.
