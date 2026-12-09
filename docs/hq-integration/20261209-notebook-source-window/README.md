# Original Notebook review: source and window lifetime

## Delivered scope

This is an isolated next-wave host boundary change, based on the accepted scoped-borrow source and peer review at ade5cd5b69dd2b074725a6c83d0a83f5b27b996d. The code commit is 3b34cfda06e20e205699d17b757c7bb133e34fd4, branch otz/notebook-source-window-05536079.

The current first-release source and admitted SDK packages are unchanged. There is no production call site for makeUnselectedReview in the complete tracked Source tree at this base. This change does not register an editor or activate shared documents, and is not a native app, mounted UI, storage, SDK artifact or TestFlight qualification.

The existing production NotebookAnnotationViewFactory uses the original local annotation provider. It was not modified.

## What changed and why

The prior accepted adapter checked the host's source owner before and after every awaited read, and rejected late results. Its published read-only session could remain retained after the original scene mapping became unavailable until the mounting host explicitly retired the review. Because this future integration had no mounting call site yet, the lifetime obligation remained at its factory boundary.

The factory now requires the existing StudyWorkspaceMappingObservation for that original scene and captures it before the first native await. The observation must carry live native mapping coverage and the same host profile as the ledger. The existing required original-owner callback is retained; it still supplies the caller's full annotation/window checks. The observation supplies a retirement signal, never account, workspace or document authority.

A private owner subscribes through the original StudyWorkspaceMappingSource.subscribeInvalidation API before opening the native workspace. It checks the captured source epoch before and after the original callback. The review retains that owner. Source/window invalidation synchronously removes the published session and cancels only this review's outstanding reads. It cannot retarget the review to a replacement epoch.

Explicit close still calls retire/retireAndWait. Hiding an unchanged scene does not create a replacement owner. The subscription has a weak consumer and the owner has a weak review reference, so observing the source does not retain a discarded presentation. The source and shared native workspace survive an individual review's retirement.

The original AnyNativeManagedWorkspace.performEditorOperation scope remains unchanged. Service, journal, SDK adapter, queue and Notebook projection stay inside each awaited original borrow. Native revoke/drain, caller cancellation, source/receipt/head guards, document identity and read-only capability checks are preserved. No create/save path was enabled.

The private source fence also retires a published review when the original-owner callback refuses a later operation. It does not invent a new annotation-event stream: immediate notification in this change is the existing mapping/window invalidation. The caller must still retain the returned ReviewPresentation, mount its session only while current, and explicitly retire it when its presentation closes.

## Actual comparison

Sentinel job job_0eb07c3b82f4 ran on Mac1 and completed 2026-12-09 14:49:10 UTC. Both builds used the same original mapping-source implementation and original native workspace/lifetime sources. The component ran under Apple Swift 6.4.2 as recorded in the raw toolchain logs.

| Execution | Result | Cases | Assertions | RESULT SHA-256 |
| --- | --- | --- | --- | --- |
| Original ade5 / scoped-borrow453 source | BASELINE_REPRODUCED | 28 pass, 7 fail | 109 | ba1b250758896c9601d4cad5cf88c83f90dedaf6b38bf9b0250d75bbc27f9d11 |
| Candidate source | SOURCE_COMPONENT_PASS | 35 pass, 0 fail | 122 | f6bd33fe250e12605ce9a6cfed1bbf5b958d63e0ffb2fd280dcd6d824214402a |

All 23 existing scoped-borrow cases pass in both executions. The additional cases exercise synchronous concealment on mapping invalidation, window retirement, pending-read cancellation, old-epoch refusal across native suspension, native-coverage/profile eligibility, already unavailable source, explicit close, weak retention, unrelated-window isolation, original-owner refusal and simultaneous reviews.

Of the seven baseline failures, five exercise the new automatic presentation-retirement behavior. Two exercise the newly required source-observation coverage/profile preconditions, which were not part of the former call signature. These source-only controls do not establish a previously exploitable production path.

