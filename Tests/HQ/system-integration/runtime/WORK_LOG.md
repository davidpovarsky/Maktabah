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
