# Native system-surface acceptance

## Frozen starting point and ownership

- Worktree: `C:\Users\DAVID\Code\Maktabah-system-runtime-20261130`.
- Branch: `codex/system-runtime-20261130`.
- Base: `9c0e8413b7247cbdc1c3a72adb11c4bb33e7bd40`.
- Maintained upstream HEAD, rechecked before edits:
  `4203de5fd77beb119e5826e039be1a61325f7be0`.
- Merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
- The initial task tree was clean. This task adds only downstream test files:
  `Tests/HQ/system-integration/runtime/**` and
  `Maktabah-iOSUITests/SystemIntegration*.swift`.
- Root owns product seams, PBX and the integration source. The source agent owns
  the existing native dependency/build lane. No additional full build is started.

## Target and test plan

| Priority | Actual entry | Required observation |
| --- | --- | --- |
| 1 | Safari's native Share sheet → Action extension | Real original catalog/search and source text; returned text delivered to the host; containing app stays closed |
| 1 | Safari's native Share sheet → Share extension | Original source selection → original annotation sheet → durable original row/tags → original app displays that same note |
| 1 | Share reader selection and favorite | UTF-16/bidi/repeated-occurrence identity, original note validation/retry and cancellation, original favorite publication/reload |
| 2 | Apple's AppIntentsTesting OS dispatch; later Shortcuts UI | Actual native App Intent invocation with the containing app terminated, useful original-source output, no app-window activation |
| 2 | SpringBoard Spotlight | Actual indexed item discovery, native long-press preview, exact book/category open and receiving-window behavior |

1. Reuse original XCTest helpers, source installers/oracles, native product
   handoffs and zero-skip verification. Record any required app-only observation
   seam before asking root to add it; tests do not replace original owners.
2. Implement runnable XCTest journeys and bounded read-only persistence/oracle
   checks. Keep exact selected methods and source/product/input hashes with the
   run. Test failures and missing native prerequisites never become passes.
3. Once genuine compatible products exist, execute focused cases through the
   existing native lane and retain the original xcresult, screenshots/hierarchies
   and exact database/favorite evidence. Do not call an intent's `perform()` and
   label it OS background acceptance.
4. Report each executed result separately. Prepare the remaining native cases
   concretely while builds run; no second always-blocked build wrapper is added.

## Original workflow and profile facts

The existing entry points are `otzaria-final-native-push.yml`,
`otzaria-final-release-push.yml`, `run-faithful-ipad-matrix.py`, and
`runtime27-release-stages.py`. The original installer is
`prepare-faithful-ipad-fixtures.py`; it invokes the app's native installer and
validates its source/profile/hash report. The original UI declaration/result
verifier is `verify-faithful-xctest.py`; raw zero-skip xcresult verification is
also retained at execution.

Original `OtzariaDataProfileRegistry` resolves launch arguments/environment/
Bundle per process and defaults to production. An argument passed only to the
containing app does not select miniTest10 inside a system-launched extension.
Cross-process acceptance therefore uses a genuine admitted production install,
or a separately proven matching original Bundle profile for every product.

At task intake there is no complete R2–R5 app/test product or admitted runtime
corpus. The source agent's R2 compile is real but its in-progress `.appex` wrapper
is not an executable handoff. No runtime acceptance has been executed yet.

## Prepared source and actual qualification

Implemented five new UI-test files and twelve concrete source-declared cases.
They operate through Safari's native activity sheet, Apple's public installed
App Intents metadata dispatch, and SpringBoard's actual search/preview UI.
The persistence witness opens only the original published annotation database
with SQLite READONLY, observes its live WAL through a read transaction, and
reads the original qualified favorites file. It has no data mutation path.

Root approved and implemented only a passive DEBUG selection witness on the
existing selected-text badge. Product commit
`5889261df53233546cafbd2fab01357b4c2becc4` supplies v1 JSON with canonical locator,
raw UTF-16 range, text mode and exact full/selected UTF-8 SHA256. It supplies no
setter. The repeated-selection test requires an actually later repeated RTL
occurrence and compares the original projected range/context in the stored row.

Actual Mac qualification used Xcode 27.0 (27A266a), the iPhoneSimulator27.0 SDK,
Swift 6 and target arm64-apple-ios27.0-simulator. All five new files plus the
unchanged original UI test base and two unchanged Foundation helpers typecheck.
There are no new-source warnings; the original base emits 56 existing warnings
under this standalone invocation. Four original Git blob identities were
verified after exact transfer. This does not qualify a linked native test app.