Both original and candidate code compiled and ran on the first paired component attempt. A later Git add initially refused the new test file because the checkout is sparse; staging those two owned files with Git's explicit --sparse option succeeded. No source or test acceptance result was changed.

## Source and boundary identities

| Input | SHA-256 / origin |
| --- | --- |
| Previous complete host adapter | fdae4e86f12df8e87eedbee507a6e18d88aa676b0d02b8e225a921b981d4da31 |
| Candidate complete host adapter | e043f52f9737cf7f9c73380ea1071642f86f2134605b63b646b1fdeac0898a17 |
| Complete original mapping ownership source | 2312adc6da96a26218e756424e5d5a363c9d8084e4dd6eba538c30093eed2f25 |
| New paired component driver | 645420efe79dd5062df1d0dd9d45c91922fd9727e8a2ca2e7f1e500ea731af0f |
| Original native borrow/lifetime source | Anytype b849ee4f42dac6a8c0ff6202f88f8ed46d8bb599; exact hashes in the retained source-input manifest |
| Original Notebook value/protocol source | Notebook 7162a75e0c8d5783959aac69b7e049fea2c61165; exact hashes in the retained source-input manifest |

The full original mapping implementation is compiled unchanged. Its unselected persistent-workspace policy dependencies are data-only test ports. Native transport, recovery journal, Annotation Exchange ledger, Notebook session/UI and document projection remain the explicitly declared in-memory ports from the earlier component harness. No native network, original ledger enforcement, database write, mounted editor or device UI runs in this component.

The original AnnotationExchangeUnifiedDocumentsLedger is unchanged and its shared-authority selection remains fail-closed. The currently admitted first-release SDK does not gain the newer managed workspace API from this source change. Coherent genuine provider exports and independently coordinated SDK qualification are still required before activation; active Anytype/Hanlin producer work has not been altered.

## Reproduction and evidence

The complete paired driver is Tests/HQ/annotations/NotebookSourceWindowControls.py. It reads the committed original runner and source at ade5, verifies the prior source-input manifest, preserves each attempt in a fresh output directory, compiles the whole host and original mapping source, and stores full command/output/result/input hashes.

Run on the recorded Apple toolchain with the original input files present:

    python3.12 Tests/HQ/annotations/NotebookSourceWindowControls.py \
      --repo /path/to/checkout --output /fresh/output/baseline --mode baseline
    python3.12 Tests/HQ/annotations/NotebookSourceWindowControls.py \
      --repo /path/to/checkout --output /fresh/output/candidate --mode candidate

RAW-PAIR.tar.gz contains the complete raw logs, executed generated Controls.swift, fixture boundaries, captured original/candidate source, input manifests, results, compiled control executables/modules and source/publication receipts. Compiler module caches are regenerable intermediates and are excluded from the evidence archive; their original paths remain untouched at packaging time. RAW-PAIR-MANIFEST.json lists every included member's exact size and hash, verified through decompression.

Original run root:
 /Users/m1/builds/otz-documents-scoped-borrow-05536079/build/source-window-pair01

## Remaining acceptance

UD-G4 task1221057624104943 and UD-G5 task1221057322526987 remain open. This delivery advances the host source/lifetime portion only. Actual coherent SDK admission, genuine shared account/workspace/document authority, a real mounting host, editor switching/draft preservation and native product acceptance remain separate required gates. First-release build ownership stays with BUILD; the source remains on its own next-wave branch.


## Independent source review

ROOT reviewed the exact source and original executed evidence and accepted only the isolated source/component scope. The immutable decision and explicit remaining native/product limitations are retained in INDEPENDENT-ROOT-REVIEW.json (SHA-256 1b620979a7ea518100fb948d1d693f87104ae7b5aa223cbf6647361d4a1678fe). No implementation or test bytes changed for this evidence-only checkpoint.
