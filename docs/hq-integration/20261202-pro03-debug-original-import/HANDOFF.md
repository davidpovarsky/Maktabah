# Original Debug import — frozen source handoff

## Outcome and authority

The original Debug driver now has an explicit authenticated import route and a separately authenticated route to its existing matrix and MiniApps test-without-building operations. It reuses the original private transport, archive restoration, source projection, SDK admission, signature/symbol checks and native runners. Release keeps its original protocol and default behavior.

This is a **source/control handoff**, not a successful hosted build, imported Apple product or native acceptance result. No GitHub API call, Mac command, provider request, SDK change, native test, publication or commit was performed for this tranche. Root owns intake and all App/native execution; the original SDK publisher owns publication. Unified Documents retains final shared integration/publication ownership.

- Worktree: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-original-import-20261202`.
- Branch: `otz/pro03-debug-original-import-20261202`.
- Exact HEAD/base: `be6005e59dbeaf25bfd6f943e3909fde30bd99af`.
- Final source packet: `build/debug-original-import-20261202/candidate-03-r4-final/`.
- SOURCE.json: 1,888 bytes, SHA-256 `2db3534b2c2e6490870a00014717eae5888140c732da15b826a0cf007f339aff`.
- Full nine-file diff: 162,407 bytes, SHA-256 `93edcadb332accd5f9490c1e7e68c7473c183b0fa669c638315003c7394b97b6`.
- Final R4-only delta from candidate02: 16,770 bytes, SHA-256 `0a3273f64a498f0805c96d102868026e2ad5c8b1bd2b5465ab9c320b4f88b996`.
- PRESERVATION.json: 1,712 bytes, SHA-256 `67fbacfed673a0b263050397d920550a2bcbf02acfdd8257ddf44dc1aec6b170`.

The seven original trees (Source, Vendor, project, UI tests, NativeTests, .github and tools) are unchanged. Exactly five existing production scripts and four existing control files changed; no workflow, product, SDK pin, original verifier or native runner was edited. Whitespace check passed. The source remains frozen and uncommitted for root review.

## Production scope

| Existing path under Scripts/CI | Change and retained boundary |
|---|---|
| runtime27_release_handoff.py | Factor the original archive/member verification and restoration. Release full-row equality remains the default. Only the explicit Debug call projects away producer inode and mtime; all other fields retain their refusal behavior. |
| runtime27_release_private_handoff.py | Add a separate Debug request/admission contract and GET-only authenticated factory. All original private Release function ASTs remain unchanged. A process-local live origin, not JSON, permits the narrow pre-UI target relocation. |
| original_editor_mac_projection.py | Add exact two-file PBX/privacy preimage checking and materialization. All eight pre-existing functions remain unchanged. Canonical or exactly compiled preimages only; foreign bytes refuse. |
| hq-original-editor-distribution.py | Add an optional live-origin check to verify_built_app. The default/Release/after-UI paths, actual codesign, framework inventory and fresh pre-UI nm checks remain original. |
| runtime27-debug-consumer.py | Capture eight exact original ownership-proof-selected Pod archives; validate finite imported bodies; bind producer Python to its complete plan and real consumer Python to its original preflight; add import/native CLI wiring and original source/package/Hanlin preflight. |

The final per-file preimages/postimages and exact added/changed function names are in SOURCE.json and FUNCTION-BOUNDARIES.json (29,920 bytes, SHA-256 `e3fa33d647c03eacf01faf9b215c706af57aa27b87aeadc6d12383fd55635211`). No original function was removed. The original MiniApps runner/delegation and its native wire, SQLite, image-origin and cleanup oracles were not changed.

## Import and native orchestration

The exact options and prerequisites are also encoded in CLI-AND-BOUNDARIES.json. All commands below describe a future root-owned execution; placeholder digests must come from real successful producer/private metadata. These are not runnable admissions for the current uncommitted candidate.

### 1. Prepare a genuine destination

The destination must already be an authorized, canonical checkout of the **same final commit and CI bytes as the actual successful hosted Debug producer**. The importer does not clone, check out, synthesize dependencies, change permissions or borrow a protected workspace. Original SDK assets, source objects and native prerequisites must be supplied by their existing owner routes.

The reviewed request is an owned, hash-bound JSON file below build/. It names the repository, exact source SHA/tree, original workflow, run/attempt/job/branch, actual private draft and INDEX IDs, whole archive size/hash, capture manifest hash and exact original Debug admission. Its consumer_capacity names an owner, timezone-aware observation, explicit remaining peer growth and positive owner margin. Unknown growth is not zero.

Original private GET uses the existing gh transport and its real consumer account. No GITHUB_* producer environment is manufactured; no credential, authorization environment or global tool configuration is carried in the archive. The last independently reported normal-m1 observation was unauthenticated gh status, so private access remains an execution prerequisite unless root separately obtains a newer authorized observation.

### 2. Authenticate and import

```sh
python3 Scripts/CI/runtime27-debug-consumer.py import \
  --debug-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json \
  --debug-capture-request build/requests/original-debug-import.json \
  --debug-capture-request-sha256 <reviewed-request-sha256>
