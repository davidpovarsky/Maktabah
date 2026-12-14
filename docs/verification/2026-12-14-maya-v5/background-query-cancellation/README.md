# Background App Intents query cancellation — Maya V5

## Product change

The six existing book/location EntityStringQuery entry points now check cancellation at entry and again after service suspension, before converting or returning entities. Identifier-query loops retain their existing per-identifier cancellation checks and add the check immediately after each resolver reply. An already cancelled empty identifier request or location-suggestion request now throws CancellationError.

The patch changes only Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundEntities.swift. It preserves the original library service, identity codec, backend selection, 100-book/25-location limits, suggestion limit 20, maximum 32 segments, error propagation and appIntentsExtension target. It creates no replacement document or search engine.

Base source: 522ac4d0228c6d7c7a513c40ac3581f6301fa4e3. Original full file SHA256: 0ebb454b2b68af4d105d55fdb41646ec73cf512e98b9c9f880228c3d2462df43. Tested candidate: 6785b2218fe2ee5a97923ca8dab053486fd67776061764853eb06af8dbbf8e94. Noam and Ariel read the full source and delta; neither review substitutes for the runtime evidence below.

## Actual acceptance

| Qualification | Original source | Candidate source | Evidence |
|---|---:|---:|---|
| Same 30 behavior controls | 17 PASS /13 FAIL | 30 PASS /0 FAIL | Original component execution20:06:18–20:06:39 UTC |
| Non-cooperative replies after suspension | 5 cases published1,1,1,2,1 entities | Same 5 cases threw CancellationError and published0 | Every case still observed one real provider reply |
| Complete-file iOS27 AppIntents typecheck | Not a native runtime test | PASS, Swift6 strict concurrency | Separate continuation20:15:23–20:15:26 UTC |

The component uses deterministic continuations: the query enters the service, the exact task is cancelled, and the service then deliberately returns its reply. No timing sleep or cooperative cancellation in the service port supplies the expected result. The same test definitions, order, assertions and oracle run against the old and new query bodies.

The other controls cover cancellation before work; empty and non-empty identifiers; 100/101 books and 25/26 locations; invalid identities; selected-library forwarding; suggestion limit 20; maximum 32 segments; location-title fallback; provider failure; and provider-originated CancellationError. Every runtime row is retained in results/RESULT.json inside the raw archive.

### Deliberate distinction between the attempts

The first overall controller result remains FAILED. Its runtime component passed17→30, and its two original domain modules compiled, but its final complete-file iOS typecheck lacked ActionSearchQuery in the fixture module. This was a fixture closure error, not a changed production type or a runtime product failure.

The continuation added the complete original ActionSearch.swift contract, 2,353 bytes, SHA256 59b585db5cd4fc0f05c5774bb1cdab4b9392940683c74302154bd1c77901b43a. All 16 previous runtime inputs remained byte exact. The continuation independently checked the previous runtime result SHA and all 30 case names/results; it did not replay the accepted component. All three commands then passed: original ActionCore module, original BackgroundCore declarations/identity module, and the complete candidate file against the real iOS AppIntents SDK.

The continuation's first admission was refused before creating a compiler, DISPATCH receipt or output directory because newly active foreign compilers were not qualified in its JOIN. Its original admission is retained as TYPECHECK02-ADMISSION-PREENTRY-REFUSAL01.json. The next entry used the same reviewed carrier and passed fresh admission. No foreign process was interrupted.

A preparation-only newline serialization discrepancy was corrected before either continuation entered; both unexecuted forms and the byte-exact rebind record are retained. No test or product logic changed for that correction.

## Source and boundary provenance

The capsule extracts the entire six query methods byte for byte from both full production files. Original full ActionJSON, ActionRequest and ActionReferences source files, the original BackgroundEntityIdentity codec, and the exact BackgroundActionFailure/BackgroundResolvedLocation declarations supply the domain types. The inline runtime identity differs only by omission of its original module import. The separate iOS phase uses the complete original identity file with that import, and the complete ActionSearch contract.

Library service, catalog, preferences, presentation policy and entity display declarations are explicit fixture ports. The runtime intentionally tests the consumer boundary when the service does not cooperate with cancellation. It does not execute the production search/index/resolver backend, live library corpus, preferences, App Group, Keychain, provider or UI. The whole-file typecheck uses real AppIntents declarations, but it is not a linked, signed or installed app/extension, Shortcuts execution or native UI acceptance.

The updated reproduction fixture includes ActionSearch.swift in its original domain list from the start. The earlier executed runner is retained unchanged in the raw archive. This fixture correction changes no runtime test body or oracle.

## Finite execution and closure

Both scopes used the verified new M4 host through the original strict fleet-mac1 SSH route, Xcode27.0 / Swift6.4. Each declared2 GiB combined RAM,512 MiB retained NEW and180 seconds total. Inner controller functions retained their original resource observations, phase deadlines and closure code; the external carrier reserves160 seconds for work and20 for closure. Fresh admission uses original memory_pressure percentage × hw.memsize; the inner original vm_stat guard remains an additional restriction. OS3 GiB, unknown512 MiB, provider128 MiB and disk reserves remained intact.

The original 8 process families are all checked, with native/linker families added. Foreign custody requires an exact live PID/birth and same-snapshot PPID descendants; PG membership alone never grants ownership. Signals can target only owned identities. No forced cleanup occurred in either completed scope.

| Measurement | Component attempt | Separate iOS continuation |
|---|---:|---:|
| Inner elapsed time |21.112s|2.550s|
| Peak sampled owned RSS |1,392,820,224B|221,413,376B|
| Peak retained NEW |120,971,264B|146,046,976B|
| Independent closure |20:07:15.616/.859 UTC|20:16:59.218/.464 UTC|

The closure receipts show all observed PID/birth identities, their process groups and each carrier PID absent in two independent snapshots. All 34 source pins (16 original plus18 continuation) remained exact. Future native RAM/NEW is0/0. Derived caches remain retained on the Mac and are not treated as deleted or as freed resources.

## Evidence custody

- Component RESULT: 8eb0c968fb4c821cac73c363097605aba6d01c4be35c27555c38afeee4eaca9c.
- Component independent closure: 92418021e96a7b1dc2a4667f6c108f1cbb18af0d0ccdf5926f92958e2ac5de6a.
- Separate typecheck RESULT: fd29f324fa0147626861574f44f3e178cd7fa0a1521b05c4eb151fd4bb98cbbf.
- Final independent closure: 4cac42d98b83066f8808fa92e0cf8fc79d2439b6f761d88b10dbb786777ae04e.
- Raw archive: background-query-raw.tar.gz,693,724 bytes,SHA256 fd8e2f42a536d2bce1c5d6d3a8bb56ecf76c93d2698e11fa15fb05a9f400dee8.
- 98 archived files were reopened and individually checked against RAW-CUSTODY.json, including exact source inputs, executable component binaries, original/corrected controllers, stdout/stderr, domain modules, failed admission and closure evidence.265 derived cache files totaling141,839,376 bytes were omitted from the portable archive and remain on the original Mac.
- Provider jobs: job_ab9080070a42 (overall failed/runtime qualified),job_90e95b0f84c3 (preentry refusal),job_730fa6d2eeae (separate iOS typecheck passed).

This delivery qualifies the cancellation change at the original query boundary and the complete-file SDK compile surface. Broad App Intents, library, SDK editor, native write, UI, full-app and release tasks remain governed by their original acceptance requirements. Codex retains release/signing/TestFlight integration.
