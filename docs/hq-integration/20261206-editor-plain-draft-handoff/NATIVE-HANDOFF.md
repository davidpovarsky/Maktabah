# G4: original local quick draft → original Notebook

## Reviewable result

The saved plain-text quick editor can now transfer its **unsaved full UTF-8 body and native UTF-16 selection** into the original Notebook editor through the existing draft-switch coordinator. The handoff keeps the existing annotation UUID, saved baseline/revision, original source/profile/window authority and original writer. It does not save, create a note, migrate storage or mint a replacement document ID during switching.

Product commit: `2124e4a3b994c5ab4e0f71f2b61c9babb249fe8f`. Original product base: `a1b9b5a8632704e0109f241360d74de777168c9b`. The six production files have not changed during fixture recovery. Tested immutable source: `a4798e79980821ed92ffa63b8ea9e8aaa6f4bc22`; corrected fixture source: `ce2477194ec4055c96a6c1dfbb3535d88c7d7650`. Published branch: `otz/editor-plain-draft-handoff-mac1-e4c21e0a`.

Task: https://app.asana.com/0/0/1221057624104943 . Master: https://app.asana.com/0/0/1221057340293893 .

**Status: ready for root source review and next-candidate integration.** This component result does not close G4, full-app UI acceptance, original rich-editor interchange or release acceptance. The frozen application consumer was not edited.

## Native evidence

The new matched comparison ran on the actual Mac1, with **Xcode 27.2 (27B52), Swift 6.4.2**, explicit macOS27.2 and iOS Simulator27.2 SDKs, Swift6 strict concurrency and warnings-as-errors. All compiler flags and acceptance assertions stayed unchanged.

| Phase | Actual result |
| --- | --- |
| Complete original Notebook session/storage/draft module | Compile PASS |
| Original quick-input control against actual UIKit | iOS simulator SDK typecheck PASS |
| Original baseline, 16 matched cases | 8 PASS, 8 exact expected product failures; 72 assertions |
| Candidate, 16 matched + 36 new cases | **52 PASS, 0 FAIL; 388 assertions** |
| Skipped / not run | **0 / 0** |
| Component elapsed time | 18.89906475 seconds |
| Result SHA256 | `d8ad4395202f4f0232afc75a40a178ff26efec3df39e15398aeae65ec84e0145` |

The baseline failures are precisely the eight supported dirty-plain-draft handoffs, each with the expected failure text. Baseline setup errors are not accepted as evidence. The existing eight refusal/guard cases still pass. These are new controls; no accepted editor46/6, G4 retry14, G5, native-menu40, search24, library, v40 or full-app suite was replayed.

Actual native phase: **2026-12-07 00:06:47.377114–00:07:06.576221 UTC**. Owner PID94743, driver94755; original storage lease `35f45b5a633a738220be43d5` finished with exit0, zero future growth and no child PID. Source staging lease `68cda7a416a2582faf6e2244` also closed. No native process remains in this lane.

Admission observed 5,642,559,488 free bytes, against 4,831,838,208 required (0.5GiB component forecast + unchanged4GiB OS margin). Actual peers and native compiler inventory were empty; reclaimable RAM was4,290,052,096 bytes against1GiB forecast. The unchanged original mac-storage module SHA is `612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9`. The supervisor uses its original plan, workspace flock, lease and audit functions. It does not impose a global foreign-process mutex or claim host exclusivity.

## What the original implementation does

### Capture and outgoing owner

The original quick UITextView remains the source of the complete body and selection. The downstream control captures the exact view/window/mount, original entry inspection/session ID, editing generation, source observer and operation UUID. It drains editing through the captured window, rechecks reentrant ownership, then locks that exact input.

The saved plain transfer requires the original saved ID, annotation identity, baseline and unchanged style/underline/tags. A body that is opaque, rich, invalid UTF-8, over the original production budget, contains NUL or has an invalid UTF-16 range is refused. Full source bytes are captured; a trimmed value, rendered preview or projected rich body is never substituted.

