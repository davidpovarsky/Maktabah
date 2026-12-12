# COMPLETE-SOURCE-RECOVERY — source/evidence closure only

Zayit schema3/v42

**Complete recovery of the 14 identified product-delta payloads and the original native evidence. This is a docs-only review packet. Actual integration and release readiness are not asserted.**

This additive recovery follows historical evidence commit `4d7b10946d827bbbbf5a91519a9aec741f337f10` on `otz/ariel-zayit-recovery-evidence-20261212`. The original 17 files, including `README-INCOMPLETE.md` and `MANIFEST.json`, are preserved byte-for-byte as the record of the earlier host outage and 11/14 recovery. Their historical “missing” and “rawAttached=false” statements describe that earlier checkpoint. This document and `MANIFEST-COMPLETE-SOURCE-RECOVERY.json` describe the later recovered material.

Prepared by Tamar (תמר), agent `agent-1455ef1652d541dc8323292dc22bb6d3`, run `chat-c4f6da10b60442b1845e8355000ce8c5`, conversation `conv-58f13cb2966d45e2b6ec953a516bda90`. Source recovery and review were authorized by Ariel. Publication of this additive packet awaits Ariel's concrete review; no product Source, Vendor, Scripts or workflow path is changed by the proposed commit.

## What was recovered

Fresh GCP inspection at 2026-12-12T19:14:35Z read the original worktree `search-zayit-publication` at clean HEAD `3faf1eaa236deff7c24a3e76a51340c289089171`. All three Swift payloads missing during the outage matched their previously recorded sizes, Git blobs and SHA-256 values. A separate full comparison at 19:17:06Z confirmed all 14 base/donor pairs against release base `61ef2a4e1e7f235116618cf432e9756ec60ccea4`.

The payload directory now represents all 14 identified product paths: 196,516 bytes in total. Eleven byte-identical originals are inherited from the historical packet; the three missing Swift files are added. These are the relevant product delta, not the entire donor tree. No source was recreated from descriptions.

All original raw copies below were read from their physical GCP paths, copied without reformatting, checked by size/SHA-256/Git blob and checked again after transfer. The actual original native query ran once at 18:23–18:24Z. Recovery did not rerun it, compile, rebuild the corpus, or package an artifact.

## Exact source join: 24/25 without the original C companion

The original producer INPUTS contains 25 source inputs. Its full bytes are now attached, not reconstructed. Every one matches the recovered donor.

| Proposed source composition | Matching original inputs | Meaning |
|---|---:|---|
| Base 61ef + 14 product payloads | 24/25 | Ten matching changed inputs from payload, fourteen already identical in base, one missing HQ C consumer |
| Base 61ef + 14 product payloads + original C companion at its actual Tests/HQ path | 25/25 | Conditional source equivalence only; not an integrated or compiled candidate |
| This docs-only evidence commit as a product tree | Not integrated | Product source remains the base tree |

The additional original input is `Tests/HQ/search/CurrentZayitFFIQueryConsumer.c`, 1,649 bytes, SHA-256 `af8e19f26b8a1381b5e686bd4fbec37620deda41438c6fe8942d8fb8409034da`, Git blob `3e10f0764f0bf2598dd1a31bd8d1defe57004ed8`. It is absent in 61ef and is preserved here at `evidence/original-source/Tests/HQ/search/CurrentZayitFFIQueryConsumer.c`. It is an original test/consumer input, not a fifteenth product change.

`SOURCE-JOIN-25.json` records all 25 rows and both compositions. The 25/25 comparison is explicitly conditional on Eitan's later integration of the C input. The new manifest uses `sourceEvidenceClosureComplete=true`, `integrationReady=false` and `integrationStatus=PENDING_EITAN`. Closure means all 14 identified product payloads, the original C companion, original runners and the bounded raw native evidence are available for review. It does not mean an integrated candidate, executable intake, Apple/package acceptance or authority to merge runtime paths. The earlier manifest's `intakeReady=false` remains its historical flag and is not repurposed. The unchanged original query runner is also preserved under `evidence/original-source/Tests/HQ/search/run_current_zayit_schema3_queries.py`; restoring a test route is a separate owner action.

The producer compiled original source `8b2437c413e204b1bc4251bac9e2299c84102ef8`, whole-tree equivalent to `37de5a19ca0b036e7fcaf6daf1843f719d71875d`, tree `74aaa017a9f653e3ba09467340e29cb3ea9498e4`. The comparison binds the original 25 inputs to donor 3faf and the proposed composition; it does not assert whole-tree equivalence of 61ef+14 and the donor.

## The eight test/runner changes

All eight paths between 37de and 3faf are under `Tests/HQ/search`; their unchanged bytes and full identities are preserved under `evidence/original-source`. `EIGHT-TEST-SOURCES.json` records their exact roles.

