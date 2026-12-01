# Original full-v40 in one hosted job

This change adds one manual workflow on the existing standard `xcode-27` runner. It composes the original same-source app/UI build, the original full-v40 cancel/resume/install/relaunch acceptance, and the original retained-simulator Reader/Inspector observations. All observed evidence stays in authenticated unpublished Maktabah release assets. It does not dispatch or register the workflow, produce SDK admissions, freeze a final UI profile, or grant native acceptance from its portable controls.

## Source and prerequisite boundary

Implementation parent: `efb765baf793dfc3f81b8fc14e19a3623c3c3838`.

The new workflow, controller and retainer are downstream orchestration. The original HQ builder, v40 installer, v32 UI implementation, v40 UI adapter, native shell acceptance, private transport and interruption helper remain unchanged in this donor. The separately reviewed installer repair `c443bfb6a0d04f61f2788fb261df233df10d2c57` must be integrated by the owner before execution. It provides the boolean `--final-product-source` route; this workflow does not copy its source verifier.

The final execution commit H must contain genuine completed three-variant hosted SDK admissions, their Maktabah private mirror, all three final-source bindings, and a separately frozen original full-v40 UI profile. None is synthesized by this change. The original profile's required settings collector must also exist. Preparation checks the profile's own bytes against HEAD, then calls the unchanged `source_context(require_frozen=True)`. The profile still excludes itself from its own input hashes. The controller's literal `REQUIRED_PROFILE_INPUTS` adds a reviewed fixed list to the original profile closure; it includes all new execution files, the source-route helper, final-source proof, owner verifier, three selected SDK configurations and the eight canonical Inspector sources.

The actual workflow dispatch, REST run and its one REST job must agree on repository, source SHA, branch, workflow, run/attempt and runner identity. The runner must be the real Darwin arm64 standard hosted `xcode-27` job. Its authenticated `started_at` anchors the budget, including checkout and setup time. No GitHub environment identity is manufactured.

Before private SDK downloads or the app build, the unchanged owner approval wrapper verifies the exact H using its original pinned verifier, policy baseline and signed exception registry. The workflow uses the existing `secrets.MAKTABAH_OWNER_VERIFICATION_KEY || vars.MAKTABAH_OWNER_VERIFICATION_KEY` fallback and pinned `cryptography==43.0.3`. It does not read or move a private signing key. The owner report and its stdout are retained privately. The signed registry is independently verified by that original guard and is not added as a self-referential UI profile pin.

The only transport credential is automatic `secrets.GITHUB_TOKEN` exposed as `GH_TOKEN`, with `contents: write` and `actions: read`. The original hosted admission validator explicitly requires `hosted_transport.repository == davidpovarsky/Maktabah`; the raw Anytype producer draft is not a cross-repository token fallback. No new secret, environment variable store, Apple credential or runner class is created.

## Exact original commands

After original source admission and toolchain selection, the controller invokes these commands once, in order:

```text
python3 Scripts/CI/hq-stage2-focused-apple.py --build-for-testing \
  --derived-data build/DerivedData --original-editor-routes \
  --simulator-data-profile production

python3 Scripts/CI/library-v40-focused-native.py --expected-sha H \
  --reserved-other-bytes N --os-margin-bytes 2000000000 \
  --final-product-source

python3 Scripts/CI/reader-full-v40-ui-observation.py execute \
  --owned-simulator U --installation-result R \
  --inspector-core-source Tests/HQ/full-v40-hosted/TorahInspectorCore-23db
```

H is the authenticated current checkout. R is exactly one new successful original installer `RESULT.json`; U is its canonical retained UUID. N is the explicit dispatch reservation plus 2 GiB reserved for private retention workspace. A missing, failed, foreign-source, overwritten or ambiguous installer result cannot enter UI acceptance. The original driver revalidates source, installed images, the actual corpus, original receipts, full natural memberships, test identities and zero skips. No prior native receipt is relabelled as this job's result.

The existing generic `preserve_original_build_audits` function saves the three original compiler-time source/Hanlin audit files before later original verifiers re-observe those paths. The same actual HQ build and the same installed simulator serve both stages. The simulator deletion option is never passed. The subsequent original UI shutdown/retention check remains required.

