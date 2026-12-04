# Keep the saved annotation editor open when deletion fails

The saved-editor callback in `AnnotationListView` called the nonthrowing `AnnotationViewModel.deleteAnnotation`. That original ViewModel method catches and logs an error from the Store. Consequently, the callback returned normally even when the Store refused deletion: the warning feedback ran, and the original editor Sheet proceeded to dismiss instead of displaying its existing error alert. The Sheet already accepts a throwing callback and already handles a thrown error correctly.

This change replaces only that callback's Store invocation:

```swift
try AnnotationStore.shared.deleteAnnotation(id: id)
```

The existing feedback line remains immediately after it. A refusal now reaches the unchanged Sheet catch; successful deletion retains the original feedback and dismissal order. The ViewModel, Store, Repository, editor Sheet, original native hooks and optimistic list swipe/context actions are unchanged. Replacing the new callback statement with the recorded original statement restores the entire `AnnotationListView.swift` file byte for byte.

## Qualified result

| Phase | Product checks | Separate setup checks | Compile | Runtime / wrapper |
| --- | --- | --- | --- | --- |
| Original `baseline01` | 28 passed, 21 failed, 49 total | 2 passed, 0 failed | 0 | 1 / 1 |
| Corrected `candidate01` | 49 passed, 0 failed, 49 total | 2 passed, 0 failed | 0 | 0 / 0 |

Both phases used the same frozen runner, expected names and values, original dependency files, Mac2 host, Apple Swift compiler, SDK selection and relevant compile environment. Compiler and runtime stderr were empty in both phases. Each launcher reached a terminal result with no remaining process in its own process group. No additional native run was needed.

The 21 changed actual results are exactly the 21 original failing checks. The original phase demonstrated that the real extracted List callback swallowed the configured Store error, emitted warning feedback and allowed the original Sheet action to dismiss. The corrected phase propagated the error and exercised the Sheet's original failure branch.

The six groups cover:

- Direct callback refusal, including the exact thrown error type/code and UTF-8 message.
- Sheet refusal, with the error retained, no success feedback or dismissal, and an unchanged draft snapshot.
- A refusal followed by the original alert-OK action and a successful retry, with the exact Store/feedback/native-hook/dismiss sequence.
- Immediate successful deletion, including an `Int64.max` annotation ID.
- Repeated distinct refusals, retaining the latest error and the draft.
- Two independent editor receivers, one refused and one successful.

The two setup checks identify the actual main-actor/main-thread execution and ensure every memory Store request had a configured outcome. They are kept separate from the 49 product checks. Hash comparisons, extraction checks and other proof validation are not counted as product acceptance.

## Original code and explicit boundaries

The fixture compiles five Swift inputs: the complete original `Annotation.swift` and `LibraryBackendModels.swift`, plus three declared component files. The latter contain the exact original List `onDelete` closure, ViewModel deletion method, Sheet deletion method and Sheet alert-OK action, together with the original throwing callback declaration. The existing PR60 extraction helper is reused solely to extract these members; its old tests are not run.

The component's Store is an explicitly configured in-memory throwing endpoint. The original Store implementation is retained as a source-contract reference, including its throwing declaration and the order of repository deletion before subsequent cache/event work. The fixture does not execute that Store, any Repository, SQLite, CloudKit, cache or event pipeline.

Mutable editor state, native invalidation notifications, feedback and dismissal are recording ports around the unchanged original action bodies. The draft snapshot includes the complete original Annotation value and byte-level draft/note/UUID strings. The ViewModel's unchanged logging statement uses genuine OSLog. DEBUG is not defined, so the original debug-only file logging branches do not execute.

This is an original-method error-propagation result. It does not mount SwiftUI/UIKit, present an alert, perform a real haptic or dismissal, validate a live native editor lifetime, or establish a database/durability/CloudKit result. Full App, SDK, device and original native acceptance campaigns remain with their existing owners.