```

Required real context includes EXPECTED_CHECKOUT_SHA, explicit RUNTIME27_HANDOFF_TRANSPORT=private-release-assets, the exact original SDK selection and FAITHFUL_RUNTIME27_IDENTIFIER. The actual Python executable must satisfy the original dependency preflight. Xcode, Swift, SDK and selected runtime must match the original producer context.

Consumer.prepare_import_origin calls the normal imported private module's authenticate_debug_import_origin. This performs fresh original run/job and complete private draft/asset observations, requires the exact successful Debug job, downloads authentic bytes through the existing bounded transport and rechecks source and metadata before exposure. The surrounding workflow may have failed while that exact original Debug job succeeded; this distinction is verified, not inferred.

The complete archive is verified before restoration. Every carried member must have its original finite input/product role. Credential names, escape paths, special files, aliases outside the carried closure, duplicate members, byte/mode drift and foreign occupied destinations refuse. Only the original PBX/privacy projection seam can replace its own exact permitted preimages. Producer HQ/capture/plan/SDK receipts remain byte-identical.

A fresh free-space observation precedes full archive materialization. Required bytes account for the complete compressed archive, the complete unpacked upper bound, one 512 MiB transfer part, bounded metadata/preimages and explicit peer growth plus owner margin. Existing 6 GiB compressed/12 GiB unpacked and separate 64 MiB Debug INDEX limits remain. This is a storage budget only, never a source/native grant or a replacement for root allocation.

The eight added libraries are exact original shared-app-ownership proof paths for FirebaseCore, FirebaseCoreInternal, FirebaseInstallations, GoogleUtilities, GoogleDataTransport, PromisesObjC, PromisesSwift and nanopb. Missing, ambiguous, aliased, foreign or changed archives refuse. The capture selects each archive individually; it does not copy all Products. The unchanged pre-UI verifier reruns nm on actual restored archives.

Only this authenticated factory issues the process-local origin. Its constructor, registry and type identity reject caller dictionaries, saved receipts, a new instance, serialization and a separately loaded module identity. Consumer passes the **same object** directly through the original SDK/plan/embedding checks. Raw observations and the later ADMISSION.json are receipts, not capabilities.

### 3. Verify the genuine consumer context

The captured producer Python remains part of the immutable complete plan. It is not installed or impersonated. The actual consumer sys.executable/resolved binary/version/hash are separately bound by the unchanged original runtime_dependency_preflight. Its fixed output must be absent on first import; collisions refuse without overwrite. Later use rechecks the current executable, original preflight body and current dependency hashes.

Before admission and before each imported native command, preflight_imported_original_sources reuses:

- Original HQ verify_actual_sources: current Source/Vendor blobs, generated privacy, current lock/build pin equality, and every real SourcePackages checkout's exact Git HEAD and clean status.
- Original prepare-hanlin-sdk.verify(pin): full current pinned package source/layout/blobs/manifests, compared to the successful build's complete original Hanlin proof and committed Hanlin pin. initialize/fetch is never called.

The existing HQ OUT binding is scoped to a new consumer audit directory and restored in finally, including every failure. Producer receipts are rehashed before/after and remain unchanged. Original verifier implementation bytes are recorded and rechecked. The source helper hashes are `67d57cb66397add1ea94d20081b6a5ca824cb376295b7f1dd5b02a197ef31831` (HQ) and `5c4dafad120a3b6b7f9dc21bc7f0687e53fbbaf20ef876efaee939aff1064a1c` (Hanlin preparation source). The live origin is checked around the preflight.

Successful import writes a separate `build/artifacts/runtime27-debug-consumer/import/ADMISSION.json` with status IMPORTED_ORIGINAL_DEBUG_VERIFIED_NOT_NATIVE and zero native credit. Fresh original SDK/current_mirror/source/Clang/signature/nm verification is still mandatory.

### 4. Explicit native selection

Every later invocation reads the exact prior admission and request, reauthenticates terminal producer/private metadata, verifies the retained archive and source again, and issues a **new live origin in that process**. It does not trust the saved JSON as authority or redownload already exact retained bytes unnecessarily.

```sh
python3 Scripts/CI/runtime27-debug-consumer.py matrix \
  --debug-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json \
  --imported-debug-admission build/artifacts/runtime27-debug-consumer/import/ADMISSION.json \
  --imported-debug-admission-sha256 <actual-admission-sha256> \
  --selection Scripts/CI/runtime27-debug-hanlin-phone.inputs.json