The final gate still requires the exact two original v40 cases, complete natural Inspector memberships and the original reported workload semantics. The wrapper records only `original_ui_observations_complete` and `original_natural_workload_gate_met` when these original results complete. Its `full_v40_ui_acceptance`, `full_performance_acceptance`, `full_row_rendering_acceptance`, physical iPad, full Native116 and full Release114 fields remain false. The original successful UI status explicitly still requires metric review.

## Time budget and truthful partial outcomes

GitHub documents a six-hour execution ceiling for hosted jobs: [Actions limits](https://docs.github.com/en/actions/reference/limits), read 2026-11-30. The YAML is bounded at 360 minutes. A larger YAML number would not extend that ceiling.

| Phase | Infrastructure envelope | Required remaining time before start |
| --- | ---: | ---: |
| Original app/UI build | 7,200 seconds | 9,300 seconds |
| Original full-v40 installer/controller | 16,200 seconds | 18,300 seconds |
| Original retained UI/controller | 9,000 seconds | 11,100 seconds |
| Private retention reserve | 1,800 seconds | Reserved throughout native work |
| Final drain/receipt margin | 300 seconds | Reserved throughout native work |

These are outer infrastructure envelopes, not replacement child test deadlines. The installer keeps its 14,500-second original native child bound and its original 1,800/10,800/600-second native phases. The UI retains its original 900-second boot readiness, 600-second install, original catalog compiler/execution limits, 2,100-second XCTest bound, original 600-second per-test allowance, original verifiers and cleanup. HQ's original unbounded subprocess calls are unchanged and run within the explicitly separate build infrastructure envelope.

The combined worst cases do not fit in six hours. This route is opportunistic: after checkout/setup/build consumes more than 3,300 seconds, the installer cannot be admitted with the full configured envelope and reserves. If a completed install leaves insufficient time for UI, UI is never started; the genuine completed installer receipt and raw evidence are retained. An infrastructure expiry is recorded as `INFRASTRUCTURE_BUDGET_EXHAUSTED`, separately from the unchanged original command outcome. It is never converted to a native pass or used to overwrite an original failure. There is no automatic second attempt.

Elapsed wall time from authenticated `job.started_at` is converted once per controller invocation to a monotonic deadline; a new phase does not restart the hosted budget. The controller also clamps each phase to the absolute retention cutoff. Only its actually created child and process groups discovered beneath that child are eligible for interruption. First interruption uses the unchanged helper's SIGINT so original Python cleanup can execute. Surviving nested sessions require a fresh matching process-birth observation before signalling. One absolute 240-second cleanup deadline bounds every process-table probe, group signal and wait; no additional per-group probes start after the remaining margin is exhausted, and an exception cannot restart the allowance. The final command-log witness has a separate maximum 45-second allowance after that same absolute cleanup deadline. An unknown/reused process birth, incomplete log witness or exhausted drain margin remains unverified. Unrelated process groups are never selected by process name. Off-group CoreSimulator agents are not claimed to have been independently drained by this Python wrapper.

Private retention is also bounded before the hosted kill. A slow or failed upload can remain incomplete; no closure is claimed unless every part and the final index pass original authenticated readback. Its small original terminal receipts and source inventory are published before large raw parts so later failure does not erase those earlier authenticated assets.

## Capacity and source delivery

Each of the three phases measures its own free disk before starting. Before any original SDK restoration, package allocation or app build, the workflow requires the dispatch input `build_workspace_bytes`, a positive explicit reservation reviewed by the integration owner. There is no invented default and the receipt explicitly states this is a reviewed declaration, not a measured build peak. Its scope is the expanded SDKs, packages, source copies, DerivedData and temporary outputs. The build requirement adds the exact compressed byte sizes of all three genuinely admitted framework archives, the 2,000,000,000-byte OS margin, the explicit external growth reservation and the 2-GiB private retention workspace. The receipt binds each selected admission path/digest, the route manifest digest, and the actual equal source/mirror asset sizes and archive digests. Missing, foreign or inconsistent archive records refuse admission before an original build command starts.

After the build, installer admission keeps the original 24,000,000,000-byte work floor plus 2,000,000,000-byte OS margin and adds both reservations. UI separately preserves its original 7-GiB floor and adds those reservations. These checks use the remaining free bytes at their actual phase boundaries. An earlier SDK runner's free-space observation is not treated as this job's capacity admission. The integration owner must derive the required build declaration from the qualified SDK inventories and available actual build evidence before a future dispatch.

The Inspector oracle directory contains only the eight exact original Swift files from TorahInspectorKit commit `23db0f84e88d9ee9c7053c49de86903fc7bb5785`, tree `39941eb7cebab6cf834c206c4317295b9c30761a`. All 52,276 bytes were materialized from existing authenticated Git objects after checking the complete original manifest, every byte count, SHA-256 and Git blob identity. The original canonical manifest remains at `docs/hq-integration/wave2-20261127/reader/natural-inspector-targets/TORAH_INSPECTOR_CORE_CANONICAL_BLOBS.json`, SHA-256 `970998c728f6096054c0005aa93ef5c23a299c341b48052d47588fdb707f47e4`. The original `qualified_core_sources` validator checks the delivered files again. This is an independent original source oracle; it does not replace the app's current TorahInspectorKit package pin.

The official v40 source/release/parts/database/count checks remain in their original drivers. The workflow does not download the corpus during preparation or portable tests, substitute a smaller corpus, or remove original capacity checks.

## Private retention

The dedicated identity and draft body are new. `GitHub`, `Publisher`, `Parts`, `archive`, and their digest/readback behavior are reused from the unchanged private transport SHA-256 `5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f`.

The 2-GiB retention reservation covers the bounded local archive part and small inventory/index/receipt workspace. Original `Parts.finish_part` closes at most one 512-MiB part, authenticates its upload and readback, writes the part receipt, then unlinks only that verified temporary part. Readback is a bounded pipe/hash stream, not a second local archive. Completed parts therefore do not accumulate locally; actual original output files remain in their existing directories and are not counted as new retention copies. The original transport code is unchanged.

The archive includes complete `build/artifacts`, complete `build/hq-stage2`, and the dedicated small `build/original-editor-hosted-metadata` root. This preserves nested Debug/Release SDK admissions, source/Clang/symbol proofs, and the actual per-job authenticated mirror responses and staging receipts referenced by the original route proof. General DerivedData, SDK archives, expanded distributions and caches are outside that selection. Each added root has its own exact symlink containment boundary; original file-mode, credential-path refusal, immutable inventory and authenticated part readback remain mandatory. All original result bytes are preserved, including failed/incomplete results. The final index is uploaded only after all parts and before/after identity/inventory checks succeed. Incomplete retention records no complete receipt and does not retry the archive.

The retainer's own live supervision log is outside the archived roots so it cannot invalidate its own closure. The durable draft/index and early original terminal assets identify what was actually retained. No public `upload-artifact` or Actions cache is used. The VM's simulator state is not archived; future work cannot assume U survives after the job. All acceptance dependent on that exact U must run in this same job before its end.

## Validation scope

Portable controls use actual Git repositories, file bytes and one real Python parent/separate-session child with a separate unrelated process group. GitHub metadata, native phase outputs and remote transport are explicitly synthetic test fixtures. The original archive/Publisher/Parts implementations process real temporary bytes; no GitHub, Apple, SDK, corpus, workflow or native request is made.

The retained validation history deliberately keeps each actual source and outcome separate:

| Source/phase | Actual result | Scope |
| --- | --- | --- |
| Initial controller `360f11f7` | 24/24 pass | Initial Git, filesystem, private transport and owned-process controls |
| Intermediate controller `0e160cb1` | 5/5 affected cases pass | First narrow process-drain follow-up; later review still found aggregate defects |
| Review reproduction on `0e160cb1` | 4/4 fail | Reproduces aggregate process probes, restarted cleanup allowance, missing build-space guard and overstated UI acceptance |
| Corrected controller `b282d1de`, retainer `642dfbba` | 31/31 pass | Corrected deadlines, explicit three-archive/workspace admission and original observation-only reporting |
| Final retainer `4cdd1404`, same controller/workflow | 7/7 affected cases pass | Six private-retention cases, including exact hosted metadata, plus the published repaired-installer inverse locator |

The final test source has 32 cases. It was not broadly rerun after the last retainer-only change: the seven affected cases were run once, and the preceding exact controller result is preserved. Every run reports zero failures/errors/skips on its passing scope and zero Apple commands, native cases, SDK downloads, network calls or workflow dispatches. The four historical reproduction failures remain failures. Raw results, logs, runner source and prior source bytes are retained under this evidence directory. These controls do not qualify the app, SDK, simulator, v40 install, UI or TestFlight.
