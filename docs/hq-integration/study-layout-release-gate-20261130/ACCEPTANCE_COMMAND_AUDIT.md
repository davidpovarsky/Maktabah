# Study layout acceptance command audit

Audited read-only against `a97ce0d3d9b16a4c167c5ecc09fa2486564b1021` on the original Mac and Windows source worktree. This is source/command evidence, not native execution or a release claim.

## Frozen inputs

- Source tree: `fb2029be363196850e524c50c686245ce74eac01`.
- UI tree: `824e8528a236dcf4d5487c8c44932f1ba95ddc4f`.
- Native test tree: `c3aff58c23b99052547763335a09cba53334712e`.
- Study UI file: 109715 bytes, SHA256 `786de9137c29b9ad1ae50192df15138605d311b8cc9b445b8a55c4a3f12ee283`.
- Original embedded observer: 14167 bytes, SHA256 `32e9eee750b7d0599fc47f8faf86395a6cd8ce9c9b7a5fe04a432200f072ae44`.
- Actual Apple result available at audit time: 37-file UI typecheck PASS only. Full app, observer, Study16, Release114 and TestFlight remained unexecuted.

## Release enforcement omission

The original `runtime27-release-manifest.json` requires 114 UI executions and two separate prototype oracle executions across five configurations. It contains no Study layout selectors. Passing Release114 therefore does not establish Study16; authoring Study16 alone does not make it a release gate.

Preserve every original configuration, selector and verifier predicate. Add a separately required same-run feature artifact, produced from the admitted original products and independently verified before TestFlight signing. The feature requires all thirteen iPad cases, all three iPhone cases, and the separate original embedded observer. Missing inputs or native evidence must fail this added gate.

## Build and target membership

The UI scheme `Maktabah-iOS` includes only `Maktabah-iOSUITests`. The native observer belongs to the distinct `Maktabah-iOSNativeTests` scheme. Both directories are genuine synchronized target groups with no membership exceptions; the native tests use the original Maktabah host executable. The UI `.xctestrun` cannot execute the native observer.

The first real app route remains:

```sh
python3 Scripts/CI/hq-stage2-focused-apple.py \
  --build-for-testing \
  --derived-data build/unified-study-native-app/DerivedData \
  --simulator-data-profile miniTest10 \
  --original-editor-routes
```

The builder requires a repo-relative `build/...` DerivedData path. Its exact original package directory is `build/SourcePackages`. An absolute path outside that boundary is invalid. The existing prepared-input receipts are not a substitute for the builder's explicit admitted prepared-input manifest/hash contract.

All three original SDK variants must be admitted. `original_editor_hosted_admission.validate_producer_metadata` requires the whole exact producer run to be completed successfully, as well as its exact successful variant job and required steps. A successful Debug job in an unfinished run does not satisfy the original gate.

After genuine app admission, the existing hosted-test projection is:

```sh
python3 Scripts/CI/original-editor-hosted-tests.py prepare \
  --routes build/hq-stage2/original-editor-routes.json \
  --routes-sha256 "$STUDY_ROUTES_SHA256" \
  --evidence build/unified-study-native-app/hosted-test-import
```

Use the original native scheme with the same DerivedData and exact package path, Debug simulator destination, arm64, existing script/bundling/signing settings. Restore the exact generated app project before the next app acceptance route:

```sh
python3 Scripts/CI/original-editor-hosted-tests.py restore \
  --evidence build/unified-study-native-app/hosted-test-import
```

The original build handoff carries the complete `Build/Products`. Its unchanged UI test-run selector matches `Maktabah-iOS_iphonesimulator*-arm64.xctestrun`, so it can coexist with the separate native test-run file. An additive observer build before the existing `pack-build` step can use this seam, provided actual app and UI product bytes remain identical and the added native products are bound in the handoff.

## Native preparation and execution

The original installer reads `sim_udid.txt` and runs:

```sh
python3 Scripts/CI/prepare-faithful-ipad-fixtures.py --artifact-label 13
```

It uses the actual native miniTest10 installer and requires its real passed/profile/book-count/hash report. It does not replace a database or disable bootstrap. Study tests inherit `R27NativeUIBase`, use `.realUI`, and explicitly reject `-smokeBypassBootstrap`.

Run the original native selector from its own generated test-run file:

```text
Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle
```

Then use the same unchanged UI test-run file for the two explicit target selectors:

