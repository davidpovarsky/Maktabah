# Genuine native system surface acceptance

These tests enter installed system surfaces and use the original app owners.
They add no bootstrap bypass, provider, renderer, note database, mutable selection
seam or direct `AppIntent.perform()` call. Preparation and SDK qualification are
separate from actual native acceptance.

## Source and membership

Original test preparation began at `9c0e8413b7247cbdc1c3a72adb11c4bb33e7bd40`.
The phase producer/gate task starts from cumulative source
`6ace315b2d33a640e322146fdf275aefb80d0470` in the isolated
`codex/system-runtime-gates-20261130` branch. See `PHASE_GATE_OWNERSHIP.md`.

The existing synchronized UI-test group owns the five `SystemIntegration*.swift`
files. The existing native-test group owns the new
`SystemIntegrationRuntimeInputTests.swift`, which imports the real application
module and runs inside its original host. No duplicate explicit memberships
are needed. The UI target separately includes these unchanged originals once:

- `Source/LibraryBackend/LibraryBackendModels.swift`
- `Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift`

They provide the original stable locator and directional projection. The UI
tests do not import the application module. The standalone SQL oracle also
compiles unchanged `Source/Otzaria/Core/String+OtzariaText.swift`. SDK preparation
uses the actual original `MaktabahUITestBase.swift`, never a substitute.

## Phase selection

`selected-methods.json` names exact declared methods, minimum phase, backend and
allowance. Every required invocation must run with zero skips.

| Phase | Additional cumulative UI invocations | Actual observation |
| --- | ---: | --- |
| R2 | 6 | Find → scoped search → read and invalid read, separately for all three engines, using actual system dispatch with the containing app terminated |
| R3 | 9 | Adds Safari → native Action → original source → explicit copy → genuine system paste into Safari, for all three engines |
| R4 | 15 | Adds actual Spotlight long-press preview/book open and exact original category/descendant open for all three engines |
| R5 | 29 | Adds five Otzaria Share/editor journeys and background note, invalid-note and favorite actions for all three engines |
| R6 | 37 | Adds original Hanlin completion with the app terminated for all three engines, plus incomplete/limited/natural-deadline responses, unavailable/disabled connections, native compact Stop, retained-answer snippet toggle and native user cancellation |

The five Share journeys cover durable note/tags and the same original app row,
editor/extension cancellation, oversized-note error and one successful retry,
real later repeated RTL selection, and the original favorite/history owner.
The invalid-read case is independent of later write intents. A missing backend
stays an explicit failure; passing Otzaria does not qualify embedded Sefaria.

The repeated-selection case tries a bounded set of native long presses inside
the actual source element, optionally beginning at a previously observed point.
Every accepted range comes only from the passive DEBUG witness on the existing
badge (product `5889261df53233546cafbd2fab01357b4c2becc4`). Unhelpful selections
are cleared through the visible original button. The case fails if it never
selects a later exact repeated RTL occurrence. It never injects a range.

Hebrew source coverage is not Arabic source coverage. Authored notes additionally
contain Arabic, combining marks, bidi text and a surrogate-pair/emoji sequence.
The original SQLite witness verifies exact bytes, source digest, UTF-16 range,
record, receipt and tags through a read-only transaction over the real WAL.
Favorites are restored through public system actions, never by editing storage.

## Genuine build and installation prerequisites

Use the original workflows `otzaria-final-native-push.yml` and
`otzaria-final-release-push.yml`, the original product handoff and the single
native build lane. Required inputs are a complete simulator app with the phase's
real extensions, original UI runner and hosted native test bundle, source-bound
`.xctestrun` files, the SDK-matched owned iPad and original runtime source admission.
Unsigned arm64 extension builds do not establish simulator or OS execution.

The R1 producer `runtime27-hosted-source-inputs.py` supplies the actual hosted
native build. Its earlier disposable simulator is deleted; its corpus receipt
cannot stand in for a current installation. This controller instead uses the
production release worker's already-owned device and actual full-v40 installer
report. It hashes that live 4,355,063,808-byte database once and requires the
original SHA and 8,259-book identity. It never builds a second app or replaces
the database.

