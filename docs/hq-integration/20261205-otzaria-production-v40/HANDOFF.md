# Original Otzaria production gates: source prepared

Status at this commit: **TYPECHECK_ONLY; native link and production runtime NOT_RUN**. The current integration product source is `5a207a7daabf9fe69b1fa9fc657f30819540d450`. No product source, SDK, engine or iOS framework changes are included.

## Source recovered and prepared

- `Tests/HQ/search/OtzariaBridgeNativeTests.swift` is the original FINAL01 gate, unchanged (SHA-256 `7d6695aa92a39fc0dd2a5484705763d31ca804b7e0c5462a61fda125914c6af0`). Its original full mode opens the existing full index, checks7,925,185documents, three50-result pages, filters, niqqud, three queries in three modes, concurrent source IDs, close/failure/reopen. It has not been run in this continuation.
- `OtzariaNativeProductionPrepare.swift` calls the original manifest policy, streaming extractor, native compatibility check and constructor on the explicitly owned isolated output. It checks the original v40 manifest and artifact identities, validates all15compressed parts and5,696,232,697expanded bytes, then requires the original engine's full document count. The native schema sidecar is created by the original constructor; no hand-authored engine metadata or index rebuild is used. This is component preparation, not application install/promotion.
- `OtzariaProductionOccurrenceAcceptance.swift` preserves the original two production requests, bounds, original async API and lossless result projection from `OtzariaPrebuiltSearchAcceptanceRunner.swift`. The projection is copied verbatim with SHA-256 `62b139382adc7eba61e1aba22f6408c3dd7fa8d170632cffd6426ace8849f0a7`. It requires the exact d5 producer/consumer route and full live corpus. Native scalar/proof outputs are observations, not an independent whole-SQL v40 oracle.

All five original native Swift files are byte-identical to the retained FINAL01 source. SOURCE-PREPARATION.json records33 explicit repository compiler inputs for preparation and the five-file native subset. Preparation also uses the unchanged original fail-fast application boundary and source-qualified original background module from Library81d186. No engine, dictionary, SDK or SQL counter is replicated.

## Current verification

All three executables passed source typechecking on Mac1 with the exact current input files and no diagnostics. TYPECHECK.json retains the argument arrays and durations. This does not prove linkage, native queries, numeric occurrence correctness or full application acceptance.

The accepted current d5 native22 producer cache is owned separately on Mac2 at `/Users/m1/builds/otz-integration-otzaria-native-82e3b3e5`: only the root producer's host `target/debug` was COW-cloned, plus the exact original sources, locked Cargo cache, upstream checkout and toolchain. No iOS target subtree was copied. Host-only original Cargo build remains pending a fresh1.5GB budget; that unconsumed reservation was released to unblock the release-critical SDK native03. The additional5.696GB index extraction remains separately queued.

Next execution must use original `cargo build --locked --offline --no-default-features --lib` in the owned host cache, link these original source inputs, then run original preparation/full/occurrence processes under a bounded, source-qualified receipt. No iOS engine rebuild or already accepted22-unit replay is required. Preserve the canonical corpus and Library managed pair; write only the new owned index. New Git commits use[skip ci] because all builds/tests run on the authorized Macs.
