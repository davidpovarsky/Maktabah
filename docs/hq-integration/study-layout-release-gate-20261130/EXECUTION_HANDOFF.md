# Additional Study release acceptance

This is an additive native execution and pre-signing gate. It requires 19 Study
cases on an actual 13-inch iPad simulator, three Study cases on an actual iPhone
simulator, and one separate original embedded-runtime observer. It preserves the
original Release114 manifest, both original prototype observers, SDK admission,
source trust, owner approval, signing and upload predicates.

The earlier `ACCEPTANCE_COMMAND_AUDIT.md` records the read-only a97ce0d3 snapshot.
The current observer's exact ordered request contract is centralized in
`Scripts/CI/study_layout_gate.py` as `RPCS`; the current committed Swift observer
and source trees, rather than that historical snapshot, govern execution.

## Required genuine inputs

The initial Otzaria/legacy flat package is only a two-provider partial input.
It cannot pass this gate or any of the Study UI entrypoints. The release owner
must first run the committed original embedded observer against the admitted
real app, preserve its entire Documents UUID directory and xcresult, and derive
the missing embedded case from those original responses. Embedded navigation,
second-group targets, original order and bilingual canonical text must come from
that runtime's own responses. Missing data fails; the packaging command never
generates or copies a legacy case into the embedded provider.

The reviewed extension preserves calls 01–07 and adds `08-catalog` (`catalog.toc`,
`{}`), `09-source-toc` (`navigation.textToc`, `{"title":"Genesis"}`), and
`10-second-target` (`text.load` for `Sforno on Genesis 1:11`, with context and
fallback-on-default-versions enabled). The final resource fence is
`11-resource-after`. All nine data payloads and both independent resource fences
are required, producing 34 original files including `RESULT.json`. An old
eight-call observation is deliberately inadmissible. The observer extension
reviewed with this gate is 15771 bytes, SHA256
`2b9f53d3884490244794bd6ab8182c310ee0c7485f7b999af4d73c0d5f4e2402`;
root owns its separate Swift commit and actual native qualification.

For the first source observation, use the original builder and reversible
hosted-test projection described in the audit. Native execution remains owned
by the release runner. The whole original SDK workflow must have completed
successfully and all three required variants must be admitted before any app
build. A successful Debug job alone does not meet that prerequisite.

When the independently derived **complete** oracle and original embedded UUID
directory exist, package them from the exact clean candidate checkout:

```sh
python3 Scripts/CI/study-layout-native.py package-inputs \
  --oracle "$STUDY_COMPLETE_ORACLE" \
  --embedded "$STUDY_ORIGINAL_EMBEDDED_UUID_DIRECTORY" \
  --output "$STUDY_NEW_SOURCE_PACKAGE_DIRECTORY"
```

The output directory and adjacent ZIP must not already exist. Packaging checks
all original file records and complete embedded request/envelope/result sets,
adds their unchanged bytes and evidence records, and binds the three app/UI/
native source trees. It does not infer any UI result or change expected content.
Retain the output byte count and SHA256.

Upload this ZIP as a new asset of an explicit private draft release in
`davidpovarsky/Maktabah`, using the authorized existing GitHub route. Do not
overwrite an asset. Use the actual API-observed IDs, size and digest to form the
required workflow input `study_source_asset`:

```json
{
  "repository": "davidpovarsky/Maktabah",
  "release_id": "ACTUAL_POSITIVE_INTEGER",
  "asset_id": "ACTUAL_POSITIVE_INTEGER",
  "bytes": "ACTUAL_POSITIVE_INTEGER",
  "sha256": "ACTUAL_64_CHARACTER_SHA256"
}
```

The three integer placeholders above must be replaced with JSON numbers. This
example is documentation, not an admissible descriptor. There is no default
asset, reference corpus or automatic third-provider fallback. A descriptor can
be checked without native execution:

```sh
python3 Scripts/CI/study-layout-native.py check-source-descriptor \
  --source-asset "$STUDY_SOURCE_ASSET"
```

## Same-run producer

Dispatch the existing `sefaria-embedded-validation.yml` at the exact published
candidate with its original `runtime27_mode=release`, immutable
`hq_stage2_expected_sha`, original nonconflicting inputs, and the explicit
`study_source_asset` string. Preserve the existing SDK/toolchain, resource and
source-admission inputs. This addition does not change their values or relax
their validation.

