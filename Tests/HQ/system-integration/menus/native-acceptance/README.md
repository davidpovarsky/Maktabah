# R1 native menu and Study acceptance

## Scope and state

The application menu module uses original scene-owned navigation, the unified
BackendCoordinator catalog, and the current original ReaderViewModel TOC.
The new acceptance sources are registered by the existing synchronized XCTest
target folders. No project-file change is needed for these test files.

This checkpoint contains four app-hosted menu cases and four visible system-menu
UI cases. Hosted tests observe the real application and its production deferred
closures; they do not establish system menu presentation. Visible tests require
actual menu-bar/menu-item accessibility elements and fail if the OS does not
expose them. Neither lane uses a synthetic UIWindow or a substitute provider.

**Native execution and TestFlight delivery are not established here.**
STATUS.json and the retained per-run receipts distinguish each evidence scope.
The actual Apple SDK signature checks used narrow application contracts and are
syntax evidence only. The older optional-selector failure is retained beside
the corrected native signature result.

## Exact original TOC acceptance correction

This test-only correction starts from `ec8a92f5f74d05ce8ac4a17ad8932df66f8e6744`
on the isolated `codex/system-menu-toc-acceptance-20261130` branch. Both existing
test files and this scope note are downstream-owned; the test files originate
in `6f8f7500247e3fba240a6e9bb967e14b6547e1c6`. No application, provider,
renderer, localization, target membership, or selector list changes are made.
The live upstream HEAD remains `4203de5fd77beb119e5826e039be1a61325f7be0`;
the task base's merge base with it is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.

The hosted TOC case now compares every original heading and action, by complete
index path and original localized title, for **both** real readers. Duplicate,
missing, stale, or extra elements fail. It retains the existing retired-reader
lease assertion. A nonempty second TOC is no longer sufficient.

The existing visible TOC case uses an actual original TOC row to observe its
exact backend/work/position locator, selects a different original section, then
clicks the genuine system-menu section action and requires the exact observed
locator. This runs for the first book, second book, and return to the first tab.
Observed original disclosure controls are expanded when needed to expose two
real section rows. Native range submenus and observed original parent headings
may then be browsed to find a section. Matching one shared heading only discovers a candidate;
it cannot pass navigation acceptance. Ambiguous controls, missing native menus,
or an inability to establish two distinct original locations fail. Each step
retains the original row identity, actual menu path, before/expected/actual
locators, hierarchy, and screenshot. No locator is guessed or injected.

Both complete changed test files passed the actual Xcode 27.0 (27A266a) iOS
Simulator 27 SDK signature check with Swift 6 and no diagnostics. This reuses
the already explicit application-contract boundaries from the earlier menu
signature gate, including its contract Maktabah module; it is **not** a build
of the original application or native XCTest execution. The source hashes,
commands, boundaries, and raw logs are retained at
`/Users/m1/builds/Maktabah-ec8a92f5-menu-toc-acceptance-qualification/RESULT.json`.
All four hosted and four visible native cases remain **NOT_RUN** pending the
genuine app/test products and original fixture admission. Existing selectors
and release gates are unchanged.

## Required menu behavior

| Lane | Required behavior |
| --- | --- |
| Hosted | Every original catalog node/work survives production lazy expansion and ranges. |
| Hosted | The current original reader's complete TOC rebuilds, and a retired tab lease cannot execute. |
| Hosted | Two OS-created scenes retain distinct original managers; responder commands affect only the focused scene. |
| Hosted | Reader/tab commands disable without a reader and recover after an actual work opens. |
| Visible UI | The real OS menu browses the book hierarchy and opens an independently selected non-first work. |
| Visible UI | Original TOC labels and navigation follow the selected real tab. |
| Visible UI | Hebrew labels, visible bounds, keyboard commands and disabled states are observed. |
| Visible UI | The New window command creates actual OS windows, with focus-specific tab/reader behavior. |

New window uses the public scene activation API and validates the actual
UIApplication.supportsMultipleScenes property. A missing multiple-scene
capability is a runtime failure to investigate, not a reason to manufacture windows.

Run hosted tests only in an owned iPad Simulator. Put
-studyWorkspaceTestingNamespace followed by a fresh UUID in the actual host
target's xctestrun CommandLineArguments before application bootstrap.
Put OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE=1 in its EnvironmentVariables.
UITargetAppCommandLineArguments is a separate UI-test key and does not configure
the hosted application. Keep normal original bootstrap and real data.

