# Original HQ11 preparation preservation and compiler retry

## Accepted scope

HQ11 remains FAILED on prepared checkout 2bf288ebceb5a6e4e8c2e6818de964462d2ea18e, product 7e9909992589ce51a06dc3937a110fb9235f3a84. Its original result.json remains byte-identical: 48,278,414 bytes, SHA-256 3aefdbf65ac6e45ea4812961a7b518055c335e5c43814d8c68dfc9c24849dfd0. The simulator-build-for-testing.log is 19,886,895 bytes, SHA-256 d1b10b10fbc6c47eee5ecbda9a3d3b527ac6e54aa75c5158de39421807bf79a9. The original stdout/compiler logs and supervisor are preserved.

The new path captures and rechecks preparation only. It never relabels that failure as a successful app build. The existing successful-build mac-prepared-inputs route is unchanged.

Historical acceptance on Mac2 for commit36fb (not acceptance of later helper edits):
- Unmodified prepared_native_host_source.verify passed on 1,347 Source/Vendor files, 50 exact clean SwiftPM pins, all six original Expo witnesses, the original Pods/private project/privacy/Node provenance.
- Final capture and read-only admission passed at 2026-12-07T13:20:35Z. 118,834 preparation entries and 673 retained evidence entries were rehashed. Original SDK admission/distribution invariants and physical consumer Python import paths were verified.
- 10 focused controls pass, including the command-line refusal to omit original SDK/capacity gates, changed dependency/project/artifact rejection, exact compiler arguments, closed JavaScript overlay scope, and provenance membership. All original HQ helper ASTs and the complete compiler/post-build tail remain equal to the original source. The existing provenance declaration changes by exactly one additional path.
- This is not new-source admission, full app/extension compilation, UI/runtime, Release, archive, signing, or distribution acceptance.

## Historical immutable capture for36fb

Physical prepared consumer:
`/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer`

Do not use this capture with a revised helper. It remains historical:
- manifest: `build/hq11-preserved-9227dcfc02/capture.json`
- SHA-256: `9437c074e1cce5f79a47f0c658e3fe66c234601740dd2df978bd5493d1e35695`
- exact helper SHA-256: `4ae5cc0020f0bf3ca0d41ddd75270b97e904297172401c0d16db979507a3a41a`
- retained original evidence: `build/hq11-preserved-9227dcfc02/hq-evidence/`

The earlier capture01/52cf28a5 receipt is retained history. It belongs to the earlier helper version and cannot qualify the current helper. Neither capture may be edited or overwritten.

The verified physical compiler cache remains at consumer/build/DerivedData, with a .storage-keep marker; it is not the unused managed-plan directory dbfe9ea4326fa32b34a6a8c5. The same real compiler path must be used. Its presence does not establish any complete cache hit or app acceptance.

## Original source and manifest rebinding — root owns execution

Prepared2bf differs from product7e only in these six generated JSONs:
1. Scripts/CI/final-integration-source.inputs.json
2. Scripts/CI/hq-stage2-focused-apple.inputs.json
3. Scripts/CI/hq-stage2-otzaria-test-additions.json
4. Scripts/CI/reader-full-v32-ui-observation.inputs.json
5. Scripts/CI/reader-full-v40-ui-observation.inputs.json
6. Tests/HQ/system-integration/release/phase-source/r5-prepared.json

Do not adopt the old generated source identities as the new candidate. Freeze the actual integrated product after pending Reader/Core/A2UI intake and review its exact components, before generating a new REVIEW.json.

The existing recipe is preserved at:
`/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01/warm-source-preparation09.py`

Previous exact review: source-review-plan06-7e990999/REVIEW.json, SHA-256 d828e02a526ba24a4d65647190da0da9d0d25f62a5ca769ee4e08cc8807bbaea. It was a 32-row product review with 115 ordered provenance paths, not authority for any new source.

Root should use the same original preparer:
```text
python3.12 -B Scripts/CI/prepare-system-phase-source.py --root ROOT --review REVIEW.json --review-sha256 REVIEW_SHA256
```

The new review must bind the actual product SHA, current source/native/UI trees, reviewed product/component deltas, previous manifest SHA and all original provenance. Derive the ordered provenance using the existing VENDOR_PROVENANCE followed by application_vendor_transition(...).profile_input_paths with the original deduplication. This commit inserts only prepared_compile_retry.py in LOCAL_RELEASE_INPUTS, immediately after prepared_native_host_source.py, so the expected current closure becomes 116 paths. Do not change the original preparer/verifier to force the count.

