# Durable TOC structure restoration — original reader/session/group paths

## Outcome and source

Source: `6a7349b4e671995c228b528a79a1e642ca6752c5`, branch `otz/reader-toc-restoration-e4c21e0a`, based on accepted `7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f`.

The original TOC owner now restores the saved navigation structure through the existing reader state, tab session, backend transition, and study group persistence paths. The optional selection is qualified by provider and work. It is seeded before the original automatic load and resolved against the actual returned structures. A missing structure uses the original first-structure fallback. Legacy payloads remain valid without a schema-version change.

Asana requirement [1220084529541947](https://app.asana.com/1/1219597879016953/task/1220084529541947) explicitly requires selected/expanded TOC state to survive profile/group switching. The original 991-file caller inventory identified live selectedStructureID but no durable field/capture path. Existing Reader/TOC/session/workspace writers and UI remain the owners; no second persistence or navigation system was introduced. Historical BACKLOG headers do not override current session authorization.

## Product design and authority

- `ReaderTOCStructureSelection` is a small optional Codable value in the existing shared session model file. Provider/work normalization occurs at original capture/restore boundaries.
- `BookTOCViewModel` owns a separate one-shot pending preference. Its weak book owner, exact intended locator and UUID prevent a confirmed selection from becoming a preference for another object/source. Existing load generation, provider generation, source identity and cancellation guards authorize publication. Failed/cancelled loads retain the pending choice; successful reconstruction consumes only the matching pending UUID.
- The original ReaderViewModel callback records a confirmed choice only after the existing owner reports a current loaded navigation structure. It does not reseed pending restoration.
- Original iOS sessions, staged backend transitions, workspace capture/hydrate, copied groups and legacy ReaderState migration forward the optional field. The existing checkpoint observer receives one additional selected-structure observation.
- macOS backend restore uses the actual `IbarotTextVC.restore -> beginMacBackendRestore -> beginMacBackendContent` path. A narrow overload seeds the intended decoded book before the existing content entry point, without an extra currentBook assignment. The legacy synchronous restore method is byte-identical to the base source.
- `Reader+Content.swift` is byte-identical to base7fb (SHA256 `3b1d2471ee009f58d462e7a0377701b6e33921610b01b289ece322630fd76458`). All prior load signatures and scheduling remain unchanged.
- Final net product scope is 11 files, captured exactly in PRODUCT.diff.json, PRODUCT.diff.gz and PRODUCT-SOURCE.json. No project/build membership edits. Existing PBX membership includes the shared session file in both macOS apps and the iOS app; ReaderState is excluded by its original MAKTABAH_EXTENSION guard in extension builds.

## Native evidence and explicit replacement accounting

The corrected native03 run completed at **2026-12-06 21:13:02 UTC**, on Mac1 using genuine **Xcode27.2 (27B52), Swift6.4.2, macOS27.2 SDK**. Both variants compiled 43 original/source-extracted units with Swift6 strict concurrency and warnings-as-errors. Baseline compile17.892s, candidate13.767s; both compile stderr/stdout were empty. Only the existing selected-setter iOS conditional arm was projected for host execution using an explicitly named fixture flag; original product flags were not changed.

| Evidence scope | Baseline | Candidate | Attribution |
| --- | --- | --- | --- |
| Actual backend restore route: 18 original predicate IDs | 6 PASS, 12 exact expected FAIL | 18 PASS | Fresh native03 execution through the genuine backend entry point |
| Isolated namespace health: 3 controls | 3 PASS | 3 PASS | Fresh native03 execution |
| Unaffected controls: 270 IDs | 147 PASS, 123 exact expected FAIL | 270 PASS | Native02 outcomes reused only after strict source/oracle/toolchain qualification |

This is **21 fresh controls plus 270 separately retained unaffected controls**, not a new single 291-control run. SOURCE-BOUND-REUSE.json and each SOURCE-SCOPED-COVERAGE file enumerate the exact retained/replaced IDs, byte hashes and origins. All original predicate expressions remain unchanged. The 18 old wrong-route executions are rejected for the corrected path and replaced; the three old health outcomes are also replaced. No affected baseline evidence is inferred from that wrong route.

The 270 retained controls include optional/legacy codec behavior, actual isolated session/workspace disk round trips and cold controller reconstruction, pending preference before first publication, failure/cancellation retry, missing/empty/opaque structures, all three providers, incoming group hydration before backend commit, independent copied groups, migration, original source/object/provider-generation invalidation and cleanup. The 27 verbatim original sourceChanges predicates passed in native02 and are source-bound reuse. No unaffected219/34, sidebar, pane447, host633 or menu suite was replayed.

## Preserved attempts and diagnoses

1. native01 / Sentinel `job_658d09b71d81`: fresh admission saw live foreign frontends and correctly HELD before any lease, compile or runtime. No foreign process action.
2. native02 / `job_849e04843b05`, source `ce222e517e05c66a97872de1133631675d603458`: both original variants compiled; original RESULT remains **FAIL**. Candidate282 passed and9 failed. Tracing actual callers showed the stale-restore setup incorrectly used the legacy synchronous restore route for backend books. This did not justify changing legacy product behavior. Its complete raw result, commands, checks and binaries are preserved.
3. native03 / `job_7a96ad86df72`, source6a7349b4: corrected only the backend restore setup and actual missing backend seed. Compiled both complete relevant closures; ran the18 unchanged predicates and3 health controls; strict byte bindings retained270 unaffected checks. Final RESULT **PASS**.

## Resource and closure evidence

Fresh native03 admission: free34,044,870,656B; own0.5GiB +OS4GiB required4,831,838,208B; reclaimableRAM5,961,400,320B against1GiB requirement; peer leases[], actual compiler list[]. Explicit child DEVELOPER_DIR/SDKROOT only; no global Xcode switch.

Lease `fd8beccb230350116f7ade57` finished at21:13:02.959756UTC, exit0, estimate0, childnull. Owner30304/runner30316 subsequently absent. Raw closure SHA256 `a2e4cbad721ec21168d1dda39139d19d36e8aa04b89672d261f3944e4f967c1a`. Both native02/native03 leases were terminal before archival; native01 never created a lease.

## Durable packet and reproducibility

- Final RESULT SHA256: `2f2337068b539eae63e3c1585b81a82492bc894499fce982ddfd2e58638d53a9`.
- Exact source preparation: `f4e2e662d2e3e14a1edb40a973da96fe64ec8b0ec778da0eee22fcc1a2a6c72b`.
- Final source packet SHA256: `1b91ecb972e7eef41631031e0996226ff7ef020a1a5158c59b2a9885e86a4945`.
- RAW-EVIDENCE.tgz: **7,361,210 bytes**, SHA256 `94f307fd387f398361d3af150f8c6e27697f50c9d76af6781f2df2eabe862a7a`;577 entries, including all original attempts, source packets, prepared source, commands, stdout/stderr, observations, binaries and owned SQLite/session/workspace fixtures.
- Archive manifest SHA256: `4be9ec478578d3fc6889e150794c97abba5b4321dcb83021499b31b8adebee6c`. Every archived file was independently reread and hash-verified.
- Reproducible compiler module caches, temporary compiler directories and Python bytecode are excluded. No source, original failure or runtime fixture was discarded.
- Original native03 workspace: `/Users/m1/builds/otz-toc-restoration-native03-e4c21e0a`.
- Source owner on Mac2: `/Users/m1/builds/otz-reader-toc-restoration-e4c21e0a/source`.
- Exact driver and original source-bound preparation/execute commands are preserved in PREPARATION.json, NATIVE03-COMMAND.json and the raw source packet. No rerun is needed for unchanged bytes.

## Acceptance limits and remaining gates

This is native **host component** validation of the original state/controller/persistence closure, with explicit UI carrier, provider transport, catalog and unrelated nil search-type boundaries. It executes real isolated SQLite identity/session/workspace persistence, but does not run live providers or mounted UI. No full-app, physical cold relaunch, Study22, accessibility, device, signing or TestFlight acceptance is claimed. The existing full native/product gate remains with the build owner on the frozen release source until parent review/integration.

### Lossless diff packaging

The exact normal-context git patch is preserved in both PRODUCT.diff.json and PRODUCT.diff.gz. Raw bytes: 19884; SHA256 `59432305f00b98e8a4d105922e34412b8a71a167cc63dd950f9849ba68e3629b`. No trimming or normalization was applied. The original doc-only diff --check failure reported required blank context markers as trailing whitespace; lossless JSON/gzip packaging keeps those exact bytes while the unchanged complete staging check passes. This did not modify product source, assertions, native receipts or acceptance flags.
