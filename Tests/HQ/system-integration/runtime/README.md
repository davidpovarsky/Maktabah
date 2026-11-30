# Genuine native system-surface acceptance

These tests drive the installed system surfaces and the original app owners.
They add no app bootstrap bypass, provider, renderer, note database, mutable
selection seam, or direct `AppIntent.perform()` call. Preparation and SDK
qualification are explicitly separate from actual native acceptance.

## Sources and membership

The task branch starts at `9c0e8413b7247cbdc1c3a72adb11c4bb33e7bd40`.
The passive selection witness required by the repeated-selection case landed
in product commit `5889261df53233546cafbd2fab01357b4c2becc4`.

The existing `Maktabah-iOSUITests` synchronized source group automatically owns
the five new `SystemIntegration*.swift` files. The existing explicit UI-test
Sources phase is empty at the starting revision. Add these two unchanged
Foundation-only originals to that UI-test target, once each:

- `Source/LibraryBackend/LibraryBackendModels.swift`
- `Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift`

They provide the actual stable locator and exact directional projection used
by the reader. The test target does not import the application module. The
small host oracle additionally compiles unchanged
`Source/Otzaria/Core/String+OtzariaText.swift`. The SDK qualification checks the
real original `MaktabahUITestBase.swift`; it does not replace it with a stub.

## Registered journeys

`selected-methods.json` contains exact source-declared selectors and their
minimum product phase. Every selected method must run and pass with zero skips.

| Phase | Journey | Required actual observation |
| --- | --- | --- |
| R2 | System find → scoped search → read | Actual App Intents metadata dispatch; exact independent original-source output; containing app remains terminated |
| R3 | Safari → native Action → original source → Copy Source | Actual extension presentation, original renderer, system clipboard paste into the foreign Safari textarea; containing app stays terminated |
| R4 | SpringBoard result long press → Quick Look → cold book open | Real OS-hosted preview with original source; real searchable-item continuation into the original bounded reader |
| R4 | SpringBoard category → exact scoped original tree | Original category and its independent descendant; excluded root siblings remain absent |
| R5 | Safari → native Share → original editor → Save | Authored Unicode note and tags, one durable original row/receipt, same original app annotation editor/tag state |
| R5 | Original editor cancel, then extension cancel | No annotation/receipt mutation; Safari remains the host |
| R5 | Oversized note save → original error → edit and retry | Original editor survives the failed transaction; exactly one valid row/receipt on retry |
| R5 | Real later repeated RTL selection → original editor | Actual passive UTF-16 selection witness, full raw source digest, exact projected range/context in the original SQLite row |
| R5 | Native Share favorite | Same original qualified store, original favorite card, same source-qualified reader location |
| R5 | Background note and favorite mutations | Actual OS dispatch, useful durable original result, no containing-app activation |
| R5 | Invalid system entity and invalid note | Actual OS errors, no original annotation/receipt mutation |

The repeated-selection case deliberately fails if the chosen word is not
repeated, or if the selected occurrence is the first one. Choose an actual
original source paragraph and a normalized long-press point observed on the
real rendered paragraph. The test reads the native selection; it never supplies
a range to the product. Record which actual script/backend was exercised.
Hebrew coverage is not Arabic coverage, and one source is not all three engines.

## Required native handoff

Use the original native/release workflows and the single owned build lane:
`otzaria-final-native-push.yml`, `otzaria-final-release-push.yml`, and the
existing source/product/resource handoff. Before executing, the lane must
provide the actual complete app, installed extensions, UI test runner,
source-bound `.xctestrun`, SDK-compatible owned iPad simulator, and original
runtime source admission. An in-progress `.appex` directory is not a product.

For the current input producer, use the genuine full production Otzaria corpus.
The original native installer report and original retained whole-file v40 hash
admission must refer to the same actual installed SQLite file in the exact
simulator. The producer reuses that identity witness; it does not hash a multi-GB
file again or replace the database. It uses the original production oracle's
bounded zstd decoder and bound-parameter SQL, then the original Swift text
policy. It never imports the expected result from the app/extension under test.

Launch arguments/environment are process-local. Passing `miniTest10` only to
the containing app does not select it in an OS-launched extension. A future
mini installation is acceptable only if every genuine product has a matching,
explicitly admitted original Bundle profile. The current preparation does not
claim that. Other backend inputs need their original source producer/resource
receipt; do not relabel an Otzaria oracle for Sefaria or embedded Sefaria.

The current UI journeys use the original English resource labels and an
English system UI on the owned simulator. The real source and authored note
remain Unicode. Product localization resources are unchanged by these tests.

## Prepare foreign input and an independent original source

Start `foreign_host.py` on the Mac in an owned small long-running process:

```sh
python3 Tests/HQ/system-integration/runtime/foreign_host.py \
  --port 0 --receipt /absolute/owned/run/foreign-host.json
```

This is an ordinary foreign Safari page with authored note text. The selection
button uses normal DOM selection. Safari's genuine native Share sheet and the
product's original preprocessing extension supply the selected input. The page
contains no replacement source catalog or app renderer. Its returned-source
textarea receives an actual system paste after the Action extension completes.

After original corpus/owner/product admission, prepare one bounded original
source row. Use a new output directory and real values from the handoff:

