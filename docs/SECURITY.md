# ZVC security model

- Public feeds and user-provided subscriptions are untrusted input.
- Parsing must be strict, bounded by size/time and must never execute downloaded code.
- Benchmarking must be rate-limited and restricted to protocol handshakes and configured test endpoints; no arbitrary port scanning.
- A fast endpoint is not necessarily honest or private. Show source provenance and do not label public nodes as trusted providers.
- Redact credentials and full connection URIs from logs, crash reports and analytics.
- Defend source fetching against SSRF, redirects to private/link-local ranges, oversized responses and decompression bombs.
- Tunnel lifecycle must clean up routes, DNS settings and virtual interfaces after disconnect or crash.
- Do not silently collect browsing history, traffic payloads, precise location or persistent device identifiers.

## Release gates
Static analysis, tests, dependency/license review, connect/disconnect/crash-recovery tests and DNS/IPv6 leak checks are required before production status. Release artifacts should be checksummed and signed where platform tooling permits.

A successful benchmark measures reachability/performance only. It cannot prove who operates a node or what metadata that operator observes.
