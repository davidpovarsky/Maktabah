# Original Release and imported Debug Hanlin proof routing

## State and source scope

This candidate is based on `04e5701f6e20e28f8b68c2a97eedbc4c46faebdc`, tree `57ba3df803732cf7628f114ef9679b97611a71b5`. It changes the two existing active consumers, adds one small consumer orchestration module and one focused control file. Root remains the sole source integrator and external executor.

One Root-allocated GCP control phase completed successfully: `job_bac3fe6b66ba`, 2026-12-03 09:13:37.381549–09:13:45.230362 UTC, outer exit 0 and controller elapsed 7.657 seconds. Its two selected baselines reproduced the exact old-format errors, then all eight candidate methods passed with zero errors, failures or skips. The three production bodies and focused test are unchanged from the statically reviewed candidate. This qualifies the stated consumer controls; it does not qualify an installed SDK, an App build, a private import, native execution, or the currently unbound package graph contract.

## Concrete defect and resulting behavior

The existing Release gate reads `hanlin_sdk_source["sha"]` at artifact admission and prepared-input summary, and its candidate dependency check always invokes the original legacy `verify(pin)`. Conditional imported Debug source preflight likewise compares `.sha` and always calls that verifier. A complete original application proof uses `revision` with an explicit application schema, so those active consumers cannot use the already admitted application route.

`runtime27_hanlin_source.py` delegates application source admission to the original FIS `reviewed_vendor_source_plan`. The existing composed guard authenticates the review, selects its original application contract, and calls the unchanged installed verifier with `check=True`. The adapter returns that entire original proof. It checks the authenticated contract, profile, revision and marker again, and never synthesizes a `sha` field or implements another SDK inventory or installer.

The committed HQ input selects `packages-v1` or `application-v1`. Omission retains `packages-v1`; its original `prepare-hanlin-sdk.verify(pin)` call and three-key dependency result remain intact, without full Vendor admission. Within application mode, only the already authenticated composed review supplies `source-v1` or `package-graph-v1`; omission retains `source-v1`. Unknown modes, selectors or proof schemas refuse. The original pending graph reader still refuses its UNBOUND contract before an installed check.

Release now extracts the pin according to that selected, freshly verified proof format at all three affected sites. The original build record, both before/after SDK proof files, candidate dependency record, generated-source checks and native/UI acceptance gates remain complete-record comparisons. The legacy summary field `hanlin_sdk_sha` contains the verified revision; the original SDK proof itself is unchanged.

Imported Debug changes only `preflight_imported_original_sources`. The original source/package audit, audit-output restoration, live factory capability rechecks, producer receipt immutability and whole producer-versus-current proof equality remain. Application mode authenticates the newly invoked verifier files before execution, repeats their physical digest checks around verification, and requires the adapter's declared implementation list to equal the caller's literal list. The ordinary hosted Debug build and the native dispatch implementation are unchanged.

## Actual executable closure and source registration

The application path snapshots these five host modules: the new adapter, FIS, the composed guard, the original System guard and the application helper. Static reads of all five show FIS loading the composed and System modules, and the composed observation loading the application helper. Historical System delegation uses the already loaded FIS namespace; it introduces no additional host Python module.

The original application helper separately authenticates SDK executable inputs. `verify_source` checks the selected immutable commit/tree and every contract source row. `prepare_application` obtains exactly `Scripts/SDK/install.py` and `Scripts/SDK/native_artifacts.py` from those Git objects into its original temporary bootstrap, loads the original installer/native helper, and invokes the original `--check` path for an existing managed SDK. Those original bootstrap bytes remain contract/Git-bound; this candidate neither stages them for its controls nor executes them. The graph branch retains the original non-generating `verify_package_closure`/`source_patterns` inspection.

The existing Release handoff `reviewed_driver_inputs` and final-push `reviewed_source` inventories include every committed `Scripts/CI` file. Once Root commits the adapter, it is included automatically and changes the exact driver-source inventory. Old producer receipts cannot be relabelled as receipts for the changed source. The two reader profiles do not invoke these consumers directly and have no existing membership for these caller files, so this patch does not invent reader-profile inputs. Any subsequent original source rebind and new producer admission remain Root-owned. Production input JSON, SDK Gitlinks, graph qualification and profiles are unchanged here.

## Actual focused controls

