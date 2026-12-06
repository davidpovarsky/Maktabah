# Original editor contracts and remaining G4 work

This audit is bound to the original SDK inputs below. No SDK implementation was modified by the host retry change.

| Original input | Source commit | File SHA-256 |
|---|---|---|
| AnytypeOriginalEditorLocalAnnotation.swift | f34d0ffecf613c1219ac5bab00ae2bde2ca03507 | fc9a6bb869bb2c7929a3242cb8d62a3a83704d31027e2e1f7b3f93a4c5027e3c |
| AnytypeOriginalEditorSnapshot.swift | f34d0ffecf613c1219ac5bab00ae2bde2ca03507 | c27021fb0ea1d1d3e757d39867ba69cc78a085c435f43dac4e281e50e5d760b5 |
| OriginalEditorLocalAnnotationRuntime.swift | f34d0ffecf613c1219ac5bab00ae2bde2ca03507 | b1ab01ce3d62c7ff7a474998593349c123b9e48a18e4225448c719b80cf81ac7 |
| NotebookEditorDraft.swift | 7162a75e0c8d5783959aac69b7e049fea2c61165 | a8312624d130d0509305e845db9a45e199c7b32645ba2fbc65bd23e5ddc3b466 |
| NotebookEditorSession.swift | 7162a75e0c8d5783959aac69b7e049fea2c61165 | c25aab5b32d1b4a3adca3ac315a22155ca3b30f5c5efebfb1d006a3705a9c1d7 |

## Available original contracts

| Original API or value | Actual supported boundary | G4 implication |
|---|---|---|
| Anytype local session captureNativeSnapshot | Full original protobuf archive after original write/RPC drain; terminal native capture. Its saved-row source remains alive through host CAS. | An explicit same-intent host storage retry can reuse proven bytes without recapturing or reopening. |
| Anytype validateCapturedSource | Validates this session's completed capture against its still-live host source. | Historical provenance is never a new source owner. |
| Anytype openLocalAnnotation | Opens a private local draft from an already committed canonical row. Transported native content must have reached that row with its own increasing revision. | Cannot pretend an uncommitted captured draft is a newly saved source. |
| Anytype captureMiniAppsContext / exportMiniAppsFiles | Context/selected native files for the original MiniApps boundary. Context capture is nonterminal but does not provide the complete canonical archive. | Must not synthesize a rich draft serializer by joining context JSON, text projection or selected files. |
| AnytypeOriginalEditorSnapshotCapture | Complete body plus retained original export URLs. Source comments explicitly classify these URLs as temporary recovery evidence. The directory is under FileManager.temporaryDirectory. | Retained export paths are not persistent draft storage or portable source authority. |
| Notebook beginDraft | Opens the original unsaved editor draft without creating a canonical document. | Existing original first-save flow remains separate from general editor switching. |
| Notebook capturePendingCreationRecovery / restorePendingCreation | Preserves an uncertain first-create request separately from the later local draft and selection; retry uses the original operation identity. | This is a specialized original recovery contract, not general rich checkpoint/restore. Consumer durable persistence still needs its original host authority. |
| Notebook handoffCommittedRecovery | Calls host-existing recovery persistence and accepts only the matching handoff/operation with a nonempty durable receipt. | An in-memory handoff or invented acknowledgement is insufficient. The SDK intentionally supplies no new serializer or store. |

## Host storage recovery boundary implemented here

The original host prepares one AnnotationLocalEditorIntent after a complete SDK capture and original source/revision checks. Its opaque body, original archive witness, secondary preview, session/database/source witness, old revision and mutation ID remain the same through all retries. The existing AnnotationLocalEditorPersistence performs its own exact intent validation and ledger replay before old-revision/source CAS. A newer head, source change, owner retirement, invalid binding, unsupported body or unknown failure never enables retry.

Only exact original SQLite busy/locked/I/O/full messages from prepare/execution failures are admitted because the existing SQLiteError contract retains messages rather than numeric result codes. No fuzzy/localized matching or original SQLite driver change is introduced. Complete real receipts are never replaced with cancellation or lost-ownership errors; uncertain throws never create acknowledgements.

This is an in-memory save-attempt owner, not a durable draft journal or cross-process recovery format. Explicit close discards that presentation's unconfirmed draft only after confirmation. Mandatory source retirement remains one-way. No new owner is manufactured from captured history.

## Requirements that remain open

1. General live switching needs an original full nonterminal checkpoint/export and compatible restore contract for each participating editor. The current host AnnotationEditorDraftSession abstraction has no concrete original full-rich adapter. The visible next-opening preference does not satisfy live switching.
2. Original SDK owners must define lossless capability checks, exact logical identity/revision binding, asynchronous write drain, checkpoint currentness, restore validation and cancellation/old-owner retirement behavior before those adapters can be implemented. This requires a separately reviewed original SDK branch/version; it is outside the frozen Release input.
3. A completed temporary native export is not durable draft preservation across process death. Durable custody must use the original approved document/recovery authority and its real acknowledgement, without a parallel host serializer or independent unsynchronised copy.
4. Original three-editor UI, sidebar/window/fullscreen transitions, iPad/iPhone sizing, Hebrew/RTL/accessibility and actual force-quit/relaunch acceptance remain independent app gates. The host Foundation checks and close-method shell establish none of those UI/device outcomes.