The workflow performs these additional steps:

1. Validate the explicit source descriptor before the original app build.
2. After the original successful app build, run `build-observer` using
   `build/DerivedData`, `build/SourcePackages`, the distinct
   `Maktabah-iOSNativeTests` scheme and the reversible original hosted-test
   projection. Require the original app, UI runner and UI `.xctestrun` byte
   inventory to remain identical. Restore the original project. Any actual
   product change fails and must be investigated; it is not silently rebound.
3. Let the unchanged original build handoff carry the complete products,
   including the native `.xctestrun` and observer-build receipt.
4. In the additional Study job, import that same-run handoff through the
   unchanged authenticated importer. Restore and verify its original admitted
   runtime/resources. Independently authenticate and download the source ZIP.
5. Create only this job's iPad and iPhone simulators on the admitted runtime.
   Install the actual original miniTest10 fixture through its existing native
   installer. Run the separate observer and then the 19 iPad and three iPhone
   selectors with `test-without-building`, using the unchanged admitted test
   products. No diagnostic phone-prefix routing is used.
6. Preserve actual xcresults, their exported attachments and complete original
   observer files. Every UI case must attach the exact supplied oracle bytes.
   The new observer must have different resource nonces and request IDs from
   the source observation while matching every original data payload exactly.
7. Upload raw evidence, bind its actual artifact ID/digest, then upload the
   independently verifiable core receipt. The final consumer requires the
   entire workflow and unique Study producer job to complete successfully.

The native command entrypoints are intentionally restricted to the real
validation workflow and exact candidate. They do not manufacture a completed
workflow record for an in-process check. Partial native success is recorded as
`NATIVE_EXECUTION_PASS_PENDING_ARTIFACT`; a failed job retains failure evidence.

The original parent `GH_TOKEN` remains available to the original authenticated
fixture and asset helpers. Native compiler subprocesses use root's reviewed
`xcodebuild_environment` boundary, which removes GitHub credential contents and
their forwarding aliases. The new producer neither stores nor prints tokens.

## Required same-book and assistive-service cases

The original sixteen test bodies remain an exact prefix of the Swift file.
The six additional cases use the same three independently derived provider
cases and run on the owned iPad. The required total is **22 UI cases: 19 iPad
and three iPhone**, plus the separate original embedded observer. The original
Release114 selector set remains separate and unchanged.

| Additional case suffix, once per provider | Required actual observations |
| --- | --- |
| `SameBookStudyTabsRemainIndependentAfterColdRestore` | Original `native.reader` new-tab URL; unchanged warm app PID; a new document UUID for the same independent book/section; distinct page/parallel modes, selected groups and source anchors; first-pane manual detachment with no inheritance by the duplicate; recorded mode/group/anchor/collapse/sync fields and document identities after cold restoration. |
| `ActualStudyVoiceOverAndHardwareKeyboardReturn` | Literal `XCUIDevice.shared.voiceOverService` utterances after real movement for the layout menu, source/commentary content, commentary menu and page controls; original real HID Escape dismissal of the library palette; same PID, document and recorded Study fields after return. |

The same-book test observes whether the original pane's manual detachment is
still visible on return. It does not require transient detachment to survive
tab recreation or cold launch. The recorded tab witness excludes typography,
column count and divider fraction. The keyboard assertion is specifically
native Escape from the palette and return to the Study document; it does not
claim full hardware-keyboard traversal. Neither case creates a second OS window.

The producer starts only its own unchanged `NativeURLDelivery` and
`HIDComparison` services. It waits for their original ready acknowledgments,
forwards their private environment values to the same admitted iPad test run,
and retains their exact per-case acknowledgment attachments, original JSONL
events, source hashes and lifecycle receipts. The original HID preparation
pins version 1.7.8 and the two existing asset hashes; it requires the original
arm64 Mac/Python/runtime prerequisites. No global idb registry or another
lane's device is used. The native command's output is streamed through both
original redactors before it reaches disk. Parent GitHub credentials still
pass through the reviewed compiler environment boundary. Owned services stop
on success or failure; unverified cleanup cannot produce a passing receipt.
Timeout or interruption retains its initiating exception after owned cleanup;
cleanup failures are recorded separately and cannot replace that original
failure. Interruption does not continue into result export as a null exit code.