The hosted test independently exports catalog, work, navigation, first section
and real global search through the original registered coordinator/providers.
It does not invoke App Intents, the background facade or Spotlight. Otzaria's
actual original book record supplies its stable path; numeric aliases are proved
through the original resolver with the raw source/search identities retained.
The original lexical/index owners validate or install the matching production
search artifact. No mini-corpus count is substituted. Its manifest is captured
under the original read-lock order, with fresh engine validation outside those
locks. Embedded Sefaria requires original host/catalog readiness, separate
search readiness, and before/after original RPC resource-epoch fences.

Only the actual original hit's locator/version/language are used to identify
the source row in Share. Embedded's documented source tuple differs from the
coordinator's delimiter-based hit ID; the independent exporter preserves that
transport distinction. Exact original rendered bytes and receiving locator are
still required after tapping the source row.

For R4/R5, the hosted test reads the original unfiltered native tree planner for
category paths and scoped accessibility identities. It never persists ephemeral
scope UUIDs or reads the Spotlight projection to create expectations. Spotlight
labels independently combine original title and original localized backend name.
Exact receiving locators and category paths remain mandatory.

## Hebrew and RTL evidence

The actual owned simulator runs `he` / `he_IL`. Global language preferences are
captured, set before cold extension launch, read back and restored in cleanup.
An app launch argument alone does not establish another process's language or
profile. Cold extensions use the genuine production profile.

Source-derived labels must match compiled Hebrew resources in the actual
admitted app and extension bundles. The final gate independently checks every
shipping SystemIntegration, Annotation and InfoPlist table required by the phase,
plus the original app labels used by the journeys. Share/Action assert actual
translated controls and right-to-left row geometry. The explicit Hebrew iOS 27
system-label contract has no English fallback or arbitrary first-match tap.

## Execute in the existing production lane

The original `run-faithful-production-release.py` invokes the following only
when shipping system targets exist, after its real full-v40 Debug installation
and before its original same-container Release upgrade:

```sh
python3 Tests/HQ/system-integration/runtime/run_phase.py \
  --repo /absolute/frozen/repository --simulator ACTUAL_PRODUCTION_WORKER_UDID \
  --installation-report /absolute/build/artifacts/production-native-fixture-install.json
```

The actual Git revision must equal the original `EXPECTED_CHECKOUT_SHA`.
The controller admits original transferred products, exact generated native/UI
test runs, installed images/resources, SDK/runtime, language and corpus before
executing. It creates no simulator, app build, provider or store. Each temporary
native test-run projection belongs to the invocation and is removed only when
its bytes are unchanged; original product custody is rechecked afterward.

Each UI selector runs through the unchanged original
`production-study-v40-ui.py.run_original_case(...)` route. This executes exact
`xcodebuild test-without-building` / `-only-testing`, uses the existing allowance,
disables parallel simulator execution, and preserves the current installation.
It retains the native log and xcresult and applies the original zero-skip,
declaration/execution and attachment-export checks. Hosted input production
uses the original native test target and strict hosted verifier separately.

The orchestration cap adds the original focused runner's existing bounds; it
does not change a test's 240/300-second execution allowance. The shared policy
counts each original UI host overhead (600 seconds), verifier (180), attachment
export (300), three original input exports (2100 + 300 each), and 1800 seconds
for shared setup/cleanup. The resulting additional caps are 16,920 / 20,880 /
28,980 / 47,640 / 59,280 seconds for R2 / R3 / R4 / R5 / R6. R6 adds eight
300-second invocations and 600 seconds of transport setup/cleanup within the
unchanged policy. These are conservative summed
maximum bounds, not observed or predicted run times. The existing production
driver retains its separate 7200 seconds; root must give each later-phase
workflow a matching job envelope including source restoration and uploads.