| Role | Original files | Connection to this delivery |
|---|---|---|
| Direct producer/query evidence | run_current_zayit_schema3_full.py; run_current_zayit_schema3_queries.py | Exact bytes match the attached producer and query ACTUAL_RUNNER files |
| Supporting prior source-admission controls | run_zayit_live_source_changes.py; ZayitNativeIndependentCancellationAcceptance.swift; ZayitNativeCreateObserver.c; run_zayit_native_independent_cancellation.py | Producer validates prior live-source and independent-cancellation receipt hashes; these controls are preserved, not rerun |
| Other retained cancellation sources | ZayitNativeCancellationAcceptance.swift; run_zayit_native_cancellation.py | Historical control source only; no new result or extra acceptance count |

The C query consumer is a separate original input already present at 37de; it is not one of those eight changes. The 25/25 source join includes it explicitly. The six supporting/historical sources are not newly required product changes or new passes. The native 19 runner imports only Python standard-library modules, validates existing producer/native inputs, and invokes the existing real C consumer. It does not invoke these six controls.

## Raw evidence

Paths below are relative to this directory; every full hash is in the complete manifest.

| Original item | Attached path | SHA-256 |
|---|---|---|
| Producer 25-input binding | evidence/raw/zayit-schema3-v42/INPUTS.json | b2adf4c2367e604704d0b7af21e650628a014e4d2436f980ca164000de301c14 |
| Producer terminal result | evidence/raw/zayit-schema3-v42/RESULT.json | 5c0d96551ed5b962b7edcfeee2795180eb16f9a8cec6e6a9f1ce07c4e23208eb |
| Native 19 result | evidence/raw/zayit-schema3-v42/native-query-01/RESULT.json | 72e3c9df55d76738ffe205c2e0a921808830e08a158e6b538218c39d0ff39a26 |
| Native frames, 403,427 bytes | evidence/raw/zayit-schema3-v42/native-query-01/FRAMES.json | 20f25c7c03056206220386f261a1f064720c2c7e6640d0e982805bc9e0292604 |
| Native input observations | evidence/raw/zayit-schema3-v42/native-query-01/INPUTS.json | 355c9a3562b651345aa3d10831c166fce3d7de7d3f6d587d49a8f57fa597aeb1 |
| Native unchanged runner | evidence/raw/zayit-schema3-v42/native-query-01/ACTUAL_RUNNER.py | 44faa1ec6eaded7664ce8060ca174e9b14723cd441746acca3f00bb259dc75f3 |
| Supervisor terminal closure | evidence/raw/zayit-schema3-v42/query-supervision-20261212-tamar-01/RESULT.json | 5150ce7f0841c207f690b7b2479c090769d37bad18224aacb9c634ef9e66cd02 |

Original compiled-build INPUTS (25 rows) and RESULT are also attached under `evidence/raw/zayit-source-admission/build-01/`, preserving the source-to-binary receipt links. Original producer ACTUAL_RUNNER, supervisor ADMISSION, START, RESOURCE-SAMPLES, SUPERVISOR and stdout/stderr are also copied. Empty stderr files remain empty originals. Source/journal/index observations embedded in raw JSON retain their original integer values; no JSON reserialization was used for raw copies.

The producer completed 8,300 books / 4,176,761,356 index bytes on December 10. The one native query job `job_f1a887a70960` passed 19/19 with the original acceptance conditions. Supervisor PID 1793275 and child PID/PGID 1793327 closed; two terminal owned-process observations were empty. Peak owned RSS was 139,726,848 bytes. This is original Linux current-source/full-v42 acceptance only.

## Performance and release boundaries

Cold whole-engine opening was 58.323940486996435 seconds on the allocated GCP CPU; same-process reopen was 0.03519642900209874 seconds. The first number includes source hashing/admission and the rest of engine opening. It is not an isolated hash duration or an Apple performance measurement.

The existing verified process-local source-identity cache and cancellation boundary are unchanged. No persistent trusted-hash shortcut, lowered identity rule, new cache, speculative optimization or acceptance modification was introduced. Native frames retain source locators and canonical results; total-hit results are not occurrence-position counts.

Release base 61ef is schema2. The recovered 19/19 schema3 evidence must not be relabeled as a passing 61ef Apple candidate. The historical Apple source closure `2eda5426bb7dd6be27484faf446d0581831312a2ec2e3faba6f9ae452a7eaa17` and SOURCE-STAGING remain PREPARED_NOT_EXECUTED / SOURCE_STAGED_NO_BUILD. A genuine source-bound Apple framework, original current-source native controls, app/device checks and packaging gates remain open under Eitan/Codex ownership.

Packaging's existing reserve stays **7 GiB (7,516,192,768 bytes)** plus required new output capacity. GCP source-copy admission observed 2,378,723,328 free bytes; that supports this small recovery copy and does not admit packaging. No packager, producer, simulator, compiler, workflow dispatch or release action was started.

## Review and next owner action

Ariel reviews this additive docs-only packet and its exact manifest before publication. The intended branch update has expected parent/head `4d7b10946d827bbbbf5a91519a9aec741f337f10`; a changed head requires new review. Root Source/Vendor/Scripts/.github subtrees and the historical 17 files must remain identical.

Eitan can inspect the original product payloads, the additional original C consumer and the unchanged runner, then arrange a separate source integration into his isolated lane. Such an integration must explicitly bind all 25 original inputs and the new source at the original Apple/package gates. No PR, final distribution, automatic test chain or implicit runtime merge is part of this evidence delivery.