Exactly two selected baseline methods and the eight new candidate methods ran. No old test method or prior six-plus-six routing campaign was rerun. The baseline child returned 1 with exactly two errors, zero assertion failures and zero skips: `KeyError('sha')` in the original Release artifact verifier and `RuntimeError("Original Hanlin source receipt and committed pin differ")` in the original imported Debug preflight. The runner retained the actual exception type, message, arguments and exact original beforeimage file/function frames; neither result was a generic fixture/import failure. The candidate child returned 0 with all eight methods passed and zero errors, failures or skips.

The eight candidate methods cover:

1. Application artifact pin extraction, complete before/after proof equality and original full-UI acceptance refusal.
2. Application prepared-input summary and unchanged generated-Expo-source rejection.
3. Exact legacy dependency route plus explicit application source/graph dispatch.
4. The actual original pending graph reader refusing before the installed check, without legacy fallback.
5. Unknown mode/selector/schema, missing revision, synthetic `sha` and legacy-format fallback refusals.
6. Original marker drift and physical adapter-byte drift refusals.
7. Imported application proof through the original package/source auditor, unchanged producer receipts, original output restoration and both live-origin calls.
8. Imported package, whole-proof, implementation and producer-receipt drift refusals.

The tests reuse the existing Release, prepared-input, imported-source and HQ fixtures. Fixture Git repositories, original contract readers, marker checks and original source/package auditing are real. Positive application admission is an explicitly labelled double that calls the original composed application observation; its installed inspection and positive graph reader are doubles. The live private-origin capability, complete UI packet and prepared-input external tools retain their existing declared fixture boundaries. No full Vendor/history gate, SDK installation, SDK check subprocess, graph generator, Swift, Apple command, download, import or native dispatch is permitted in these controls.

The original HQ fixture patches the shared `runpy` module to return its actual loaded FIS/helper dictionaries. The new fixture's `patch.dict` replacements therefore remain active when the adapter subsequently loads those exact paths. Static peer review independently confirmed this connection, and the actual selected controls completed through those declared fixture boundaries.

## Actual custody and source integration boundary

The actual single GCP phase used the retained finite HQ supervisor and reaper: normal UID999, a 30-second phase deadline plus the unchanged 20-second owned-group failure drain, 8 MiB owned storage and a 4 GiB free-space floor. The six inherited Git routing/object overrides were guarded before fixture Git, and temporary paths remained beneath the owned phase. Both direct children were reaped, both groups were empty, and there were no signals or cancellation requests. All 59 execution inputs (2,126,608 bytes) remained unchanged. The original HQ and added explicit Git calls retain 20-second subprocess limits; the original imported-source fixture repository helper has no individual timeout and was covered by the outer finite group bound.

Canonical actual evidence is `/mnt/development/projects/evidence/otz-pro03-runtime27-hanlin-proof-routing-20261203/controls01/`. `RESULT.json` is 41,292 bytes / SHA256 `0b53f5360eb2e17487ab1a7b91b600510b06265aad7e9494b9576da8634dcb8d`. Candidate stderr is 1,724 bytes / `255e65ed849b6c775f0c87bda33c45cdb7d90536a543567f012bb2ac9d87af94`; candidate outcome is 1,035 bytes / `87ceaef1be8c1fb1ccd9876a6f51f0761cbc3facb46ce865d42c052d1d8da309`. Root independently joined all 59 inputs and six raw streams/outcomes (14,347 bytes), including both complete baseline traces. Static source review is `e4c2e560c3b69e87519b3877bb739691ea350cc9295fbd2a5aea98bfdd1a717d`; control-plan review is `621bb21608fdc4598aab1d37d84f65add0e9f034cc63dfab3fdcad6d7547006a`.

Root remains the sole shared-source writer, committer and publisher. The next source integration contains only the four reviewed Python files, this handoff and one project-board append. SDK pins, production JSON, pending graph qualification and the five product/native trees remain outside that change. No additional tests or SDK/native operation is implied by this handoff.

Root independently accepted the exact control/source scope in `/mnt/development/projects/evidence/otz-pro-coordination-20261201/future-editors-integration-20261203/runtime27-hanlin-routing-controls45/ROOT-ACCEPTANCE.json` (4158 bytes / SHA256 `638f34526c7f626d9cfa9f1d767352285412f0a83f6c15b73275a5963330d7e4`). The separate source46 committer reads that immutable acceptance directly and preserves its raw bytes in the commit custody. This control acceptance is not an SDK, graph, native or App qualification.
