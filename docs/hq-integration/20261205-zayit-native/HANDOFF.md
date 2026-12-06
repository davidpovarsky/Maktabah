# Original Zayit native component and XCFramework — 2026-12-05

The original Zayit Rust library and iOS XCFramework are built and ready for application integration. Native component acceptance passed. Application linking, iOS runtime, full-v40/device acceptance and release remain integration-owner gates.

## Source and environment

- Rust build source commit: b4dfff4b549cb4639b06fd820dd75c0c103da9f5.
- Rust tree: 5a031677b37d05f6777942f9f5b4bcd8322ac047.
- Cargo.lock SHA-256: c33122307109c6d8db89eeb3043d8bb76eb61c8caa9b89655d334bc037709388.
- Unchanged original builder: Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh, SHA-256 fd36b637c38582a1aa322553bc252cfa6f72f5c3f486410ac12e15d7cbacc1d0.
- Mac1 workspace: /Users/m1/builds/otz-integration-search-82e3b3e5.
- Rust 1.100.1, compiler commit 20ddd01716a87c0fcf06ae4752d85a4abc15bcdf; Xcode 27.0 (27A266a).
- All 19 Rust source/header/lock files matched the preserved FINAL01 native packet byte-for-byte before cache reuse. APFS copies placed its partial target and toolchain in this isolated workspace. Original source/cache/log directories were preserved.
- Rust product source, Swift bridge/models, C ABI and builder were not changed. The recovered Swift repository fix is already in b4dfff4. This follow-up retains the native harness and evidence.

The native harness files were content-hashed before execution and are retained by this follow-up commit. The recorded build source remains b4dfff4; an evidence-only successor commit does not change the historical build inputs.

## Executed acceptance

| Stage | Actual result |
| --- | --- |
| Locked offline Cargo metadata | Exit 0 |
| Original Rust library tests | 5 pass, 0 fail |
| Real SQLite/index/C ABI fixture | 1 pass, 0 fail; one production-v32 case explicitly ignored |
| Original line decoder tests | 3 pass, 0 fail |
| Original native Swift harness, first fixture | 23/26 pass; three metadata failures retained |
| Same Swift harness, corrected source fixture | 26/26 pass; 125 source IDs and 125 references independently compared with SQLite |
| Original iOS XCFramework builder | Exit 0, 94.808 seconds |
| Original XCFramework verifier | Exit 0; device arm64, simulator arm64 and x86_64 |

The Rust cases include the 64-token ambiguous lexical-cache regression, real 50/50/25 pagination through the public C ABI, Hebrew queries and filters, source identity, highlighting, reopen, plain/compressed line content and dictionary decompression.

The Swift native pass covers all three pages, actual source metadata, book filtering, Hebrew niqqud, failed replacement/open recovery, cancellation, concurrent actor callers and read-lease cleanup. It uses the real compiled Rust library and original Swift sources. It is an isolated generated SQLite/Tantivy fixture, not a production corpus or application runtime.

### Preserved fixture correction

The original FINAL01 helper omitted the optional line.heRef column while its Swift test required nonempty reference. All three page-metadata assertions therefore failed; 125 source identities and all lifecycle/paging/cancellation checks already passed. Original LineDecoder explicitly returns an empty reference when that column is absent.

The helper now supplies real heRef values in the generated fixture and independently checks each returned reference against its SQLite row. The Swift assertions were not weakened; the original native test file remains byte-identical to FINAL01 (SHA-256 5dd08954ce25c8221040ab70108108cba7ef5432de3772ad8c194859d3fa1dea). Helper before/after SHA-256: c707f9cbcc075b74f3550de06a149c91a55bf037fb56b792740048e7b4d0efc2 → a162e22d50a99fc686e480dcfa9120082ceb9af6719edca8a86775a341ea9e37.

### Preserved toolchain repair

The restored toolchain advertised all iOS targets as installed, but their actual lib directories were absent. The first iOS attempt failed with E0463. Component removal also failed because the transferred install manifests referred to missing files.

The original rustup installer installed the explicit 1.100.1 toolchain into the owned copy:

~~~bash
rustup toolchain install 1.100.1 --profile minimal --target aarch64-apple-ios,aarch64-apple-ios-sim,x86_64-apple-ios --no-self-update
~~~

All three target libcore files were then present and hashed. Old/new rustc binaries match SHA-256 e0dcbc50f9763a8e66cc16316bf6d70193897fa7059573f6fbedc5d4fad47359. The unchanged builder ran with RUSTUP_TOOLCHAIN=1.100.1-aarch64-apple-darwin. Earlier failures and the repaired toolchain receipt remain in the evidence bundle. No owner toolchain was modified.

## Artifacts

| Artifact | Bytes | SHA-256 |
| --- | ---: | --- |
| MaktabahZayitSearch.xcframework.tar | 123811840 | 5eaba3c468e7b14a779bc1501119da858312ca4e82264436861bec5bcc9a23b8 |
| Device arm64 static library | 41494136 | 369c58fc6fc49b484884e6fee6ae475201b5159ccd8f9605de10c87022bb64af |
| Universal simulator static library | 82292400 | 1bdee206184c7eb31fb0c6cf59901b22cafee0664d73717972307854943018ee |
| Darwin host static library | See local manifest | 8d1327b63d026cd3653bc5fe448f741cc081afb1b2f9dbf4b4a3e71c2f6cd511 |
| Zayit-native-evidence.tar.gz | 34569 | 30f195a048c142413d59601f46de9522148bcce95d253f99fde7ad23052a7501 |

The framework tar top-level directory is MaktabahZayitSearch.xcframework. Its internal headers/module maps are unchanged source bytes. artifact-manifest.json records every framework file, architecture, source hash, toolchain repair and executed command/log identity.

Verified encrypted framework object:

builds/Maktabah/b4dfff4-20261205-zayit-original/MaktabahZayitSearch.xcframework.tar

The native evidence bundle contains 37 raw receipts/logs/fixture inputs plus the exact native harness and selected Swift/builder sources. Archive verification records are retained in archive-receipts.json.

Local artifacts and raw evidence remain in build/zayit-native/. Local free space was 23.89 GB after cache copies and 20.59 GB after native builds and packaging. No Google-host staging, production index rebuild, new engine, signing or upload was performed by this worker.

The framework encrypted upload completed with VERIFIED_OFFLOAD_OK, including plaintext readback. The small evidence-bundle upload encountered shared Drive API request-quota 403 on two attempts; it remains queued locally for a bounded retry. No archive success is claimed for that separate object until its verified receipt is recorded.