```

Other unchanged explicit selections are runtime27-debug-hanlin-ipad.inputs.json and runtime27-debug-study-ipad.inputs.json. Phone consent has one selected method. iPad consent additionally requires its original Safari oracle. Study has three selected methods plus its original Safari oracle and exact three-provider source witnesses. No original oracle or corpus requirement is removed.

MiniApps uses `miniapps` or separately `miniapps-recovery`, the same imported-admission pair, and `--miniapps-inputs Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc.inputs.json`. The original standalone producer App and complete source/export/current-product/paired-image/wire/SQLite prerequisites remain mandatory. Mini3 and recovery1 are separate fresh scopes.

Imported `hosted`/Host6 and build operations explicitly refuse the imported-admission options. Host6 still requires its own original additional native-target build and corpus prerequisites; this work does not make that route compile-free. Existing local hosted/build behavior remains unchanged.

The native boundary remains the original run-faithful-ipad-matrix or run-current-miniapps-native invocation after all preparation gates. Their actual simulator/case/oracle/cleanup checks determine acceptance. Operation output directories and command logs must be fresh; previous results are retained and never silently overwritten or deleted.

## Actual control history

All controls ran on Google with real temporary files, Git repositories, archive construction/restoration and original verification methods. Service, Apple execution, source-admission or live-origin boundaries are explicitly doubled where named. No fake native result or application reply was generated.

| Actual attempt | Result and meaning |
|---|---|
| 01 | 23 PASS; 11 new private-import methods errored in common fixture setup before importer execution. A tracked workflow was absent physically in the sparse checkout. Its exact existing Git blob was then used for that fixture. |
| 02 | Genuine R1 RED: Release extra field accepted. Genuine R2 RED: the factory rejected its own legitimate download-count change. |
| 03 | Genuine R3 RED: a permitted original header alias could carry a canonical unreviewed root file. Separate ordinary import positive passed. |
| 04 | 6 archive +13 private +2 alias controls PASS after R1–R3 corrections; all source hashes unchanged during execution. |
| 05 | 4 original source/package/Hanlin preflight controls PASS on their first execution; original output context and producer receipt preservation checked on success/failure. |

Exact RESULT hashes: attempt01 `dd11a3c6c380dbcf92faa0a01db5d8749dc856b5fbe45c0f6b7d32f35f28b5db`; attempt02 `4d0b71c412346c1d4227bf9e24ec800c3041a433dbd1982b999d2e41851746c1`; attempt03 `c7674f54e2ca6c7a50ce6ff615ad0087932811b3ee4045c968dd8f24d16ce3e1`; attempt04 `fb842c20011795acaf771807086e5a2f852f1818a34a7a8c33b65d12e22c9570`; attempt05 `7052ed51f88f9740a8c394c8421b90cf974e82c5328df345437e03df457a2da2`.

There was **no final 44-case suite run**. The retained record covers 44 distinct methods: 19 unchanged prior outcomes, 21 correction outcomes and four new preflight outcomes. CONTROL-HISTORY-v2.json (52,680 bytes, SHA-256 `43d7d2cca1b2445305ed00a551358724df477f30dea46fc8293778128ca6e776`) records each actual command, raw-log hash, latest result and current method AST identity. Method equality alone is not claimed as a full transitive dependency proof. The four source-preflight additions do not change the R1–R3 tested functions; the producer capture/archive/retention controls outside those changed boundaries were not replayed.

The first history parser counted 43 because one original unittest's status followed a retained ResourceWarning on another line. Its original receipt remains; v2 reparsed the retained stderr and corrected the count without rerunning a control. Initial setup warnings and all RED output remain literal.

## Independent review and remaining execution prerequisites

SDK reviewer closed R1/R2, verified all nine final source copies and unchanged live-origin/embedding slice. Its final review is `/mnt/development/projects/evidence/otz-pro03-debug-sdk-20261201/debug-original-import-implementation-independent-20261202/candidate03-final-slice/REVIEW.md`, 5,779 bytes, SHA-256 `6777dd2b4126353ad77ee88ac085cc99e01fd82354a29c2d600700458f1c81bc`. Mini independently closed R3/R4 from actual source/control receipts. Its final review is `/mnt/development/projects/worktrees/Maktabah-otz-pro03-miniapps-native-catalog-20261202/build/artifacts/debug-original-import-independent-review-20261202/closed-candidate03/REVIEW.md`, 10,787 bytes, SHA-256 `cf3e64543199741e3ba0b9e556460c61e35a6aadc485b109efc96b5df412a84c`. Reviewers ran no controls or native work.

Root's original protected-Mac inventory found 17 of 23 required future SourcePackages identities absent and six present but unqualified because of retained foreign alternates (with a Kit pin mismatch as well). That is a genuine execution prerequisite; this importer does not repair/fetch/copy those checkouts. The new original preflight refuses such a destination before UI.

A future successful build on the same final source/CI commit, its actual captured private artifacts, verified consumer private access, exact source/dependency restoration, actual Apple toolchain/runtime, original SDK/current_mirror and specific native oracle/producer inputs are still required. No successful producer workspace or archive has been assumed. Hanlin9bc/original38d Debug remain the existing pin/profile; all-three SDK, Live/provider, full Study22, Library/Search, Release/device, signing and TestFlight are separate unchanged gates.