Preserve the dirty generated leaf outputs before the original clean-source preparer, with original bytes/modes/symlink targets and verified capture references. The historical warm-source09 moved Pods and one resolved package because that earlier source required it; the present capture proves those current inputs. Do not replay that custody/reset unnecessarily. Keep the physical Pods, all 50 package checkouts, Hanlin source, SDK distributions, DerivedData, original inputs and failed HQ evidence intact. After the original source-only rebind/full verification, restore the exact captured generated leaves to their original paths for the retry inventory.

The authentic ignored Study input is already present in the prepared consumer:
`Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/otzaria-official-miniTest10.db.zst`
7,774,478 bytes, SHA-256 e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3. Its original derivation and partial-case receipts remain authoritative. Do not synthesize or regenerate that dataset for source binding.

After original preparation, review/commit only its six declared JSON outputs and invoke the existing full verifier with the actual new manifest digest:
```python
sys.path.insert(0, str(root / 'Scripts/CI'))
result = runpy.run_path(str(root / 'Scripts/CI/final_integration_source.py'))['verify'](
    root, 'Scripts/CI/final-integration-source.inputs.json', actual_manifest_sha256)
```

Retain the exact original result, SHA and GitHub ref readback. The previous result at warm-source-preparation09/original-full-source-result.json (5fa7927fb004292705d9fcac198e692fc093cc3c4202daaa13679bebb24132f4) belongs only to 2bf/7e and cannot substitute for the new verification.

## Compiler retry

The manifest/SHA examples below are the historical36fb pair. The later preflight-custody revision requires a new immutable capture after review and a passing original capacity plan; do not execute the old pair with the revised helper.

The existing original HQ main accepts these additional explicit arguments:
```text
--prepared-compile-manifest build/hq11-preserved-9227dcfc02/capture.json
--prepared-compile-sha256 9437c074e1cce5f79a47f0c658e3fe66c234601740dd2df978bd5493d1e35695
```

Retain original:
- --build-for-testing
- --derived-data build/DerivedData
- --simulator-data-profile miniTest10
- --original-editor-admission Scripts/CI/original-editor-application50b-debug03.inputs.json
- --local-engine-artifacts /Users/m1/builds/otz-integration-release-82e3b3e5/local-engine-artifacts
- --compiler-capacity-plans with a new append-only plan directory and current source identity.

Use the existing original workspace lock/lease/supervisor pattern, updated only for the new source/code/capture identities and the explicitly preserved existing evidence. Root's full native gate remains 10 GiB compiler headroom + 4 GiB OS margin + all actual peer reservations. Auxiliary capture checks used a separate measured 0.5 GiB + 4 GiB gate; they do not authorize the full compiler.

Admission rejects any changed canonical project, Pod/npm/engine/resource preparation input, toolchain, SDK distribution, current prepared inventory, immutable evidence, producer helper, or compiler argv. Current Source changes require the original newly bound preflight and all native checks. Vendor changes are restricted to the exact already-reviewed JavaScript overlays.

The present cold-search intake changes chavrusaRPCFacade.js. The retry therefore verifies the retained original resource ZIP, restores only its authentic baseline main.jsbundle member, and executes the original prepare_matching_embedded_bundle producer for the newly reviewed source. A stale previously generated bundle cannot be reused.

Six Expo targets are re-executed by the original producer against the current source. Their authenticated original pre-entitlement bootstrap bytes come from the preserved original witness; no provider is synthesized. The original pre-SDK CocoaPods project is restored byte-for-byte from its producer receipt, then the unchanged original SDK admission/configuration runs. No pod install, npm install, package restoration/resolution or SDK framework rebuild is introduced.

The same original compiler arguments must compare equal to HQ11. The original native source/package checks, pinned macro authorization, SDK API admission, actual compiler, built data profile, Zayit/native test metadata, matching JS bundle, package pins, Hanlin identity, full SDK embedding/signatures/shared ownership and runtime-absence checks all remain mandatory.

## Preserved failed controls

- Capture01 stopped before snapshot creation because a new comparison mixed the original HQ stdout receipt with the richer toolchain stdout+stderr receipt. Actual Xcode/Swift/SDK versions matched. The corrected code compares original stdout receipts and retains the full toolchain inventory separately.
- Admission01 was held before execution by the original auxiliary gate, including a live 3 GiB peer reservation.
- Admission02 failed before mutation at a Python import from an external test harness. The helper now binds original SDK imports to the selected physical consumer's Scripts/CI.
- Controls02 expected the new retry diagnostic, while an earlier unchanged original capacity guard correctly rejected that invocation. The test expectation was corrected; the guard was not changed.
- Each failed log is retained alongside the subsequent explicit success. No app/SDK/runtime pass was inferred from these source and preparation controls.

MAIN_SESSION/UD-G7 retains the sole integrated archive/upload lane. Maintenance TestFlight11301 is separate. No build number or distribution action is part of this handoff.