```text
Maktabah-iOSUITests/StudyLayoutPadAcceptanceTests
Maktabah-iOSUITests/StudyLayoutPhoneAcceptanceTests
```

Use `xcodebuild test-without-building`, `-parallel-testing-enabled NO`, the actual device UUID, and a new result bundle per execution. Preserve the original timeout policy. The test runner requires these inherited variables, with the normal `TEST_RUNNER_` forwarding prefix at the xcodebuild boundary:

- `FAITHFUL_VIEWPORT_DIRECTORY`: current owned app container's actual Documents directory.
- `STUDY_LAYOUT_ORACLE_PATH`: the exact sealed complete oracle file.
- `STUDY_LAYOUT_ORACLE_SHA256`: its actual SHA256.

The existing diagnostic matrix's phone-prefix classification does not include `StudyLayoutPhoneAcceptanceTests`; passing its cases through `FAITHFUL_DIAGNOSTIC_CASES` would route them incorrectly. The new explicit per-device execution avoids changing that existing path.

## Genuine oracle and extraction

The initial flat two-provider package was independently checked: 73525-byte partial oracle SHA256 `16dd91e196e44a39420978b580c0e375ec14a51acc6966c1ced385aad4f0824d`, ten Otzaria and twelve legacy evidence records, all bytes/hashes correct. It is incomplete: the tests require exactly all three providers even when a single provider selector is chosen.

The embedded observer retains eight original RPC request/envelope/result sets and a RESULT file under the actual app `Documents/StudyLayoutEmbeddedOracle/<UUID>`. Preserve that exact directory and the xcresult, including failure evidence. The original extraction commands are:

```sh
xcrun xcresulttool get test-results summary --path "$STUDY_RESULT"
xcrun xcresulttool get test-results tests --path "$STUDY_RESULT"
xcrun xcresulttool export attachments --path "$STUDY_RESULT" --output-path "$STUDY_CAPTURES"
```

Result attachments alone omit the original request files. The complete UUID directory is necessary. Every flat evidence filename must be a regular nonsymlink basename, with bounded exact size/hash; no nested path or traversal is accepted.

The source package must retain the observer's own six text/link/version payloads, plus fresh, separately checked resource fences. Strict comparison of a later observer's payloads is deliberate; their byte stability has not yet been demonstrated. Any actual mismatch must be diagnosed against the original fields, never fixed by blindly dropping metadata.

## Credential boundary

The original `gh api` SDK admission/download calls inherit the parent process environment. The native installer explicitly reads `GH_TOKEN`, not merely `GITHUB_TOKEN`, and forwards `SIMCTL_CHILD_GH_TOKEN`. The original Ruby preparation environments copy the parent environment.

The old `hq-stage2-focused-apple.py` logger writes raw child output and prints the final hundred lines. At audit time the generated app/Pods had 27 shell phases without explicit environment hiding. Nine bounded retained preparation logs had zero token-name matches; that does not establish future native-build safety. Root owns the narrow compiler-child environment scrub, preserving authenticated parent/installer calls and all original commands/gates. The new producer must use that same boundary.

The original TestFlight workflow scopes credential-content variables (`ASC_KEY_P8`, `APPLE_CERTIFICATE_P12_B64`, `APPLE_CERTIFICATE_PASSWORD`) to their dedicated restore/import steps. Its later archive/export steps declare no such content variables; only IDs/pathnames are persisted through GITHUB_ENV. This source-level separation does not prove an arbitrary parent shell lacks inherited credentials.

## Remaining sequence

1. Whole original SDK producer success and exact three-variant admission.
2. Original full app build; actual hosted observer build with reversible original projection.
3. Genuine original observer and complete independently qualified three-provider source package.
4. Study13 iPad + Study3 iPhone from the exact same admitted UI products, with zero missing/skipped/failed cases and exact source/oracle/device bindings.
5. Original full R27/Release workflow: Debug/prototype build handoff, original native matrix, native handoff, actual production provisioning and same-container Release upgrade, unchanged full gate.
6. Original `ios-testflight.yml` with production profile, exact candidate SHA and completed matching `ui_acceptance_run` within its existing 24-hour policy; require both original Release114 and the added Study artifact.
7. Existing signing, device SDK, prepared-input equality, archive/export and resource checks; App Store Connect validation/upload; actual Apple processing result.

The Study gate does not replace remaining performance traces, 100/500/2000 genuine-link stress, two tabs of the same book, two-window acceptance, physical accessibility/device checks, or the original editor's separate qualification. No such coverage is inferred from these commands.
