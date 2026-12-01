# Independent review of the exact SDK 65bc source profile

Status: **CLEAR — source profile only**.

The profile with SHA256 73b5192ed0c5ed10c5cacce80196f5132a72827e7c4168522893bdccc0f1e756 correctly identifies published SDK source 65bc46aa427e2b82852205678425ee80911728ec and tree 6e241a1ad3a68d29cb0993faaa7657e8b2178c0d. At 03:15:44 UTC on 2026-11-30, independent existing Git-object reads verified all 26 input records. An authenticated exact-commit metadata response confirmed the published identity.

Only the source SHA, tree and required source records differ from the canonical bd9 profile. All 14 remaining fields are equal. The 13 original required paths remain: 11 are byte-identical and two explicitly bind the reviewed controller/adaptation update. Thirteen additional paths bind the device/cancellation implementation and fixtures. The five original product/source trees are unchanged.

The actual source_observation function, SHA256 efd13658da77b049c55fc990c97150f8239629fa5f4480d09cb6544ce4e7cdf2, collects all of these paths, including the hosted workflow, with regular-file, exact HEAD Git-blob, byte-count and SHA256 checks. The profile remains below the original 65,536-byte bound.

The canonical consumer still requires a reviewed explicit selection. W3 owns the separate additive integration for bd9 and 65bc. It must carry the chosen review digest through source, distribution, app and after-UI proofs. No generic future-source admission follows from this review.

The original source/API/ownership/image/resource/transport and three-job SDK requirements remain applicable. The existing 19 inverse checks and three-export/fifteen-refusal fixture are retained at their original scope; none was rerun. No new SDK, app, Release, native or TestFlight acceptance is granted.

SOURCE_REVIEW.json records the findings and limits. INDEPENDENT_GIT_OBSERVATION.json contains the exact source records, product tree comparison and authenticated existing inverse receipt. The review performed no compiler, simulator, test, mirror, signing, workflow dispatch or producer mutation.
