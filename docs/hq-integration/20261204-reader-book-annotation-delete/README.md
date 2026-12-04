# Book annotation editor: propagate deletion failures before dismissal

The saved-note editor in `iOSBookAnnotationsView` supplied a synchronous throwing deletion callback to the original `iOSAnnotationEditorSheet`, but its implementation only started a `Task` and returned. The Sheet therefore followed its success path and dismissed before the deletion ran. The existing asynchronous helper caught a Store error internally, so that error never reached the Sheet's original error presentation.

This leaf invokes the existing parent deletion callback synchronously inside the saved-editor closure. It retains the existing warning/error feedback requests and rethrows an actual deletion error to the Sheet. A missing optional parent callback now throws the existing `AnnotationLocalEditorError.noConnection`, matching the existing update callback's refusal policy. The mounted parent normally supplies a callback; the absent-callback cases qualify the public callback boundary, not an observed absent callback in the mounted app.

## Exact source scope

- Base: `6d5f7cd5bbe7bb406438a17af88c60caec6a9152`.
- Sole product: `Source/Features/Reader/iOS/Toolbar/iOSBookAnnotationsView.swift`.
- Original SHA-256: `4e0cc88490a2b25a03aa1dea6bc5ccbb0067b5b9238cf4d82780b0990ad45d60`.
- Candidate SHA-256: `f0878d299b29ffe6590fa29e9160ae583bcf80d18a5a981250b484e6711434de`.
- Candidate Git blob: `3f3398c3993e02b4f72d20295cac99e786460919`.
- Product change: eight added lines, one removed line, inside the existing saved-editor `onDelete` closure.

The complete file reverses byte for byte to the original by replacing that one closure. The separate context-menu action, its private asynchronous helper, the parent mount, Sheet, Reader, Store, value models, native editor hooks, and all remaining source bytes are unchanged. `CANDIDATE-DELTA01.json` and `PRODUCT.patch` retain this exact comparison.

## Actual paired result

| Retained phase | Product assertions | Setup assertions | Compiler / runtime / runner | Qualification |
| --- | --- | --- | --- | --- |
| `baseline01` | None executed | None executed | 1 / not run / 1 | Unqualified fixture compile failure |
| `baseline02` | 69 passed, 36 failed, 105 total | 8 passed | 0 / 1 / 1 | Qualified original behavior |
| `candidate01` | 105 passed, 0 failed, 105 total | 8 passed | 0 / 0 / 0 | Qualified corrected behavior |

The qualified phases ran on the same Mac2 host, with the same Apple Swift 6.4 compiler, SDK 27.0, Python interpreter, strict Swift 6 concurrency options, warnings-as-errors, source closure, receiver ports, and test driver. The compiler executable SHA-256 is `84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7`. The source and runner were unchanged during each phase. Compiler and runtime diagnostics are empty in both qualified phases; the compiler version command emits the same retained 30-byte driver banner on stderr.

All 105 ordered assertion names and expected values are identical. Exactly 36 observed values change. The eight setup observations are identical and pass. Both private process groups were observed empty after completion; no cleanup signal, timeout, or foreign-process action occurred. The component used a private cache with one `nice 10`, `-j 1` compiler. Host admission inspected actual pressure, available memory, disk, existing jobs, and exact owned process paths immediately before each phase.

## What is exercised

The fixture compiles the two complete original `Annotation.swift` and `LibraryBackendModels.swift` files. It extracts eight complete original members and retains two exact callback declarations from the Book view, its real parent mount, Reader deletion, Sheet deletion and alert dismissal, and the existing local-editor error enum. The Book receiver remains a `MainActor` struct so its captured annotation and callback have the original value-receiver semantics.

The ten scenarios cover a direct parent deletion refusal; the Sheet's refusal/error/draft path; clearing the original alert and retrying; successful deletion including an intact `Int64.max` identifier; direct and Sheet missing-callback contracts; independent captured annotations; and the three unchanged context-menu success, refusal, and absent-callback paths. The expected traces require Store completion before the saved editor dismisses, preserve exact error content, count reload and refresh requests, and retain the source-format draft fields. Draft assertions are continuity checks on the declared state receiver.