Successful saved-note inspection is retained as a read-only source owner. Superseded or failed inspection still retires. The outgoing transfer creates its own original source observer and temporary lifetime; retiring a failed target does not retire the still-reachable quick draft.

### Original Notebook restoration

The original Notebook package remains at `7162a75e0c8d5783959aac69b7e049fea2c61165`. Its complete original `NotebookEditorSession.swift`, `NotebookEditorStorage.swift` and `NotebookEditorDraft.swift` are compiled unchanged in the component. The SDK consumer, producer and public contracts were not edited.

The incoming adapter opens the **existing** original document using the original saved-storage adapter, checks the complete original baseline document, selects its complete original range, replaces that selection with the captured full source and restores the native selection. These are the actual original public `open`, `select` and `replaceSelection` methods. Switching calls no canonical save, create or begin-new-document operation.

The incoming session/controller remain read-only until source/identity/baseline/selection/controller-generation checks and host publication succeed. The original saved storage, revision/CAS, opaque data, durable acknowledgement and eventual explicit Save behavior stay in their existing owners.

### Publication, immediate retry and successful close

The coordinator accepts a synchronous throwing host-publication callback. The outgoing owner is retired only after that callback succeeds. The dirty full-screen route has a new throwing admission hook that checks the captured sheet, original window and lock, assigns the modal and reads back its exact ID. This is **State custody acknowledgement**, not proof of UIKit visible appearance.

Cancellation immediately clears the chooser task/coordinator/operation only outside the synchronous publication window. A provider that drains later cannot clear a newer operation because defer, error and publication paths compare the captured operation UUID. The original input lock has its own operation token; old cleanup cannot unlock the next attempt. During synchronous publication, the coordinator retains ownership until that operation completes.

A successful transfer intentionally leaves the old quick editor locked. Its original save/delete/cancel, interactive-dismiss and native-command blocked state all observe the active editing operation. The existing full-screen onDismiss closes the quick sheet; it does not return an editable stale quick draft that could overwrite an original Notebook save. The new restored wrapper has no deinit that retires a published editor; the original HostedPresentation retains its actual model and lifecycle.

The actual Notebook target keeps a separate original local/storage/source owner. Temporary outgoing source retirement therefore does not revoke the target's new saved-storage lifetime.

## Exact production scope

Six existing product files only; no new project membership, PBX registration, dependency or SDK edit:

| Path under Source | SHA256 |
| --- | --- |
| ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorAvailability.swift | `fbd8a9699e448516ad711e3b5b420a8edce92c4966d8146c4166b848f86a0306` |
| ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorDraftSwitch.swift | `5f85dd103007d5fe36c2a2bc763dbeaf4a0d86848ad576164421b4fc5ed604ed` |
| ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift | `bb979de93bc780531973902b9c01b05eedfd5f6d0a622e4d9d8ad36f696ab677` |
| ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift | `e18390a7597def1243fdcca3340d9c3ed3119694f80615aa50cc1c7e77db97a3` |
| ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationEditorUI.swift | `1c79afc26f927b2d05256e6a860cbc5232cceecbe19bb099999892b6f494f1e4` |
| Features/Reader/iOS/iOSAnnotationEditorSheet.swift | `12a5a03b836cada0239e197b864165824824c3b81122d55c541616613494b50d` |

The first five are downstream annotation/editor integration. The existing upstream reader sheet receives only the necessary original control capture, source-change, block-state and throwing-modal admission hooks. No original editor is copied into product source. The new visible progress/cancel/refusal strings reuse the original localization tables and keys.

The complete **58,596-byte** product diff is gzip-preserved in `PRODUCT.diff.gz`; decompressed SHA256 `d047171fb5e273dad057e45147be5d2e5f0e77867b4d4b13560be10d782cd7ad`. It has not been trimmed or rewritten.

## Component boundaries and remaining acceptance

The native test compiles original SDK session/storage/draft logic, original saved storage/projection/source observation, mapping ownership, original host/presentation models, the changed draft coordinator and source-extracted original entry/admission/cancel code. The UIKit input control is separately typechecked against the real iOS SDK.

