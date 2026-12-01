# Frozen 259 + original 38d Debug: Apple consumer execution review

Prepared 2026-12-01 from exact committed Git blobs. This is a read-only execution review, not a Mac build, binary admission, runtime acceptance, signing operation, release, or build-number reservation.

## Source boundary

- Frozen application product: `2593318783a129a209feeb1b3acf718a7df90dbf`.
- Reviewed source carrier: `a8c28a53f91b60f01b10e8ba69ee4310ddab3c83`.
- Subsequent root consumer-control carrier inspected: `047483e58546420d6ed22fd241a2b3c1a1024aa9` (root's cherry-picks of 98cc and 2bf). This is not assumed to be the final execution HEAD.
- Final source manifest: `e4f460fd074094a105f0308681b8a5fb204b3201b039e8bd58bbfad47b9484fe`.
- Original source verifier: `f5185dd3ebde805bf50b7eb026d73d1d8d88a6c9382977f382658fb782042d55`.
- Root's independently completed full source result: `b7cfc562e19f288f2b72d0161fe676d80cb8bd1f03d28f545340684966a2fbee`, 375 rows, 20:22:10 UTC. This review did not rerun that gate.
- Application build inputs: `916659c777ad51600931d082bf92d7de303853a48685d870f77b3d225312c090`.
- Canonical Host lock: `3bfa3fdb2cf6941a47dd46279d0de4850a059525e0d61838f775a232f9c273b8`, 23 pinned remote packages.

Original SDK source remains `davidpovarsky/anytype-swift@38d217775b3ef8ec82d76ac82699db339708c265`, tree `d1eb1c9a9b0745c72e24c2614026261abc74c277`, run 46588607805 / attempt 1 / overall FAILURE, successful Debug job 142440544804. Its immutable packet's in-progress observation remains unchanged, with a separate authenticated completed-job observation. No Release or archive qualification is inferred.

## Two concrete prerequisites discovered

### 1. Fresh private-mirror authentication on the consumer

`original_editor_hosted_admission.current_mirror()` unconditionally invokes:

```text
gh api repos/davidpovarsky/Maktabah/releases/465371587
gh api repos/davidpovarsky/Maktabah/releases/465371587/assets?per_page=100 --paginate --slurp
```

It validates the returned actual release identity, draft/unpublished state, tag, target and each exact mirror asset through the original `validate_mirror_metadata()`. Both the original hosted restoration and `hq-original-editor-distribution.admit()` require this check, even with the entire framework and metadata already staged. `OTZARIA_STAGED_INPUTS` does not cover this SDK mirror predicate.

Last actual authentication evidence: Windows existing gh is authenticated; Mac gh returned unauthenticated rc4. Do not copy credentials, remove the fresh check, or substitute the retained 20:15 mirror snapshot for a new consumer-side observation.

I reviewed OTZ-PRO-01's exact adapter commit `d60377d77f86053b0281f22620d196d0e6b87025`. It changes only the finite Windows-to-Mac launcher transport. Its four authentic GitHub reads remain on Windows; it is not a consumer GET relay. Its one-use request, genuine Sentinel job, complete terminal response and truncation rejection are a useful custody pattern for a separately reviewed, allowlisted two-GET consumer bridge. The original producer and all-three contracts must stay untouched.

Coordination was posted to original owner task1221006210489998 as story1221073834981316. No adaptation has been edited or executed. Root owns assignment/publication of any new consumer bridge.

### 2. Broader native orchestration still selects all three variants

The genuine single saved-editor Stage B journey already accepts `ORIGINAL_EDITOR_HOSTED_ADMISSION` and its `original_editor_distribution` receipt. It is reachable through the separate Debug input without an all-three route receipt.

The wider `runtime27.py` orchestration still hardcodes `--original-editor-routes`. `runtime27-hosted-source-inputs.py` reads `build['original_editor_routes']`, and `original-editor-hosted-tests.py` calls the strict all-three `routes.admitted_route()`. The new Debug marker correctly fails that path. Do not invent a three-variant receipt or relabel the failed SDK run.

The genuine matrix engine supports bounded declared test selections, but a separate reviewed orchestration must retain same-source App/runner/test fingerprints, original source gate, SDK/signature pre/post checks, actual runtime identity, zero skipped tests and existing oracles before broader Debug-native acceptance can be claimed. No claim that the full Native/Study/Release aggregation is already unblocked is warranted.

## Exact preparation and original consumer sequence

The final execution HEAD must be provided by root first. Prepare through the already committed Debug utility on the existing authenticated Windows host, from a clean checkout at that exact carrier:

```text
python Scripts/CI/SDKPrivateMirror/prepare_debug_job_admission.py
  --root <root-owned exact clean checkout>
  --source-handoff C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-source-handoff
  --mirror C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-private-mirror
  --mirror-closure-sha256 c9ed7db8faa77e4e2d60c22e9b5d4cc5987c06e14b7f2aa9453478ae98ca145c
  --final-manifest-sha256 e4f460fd074094a105f0308681b8a5fb204b3201b039e8bd58bbfad47b9484fe
  --output <same root>/build/<new owned proposal directory>
```

This is a multiline description of arguments, not an executable shell continuation. Windows' known Python is `C:\ProgramData\SentinelX\.venv\Scripts\python.exe`. It writes proposals only; root must review and commit exact bytes for:

- `Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json`
- `Scripts/CI/original-editor-hosted-debug-job-38d21777-provenance/producer.json`

The original restorer and admission reject uncommitted configuration/provenance bytes. `DEBUG_PREPARATION.json` retains the exact preparer source checkout and new file identities. Its success does not grant binary or App acceptance.

Once root has a coordinated Mac allocation, the exact committed candidate, live authentication/relay and all inputs, the original restoration command is:

```text
python Scripts/CI/restore-original-editor-hosted-distribution.py --admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json
```

The original app entry is:

```text
python Scripts/CI/hq-stage2-focused-apple.py --build-for-testing --derived-data build/DerivedData --original-editor-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json
```

**The explicit `build/DerivedData` is required.** Existing Stage B and matrix consumers use `build/DerivedData/Build/Products`; the app driver's default `build/hq-stage2/DerivedData` is incompatible with those fixed paths. The app driver does not restore the SDK by itself.

The genuine single saved-editor sequence is the original `runtime27-original-editor-native.py prepare`, then the original App build, then `run` and `collect`, with:

```text
EXPECTED_CHECKOUT_SHA=<actual final execution carrier>
ORIGINAL_EDITOR_HOSTED_ADMISSION=Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json
```

Its exact selector is `OriginalEditorAnnotationAcceptanceTests/testSavedBlankAnnotationUsesOriginalEditorAndReopensMixedBlocksAfterProcessRelaunch`. Its own original guards and current source projection run; it grants only that Stage B journey. Do not mix `FAITHFUL_DIAGNOSTIC_CASES` or a Release manifest into it. Runtime selection must use the actual installed SDK-matched runtime observation.

Use original invocation-local `GIT_ATTR_NOSYSTEM=1`, `GIT_NO_LAZY_FETCH=1`, `GIT_OPTIONAL_LOCKS=0`, `GIT_TERMINAL_PROMPT=0` and `PYTHONDONTWRITEBYTECODE=1` as applicable after materializing required objects. Do not change global Git settings. No GitHub run identity may be fabricated for manual native work.

## Original binary, toolchain and signature admission

The unchanged `hq-original-editor-distribution.py` is SHA256 `2b63e43f4d4ade6497de0389dc634dda00ddd1a3feb1bf339b83a862083f01d8`. It retains:

1. Committed CI input equality; original archive length/hash; exact complete distribution inventory; independent qualification, Hanlin and source sidecars.
2. Original authenticated push/job/source/asset metadata, raw-retention closure, native ABI donor and exact EN/HE external resource runtime observations.
3. Exact live Swift compiler and SDK equality. Schema3 `prepare()` also requires exact Xcode equality.
4. Real `otool -hv` for each framework; each dynamic framework must pass `codesign --verify --strict`, actual `lipo -archs`, and `xcrun vtool -show-build` reporting IOSSIMULATOR. Original universal Simulator bytes may contain arm64+x86_64; arm64 is mandatory and unsupported/duplicate/ambiguous slices are refused. Do not thin or re-sign retained SDK bytes.
5. Exact shared package/source/module/Clang ownership, 13 SDK implementation modules, 12 direct Host products and separately owned Logging, using the new source-bound38d review alongside unchanged bd9/65bc policies.
6. Actual Swift exported API typechecking, including the original distribution, local-annotation and MiniApps compiler probes, on the real exported binary modules and complete Clang declarations.
7. Genuine CocoaPods Ruby execution context, exact generated app-target projection, inverse/other-target preservation and original embed phase.
8. Real Debug arm64 Simulator build-for-testing with original pinned package resolution and exact macro trust. Simulator signing uses `CODE_SIGNING_ALLOWED=YES`, `CODE_SIGNING_REQUIRED=YES`, `CODE_SIGN_IDENTITY=-`.
9. Before native acceptance, exact embedded SDK/resources and app signatures, actual shared runtime symbol ownership and original SwiftSyntax runtime-absence proof; post-UI checks repeat relevant unchanged byte/signature predicates.

Expected SDK toolchain, to compare with actual Mac observations:

```text
Xcode 27.0
Build version 27A266a

Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1)
Target: arm64-apple-macosx27.0.0

iPhoneSimulator SDK 27.0
```

Simulator ad-hoc signatures are not Apple Distribution signatures. This route requires no new certificate/profile and gives no device/archive/TestFlight credit.

## Source and input transport closure

### Exact Git/source material

Transport the exact root execution carrier and the genuine Git objects used by original source ancestry/blob/patch predicates, not only a flat source ZIP. Keep all physical `Source`/`Vendor` regular files materialized because `verify_actual_sources()` uses `git hash-object --no-filters` on the full tracked source inventory. Keep committed project/locks, the full Scripts/CI tree and fixtures, workflows, UI and hosted-native tests, runtime manifests, referenced original provider witnesses and tools intact. Recompute the original reviewed driver inventory against the actual final carrier; the earlier380-file closure cannot be asserted for newly added consumer scripts.

`Vendor/HanlinSDK` must be a real clean original repository at `9bcdecfc829d446a773a78b249e894e204b1bcaa`, with complete original package files for HanlinAgentSDK, HanlinPlatform, HanlinPresentationSDK and HanlinMiniAppsBridge. The original preparer validates all four package layouts and raw Git blob bytes. A binary SDK alone or a copied subset is insufficient. The shared host-source equivalence additionally needs its explicitly reviewed historical Hanlin Git objects; use the original `prepare_hanlin_source_composition.py` path.

`Vendor/SefariaMobile/Upstream` must be the original pinned repository at `2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c`, with the unchanged npm lock and real React/Expo/CocoaPods inputs. The original five reviewed downstream JS overlays must build a new current-source Metro bundle; the older bundle is only a verified baseline. The source gate already describes this obligation.

Host key pins include SwiftAI `abf0921c6e89e6521cc2b510ff11016b45a0ef08`, TorahInspectorKit `414e0d3e95d53509381d233a23fcdd28ef24167a`, Equatable `597c2bb34af0c51331eb3b5e705f942d8ee20daa`, Swift Collections1.3.0 and the exact complete23-entry Host lock. Preserve source-identical originals, original operative Hanlin locks and shared Pod versions; do not create copied SDK implementations.

### SDK binary transport

The generated configuration maps ten actual mirrored roles into:

```text
build/original-editor-hosted-debug-job-38d21777/assets/framework_archive.zip
build/original-editor-hosted-debug-job-38d21777/assets/<other_role>.json
build/original-editor-hosted-debug-job-38d21777/distribution/
```

Roles: packet, framework_archive, framework_distribution, qualification, original_source, hanlin_source, source_before, source_after, public_host_contract, raw_output_retention. Their source/mirror identities are committed by the preparer. The auxiliary FINAL and private closure are preparation/audit inputs, not invented SDK admission roles.

Reuse the already complete verified original ZIP, 492,777,389B, `cfef3d006bf1fa2ccd8a0fd90ca5dc97e1b9460dd82617566480695ad7d4e32d`, mirror asset819048183. Its original restoration produces3297 files /1,549,199,570B. Stage metadata from the exact original source handoff and verify each generated destination's size/hash; source and mirror bytes are identical. Avoid downloading a second copy merely because asset IDs differ. The already verified2.3GB raw closure remains retained separately; it need not be retransferred to build the App.

Original restore accepts a pre-staged target only when its exact length/hash matches; it refuses different bytes and preserves interrupted partial transfers. Its original ZIP/member/mode/inventory and independent qualification checks remain mandatory on the Mac.

### App framework and dependency artifacts

The original `OTZARIA_STAGED_INPUTS` contract requires an absolute nonsymlink directory and `manifest.json` with `schema_version:1`, repository `davidpovarsky/Maktabah`, and exact per-file bytes/SHA256. Stage the original four ZIPs and the real metadata below, or use existing authenticated original fetches:

| Artifact | ID | ZIP SHA256 |
|---|---:|---|
| Otzaria XCFramework |14596463166|efc73de90d74fdd380ffecfa334fe9dcece38519832b89cf3fb2a5741dcc25ad|
| Zayit XCFramework |14595389912|64f4ba7b8d6cfced525732699fd1958ca0cc5ec836369dcf839d91df855914d7|
| Swift package sources |12763481138|9c0eb8afe950b93d40ed78507da45a7050babc39945f7fa3ae47d29db1686fdd|
| Sefaria baseline resources |13658066283|12cc781436c0459acb05060211ef5f3e109791e7f5297d8bf61e1b38c74f8cda|

The first two require `14596463166-artifact.json`, `14595389912-artifact.json`, `44661774024-attempt-1.json`, `136041463727-job.json` and `136041463406-job.json`; original metadata predicates bind exact source99f7927e, completed successful framework jobs and original failed overall run. No whole-run success is inferred. The two framework byte sizes are201,330,360B and123,727,544B respectively.

Seven exact Sefaria metadata resources (calendar, hebrew_categories, packages, people, search_toc, toc, topic_toc) remain pinned in the committed build input. The original restore presently fetches them from the exact public upstream commit. React setup uses the original pinned sharp/libvips helper, npm ci, unchanged lock, genuine Pod install and project/privacy audit. Python must support hashlib.file_digest and safe tar extraction; use the existing verified compatible Python runtime rather than Sentinel's generic Xcode Python by assumption.

An existing `mac-prepared-inputs.py` capture can replace repeated preparation only if its full predicate passes: same physical root, successful original prior App/UI-runner build, matching Vendor/project trees, pins, source/lock/configuration inventory, native images and exact toolchain. It is not a portable cache manifest and may not be relocated or relabelled. No eligible capture for frozen259 was established by this review. Source/download caches may still be reused under their existing verified ownership and lock rules.

## Ownership and remaining actions

OTZ-PRO-03 root owns the final execution carrier, proposal review/commit, coordinated native consumer allocation and any explicitly assigned new consumer bridge. OTZ-PRO-01 retains the original all-variant SDK producer, publisher/route/listener and Release Simulator continuation. Unified Documents PRO-03 remains sole final combined three-app publisher.

Before a native dispatch: root must supply the exact execution HEAD; prepare/commit the two genuine Debug inputs; settle the fresh Mac mirror authentication transport; stage exact source/dependencies/SDK bytes; validate actual toolchain/disk/ownership; and choose a real bounded Debug acceptance orchestration. Historical receipt reuse does not qualify changed current App/source. No native, archive, release or Apple processing result is claimed by this review.

## Primary source locators

- [Original exact Apple driver](https://github.com/davidpovarsky/Maktabah/blob/047483e58546420d6ed22fd241a2b3c1a1024aa9/Scripts/CI/hq-stage2-focused-apple.py)
- [Original binary/toolchain/signature admission](https://github.com/davidpovarsky/Maktabah/blob/047483e58546420d6ed22fd241a2b3c1a1024aa9/Scripts/CI/hq-original-editor-distribution.py)
- [Original hosted metadata/transport admission](https://github.com/davidpovarsky/Maktabah/blob/047483e58546420d6ed22fd241a2b3c1a1024aa9/Scripts/CI/original_editor_hosted_admission.py)
- [Existing single-editor Stage B consumer](https://github.com/davidpovarsky/Maktabah/blob/047483e58546420d6ed22fd241a2b3c1a1024aa9/Scripts/CI/runtime27-original-editor-native.py)
- [OTZ-PRO-01 external Sentinel transport](https://github.com/davidpovarsky/Maktabah/tree/d60377d77f86053b0281f22620d196d0e6b87025/docs/hq-integration/20261201-pro01-sdk-sentinel-transport)
- [Owner coordination](https://app.asana.com/0/1219602719070493/1221006210489998)
