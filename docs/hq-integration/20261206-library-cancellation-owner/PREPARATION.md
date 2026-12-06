# Library installation cancellation ownership — prepared source

## Product gap and scope

Bootstrap previously cancelled process-wide managed-DB preparation and both optional search services, even when this scene had no admitted installation. Settings also cancelled the adapter's process-wide preparation in addition to its own parent task. The unchanged original adapter already forwards parent cancellation to the child captured by that exact invocation. A stale/never-admitted caller therefore could cancel a different owner through the redundant global path.

Settings progress was admitted using only isInstalling, allowing a retained callback from a previous failure/cancellation to target a later retry. Bootstrap's UUID protected retries/cancellation but did not retire at terminal success/failure, allowing queued progress to replace its terminal state.

Only these product paths change:
- Source/UI/iOS/Managers/BootstrapManager.swift: cancel its own Task, reject already-cancelled work before adapter admission, retire its existing generation on owned terminal paths, and avoid clearing a newer task.
- Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift: cancel its own Task, reject before resource admission, and bind queued progress to one install generation retired on cancellation/completion.

The original adapter, installation policy, manifest validation, exclusive-resource update body, selected-source checks and non-cancellable promotion/activation/rollback are unchanged.

## Source and ownership

Base: 7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f.
Branch: otz/library-cancellation-owner-e4c21e0a.
Mac2 workspace: /Users/m1/builds/otz-library-cancellation-e4c21e0a/source.

Fresh target scans found no dirty target paths in 51 Mac1 and 55 Mac2 roots. Twelve historical Mac1 roots emitted missing-alternate/tree errors; those are preserved and not treated as proof of inactivity. Root explicitly reserved the two paths and the current sibling owners confirmed disjoint scopes. Two foreign Hanlin frontends were observed on Mac1 at 21:03; this is not native admission.

Actual upstream https://github.com/bismillah-100/Maktabah main was checked through git ls-remote and remains 4203de5fd77beb119e5826e039be1a61325f7be0. Bootstrap is an upstream-owned file containing an existing downstream managed-download integration seam; the task changes only that narrow lifetime hook. The upstream core downloader path is untouched. Settings is downstream-owned and absent from that upstream tree. This shallow checkout cannot establish a merge base; the failed lookup is retained rather than inferred.

## New component controls — not executed yet

The prepared pair has 25 new cases: thirteen expected baseline failures and twelve positive boundaries. It compiles complete baseline/candidate Bootstrap and Settings files, the whole unchanged original adapter, whole original download models and update policy, and the exact original progress/BackendID declarations. Original exclusive-resource update and Preparation declarations are extracted byte-for-byte into explicit test host boundaries.

Only read accessors for private Task handles are appended to the complete caller files. The test fixture supplies explicit controlled network, storage, engine and remaining app-host ports. Original manifest decoding and update policy execute against a tiny owned fixture directory. These boundaries do not establish SQL, real installer, FFI, actual iOS view/navigation, signed App Group or full-app acceptance.

Cases cover foreign DB/corpus owner preservation, pre-admission cancellation, own-child draining, old progress after cancellation/retry/terminal completion, valid current Hebrew progress, selected-source rejection before admission/promotion, and both database/paired publication after the original cancellation window closes. Candidate execution must be held if baseline expectations are unexplained.

Previously accepted original downloader, recovery-owner, update-policy, full-v40, engine, G4/G5, menu and Study suites are not replayed. A fresh original disk/4-GiB OS/live-peer/RAM admission and checked ps-comm compiler inventory are required before native compilation. The old R03 invalid pgrep limitation is not reused.

## Preparation custody

The first fresh sparse checkout retained the initialized index but had missing selected working files. The status guard stopped before product changes. Its full failure and diagnosis are retained outside the repository under evidence/PREPARATION-01-FAILED.json. Only the new owned worktree's exact HEAD-selected paths were materialized, restoring a clean baseline before edits.

Acceptance remains open until actual component receipts and the original full-app/UI gates are supplied.
