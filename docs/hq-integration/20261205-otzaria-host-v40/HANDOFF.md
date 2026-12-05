# Original Otzaria host library and production gate binaries

## Result and limits

The original Otzaria Rust macOS arm64 static library built successfully on Scaleway Mac1. Three original-source Swift production executables linked against that library successfully. The full v40 index extraction and runtime acceptance are **NOT_RUN / QUEUED_CAPACITY**. This is native build/link evidence, not full application acceptance and not an independent SQL occurrence oracle.

No product source, engine ABI, Cargo lockfile, installer policy or accepted-test assertion changed. The existing root native 22 tests, iOS frameworks and earlier Zayit production tests were not replayed.

## Exact inputs

- Product source: `95c4e64ebbeefd2bf30fc6f3eb607d48cfb35f38`.
- Git source checked: `2251fa9af33be3d688d0ce489606dd217ffbf153`.
- Prepared Swift input source: `5a207a7daabf9fe69b1fa9fc657f30819540d450`; all 33 repository inputs and three original gate files were byte-checked against Git 2251fa9. See [GATE-SOURCE-CLOSURE.json](GATE-SOURCE-CLOSURE.json).
- Original upstream: `d5d59d1269bdf87fb0a6901cf31941726a0c699b`. All 18 Vendor/OtzariaSearchEngine inputs remained unchanged before/after the build.
- Cargo.lock SHA-256: `34115989b7df644333d2978ca15a1bdd612e8859e4ed62f7ee43c9c3508261eb`.
- Original source preparation: `sync-otzaria-search-upstream.py --check --skip-validation`. This checked/materialized the original source/resources only; it did not repeat Cargo tests.
- Rust 1.100.1, rustc commit `20ddd01716a87c0fcf06ae4752d85a4abc15bcdf`; Cargo 1.100.1; Xcode 27.0; Swift 6.4, Swift 5 language mode.
- Owned workspace: `/Users/m1/builds/otz-integration-otzaria-host-mac1-82e3b3e5`.

The original BackgroundCore archive and the deliberately bounded component interface are the same prepared inputs used by the accepted Library component run. The input packet is included in the encrypted archive. Application activation and dictionary UI remain outside this component boundary.

## Native build and links

The actual original Cargo command was:

```text
cargo build --locked --no-default-features --lib --message-format=json-render-diagnostics
```

It exited 0 in 31.9492867 seconds on 2026-12-05 at 19:48 UTC. The compiler reported 255 rebuilt artifacts and zero fresh artifacts; the reused COW cache was therefore not treated as proof of a fully incremental build. The original locked dependency fetch remained enabled. Semantic embedding is outside this no-default-features lexical build.

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| libotzaria_search_engine_ios.a | 338,793,736 | `72e01529ee4a65bdf772baee4d438d7a42ed0591b03d5e77f50eebdcd6623311` |
| OtzariaBridgeNativeTests | 79,570,376 | `7be55e9bbc740eb84d8df697108a5d1fc2a25d195f78870202bfd8b909097665` |
| OtzariaProductionOccurrenceAcceptance | 79,720,680 | `da5dc69a1fc005cba0933050d41d15a9ad682c834f080dc73a4b2468bc6040d7` |
| OtzariaNativeProductionPrepare | 82,509,136 | `f026048f83b0b503f967511fbdc38c816639e2b8fb61d3e35e6ce1e647d5b4c2` |

The three Swift links exited 0 in 5.055976, 2.558323 and 10.093451 seconds respectively. Their exact argument arrays and source hashes are in [SWIFT-LINK.json](SWIFT-LINK.json). Executables are arm64 Mach-O, macOS minimum 27.0 and SDK 27.0. The preparer also requires the installed original zstd dylib at `/opt/homebrew/opt/zstd/lib/libzstd.1.dylib` (635,280 bytes, SHA-256 `f07bd1a16d06bc648ba2111516487cb6156abacbcc14f995228fcd82fc5dc2d1`).

The first link attempt stopped at a relocated SwiftShims PCM path. Its failure is preserved. The successful attempt used a fresh compiler-created module cache at its actual path; validation was not disabled and existing PCM files were not relocated. A later evidence-packaging attempt encountered Python 3.9's missing hashlib.file_digest; that failure is also retained and packaging used the standard streaming SHA-256 API.

## Capacity and ownership

The original mac-storage plan and exclusive workspace lock were used. Admission reserved 3.5 GiB build growth, 1.5 GiB margin and 4 GiB for other lanes. Free bytes moved from 10,303,864,832 to 8,364,683,264 during the Rust phase; Swift linking observed 8,591,597,568 to 8,323,010,560. These are measured whole-volume values, not a claim of uniquely attributable allocation. No fixed CPU cap was added. The lane has no active compiler or remaining growth reservation.

The Mac2 canonical source corpus and compressed index parts were not copied or modified by this build/link phase. Full index extraction still requires 5,696,232,697 output bytes plus actual staging/runtime margin and other active reservations. Root retains priority for the application build; these executable artifacts do not authorize that allocation by themselves.

## Persistent artifact custody

[HOST-ARCHIVE.json](HOST-ARCHIVE.json) and [ARTIFACT-MANIFEST.json](ARTIFACT-MANIFEST.json) describe the 24-member archive:

```text
dev_archive_crypt:builds/Maktabah/95c4e64-20261205-otzaria-host-v40/Otzaria-original-host-and-production-gates.tar.gz
```

- Archive bytes: 120,674,826.
- Archive SHA-256: `063de820569d7a3c9b8883cc6af7711b061f138a03892dfd5745f6a4f67e38cd`.
- Raw member bytes: 581,102,181.
- Manifest SHA-256: `e06921c9c09a9f1df0c5d482544a72234ecaa9c414b4a3032dfc21d9adbf6ec0`.
- The original archive-object.py returned VERIFIED_OFFLOAD_OK after encrypted readback, exit 0, at 20:06:49 UTC. Local artifacts remain present. See [ENCRYPTED-HOST-OFFLOAD.json](ENCRYPTED-HOST-OFFLOAD.json).

The small Git-backed raw evidence packet has its own byte/SHA/member manifest in [RAW-PACKET.json](RAW-PACKET.json) and [EVIDENCE-MANIFEST.json](EVIDENCE-MANIFEST.json). It contains original build/link logs, commands, storage plan, failed attempts and source provenance. It contains no large native binaries.

## Original runtime continuation

After root admits capacity, restore the verified executables into an owned directory and verify their exact hashes and the host/zstd compatibility. Use the existing read-only Mac2 canonical `otzaria-parts` and manifest, the already accepted managed `seforim.db` and its actual installation JSON. The original preparer creates and validates the index using the real production mechanisms:

```text
OtzariaNativeProductionPrepare <otzaria-search-manifest.json> <actual-managed-seforim-installation.json> <actual-managed-seforim.db> <canonical-otzaria-parts-directory> <fresh-owned-index> <report.json>
OtzariaBridgeNativeTests <owned-index> full <report.json>
OtzariaProductionOccurrenceAcceptance <owned-index> <otzaria-search-manifest.json> <report.json>
```

The fresh index must not exist and must remain under `/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/`, as enforced by the original gate. No direct application-container DB installation, fabricated installer receipt, or engine substitution is part of this handoff. Runtime acceptance remains pending until those real commands complete successfully.
