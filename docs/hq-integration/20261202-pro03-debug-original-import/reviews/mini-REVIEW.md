# Independent Debug importer review — MiniApps / native consumer slice

## Decision

Accepted for the bounded SOURCE slice on candidate-03-r4-final. R3 and R4 are closed by the reviewed original-source corrections and the author's retained focused controls. This review grants no live import, SDK, App, native UI, Release, device, archive or TestFlight acceptance.

Reviewer: OTZ-PRO-03-MiniApps. The reviewer executed zero tests, native processes or GitHub/Apple authentication/API calls, and changed no product, test or shared source. The parent remains the sole integrator and executor. Release archive factoring, private authenticated origin/factory internals and the imported embedding seam belong to the independent SDK reviewer; this is not a duplicate whole-change review.

## Exact source custody

Original base: be6005e59dbeaf25bfd6f943e3909fde30bd99af.
Author branch: otz/pro03-debug-original-import-20261202.
Canonical packet:
`/mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-original-import-20261202/build/debug-original-import-20261202/candidate-03-r4-final`

- SOURCE.json: 1,888 bytes, SHA256 2db3534b2c2e6490870a00014717eae5888140c732da15b826a0cf007f339aff.
- R4-only DELTA-from-candidate02.diff: 16,770 bytes, SHA256 0a3273f64a498f0805c96d102868026e2ad5c8b1bd2b5465ab9c320b4f88b996.
- Final runtime27-debug-consumer.py: 106,879 bytes, SHA256 acb3c3c779bfe26264fe3ca974a353d2d9d5b2c14ff64a03721079df05f646ad.
- Final test-runtime27-debug-consumer.py: 115,731 bytes, SHA256 f75538967889d45710061349a1aa396cc9c41ab33de0393cd8dd632d1aaf1707.
- original_editor_mac_projection.py: 15,600 bytes, SHA256 8829de1d86bd306effd38327279e2b9e39aa58e303ce9c5094642b40000234e1; unchanged through all three packets.

The final manifest and narrow delta were read from the canonical GCP packet. During the transient Sentinel outage, exact local copies of the final runtime, tests and actual R4 receipts were independently hashed and read. These match the subsequently closed canonical manifest and the actual control result's source hashes. The final custody sealing command rechecks all nine packet source members, without executing them.

The initial HOLD remains immutable at:
`/mnt/development/projects/worktrees/Maktabah-otz-pro03-miniapps-native-catalog-20261202/build/artifacts/debug-original-import-independent-review-20261202/initial-review/REVIEW-NOTES.json`
(5,328 bytes; SHA256 2ea96ffb796a2345ab30e268ec1253739f3b526cdab8a8ab822829a0cedee8af).

## Host archive and projection review

The capture requires the exact original eight POD names and the original direct pre-UI shared-app-ownership proof. Each original library path, size and digest joins the real proof and a unique regular Debug Products archive; aliases, ambiguity, wrong names and foreign roots are refused. The receipt explicitly says that native symbol proof is not replayed. Actual package/library compatibility remains subject to the original live producer and verifier; this is not a substitute archive or engine.

Captured input/product members are closed against their role inventory. Additional raw evidence remains permitted only within the original declared raw-evidence subtrees; this is not a claim that every raw log file is individually a source-proof input. The finite source/input role check runs before materialization, followed by genuine original local-input selection and source-gate revalidation.

All eight pre-existing projection function ASTs were compared with the immutable original and remain unchanged. The added materializer admits exactly the compiled PBX and PrivacyInfo bodies, verifies original/generated hashes, checks current canonical-or-identical-compiled preimages, preserves preimages in a new owned directory, reads writes back and invokes the original privacy semantics. It does not grant native acceptance or claim transactional rollback.

## R3: pre-materialization alias authority — closed

Initial candidate01 followed an allowed Pod header/modulemap alias using canonical-path checks only. Its target could enter the selected set outside the original role roots. A source-level example was an original FirebaseCore public header pointing to a canonical absent unreviewed.txt in the checkout root. The original restorer would not overwrite an existing differing file; the defect was authority to create an otherwise unreviewed absent destination before the post-materialization source gate. Authentication was not claimed to be bypassed.

The candidate02 correction derives the allowed original Pod, public/private header and target-support roots from the existing Clang Pod and captured original module-map roles. It carries that same role tuple through every alias hop and checks both target and resolved leaf before restore. Permitted header/modulemap suffixes and directory/link roles remain explicit. Candidate03 preserves this correction.

The actual retained negative control failed on candidate01 (RuntimeError not raised) and passed after the correction. A positive actual archive/factory fixture preserves the original same-Pod header and generated-modulemap aliases. The tests use genuine temporary Git/files and the original capture, retainer, archive and importer functions; service and Apple admission boundaries are explicit test doubles.