The small host oracle compiled against the real original model, text policy,
Otzaria plain-text conversion and directional projection. Three conversion
cases preserved source/translation behavior and exact Hebrew/Arabic, combining
mark, surrogate-pair/emoji and bidi-control bytes. The foreign-host helper
served two actual loopback HTTP cases; normal input was 137 UTF-8 bytes and the
oversized retry input 72,138 bytes, within the real shared-input bound and over
the original note-save limit. Python syntax and all twelve selected method
declarations were checked. These are preparation checks, not native UI results.

The original production focused runner was confirmed by the release owner:
`production-study-v40-ui.py.run_original_case` preserves the current production
installation, consumes the actual xctestrun, and applies the original zero-skip,
declaration/result and attachment-export checks. No additional build runner or
always-blocked wrapper was introduced. Instructions are in this directory's
README; exact selectors and per-case allowances are in selected-methods.json.

Native tests executed at this checkpoint: **0**. Complete app/extension products,
the original runtime corpus admission, actual system hierarchy observation,
two-window receiving-scene evidence and additional backend resource runs remain
with the shared genuine native lane. No result from R1/R2 component tests is
relabeled as R3/R4/R5 system UI acceptance.

## Phase producer and gate follow-up — 2026-11-30

Root assigned a new isolated branch/worktree `codex/system-runtime-gates-20261130`
from cumulative `6ace315b2d33a640e322146fdf275aefb80d0470`. The original runtime
preparation history above remains a historical checkpoint. Current ownership is
in `PHASE_GATE_OWNERSHIP.md`.

The existing full production release worker now conditionally invokes one
focused controller after its genuine Debug corpus installation and before its
original Release upgrade. The controller consumes the original transferred
app/UI products plus the real R1 hosted-test build; it adds no build or simulator.
The additive hosted test obtains all three backends through original owners,
including real search readiness and full production index provenance. It does
not derive expected content from an Intent, Spotlight or the background facade.

Independent review found and corrected a real identity assumption in preparation:
Otzaria catalog work keys normally use original file paths, while old search
results exposed numeric aliases. The producer retains both raw identities and
proves them through the original resolver with `expectedBookId: 0`, followed by
an exact ID/line comparison. The source agent separately fixes the production
adapter. Strict ActionCore catalog/scope validation and exact Intent identities
remain unchanged. Embedded's structured search-hit ID is derived solely from
its observed original locator/version/language tuple; its coordinator ID has a
different delimiter representation.

Read/write negative cases are split. Phase selections are 6/9/15/29 cumulative
real UI invocations for R2/R3/R4/R5 respectively. Core read/search, Action and
Spotlight paths require all three engines; later phases cannot satisfy earlier
missing backend work. Source-qualified Spotlight metadata is a separate reviewed
product correction (`f41980750`), with exact evidence (`84c538ea3`); all 16 original
projection/SQLite/reconciliation control groups passed on the Mac. CoreSpotlight
metadata APIs typecheck on the actual Apple SDK. That proof is not OS preview or
dispatch acceptance.

The controller admits exact installed images, source, live v40 corpus and actual
compiled Hebrew resources. UI journeys read exact catalog-derived labels and
observe native RTL geometry; English fallback is absent. Selection uses bounded
real gestures and the passive original range witness. The final gate reruns the
unchanged strict native/UI verifiers and rejects missing/duplicate cases, wrong
backend/phase/language/source, changed evidence, failed/skipped raw results and
unrestored simulator language preferences. Original 134+2 release gates remain.

Fourteen portable policy control groups passed locally, including real loopback
Unicode/oversized/Hebrew HTTP documents. Synthetic verifier fixtures are temporary
adversarial controls only, never retained as native execution evidence. The
updated eight-file original UI closure passed actual iOS 27 SDK typechecking
in 22.50 seconds, with no new diagnostics and 56 pre-existing original-base
warnings. The first standalone attempt omitted Xcode's XCTest Swift overlay
search path and failed only on original XCTest assertions; both attempts are
retained. Original source was not changed to repair that invocation. The new
hosted producer passes syntax parsing; full qualification requires the genuine
Maktabah module and hosted native target.

Independent release review confirmed the actual hosted receipt and xctestrun
handoff shapes. It identified two orchestration defects before execution:
additional phase work shared the original production deadline, and optional
MP4 files would be absent from the main final-gate artifact. The fixed policy
adds the existing native bounds to the untouched original production budget,
and mandatory evidence excludes optional recordings retained separately. Root
owns the corresponding later-phase workflow job envelope. Native system
surface executions at this preparation checkpoint remain **0**.