## Cumulative UI selection

All old selectors remain in their original order; both prototype oracles remain separate.

| Configuration | Previous UI | Current UI |
| --- | ---: | ---: |
| iPad 11 | 63 | 80 |
| iPad 13 | 34 | 34 |
| Largest text | 1 | 1 |
| iPhone | 15 | 18 |
| Production Release | 1 | 1 |
| Total | 114 | 134 |

Additions are four menu cases, thirteen StudyLayout iPad cases and three
StudyLayout iPhone cases. The distinct original full-v40 production phases,
offline ordering and PERF01–03 prerequisites remain separate requirements.
This selection does not establish their execution or acceptance.

## Original Study source inputs

The producer separates responsibilities:

- study_layout_source_contract.py checks bounds, source reuse and independent text/identity witnesses.
- study_layout_embedded_oracle.py derives only from original resident RPC responses, fences and paired-language proofs.
- study-layout-source-oracle.py seals, verifies source/resource identity and delivers inputs to the original UI runner.

The retained two-provider partial manifest SHA256 is
16dd91e196e44a39420978b580c0e375ec14a51acc6966c1ced385aad4f0824d.
All twenty-three retained files, including that manifest, were byte-verified
against the current provider/test Git objects. These are source observations.

    python3 Scripts/CI/study-layout-source-oracle.py audit-original-pack \
      --partial /absolute/original-pack/partial-original-provider-cases-extended-native.json

Embedded data must come from the existing hosted case
StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle
on the rebuilt original app and Expo/Hermes runtime. Retain RESULT.json and all
eleven request/response/result triples. Another provider, changed epochs,
nonpassing fences or missing original documents fail the producer.

The canonical UI zero-skip verifier deliberately rejects Unit test bundles and
is unchanged. Use the distinct hosted verifier:

    python3 Scripts/CI/verify-hosted-native-xctest.py \
      --xcresult /absolute/hosted.xcresult --log /absolute/hosted.log \
      --required-case StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle \
      --expected-device ACTUAL_OWNED_SIMULATOR_UUID \
      --out /absolute/capture-context/hosted-zero-skip.json

It retains and reverifies the raw summary, test tree and native log, exact Unit
bundle, names, actual device/OS, counts and zero skips. It grants no UI acceptance.

The immutable context JSON contains:

- kind ORIGINAL_HOSTED_EMBEDDED_SOURCE_OBSERVATION;
- actual source_sha and provider_objects from the compiled source;
- the exact test_case above and bundle_id com.davidpovarsky.chavrusatext;
- main_jsbundle_sha256 measured from the actual test-host app;
- native_ui_acceptance set to false;
- native_zero_skip_verification and hosted_build_receipt FileWitness objects,
  each with a flat relativePath, actual bytes and SHA256.

The native verification is recomputed from retained raw evidence. All provider
objects must equal current R1 source; UI delivery also checks the captured JS
hash against the actual original Debug build. Do not enter anticipated values.

After the real inputs exist:

    python3 Scripts/CI/study-layout-source-oracle.py seal \
      --partial /absolute/original-pack/partial-original-provider-cases-extended-native.json \
      --embedded /absolute/actual-resident-RPC-capture \
      --capture-context /absolute/capture-context/context.json \
      --output build/study-layout-source-oracle

The output directory must be new. The producer preserves both retained provider
cases, independently derives Embedded, then the runner copies only these
source-input files to its owned Simulator Documents directory. It never seeds
app databases, annotations, accounts or engine responses.

If the original Rashi chapter capture contains nested arrays, preserve that
actual failure. The producer does not flatten arrays or invent refs. Obtain
original verse-level sections through proven navigation before updating the
source-qualified capture.

## Evidence boundaries

Ten portable controls cover scope mixing, wrong devices/OS, missing/duplicate
cases, failures/skips, build-only logs, changed hashes, non-flat paths, legacy
relabeling and original null/expanded-anchor semantics. Their fixtures are
parser controls only.

The source gate, genuine SDK qualification, all original native/production
gates, owner signatures, signing and TestFlight processing must still pass on
the exact final candidate. Source packs and signature/parser checks do not
substitute for those results.