- RED RESULT: c7674f54e2ca6c7a50ce6ff615ad0087932811b3ee4045c968dd8f24d16ce3e1.
- RED raw stderr: 1,004 bytes, 9863f7c046aa2352bd32a7990c06a7c6a4d080d58ada5c8d4d9f9b9650914269; one selected FAIL.
- GREEN RESULT: fb842c20011795acaf771807086e5a2f852f1818a34a7a8c33b65d12e22c9570.
- GREEN raw stderr: 487 bytes, 0c02f97b1cdc567acdf294bdae2136c7e168175cec81b330311772282668cd3d; two selected PASS.

Both raw logs were read and hashed independently and match their original result records. No controls were rerun by the reviewer.

## R4: genuine source prerequisites before UI — closed

The unchanged original Mini collector calls HQ verify_actual_sources, which requires each real SwiftPM checkout at the build's pinned Git revision with clean status, then the original Hanlin source verifier. These are real external source prerequisites, not reconstructed receipts. Previously the import path did not establish them before native dispatch.

The added preflight_imported_original_sources now runs during prepare_import_origin, before imported context and any UI dispatch:

1. Recheck the same live origin and record the exact original verifier implementation hashes.
2. Bind the successful build's package pins to the actual original lock and its Hanlin proof to the committed pin.
3. Call the unchanged HQ verify_actual_sources function. The temporary output directory is assigned through that function's real __globals__ dictionary, not a detached runpy result copy. ROOT, __file__ and the old OUT are checked; OUT is restored in finally on every exit after assignment.
4. Require the new original source inventory bytes to equal the producer inventory.
5. Call only the original prepare-hanlin-sdk.verify(pin) API and compare its entire returned proof to the successful build. initialize, package resolution and fetch are not invoked; Git prompts and lazy fetching are disabled for these checks.
6. Recheck producer receipts, verifier implementations and the live origin, then retain separate consumer audits and an honest terminal result.

The original verify implementation's source identity is 5c4dafad120a3b6b7f9dc21bc7f0687e53fbbaf20ef876efaee939aff1064a1c. Its full verify body was read in the retained original-function observation; root independently joined the complete 4,150-byte public be600 file to that hash. Original HQ source is 67d57cb66397add1ea94d20081b6a5ca824cb376295b7f1dd5b02a197ef31831, and original Mini driver is ad916998d234504b487f765a07cde2c18b30847678fc1afa037081feb291dee2. The separate initialize/main path was distinguished from verify; no permission or initializer behavior was invented.

Actual R4 first-attempt RESULT is 3,614 bytes, SHA256 7052ed51f88f9740a8c394c8421b90cf974e82c5328df345437e03df457a2da2. Raw stderr is 1,010 bytes, SHA256 987b0fb6cba0fb8e50da76e885fc44c0287a20012565e88e9020b77fa197dfd6: four selected tests PASS, 6.427 seconds. They execute the real original source/Hanlin verifiers over temporary Git repositories and explicitly double the separately tested live factory.

The reviewed controls cover the successful source/package/proof path, missing/dirty/wrong-revision package refusal, changed tracked source/SDK/proof refusal, output-context restoration, producer receipt preservation, initializer exclusion and actual Consumer early refusal before context/native dispatch. They are portable source-bound controls, not Apple/App acceptance.

## Python, origin and original native delegation

The first actual consumer Python preflight requires the original fixed destination to be absent and runs the original dependency preflight. Later commands recheck the actual executable invocation/resolution, version, size/hash, UID, retained original preflight and its source hashes without overwriting it.

The normally imported private module owns one live capability retained by the Consumer and passed through target-plan/SDK pre/post checks and context checks. A persisted ADMISSION references prior receipts and triggers fresh original authentication; no capability is serialized or recreated by a duplicate runpy module.

The original MiniApps chain remains prepare → one original product export → original three build trees plus separate UI-export custody → original producer restore → original execution → finally original collection. Its original source, loaded-image, wire/SQLite, selected-case, zero-skip and cleanup guards remain delegated. The separate recovery result is not relabelled as one of the original three cases. No extra App build was added.

## Remaining actual execution gates

This source approval does not supply normal-m1 GitHub authorization, an actual successful hosted product/export, coherent original SDK/materialized package sources, or a native allocation. The separate SDK owner's actual Mac inventory reports 17 of 23 package checkouts absent and the six present checkouts unqualified; this review did not reread that host or infer a current reservation. The new early gate must refuse such prerequisites. Their restoration/resolution is a separate original preparation phase after exact-source publication.

The existing full source, SDK signature/ABI, App/runner/xctestrun, actual toolchain/runtime, post-UI and acceptance-oracle gates remain required. Default/full-three/Release behavior and private authentication/embedding have their own independent reviewer. No source approval here closes Native116, Study22, Release136+2, Hanlin Live, MiniApps3, Recovery1 or physical-device gates.
