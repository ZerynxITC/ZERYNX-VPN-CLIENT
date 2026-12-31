# Third-party notices

## Xray-core runtime

ZVC downloads the pinned Xray-core runtime from the upstream patterniha/Xray-core GitHub release endpoint at first use. Xray-core is distributed under GNU General Public License version 3.0 (GPL-3.0-only). The runtime archive includes its upstream license and required data files where provided.

- Runtime source/distribution: https://github.com/patterniha/Xray-core
- License text: [LICENSE](./LICENSE)
- Version and SHA-256 pins are maintained in `apps/zvc_flutter/lib/engine/xray_benchmark_engine.dart`.

## ArasClient, PattNG and PattN

These projects were used as product-feature references for compatibility planning. This repository does not claim ownership of their trademarks or source code:

- https://github.com/ArasTey/ArasClient
- https://github.com/patterniha/PattNG
- https://github.com/patterniha/PattN

Any third-party source code incorporated in future releases must retain its original copyright, license notices, modification notices and corresponding-source obligations. ZERYNX branding does not replace upstream legal notices.

## Android Xray mobile library

The Android build links the pinned `libv2ray.aar` artifact from `patterniha/AndroidLibXrayLite` release `v26.12.30`. The artifact is SHA-256 verified in CI before linking. The library is LGPL-3.0; it incorporates Xray-core, which is GPL-3.0. The upstream source repositories and license terms are:

- Android binding source: https://github.com/patterniha/AndroidLibXrayLite/tree/v26.12.30
- Android binding license: https://github.com/patterniha/AndroidLibXrayLite/blob/v26.12.30/LICENSE
- Xray-core source: https://github.com/patterniha/Xray-core
- Xray-core license: GPL-3.0

The Android binary is a third-party prebuilt and is not represented as ZERYNX-authored code. Release packaging must retain these notices and provide the corresponding source references.