The viewport renderer/parser/undo, actual UIKit window, canonical SQLite/CloudKit transactions and unsupported Anytype runtime objects are **explicit ports**. The reference-backed fixture state preserves the original value-self capture shape; it is not SwiftUI lifecycle proof. Actual original native rendering, real touch/keyboard dismissal, scene/sidebar/window appearance, original database transactions, full app, device, SDK Release, signing and TestFlight gates remain open.

Only **saved plain local → Notebook** is supported by this new path. General nonterminal Pinkha↔Notebook rich checkpoint/projection, unsupported rich interchange and any missing original public SDK contract remain explicit dependencies. The incoming wrapper refuses to invent a generic rich export. Source selection, style/tags and unsupported body refusals are intentional capability limits.

The focused cases cover complete Hebrew/harakat/Unicode, empty and whitespace-only text, >8KiB input, UTF-16 selection, byte budget/NUL, exact revision/title/opaque baseline, identity mismatch, source/profile/window/row and controller A→B→A invalidation, original read failures, failed target preparation, publication refusal, ignored modal acknowledgement, pre-admission cancellation, immediate retry and late cleanup. They also assert zero implicit canonical write/create and continued source draft reachability after failure.

## Reproduction and authentic custody

Use the existing original mac-storage shared-resource admission before any new run. The accepted result should be reused for these exact inputs; integration alone does not require replay.

- Driver: `Tests/HQ/unified-editors/plain-draft-handoff/run.py`, SHA256 `8de28d2cc5baffbcf49bdfc4516a53879295ee2412811d7712746bc609819344`.
- Exact54-file packet: `Tests/HQ/unified-editors/plain-draft-handoff/source-inputs-04/INPUTS.json`, SHA256 `d5b34a9e980a5287339f4b826212de49985580f3d56c5bab66171fcfebcf1666`.
- Authenticated Git archive:276,480 bytes, SHA256 `ba07625641d15f428161287b997dc711e55ef11db88bd65bba3ce2cb51d11cc4`, PAX commit exactly `a4798e79980821ed92ffa63b8ea9e8aaa6f4bc22`. All archive members and all54 compressed/decompressed inputs were verified before compilation.
- Native workspace: `/Users/m1/builds/otz-editor-plain-draft-native03-e4c21e0a`.
- Source/proof workspace: `/Users/m1/builds/otz-editor-plain-draft-source-mac1-e4c21e0a/source`.
- Original Mac2 product/source workspace is preserved: `/Users/m1/builds/otz-editor-plain-draft-handoff-e4c21e0a/source`.
- Raw commands, code, diagnostics, leases, results and binaries are preserved in `RAW-NATIVE-CUSTODY.tar.gz` and its exact byte-readback manifest. Reproducible compiler caches are omitted from that archive and remain local.

## Preserved failures and source-only recovery

Native01 stopped before any compiler because six manifest-listed SDK snapshots were absent from the exported Git tree under an existing ignore rule. All68 controls were NOT_RUN. The exact immutable snapshots were then force-added; no ignore rule, source or assertion was changed.

Native02 compiled the original SDK embedding source and failed because the explicit renderer port omitted its original `public private(set) var isWaitingForText = false` property. All68 controls were again NOT_RUN. The original controller declaration was verified against exactSDK7162 Git bytes and its live qualified checkout. Only that single port declaration changed: **53/54 raw input files stayed byte-identical**, including every original SDK file, every production source and every assertion. Native03 is the first actual runtime comparison.

Mac2 fixture preparation was capacity-held before mutation, respecting the live application and Hanlin forecasts. Recovery used a separate authenticated shallow Mac1 Git branch, preserving every initialization, checkout, archive timeout and source-preparation receipt. The temporary clone's total allocation was larger than its initial256MiB forecast; the limitation is recorded explicitly. Source-phase admission/final free-space samples remain above the original4GiB OS floor. This is not a continuous peak-free-space measurement or a claim that the initial forecast was accurate.

No historical acceptance was relabelled, no required guard was disabled, and no foreign source/cache/process was changed.