The only executable-source observation wraps the existing Task expressions to retain their actual handles. Both transformations have exact inverses. The driver observes the synchronous sequence before yielding and then awaits every original `Task.value`; it uses no timing sleeps or replacement scheduler. The original phase launches and joins nine editor Tasks plus three context-menu Tasks. The candidate's editor is synchronous, so only the three original context-menu Tasks remain; all three are joined, with no pending task. Context-menu assertion rows remain identical.

The Store is an explicit in-memory throwing port. Reload, refresh, haptic feedback, Sheet state notifications, and dismissal are explicit recording receivers. Their order is driven by the unchanged original members. This proof does not mount SwiftUI/UIKit, operate the annotation database or CloudKit, validate native editor custody, render alerts or haptics, or execute an App, SDK, or broad native acceptance suite. The earlier PR112 AnnotationList campaign is a source reference only and is not rerun.

## Retained setup failure and correction

`baseline01` compiled the unchanged original product with the earlier fixture `beedb2a3…`. Swift rejected direct `Thread.isMainThread` access inside the asynchronous driver entry point. There was no runtime process and no assertion result. Its complete compiler diagnostics, source snapshots, generated inputs, controller, fit and terminal receipts remain in the raw archive.

The fixture-only successor uses a synchronous `MainActor` helper to obtain the same actual thread witness. Its runner SHA-256 is `e355553ce0aa55c79c467cfaafde9767d9eb4047051795873ee014008ed6b8cb`. The 12 original input files, eight original members, both callback declarations, both Task-observation transformations and all 105+8 expected checks remain exact. `FIXTURE-CORRECTION01.patch`, its receipt, and `CONTROLLER-CORRECTION01.patch` preserve the transition. The qualified pair uses this one unchanged successor throughout.

Initial sparse checkout preparation encountered absent promised `.gitattributes` and `.gitignore` objects. The exact public objects were verified and imported only into this private clone. The failed output, both state reconciliations, and successful preparation are retained separately. No shared Git configuration, credentials, access permissions, cache or branch was changed. A later candidate-writer transport error was reconciled by observing the original source, absent outputs and no writer process before a single successful retry. None of these preparation or transport attempts is counted as product test evidence.

## Evidence custody and verification

`RAW-EVIDENCE01.tar.gz` contains 125 complete retained files plus its index, 126 ordinary file members in total. The archive SHA-256 is `4283fb8bfe7eec8f13417992928f8443b57bba367badc871902a14562e7fe2fc`; it is 915,813 bytes and retains 8,425,474 raw bytes. `RAW-FILE-INDEX.json` has SHA-256 `43006f2e06e2b265346128643886927a30daa51c55a01882ab03014916a8f6b9`. The owned Mac retains the executable and private compiler caches; they are excluded from transport. Executable hashes remain in the qualified `RESULT.json` files.

`QualifyPair.py` performs read-only qualification of the archive, raw hashes, full inventories, every recorded actual-versus-expected comparison, strict exits, source snapshots, original member inclusion, declarations, Task inverses, generated sources and exact compiler input order. It rederives the six generated files from the frozen runner's literal templates without importing or running the component producer. It verifies the one-closure whole-file inverse and the unchanged 12 inputs between the qualified phases. `PAIR-QUALIFICATION.json` is the resulting record, SHA-256 `9772da9ef086cd892f2b424bdacf99ad08985506359385158848f32c9b1841bc`.

The separately indexed `PREPARATION-EVIDENCE01.tar.gz` preserves sparse preparation, source-only fixture preparation, correction and transport records. These are outside the native assertion totals.

To inspect the existing raw proof, extract the archive into a new directory and run the read-only qualifier with that directory, this archive, `CANDIDATE-DELTA01.json`, and a new output path. No compiler is invoked by the qualifier. The standalone native runner is `Tests/HQ/reader/ReaderBookAnnotationDeleteControls.py`; a future deliberate rerun requires a separate output directory and the complete declared original input set. No repeat run was used to generate this paired qualification.
