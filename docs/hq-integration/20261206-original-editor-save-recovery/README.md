# Original captured-save recovery — source and native component delivery

## Outcome

The original editor now keeps one complete prepared save after an eligible storage failure and offers an explicit retry through the same original host and SQLite transaction owner. Retry does not recapture, rebase, create a second mutation ID, adopt a new source owner, or claim a thrown operation committed. Programmatic and visible close require explicit discard while an unconfirmed save remains.

Product base: `b474116f4cb515190f7323c480e15d1b0ceb12cb`. Product implementation: `495226c18c5756d9b6a27ded3e09482b3f3ad940`. The later test-preparation commits leave those product bytes unchanged. Native runtime source: `c245893e091dd6bc8432008ee1ff988195a61248`.

Only three product files change:

- `Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorMount.swift`
- `Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift`
- `Source/ChavrusaText/Annotations/LocalEditor/OriginalAnnotationEditor.xcstrings`

The Foundation attempt owner is before the existing platform guard in the already-registered Mount file. No project registration, original SDK, SQLite driver, schema, source-owner contract, lockfile or release configuration changes. `PRODUCT-DIFF.patch` and `PRODUCT-BINDINGS.json` record the exact reviewable delta.

## Actual acceptance

| Proof | Actual outcome | Scope |
|---|---|---|
| Exact original close declarations, baseline | 5 PASS / 3 expected FAIL | Foundation state/callback boundary; original UI declarations extracted byte-for-byte |
| Exact close declarations, candidate | 8 PASS / 0 FAIL; four static UI connections verified | Programmatic close, explicit discard, in-flight refusal and retained-window callback; no rendering or gestures |
| Whole current original storage/host closure, native-attempt04 | Compile exit 0, 103.294567208 seconds | Original Environment, Storage, FileLease, Repository, SQLite, Store, Session, persistence and helper compiled with Swift 6 strict concurrency |
| New recovery controls, native-attempt05 | **14 PASS / 0 FAIL, 163 assertions** | Actual original Foundation host/persistence/SQLite and owned file-lease namespace |
| Accepted old editor suite | 0 cases replayed | Existing 43-case suite reused only as fixture-helper source; none selected |
| Accepted close checks in attempts04/05 | 0 cases replayed | Exact input/method/binary/receipt/toolchain bindings; marked freshPass:false |

Native05 closed at **2026-12-06 17:52:38 UTC**, original lease `68b2420cbc4f0686a0513423`, exit 0. Source hashes were unchanged.

Native05 RESULT SHA256: `bb4fe9faf84833a46af00632ea8b7e6e6965a8cce278bcdaaba50360cb991d3a`.

The actual compiler was Apple Swift 6.4 / **macOS27.0 SDK** on Mac1. This component does not qualify the application owner's **27.2 full-app gate**, an iOS application, signing, a device, or TestFlight.

## What the new controls establish

The fourteen named controls exercise a real second SQLite writer lock; exact replay after an explicit lost-ack boundary following a real durable commit; changed source and newer rich revision refusal; retired-owner refusal without adopting a fresh session; repeated transient failure with one prepared intent; incomplete capture; cancellation and retirement during capture; late real receipt preservation; overlapping retry; exact SQLite failure classification; cancelled retry; and the original completedWithoutOwnership result after a real Store event retires the session.

They verify exact retained body/attachment fixture bytes, preview, original archive witness, session/database/source witness, revision, mutation ID and intent digest. Actual ledger versions, outbox entries, database images and original publication callbacks are checked where relevant. The capture fixture is explicitly opaque test content; it is not an original native SDK export.

Only exact canonical SQLite busy, locked, I/O and full messages exposed by the existing prepare/execution errors enable retry. Source/revision/CAS, invalid intent, owner retirement, binding/schema/corruption, cancellation and unknown errors do not. A real receipt always remains authoritative, including after cancellation or retirement.

## Explicit platform boundary and preserved failures

Native03 preserved a missing standalone source dependency failure before any of the fourteen cases executed. Its accepted close controls were retained and reused unchanged.

Native04 then compiled the complete original closure successfully. Runtime deliberately stopped before opening a fixture database because macOS's group resolver returned the live application's group location. The resolver was invoked; the original live-group Store/FileLease path was not executed. The original connectionLease constructs a real connections.lock before checking a published folder, so a fixture URL outside that group would not have avoided a live-group write.

Native05 replaces only platform group-location selection with a declared owned namespace. It extracts the original isExtension and connectionLifetime declarations byte-for-byte and keeps complete original Storage/FileLease/Repository/persistence bodies. Its runtime guard admits only the isolated owned root and its result confirms a real original scoped connections.lock was created. This is not signed AppGroup, extension, migration or platform-container acceptance.

Preparation failures, original failed results, compiler/runtime logs, source snapshots, generated boundaries, executed binaries and owned SQLite fixture files are preserved in `NATIVE-EVIDENCE.tar.gz`. All 225 original payload members were read back and verified by SHA256 after Mac1→Mac2 transport. Readable result/log files are also under `raw/`. Custody does not authorize deleting the originals or claim full filesystem metadata restoration.

## Product limits and next owner

The retained attempt is in-memory custody while the same original presentation remains alive. Temporary original SDK exports are not durable recovery across process death. The existing source retirement and security invalidation remain mandatory; a captured history record never becomes a new owner.

The general three-editor live switch still needs compatible original full nonterminal checkpoint/restore contracts. The current next-opening preference does not complete live draft transition. Original SDK pins and actual available APIs are recorded in `ORIGINAL-SDK-CAPABILITIES.md` and `ORIGINAL-SDK-SOURCE-PINS.json`.

UD-G4 remains open for that original SDK contract, durable draft authority, actual three-editor UI, window/sidebar/fullscreen transitions, iPhone/iPad, Hebrew/RTL/accessibility, and real relaunch/device acceptance. Root owns integration and the full application gate. Do not replay the accepted component controls on unchanged inputs.
