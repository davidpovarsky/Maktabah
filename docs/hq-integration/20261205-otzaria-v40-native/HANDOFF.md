# Original native Otzaria v40 — initial run and independent SQL checks

## Actual result and boundary

The original full bridge run at source cc0ee73f6163735a2be2ccdb22c277a6ba80145f passed 32/33 checks and failed only cancelled_search_throws_cancellation. Its raw BRIDGE.json and failure are preserved. This handoff does not change that result or claim complete app acceptance. The separately published search-only cancellation repair has its own before/after evidence.

The unchanged original prepare program restored the 15 canonical Otzaria parts, verified their hashes, extracted 5,696,232,697 bytes and opened 7,925,185 live documents in 359.543599 seconds. Original bridge runtime was 7.014184 seconds. The index is retained at /Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/index-owned on Mac2.

The passed original bridge cases cover page offsets 0/50/100 with 150 unique results; stable totals and IDs; exact/fuzzy/advanced Hebrew queries; niqqud; book filtering; eight concurrent callers; close/missing-index handling and reopen identity. Do not treat those component checks as actual app/UI navigation.

## Independent follow-up, executed once

The original occurrence executable and original sql_locator_checks function ran separately after the bridge supervisor correctly stopped on its failure. Follow-up completed at 2026-12-05T21:27:30.749233Z in 2.021971 seconds, without another extraction or search-page query.

| Query | Native occurrences | Independent SQL occurrences | Matching live documents, both |
| --- | ---: | ---: | ---: |
| בראשית | 148854 | 148854 | 107914 |
| אברהם | 182166 | 182166 | 117583 |

The independent full-v40 SQL oracle is published at 3abb7a7d66e331f81b6e4a601384b5216b3478b0; its RESULT hash is 65eb5ae96ed98119afa886dc9eaf640e14d9a5450ceda80e0bf5e7b59d68a2a3. Both native proofs bind original d5 and all 7,925,185 live documents. The original standalone executable's compiled SQL_NOT_RUN scope note is deliberately unchanged; SQL-COMPARISON.json supplies the separately executed relation.

The unmodified original sql_locator_checks from hq-otzaria-old-index-runtime.py validated all 150 already-produced Swift results against immutable v40 SQLite. It checked URI book identity, packed catalogue/ordinal IDs, segment/line position, title and decoded snippet inclusion. It did not execute UI navigation or independently qualify every reference/display rule. Original decoder byte-parity checks: 32. The adapter only wraps actual successful Swift pages in the original helper's response shape; it does not synthesize results or invoke the old Windows main/compile/search paths.

## Source, dependencies and custody

- Actual initial source: cc0ee73f6163735a2be2ccdb22c277a6ba80145f, bridge byte SHA 51ba13a30cf33d7a3c274531a44f2a3eb8098c42614e7ffd5a306e714b805c5e.
- Original Rust producer: d5d59d1269bdf87fb0a6901cf31941726a0c699b. Native host evidence: 99d7e0868f2ccdad7db73a327836e09bd6128a8f. The existing three executables were transferred, not rebuilt for this run.
- v40 database: 4,355,063,808 bytes; SHA 8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01; 8,259 books.
- Original Otzaria manifest SHA c10824ac3cc38514b64cb59e0c588c8b56d5d86ac3213bcd56bd75048cfb2b8b.
- All 36 gate/repository inputs were checked before execution. Canonical and managed corpus metadata remained unchanged.
- Private original zstd 1.5.7: SHA f07bd1a16d06bc648ba2111516487cb6156abacbcc14f995228fcd82fc5dc2d1, version 10507. DYLD_PRINT_LIBRARIES recorded that exact private path for the original extractor. Installed zstd 1.6.0 and executable bytes were not changed.
- Original mac-storage plan, exclusive workspace lock and real PID/child-PID leases were used. The extraction lease was closed at the bridge failure. The independent 64MiB output lease was closed after the follow-up. No current compiler/index-growth reservation remains in this lane.
- The index, source, binaries, raw failures, canonical compressed parts, database and manifests are retained. No user database or app container was used.

## Evidence

original-initial-and-independent.tar.gz contains all 36 original receipt/source members (597,678 raw bytes); SHA 0d6dad7457168c1e19fd2ade7c17e1b6416f894d9359df890ab774a83e7c964b, 139,638 bytes. The complete inventory is NATIVE-EVIDENCE-MANIFEST.json inside it. The most useful unchanged JSON records are also exposed separately here.

Initial BRIDGE SHA: 2ab3b2cec6996a76521221e7f2a1daae7ae68a373a0b60fc20794a2cb2d14140.
Native occurrence SHA: e438e2bebe323cd3675c72c54ead19550f54a8f77a5e51d61d7d462df6597480.
Independent comparison SHA: fc6f5e51c83bf10bc155b375a55d097e175be6fcca65126ad04cfe1f1a6d318c.
150-locator result SHA: d2e9df24f9edd4511d2719d6fde94dc672ff2037ed935d5fa989e333fc15f24b.

The exact argv, source closure, dependency/load evidence and native/SQL raw outputs are preserved in the packet. Sentinel jobs: job_cf538615e9e0 (initial failed bridge), job_c851b7905ac3 (independent follow-up passed).
