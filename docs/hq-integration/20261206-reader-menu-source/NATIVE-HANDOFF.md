# Original reader annotation menu source ownership — native component handoff

## Result and exact source

The candidate passes **40/40 new cases and 211 assertions** on Mac1 with **Xcode 27.2, Apple Swift 6.4.2 and MacOSX27.2.sdk**, using the component's explicit arm64 macOS15 deployment context. The unchanged baseline passes its eight valid controls and fails exactly the 32 specified stale/duplicate/callback-ownership cases. No prior accepted G4, G5, reader, SQLite, source-observation or full-corpus suite was replayed.

Product commit: **0a09f3f8d71af57637ed20fde51d9b27066e1653**. Executed immutable input commit: **d5d2a213e3f03e40309e27e6227468452c439bea**. Base: **72a11731c222f971bcaab29d75892924459401a9**. The fixture preparation commits after the product change add only focused controls, explicit host compilation context and evidence. The product and the fixed forty-case oracle were never weakened.

The complete two-file patch is retained as **PRODUCT.diff.json** (lossless UTF-8 JSON), as archive member **publication01/PRODUCT.diff**, and at the original Mac1 publication01/PRODUCT.diff path, SHA256 **2eb0ddf314cbb0042c6413e8de5e16d401376c883a2a4b28079d638b8e618d71**.

| Original product file | Bytes | SHA256 |
| --- | ---: | --- |
| Source/UI/iOS/Wrappers/iOSIbarotTextView.swift | 74054 | a7c5969a9e601861f4e1cf2696eb74d553031fc9b617c307ca4c03683bf5695e |
| Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift | 11640 | d77f0dbfde095de2379fddeb12fa6ab201bc750c8c390809446b5d8a8d6b80ab |

## Defect and repaired behavior

A retained annotation menu used the coordinator's later parent callbacks. After a redraw or reader/profile replacement, its old quote/range or annotation ID could be dispatched through the replacement reader. The source now retains the original reader, original Store/DB connection and lifetime, original callback, source bytes, selection, render generation, content-request identity and window/scene witness. The real original one-way source observation and original Store publications retire the capture permanently; restoring equal values does not rearm it.

Each action consumes its original owner once before validation. Its final original action runs under the original SQLite serialization lock; the lifetime mutex is never held across Store callbacks. Fresh current connection/row checks validate the captured owner without replacing it. A successful original write may invalidate its own menu after COMMIT, and remains a completed effect. Exact existing-row metadata bytes are retained; coordinate-only original Study display projections remain valid.

The original add/delete persistence, local-editor/ledger/SQLite bodies, MiniApps/share handlers, upstream selection mapping and SDK contracts are unchanged. No alternate editor, DB/schema, public navigation contract or new source identity is introduced.

## Actual proof and boundaries

The executable compiles the complete original Annotation model, Store, Repository, SQLiteDatabase, local-editor/connection/lifetime, exchange ledger and original local ActionCore/UIRouting package sources. It executes the byte-exact new owner, original source-observation declarations, exact original baseline/candidate menu/delegate action bodies, original delete body and complete original selection mapper.

The new matched cases cover original Hebrew and pointed Hebrew source bytes/ranges, an explicit harakat display mapping, edit/delete/link positives, coordinate-only projections, original default links, captured callbacks, add/edit/delete after book/page/profile/parent replacement, source/selection/window/scene/backend retirement including A-to-B-to-A transitions, raw and Store-published row changes, single-use actions and reentrant profile retirement under original SQLite serialization.

Reader/UIKit/window/geometry/render-transform and editor-presentation callbacks are explicit fixture ports. The add port writes through the actual original Store with the exact captured arguments; edit is a presentation callback. CloudKit transport is a recorded boundary with real original Store publication. The standalone group locator is confined to a new owned namespace, while original connection admission and complete Storage/FileLease bodies remain exact. **No UIKit lifecycle, original text renderer, real SDK editor, signed AppGroup, iOS full-app, hosted UI or TestFlight acceptance follows.** Those original gates remain open with the build owner.

The app/extension source membership was mechanically checked in EXTENSION-GUARD-NOTE.md. All new Coordinator/helper references remain behind the original !MAKTABAH_EXTENSION guard; extension base UITextView hooks reference only UIKit/closures. No project change is required.

## Runtime and preserved failures

- native01: exact source232297; original iOS-only UIRouting manifest produced a host dependency deployment floor of macOS12, rejecting existing Observation availability. Zero runtime. Full log/result retained.
- native02: explicit macOS15 context compiled both unchanged local packages, then the headless geometry port needed the explicit CoreGraphics overlay. Zero runtime. Full log/result retained.
- native03: only that fixture import and explicit child-only verified Xcode27.2 selection; first actual runtime pair. Baseline8 PASS/32 expected FAIL, candidate40 PASS/0 FAIL/211 assertions. Compile39.278s, runtime0.934s. All153 source inputs identical before/after.

The three original leases are terminal, estimate0 and childnull. Successful lease **98af6f6d27fcd47d699f1578**, owner PID75104, finished **2026-12-06T19:51:47.721086Z**. No compiler remains in this lane.

## Custody

Raw Mac1 root: /Users/m1/builds/otz-reader-menu-source-native-e4c21e0a/evidence. Original successful RESULT SHA256 **f8c907c10d4262e952ff6b65ef23bb64f969b0914fcce9d731f0ec123fb72f40**. Reviewable reports/commands/cases/source bindings are under raw/; complete exact original/generated inputs, actual database outputs, failure logs and successful product bytes are retained in **reader-menu-native-evidence.tar.gz**.

Archive: **6108262 bytes**, SHA256 **f8f94328d2d309c0b9b02ff92d854a6e0e5980a664705fe26a1c58d4ca5bbf69**; **663 indexed payload members**, **30616367 bytes**. Every indexed payload and mode was verified by archive readback on both Macs. This is byte/mode custody, not signed app-bundle or kernel sandbox restoration acceptance. Reproducible compiler caches remain untouched on Mac1. The transport streamed immutable bytes through the already authorized pinned SSH aliases; no Linux code work or persisted transport copy and no Windows dependency.

Root owns review/integration and actual full-app/native gates. The broad annotation and unified-document task remains open.

### Exact artifact text packaging

Git flags required blank unified-diff context prefixes and original compiler whitespace when those raw artifacts are added as new text. Their exact bytes remain in the verified archive and raw evidence; seven lossless UTF-8 JSON wrappers retain the same SHA256 and byte count. PACKAGING-CUSTODY.json preserves the failed packaging check. The unchanged complete staged Git diff check now validates the delivery without changing product, assertions, raw logs or whitespace policy.
