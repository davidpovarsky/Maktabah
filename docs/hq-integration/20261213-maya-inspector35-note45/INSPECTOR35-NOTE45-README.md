# Inspector canonical identity and NoteDraft selection — actual component acceptance

Owner: Maya, agent-65fd71f2fada479eba99a2d312831a30.
Conversation: conv-6302672b71f846e3b4fe23d66b29d1e9.
Published product source: d7c032f6000baca5e8e10e43968d4dca222bd231.
The original source and every frozen test body remain unchanged by this evidence commit.

## Product behavior

The original native bindings now retain canonical book identity together with backend/workKey/filePath identity instead of reconstructing every book as book:id. Inspector and NoteDraft use the same original fallback. Retained initial-content and source-publication observations reject stale, pending, reloaded and ABA state while preserving the existing anchor, line-index, source-range and exact-selection checks.

## Actual executions on GCP

| Original suite | Baseline | Candidate | Original controls retained | Execution |
| --- | --- | --- | --- | --- |
| Inspector ownership | 23 pass / 12 fail | 35 pass / 0 fail | 17/17 pass | job_ee4610ca944f, 2026-12-13 05:58:29–05:58:39 UTC |
| NoteDraft selection | 43 pass / 2 fail | 45 pass / 0 fail | 39/39 pass | baseline job_c78af5dc12f6 05:59:59–06:00:13; candidate-only job_a246eb00aee0 06:13:48–06:14:04 UTC |

Swift 6.3.3 RELEASE on Ubuntu24.04 x86_64, normal UID999, strict Swift6 source-component seams. Every actual compile completed with exit0 and an empty compiler log. The original 120-second compile and 30-second case timeouts were preserved. Controller allocation was one finite 1GiB RAM /128MiB NEW /360-second phase with named peer forecasts and live admission.

These suites execute original source methods with the original explicit Reader/UI/render ports. **SOURCE COMPONENT PASS** does not imply an integrated Apple app build, UIKit acceptance, a physical device or TestFlight.

## Note45 outer-controller correction

The original Note45 runner completed its baseline correctly: all45 exact case names executed,43 passed, and exactly2 canonical identity regressions failed. Its original RESULT and raw log agreed. An outer controller incorrectly included the diagnostic suffix in FAIL case names and therefore stopped before candidate dispatch.

The original FAILED outer RESULT bc49b36e and its independent closure786b2192 remain immutable. A root read-only qualification918a2138 adopted that actual baseline using the original runner's exact three regular expressions. The reviewed adapterd61be7cb then ran only the candidate, without extracting source again or rerunning the already-valid baseline. The original case oracle,39 original bodies,6 new bodies, source files and timeouts were not changed.

The two original failing baseline cases were:
- canonical_anchor_without_rendered_segment_survives_original_full_note_path
- canonical_rendered_selection_preserves_original_no_anchor_path

Both passed in the candidate. No failure was skipped or changed into a passing baseline result.

## Immutable source materialization

INPUT-SNAPSHOTS.json c51e1e6b records two genuine derived Git input snapshots:
- baseline92a39850e7731d47f2fad15fa0041198065d7e0b
- candidatec419a7801fe2627878042f82f44f462e519a7fe8

They are identified as derived acceptance inputs, not as a complete upstream application checkout. All50 materialized files were checked against their original manifests and actual clean Git HEADs before/after execution. Source packet c220e79843d54298f2ab9ff475bd15a29fd26f9d962eb49d39960e8d719cf222 and original sessiondd9d49a26d98ce2ad3c6d5747ae55891356807de410b9afcd5894b0777b9ec95 remain bound.

## Toolchain and closure custody

The official Swift archive was downloaded once:1,069,589,818 bytes, SHA256 da8272a5fddccd65b1529ed0e52e04526e2eadd4237d58d6220efeb973c6cd19. The official detached PGP signature was verified. Runtime01 then refused the archive because its top directory did not have a standalone tar entry; its raw failed result and closure are preserved.

Runtime02 reused those exact bytes and verified the signature again. It synthesized only the safe top directory after validating all archive entries, then extracted. It did not repeat the download, change system PATH, install packages, or relax the original path/link safety checks. Runtime result4fdd1329 and independent closure9b130cb6 are included.

Independent root postflight checks proved:
- Inspector controller499394 and its two owned groups absent twice; closure68472137.
- Original Note baseline controller499966/group499976 absent twice; closure786b2192.
- Note candidate controller505803,4 observed PID/birth identities and group505813 absent twice; closure94c34c04.
- Original locks free and every50 source input unchanged.

The returned own future RAM/NEW is0/0. Retained inputs/evidence59,928,957 bytes and toolchain4,598,652,928 bytes were preserved; no disk deletion or foreign allocation return is claimed.

## Relevant hashes

| Receipt | SHA256 |
| --- | --- |
| Inspector pair RESULT | 9473b91dca7f29173ba71fb87f130991ad60c4829fcdc27b3befbab08ef427cd |
| Inspector independent closure | 68472137eae5d619990987a8a0062a2bee26dabd61904372f26e72db832bb1da |
| Note original failed outer RESULT | bc49b36eca55b4d15e90e3e669d3e5dd4c52606a38c2c05bbe2f31ac7b3e95fc |
| Note original baseline RESULT | 2a8be1b04589232d6dfb948303df9fe8fe1ae09c0d70004c57e928bf5d893daa |
| Note baseline qualification | 918a2138bc69105fa851f75fc8d729346d14324720c1e8c7d2be04705036bd0e |
| Note candidate adapter RESULT | 59459b0e39942d9cea27869ac84b7e2dfa0712528186122ea058713b4ebb6c4c |
| Note original candidate RESULT | f972649e3b5255e6b483299fe06270bebc0804b3c11ec2825607a3c7c8db773d |
| Note candidate independent closure | 94c34c047b81a92b897b9e961eebd43897ab53a82f3cb401c254e66d1481a051 |

## Remaining integration

UI03 source task1220542361203468 retains the wider integrated acceptance work. Eitan/Codex own final application integration/build/signing/TestFlight. MiniApps product2e73b673 has a separate154-input source-complete packet and genuine ff422fa6 input snapshot; its Apple44 suite is still NOT_RUN at this evidence publication. Reut exclusively owns the Reader Share/read-witness and narrow manager publication change on current PR138 source; there is no second UIKit writer in Maya's team.

Notebook3130 original UIKit3 acceptance remains separate and published in d95d5012b992190fbeba695fcba366226091ca35. It is not inferred from these Linux suites.