The previous PR60 component directly injected a throwing callback into the Sheet. It therefore established the Sheet's behavior but did not exercise this List/ViewModel caller that swallowed the error. This packet closes that specific caller gap without repeating the previous campaign.

## Toolchain and execution qualification

The frozen runner is SHA256 `bcdb836338e31fe94319f49120a6c6223c46a25915a25c2060e73b936f8b65fa`. It uses Swift 6 strict concurrency and treats warnings as errors. It enforces the complete ordered 49-name product inventory, both setup checks, actual counters, child completion and runtime exit consistency. Missing/malformed case output, a compile failure or a failed runtime produces a nonzero wrapper result.

The launch receipts capture the actual `swiftc` invocation path and resolved file SHA, compiler version, Xcode developer path, SDK path/version, SDKROOT and relevant compile environment for each phase. The runner has no explicit `-sdk`; both phases used the same recorded SDKROOT and Xcode selection. The compiler file SHA is `84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7`; its reported version is Apple Swift 6.4, with macOS SDK 27.0. Individual OS framework bytes were not separately hashed.

Actual host pressure, available-page estimate, aggregate native CPU/RSS, disk capacity and process scopes were checked before each phase. The jobs used separate output/module-cache directories and no foreground window, shared cache, service restart or foreign-process action.

Before the product edit, one exact-context guard used an incorrect indentation count and stopped before writing anything. The unchanged original SHA was reread, the actual indentation was used, and the one-call inverse was then verified. This is retained as preparation history, not a native failure or product result. Both native phases themselves qualified on their first execution.

## Source and ownership

The allocated base is `d7f79404e0294968d2ffaff3143177ca6c9562b0`. The sole product path is `Source/Features/Annotations/iOS/AnnotationListView.swift`; the new test is `Tests/HQ/annotations/AnnotationListDeleteErrorControls.py`.

The maintained upstream source was checked at `bismillah-100/Maktabah` commit `4203de5fd77beb119e5826e039be1a61325f7be0`. It contains the same swallowing callback. This is a minimal downstream hookup to the already-existing throwing Store contract, not an upstream synchronization or a replacement editor/store. Full provenance is in `UPSTREAM-PROVENANCE.json`.

The G4 allocation and exact-file ownership checks are summarized in `OWNERSHIP.md`. The isolated branch preserves every other product byte, including the existing original native owner paths. This component does not close the broader G4/G6/G7 acceptance gates.

## Retained evidence

- Product before SHA256: `cc234714d18265d9e950ccef11e265b4fd3c604298dedb385b5ef17f4314bd28`.
- Product after SHA256: `72e02138a26222aa44297cf750341ad8b8e065b1ee3846f62161901f257b8067`.
- `NATIVE-RAW.tar.gz`: SHA256 `4618d67493d7fe20678ec7def1503a12740c51c7399d74f51a0c60ada2eb8bd0`, containing 68 raw files plus their index.
- `RAW-INDEX.json`: SHA256 `e7117a1033ed681502ea95ce94f907dc9164405621a6262bf3c2725616e062e5`.
- `PAIR-QUALIFICATION.json`: SHA256 `ab7a6a18e2919cd9626bc688b39d5d74b6bf56b728f7bb7c4f791d09c34e85d5`.

The raw archive includes all input snapshots, exact extracted members, generated Swift, actual commands/results/cases, compiler output, source staging manifest, native launcher, and fit/admission/toolchain/process receipts. `QUALIFY.py` performs static inspection without invoking any native test: it rehashes all raw/archive members, binds 16 input snapshots to the base/current source, reconstructs eight original member extractions and six generated files, checks both original callback declarations, and verifies the exact five-input compiler commands and complete paired case inventories.

To inspect a copy of the evidence, unpack the raw archive into a new `darwin-receipts` directory beside a copy of `NATIVE-RAW.tar.gz`, then run the static qualifier with `--repo` pointing at this immutable branch and `--evidence` pointing at that new directory. Its output path must not already contain a `PAIR-QUALIFICATION.json`; retained qualification files are never overwritten.