Evidence is retained in `build/artifacts/system-surfaces/`: exact admission,
compiled Hebrew tables, all three original exports and hosted raw results,
per-case runtime inputs, UI raw results, screenshots/hierarchies and actual OS
executable-path samples. The independent final phase gate reruns the original
verifiers and requires every expected phase/backend case. Missing, stale,
failed, skipped or blocked invocations cannot pass.

Optional MP4 recordings belong to the unchanged
`runtime27-release-production-captures` artifact. Their metadata is retained
for review, but the final gate does not require files that the main evidence
upload deliberately excludes. All nonvideo captures and raw native evidence
remain required and hash checked.

All original **134 UI cases plus two separate oracle executions** remain
required. Main-only R1 is unchanged. The additional system result does not claim
full release acceptance. OS and XCUIApplication samples supplement actual system
dispatch; they are not a continuous process-lifetime trace.

## Foreign input and optional independent SQL cross-check

The controller owns a small loopback `foreign_host.py` process. Its ordinary
Hebrew Safari page contains authored notes and normal DOM selection. Safari's
native activity sheet and original preprocessing extension supply shared input.
The returned-source textarea receives a real paste after explicit Copy Source.
It contains no replacement app catalog or renderer.

For an independent bounded SQL cross-check of an already exported Otzaria row,
`prepare_runtime_input.py` reuses the original zstd decoder and text policy:

```sh
python3 Tests/HQ/system-integration/runtime/prepare_runtime_input.py \
  --repo /absolute/frozen/repository --source-revision FULL_ACTUAL_COMMIT \
  --database /absolute/owned/simulator/Otzaria/seforim.db \
  --database-identity /absolute/original/whole-file-admission.json \
  --installation-report /absolute/original/production-native-fixture-install.json \
  --simulator ACTUAL_OWNED_UDID \
  --shared-user-data-root /absolute/owned/group/SystemUserData/v1 \
  --host-receipt /absolute/owned/run/foreign-host.json \
  --original-owner-input /absolute/owned/run/original-otzaria/original-input.json \
  --language-contract /absolute/owned/run/language.json --phase R5 \
  --book-id ACTUAL_BOOK_ID --line-index ACTUAL_LINE_INDEX \
  --search-query 'An actual original-source phrase' \
  --output-directory /absolute/owned/run/source-input
```

These placeholders are not admitted fixtures. The original owner supplies the
canonical key; the SQL id never manufactures `book:<id>`. Converted SQL text
must agree with the original provider text. The helper reports preparation only
and does not launch the app. Optional Spotlight input must come from the genuine
original category exporter, with `sourceLabel`, original paths, bounded reader
locator and excluded root identities. It must not be copied from actual system
results or treat opening the library root as a successful category route.

## Proof boundaries

Apple's public `AppIntentsTesting` resolves the actual installed metadata by
bundle ID, chains returned entities and dispatches `AnyAppIntent.run()` through
the system. The tests do not call `perform()` or import the app. Public app state
is sampled before, during and after dispatch; starting the containing app fails.
This is not a claim that the Shortcuts app's own UI was exercised.

Primary Apple references:

- <https://developer.apple.com/documentation/AppIntentsTesting>
- <https://developer.apple.com/documentation/appintentstesting/testing-your-app-intents-code>
- <https://developer.apple.com/documentation/appintentstesting/anyappintent/run()>
- <https://developer.apple.com/videos/play/wwdc2026/295/>

The actual Xcode 27 SDK marks those testing APIs iOS 27.0. This does not change
the product's supported minimum OS. Other OS versions need their genuine
appropriate system entry point.

At this preparation checkpoint native system executions remain **zero**.
The first real run must observe the native accessibility hierarchy and retain
failures if the actual OS exposes controls differently. The two Spotlight tests
cover a genuine receiving single window. Two-window isolation still requires the
real OS New Window path and original receiving-scene evidence; no synthetic
scene or result is created here. Real provider interruption/cancellation and
additional offline failure experiences remain explicit later native observations.

Notes/receipts stay in the explicitly owned simulator for evidence. The tests
never clear a user's database or create an alternate store. The original worker
reclaims its own device only after retaining the native outputs.