```sh
python3 Tests/HQ/system-integration/runtime/prepare_runtime_input.py \
  --repo /absolute/frozen/repository \
  --source-revision FULL_ACTUAL_COMMIT \
  --database /absolute/owned/simulator/Otzaria/seforim.db \
  --database-identity /absolute/original/whole-file-admission.json \
  --installation-report /absolute/original/production-native-fixture-install.json \
  --simulator ACTUAL_OWNED_UDID \
  --shared-user-data-root /absolute/owned/group/SystemUserData/v1 \
  --host-receipt /absolute/owned/run/foreign-host.json \
  --book-id ACTUAL_BOOK_ID --line-index ACTUAL_LINE_INDEX \
  --search-query 'An actual original-source phrase' \
  --output-directory /absolute/owned/run/source-input
```

The placeholder values above are arguments, not an admitted fixture. The
preparer validates the current exact Git source and original file identities,
produces `runtime-input.json` plus provenance, and reports only
`PREPARED_ORIGINAL_SOURCE_INPUT_ONLY`. It does not build or launch the app.

For the repeated-selection case, `--selection-x`/`--selection-y` record the
actual observed normalized long-press point. Without those arguments, the
public native gesture uses the center of the source view; the repeated/later
occurrence assertions still apply. No private accessibility setter is used.

For Spotlight, `--spotlight-oracle` accepts a separately source-derived object
with `bookQuery`, `bookLabel`, `bookOpenedLocator`, `previewText`,
`categoryQuery`, `categoryLabel`, `categoryScopeIdentifier`,
`categoryDescendantIdentifier`, and nonempty `excludedRootIdentifiers`.
Use the original source's bounded first reading unit and original tree
accessibility paths. Do not fill the expected locator from the actual result,
persist the native category scope's temporary UUID, or accept opening the
unscoped library as category success.

## Execute through the original production UI runner

Do not use the matrix runner's default mini installer on an already admitted
production installation. The original focused route is
`Scripts/CI/production-study-v40-ui.py`:

1. Load that original module and call its `load_core()`.
2. Pass the genuine admitted xctestrun, exact owned simulator, one selector
   from `selected-methods.json`, its real allowance, a new case directory, and
   the original environment to `run_original_case(...)`.
3. Set `TEST_RUNNER_SYSTEM_INTEGRATION_RUNTIME_INPUT` to the generated absolute
   input path. The original Xcode test-runner propagation removes the
   `TEST_RUNNER_` prefix, just as it does for existing original oracle inputs.

The original helper executes unchanged `xcodebuild test-without-building`
with one exact `-only-testing` selector and no parallel simulator jobs. It does
not install or bootstrap a replacement corpus. It retains `RUN_ATTEMPT.json`,
the native log and `.xcresult`, then applies the original
`tools/verify_xcresult_zero_skips.py`, the original
`verify-faithful-xctest.py` declaration/execution check, and attachment export.
All are required. Timeouts, absent controls, missing products, skips and failed
assertions stay failures/incomplete attempts.

Retain the original source/product/resource/installed-image handoff alongside
the per-case output. This module does not mint a competing release receipt.
Capture an actual OS process trace during background-intent cases, in addition
to the public `XCUIApplication` state samples attached by the tests. Samples
are labeled as samples, not a complete process-lifetime trace.

## App Intents Testing proof boundary

The existing suite already uses Apple's public `AppIntentsTesting` framework.
It addresses the installed app's real metadata by bundle identifier, chains
returned system entities, and dispatches `AnyAppIntent.run()` out of process.
No app source is imported or called directly. Each action is surrounded by
public app-state observations and a monitor while the async dispatch runs.
If the framework starts the containing app, the test fails its cold-background
claim. A real Shortcuts-app run remains useful experience acceptance; this
suite does not claim that its UI was exercised.

Apple primary references:

- <https://developer.apple.com/documentation/AppIntentsTesting>
- <https://developer.apple.com/documentation/appintentstesting/testing-your-app-intents-code>
- <https://developer.apple.com/documentation/appintentstesting/anyappintent/run()>
- <https://developer.apple.com/videos/play/wwdc2026/295/>

The actual Xcode 27 SDK declares these APIs at iOS 27.0. Testing older supported
product versions requires their appropriate actual system UI path; do not turn
this test framework's availability into a different product minimum OS.

## Evidence still requiring genuine products

At preparation time no complete R2–R5 app/extension/UI-runner handoff exists.
SDK qualification of these files is not native UI acceptance. The first actual
run must confirm the system accessibility hierarchy and adapt a bounded UI
selector if the genuine system exposes a control differently; a source check
is not a substitute for that observation.

The two Spotlight methods cover a real receiving single window. Two-window
isolation still requires the actual OS Window/New Window path and the original
receiving-scene routing receipt. No additional scene or success receipt is
manufactured by this preparation. Real Sefaria/embedded resources, original
offline failures/retry, and interruption during a real active system operation
likewise remain separate native observations until executed.

Every note is uniquely named in the explicitly owned simulator installation.
The tests preserve those actual rows and receipts for verification; they do not
clear a user's database or copy it into an alternate store. Reclaim the owned
acceptance installation only after retaining its native evidence.
