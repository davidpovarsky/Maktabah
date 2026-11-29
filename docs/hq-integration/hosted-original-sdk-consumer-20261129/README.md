# Exact hosted original SDK intake

This change adds explicit GitHub producer and private release transport routes for the current original SDK. The original local Mac input files, local admission modules, ZIP safety predicates, compiler/API checks, binary checks, shared implementation checks, native UI assertions and archive/signing checks remain in place.

The current SDK producer is still a prerequisite. No actual SDK admission JSON, private mirror ID or qualified route manifest is invented by this source change. These inputs must be populated from the successful producer and committed before execution. Mechanical fixture controls grant no SDK, application UI, physical device or TestFlight acceptance.

## Exact supported producers

All three SDK variants must share one immutable source/tree, workflow run and attempt 1. They retain three different actual GitHub job IDs.

| App variant | Original job | Original configuration | Platform | Packet status |
| --- | --- | --- | --- | --- |
| `debug-simulator` | `original-editor-framework` | `Debug-Anytype` | `iphonesimulator` | `PASS_ORIGINAL_DEBUG_SDK` |
| `release-simulator` | `original-editor-release-iphonesimulator` | `Release-Anytype` | `iphonesimulator` | `PASS_ORIGINAL_RELEASE_SIMULATOR_SDK` |
| `release-device` | `original-editor-release-iphoneos` | `Release-Anytype` | `iphoneos` | `PASS_ORIGINAL_RELEASE_DEVICE_SDK` |

The producer repository is `davidpovarsky/anytype-swift`, workflow `.github/workflows/otzaria-current-original-sdk.yml`, branch `codex/otzaria-wave1-sdk-shared-deps-20261129`. Its actual native donor remains source `04e0ab2c916542597a40f3a84669cee7fc44d529`, run `46259857756`. The SDK and native donor identities are never interchanged.

The Debug producer must complete before either Release compiler starts. Each Release packet retains the original Debug source observation, original Debug qualification and an independent Release execution descriptor. The app intake verifies that separate identity chain, its own actual platform/compiler qualification, the original native adoption receipt and the unchanged production input facts.

## Current public contract

The historical file `original-editor-files-miniapps-public-contract.json` remains unchanged at SHA256 `6ba6e80fad98cbcf967df2866134369df3310b0b231dd462cb0a4c2e71f44141`, with 270 public declarations and 22 Debug SPI declarations.

The separate current file `original-editor-hosted-files-miniapps-public-contract.json` has SHA256 `e32e9a46b7c7cfca96f853819b7363c51c45f52903306e344595c49480c20bf3`. Its six additional existing SDK declarations are `AnytypeOriginalAnnotationDiscoveredCopy`, its `accountID`, `spaceID`, `objectID`, and `annotationUUID` properties, and `AnytypeOriginalEditorAccountSession.discoverOriginalAnnotationCopies(sourceLifetime:sourceIsCurrent:)`. The new type is nonconstructible by consumers. Nothing is removed and all 22 Debug SPI declarations are identical.

The original compiled graph validator therefore requires 298 declarations for the current Debug SDK, or 276 public declarations plus actual absence of all 22 Debug declarations for Release. The historical counts remain exact for the historical contract. This source contract is a compiler input; only the actual producer compiler graphs establish API qualification.

## Committed producer observation

Each new admission has `producer_observation: {path, bytes, sha256}` pointing to an exact committed JSON under `Scripts/CI`. Its schema is `otzaria.hosted-sdk-producer-observation/1` and `observation_kind` is `AUTHENTICATED_GITHUB_API`.

The observation retains original server responses under `repository`, `run`, `job`, `release`, and the five-field `packet_asset` reference. `release.assets` must include all selected original SDK assets and all raw retention parts. For Release it must also include all original Debug packet inputs and retention metadata, and the observation adds the independently observed completed `debug_job`. Capture the source release's complete asset listing when assembling this record.

The original run and selected job must be completed and successful, with the exact push branch, workflow, source, attempt, hosted `xcode-27` runner, and original required successful steps. Original SDK asset creation timestamps must fall inside their own successful job. The Release prerequisite Debug job must have completed before the Release job started.

The source packet is schema `otzaria.private-qualified-original-sdk/1`. Its admission-time `job` snapshot may still say `in_progress`; the separate retained server job response must show final success. This preserves the actual timestamps and avoids rewriting producer metadata.

## Separate private mirror

Each admission has `hosted_transport` with schema `otzaria.private-sdk-mirror/1`, repository `davidpovarsky/Maktabah`, the exact new private `release_id`, `tag_name`, `target_commitish` and `draft: true`.