The consumer independently checks all six per-case proofs and their exact
oracle binding, not only a claimed case count. It correlates three original URL
and three original HID acknowledgments to the raw events and owned device,
rejects duplicate/stale nonces or any key other than Escape, and requires the
literal speech to contain the original controls and independently supplied
source/commentary phrases. An accessibility label, audit, platform capability
probe, or portable control cannot supply those spoken outputs. Public API
availability alone does not qualify this native scenario; any actual speech
failure remains a failing required case with retained evidence.
Each spoken stage establishes actual foreground readiness and begins with
`moveForward()`, which returns speech for the moved-to element. It does not
assume `currentSpeech()` establishes initial VoiceOver focus.

## Pre-signing consumer

Keep the original `ios-testflight.yml` candidate, production profile, owner
authorization and `ui_acceptance_run`. Immediately after the unchanged full
Release gate, the workflow runs:

```sh
python3 Scripts/CI/verify-study-layout-release-gate.py \
  --run "$ACCEPTANCE_RUN" --expected-sha "$(git rev-parse HEAD)" \
  --original-gate "$BUILD_DIR/logs/runtime27-release-gate.json" \
  --out "$BUILD_DIR/logs/study-layout-release-gate.json"
```

The consumer requires the same candidate, workflow, run and attempt, the
existing 24-hour freshness window, unique successful producer jobs, authentic
artifact uploads within those jobs, and the original authenticated build
receipt. It reuses the original complete archive/member/product validator and
private handoff index/asset validators. It downloads the original source ZIP
again and compares its complete file inventory against the UI input package.
It verifies every case, device, no-skip result, unique raw XCTest outcome,
original observer envelope/fence, attachment bytes and actual test-product hash.
Missing, replayed, failed, stale or foreign evidence prevents signing.

Tracked source files use their repository Git identity and permit only the
ordinary LF/CRLF checkout difference. Recorded execution-file SHA256 values
remain exact. Downloaded source assets, original RPC replies, provider evidence,
UI oracle attachments and XCTest exports receive no newline normalization.

The existing final signing, archive, export, resource verification, App Store
Connect validation/upload and Apple processing checks follow unchanged. A
Study gate receipt alone is not a TestFlight delivery receipt.

## Portable controls and remaining scope

Run the disposable verifier controls with the existing Windows Python:

```text
C:/ProgramData/SentinelX/.venv/Scripts/python.exe Tests/HQ/study-layout/StudyReleaseGateChecks.py
```

Their synthetic JSON/log/device/provider values exist only in temporary
directories and are explicitly labeled
`TEST_ONLY_SYNTHETIC_CONTROL_DATA_NOT_NATIVE_EVIDENCE`. They exercise positive
legacy/private handoff paths and rejection of missing/skipped/failed/duplicate
cases, wrong devices, replayed observations, altered source assets, substituted
products, missing case attachments, stale runs and unsafe archives. A passing
control does not count as an Apple test or provider observation.

The additional controls cover each of the six new selectors missing, failed
or skipped, distinct/cold-restored tab identities, detachment isolation,
missing or substituted speech, current-only VoiceOver output, wrong HID input,
foreign acknowledgments, substituted transport drivers and unverified owned
cleanup. A real portable Python child exercises the log pump using explicitly
test-only strings and the original redactor methods; no native service starts.
The source coherence control checks the exact original sixteen-case prefix,
all 22 method names and device selector counts. Its source-only newline
normalization never applies to execution evidence.
Two focused portable controls additionally start only disposable Python
children: an actual timeout with an injected cleanup fault must retain the
timeout and close its owned process, and an injected interruption must close
the owned test services and preserve the original interruption object. They
do not start native transports, Simulator, VoiceOver or Xcode.

At authoring time, original raw payload stability across two real runtime
observations remains unmeasured. A mismatch is a real diagnostic outcome; do not
strip metadata or loosen the comparison without inspecting the actual original
responses. At authoring time the added six native cases have not run; their
implementation and portable controls are not native acceptance. The gate makes
no performance-budget, 100/500/2006-link Study stress, before-feature regression,
genuine network-failure/offline, two-OS-window, full keyboard traversal or
physical-device claim. Those remain separate acceptance tasks and cannot be
inferred from 22 passing Study cases.