Every `assets` row has exactly `source`, `mirror`, and `path`. Both asset references contain `id`, `name`, `size`, `digest` (`sha256:...`), and `state: uploaded`. Source and mirror IDs remain distinct observations; size and digest must agree. Paths are canonical owned `build/` destinations. Private release asset IDs never enter an `artifact_id` field.

Debug has ten transport roles: the eight original packet inputs (`framework_archive`, `framework_distribution`, `qualification`, `original_source`, `hanlin_source`, `source_before`, `source_after`, `public_host_contract`), plus `packet` and `raw_output_retention`.

Release has those ten plus its five original extra packet inputs (`production_input`, `release_execution`, `debug_producer_context`, `debug_qualification`, `native_adoption`) and the independently mirrored original `debug_packet` referenced by `debug_producer_context.packet_asset`. The latter remains a Debug asset with its original ID and job timestamp.

`raw_output_retention` is the small original `RETENTION.json`, whose `parts` identify the large retained archives. The large archives are not represented as JSON sidecars. Every original raw part remains pinned against the retained original release asset metadata; the app intake does not download or duplicate the raw evidence archive to admit the separately qualified framework ZIP.

The consumer freshly reads the actual Maktabah mirror release and paginated asset metadata before transfer and admission. The mirror must still be an unpublished private draft. Downloads are sequential, immutable, size/hash checked and written to new owned destinations. Interrupted partial files are retained and never adopted. Existing different inputs are never overwritten.

## Admission and source projection

All admissions use `hosted_input_schema: otzaria.hosted-original-editor-input/1`, `producer_kind: github-actions`, and `artifact_kind: private-release-asset`. Debug retains numeric schema 3; Release retains `otzaria.original-editor.production-input/1`.

The new admission must retain the observed source SHA/tree, repository ID, run/attempt, job ID/name, configuration/platform, original archive and sidecar digests, actual Xcode/Swift/SDK toolchain, native source tree, current public contract and original shared runtime contract. Release also retains its actual `control_sha`, `hosted_execution_sha256`, complete `hosted_receipts`, distribution inventory, and original signing team. Only owned transfer paths and explicit reviewed Host source equivalence may differ from the original compiler-derived production input.

`app_source_binding` is `{manifest: Scripts/CI/final-integration-source.inputs.json, sha256: ...}`. It must equal the final HQ source binding. The original `final_integration_source.verify` validates the current app source; the original generated project/privacy projection validator validates the real build projection. The new hosted output is named `hosted_source_composition` and never claims a local Mac execution.

The safe binding order is final app product freeze, final source manifest generation, the new SDK admission references, then the separate three-route manifest. The final source manifest does not gain a reverse dependency on the SDK admission digest.

## Execution selectors

For one exact Debug input, first run:

```sh
python3 Scripts/CI/restore-original-editor-hosted-distribution.py --admission Scripts/CI/<qualified-hosted-debug-input>.json
```

Set `ORIGINAL_EDITOR_HOSTED_ADMISSION` to that same committed input for the existing original-editor native runner or MiniApps Debug runner. A new MiniApps input may instead pin it through the existing `original_editor_debug_admission: {path, sha256}` field. The independent MiniApps application producer/equivalence remains separately required.

For complete original archive/signing routes, set `ORIGINAL_EDITOR_HOSTED_ROUTES` to a separate committed manifest with schema `otzaria.hosted-original-editor.build-routes/1` and status `QUALIFIED_ORIGINAL_SDK_VARIANTS_NOT_APP_ACCEPTANCE`. It pins the common SDK source/tree, native source tree, run/attempt, signing team, app source binding, and exactly three `routes` rows. Each row contains configuration, platform, admission path and admission SHA256.

The existing `--original-editor-routes` path then selects the explicit hosted transport. All three transfers and restorations run sequentially. The original per-variant binary admission, target planning, embedding, archive verification and signing checks continue unchanged. Without either explicit hosted selector, the historical local routes remain selected.

## Verification and remaining acceptance

The source controls use clearly synthetic metadata and temporary real Git repositories/ZIPs. They exercise failed producer runs/jobs/steps, wrong source/ref/attempt, private asset aliases, changed mirror bytes, path traversal, changed restored products, source drift, native donor relabeling, missing language observations, Release job/platform mixing, stale Debug prerequisite packets, immutable production facts, current public API counts/protected constructors/SPI absence, and original caller selection. They preserve actual evidence boundaries.

The actual qualified SDK/private mirror bytes still need to pass the existing original compiler/binary/API/shared implementation admission on Apple. The actual app build, original native UI suites, production library/search/reader/performance checks, device/archive checks and TestFlight delivery remain separate acceptance steps.
