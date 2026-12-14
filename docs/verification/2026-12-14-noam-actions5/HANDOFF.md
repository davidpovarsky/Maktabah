# Actions5 — one closed runtime failure, no behavioral acceptance

## Outcome

The reviewed V4 carrier was dispatched once on Mac2 on 2026-12-14. All three original compilation commands succeeded. Each of the five original selector processes then terminated with signal 5 (SIGTRAP), before producing its Swift behavioral receipt or making an HTTP request to the fixture. This is a runtime startup failure investigation, not five failed product assertions.

The original runner's `FAIL` and the outer controller's `REFUSED_OR_ABORTED` remain unchanged. There was no retry, oracle change, timing change, replacement accepted result, or replay of the historical 14-case suite.

## Provenance and exact scope

- Owner/operator: Noam, `agent-fdf37b4d838c4488840bf300ee76892b`.
- Run: `chat-3fb9057b5620473aa780e0eeabf27546`.
- Parent: `conv-d6a5d86b81754bb3adec6ba9b7762ceb`, Ariel V4.
- Actual Mac2 root: `/Users/m1/builds/otz-noam-actions5-d6a5d86b-attempt01`.
- Provider: `job_17f87c36e893`. The provider continued the same invocation in the background after its synchronous response window; it was not dispatched twice.
- Actual original product source: `4d0d4305913813133af8b64cdf1ed5768a57fc5d`.
- All 18 repository input blobs, lengths and SHA256 values match original source, `ab9cd74cd4d4fc37e4333110427c751adf93c022`, and PR138 `bac73d06ff259e82f985f1448f8faeb51e98a897`. See [CURRENT-SOURCE-EQUIVALENCE.json](CURRENT-SOURCE-EQUIVALENCE.json). This statement is restricted to those exact trees.
- ZIPFoundation remains `22787ffb59de99e5dc1fbfe80b19c97a904ad48d`, tree `a0d183ff207d67bec63856c91e4788d03df9a8c2`. The 26 dependency inputs were read from genuine donor Git objects. Its worktree was not checked out, reset or changed.
- The after-failure read confirms all 18 physical product inputs and all 44 captured input bindings still match, source HEAD is exact and clean, and the donor HEAD/status are unchanged.

No Actions product file changed in this evidence branch.

## Explicit carrier repair

The historical manifest incorrectly expected executable mode 100755 for `run_controls.py`. All three immutable trees record mode 100644 and the identical blob `761ce3b00af4ef7ba920dc32ed17d1be0a23679c`. [MODE-PROOF.json](MODE-PROOF.json) records the actual Git rows.

The reviewed successor changes that one mode field and its derived manifest hash, plus the genuine operator/reporter/run/conversation and private path bindings with their derived runner hash. It does not chmod source, fabricate an index, alter a selector or assertion, weaken a gate, or change a timeout. Historical files remain byte-exact under `historical/`; the complete delta is [REVIEW-DIFF.patch](REVIEW-DIFF.patch).

| Artifact | SHA256 |
| --- | --- |
| Reviewed outer controller | `d52b2dca9343a4c1d73e2dc652870320341c91d9d5b1249913540b075566566e` |
| Rebound original runner | `15ac6fe9de9f44ee9a6b2976cce438102859fb72dffb756418fff793b5216805` |
| Independent closure helper | `18141370a878a78d4cfbf015d3ced5243a0b116304de4ba639201b9f29e88557` |
| Complete reviewed delta | `8434b917cf3cb82e63c1f63aad49ceb78536daa39bf4191d57b327b405708062` |

This repair makes the original carrier agree with the immutable source metadata. It is not an Actions product fix or an acceptance PASS.

## Actual execution and original limits

Provider entry was 01:07:55.357 UTC. Bootstrap admission at 01:07:58.334 UTC retained the original owned limit of 1 GiB aggregate RSS, 512 MiB NEW and 600 seconds from staging through independent closure. The original 75-second compile, 25-second case and no-foreign-compiler conditions remained in force.

The joined admission retained OS 2.5 GiB RAM/7 GiB disk; oldOTZ 6 GiB disk; UNKNOWN 512 MiB RAM/8 MiB disk; a source-backed conservative offload allowance of 2 GiB RAM/2 GiB NEW; and explicit provider/bootstrap 128 MiB RAM/4 MiB disk. These foreign planning allowances were not represented as enforced foreign caps or ownership returns. Needed totals were 6,576,668,672 B RAM and 16,655,581,184 B disk. Admission observed pressure 1, 8 GiB in the original outer available-RAM estimator and 23,261,040,640 B disk; the distinct original inner reclaimable measure was 4,666,720,256 B. Both models and their original gates were preserved.

The original runner entered at 01:08:40.954 UTC.

| Original stage | Exit | Actual duration |
| --- | --- | --- |
| ZIPFoundation compile | 0 | 10.454 s |
| Background module compile | 0 | 3.200 s |
| CancellationControls compile | 0 | 5.599 s |
| snapshot-package | -5 (SIGTRAP) | 0.604 s |
| snapshot-work | -5 (SIGTRAP) | 0.119 s |
| successor-work | -5 (SIGTRAP) | 0.193 s |
| latecancel-package | -5 (SIGTRAP) | 0.114 s |
| latecancel-work | -5 (SIGTRAP) | 0.644 s |

All compile and case stdout/stderr logs are preserved, including their actual empty content. Each case has no Swift RESULT and zero HTTP requests. The runner nevertheless records one wrapper check per case, “original HTTP route/query/body accepted by fixture contract,” because there were no observed HTTP contract errors. Its aggregate `assertions: 5` therefore must not be described as five executed behavioral checks.

Initial fixture seed `BEFORE.json` files exist. The original launch log records CFNetwork/AppSSO initialization. It would be inaccurate to claim that no Swift code ran; the narrower supported statement is that no behavioral oracle receipt was produced.

Original runner terminal time was 01:09:06.020 UTC; outer terminal time was 01:09:08.877 UTC. Whole time from provider staging was 73.5203 seconds. The outer controller observed peak aggregate owned RSS 383,713,280 B and maximum owned NEW 74,809,344 B.

## Physical closure and preserved evidence

The original lease became finished at 01:09:06.020 UTC with null child PID and zero future incremental estimate. Independent closure at 01:10:46.169 UTC, within the original deadline, observed no retained owned PID/birth or process-group members twice and acquired both original locks. It sent no signals and changed no foreign lease.

Own future RAM/NEW are zero after this physical closure. Retained source, binaries, cache and evidence remain protected; zero future growth is not a claim that their disk allocation was reclaimed.

| Original receipt | SHA256 |
| --- | --- |
| [Original result](attempt01/original-evidence/RESULT.json) | `97c3ecde9ef34e047257da086a251f74056af12a9fef9f45db8fc3a3a2b6c69e` |
| [Outer result](attempt01/OUTER-RESULT.json) | `a54ab968ba6f6350beb76ab873cb1957c4a33d383ad915716bef1b3f0c75bdb6` |
| [Independent closure](attempt01/INDEPENDENT-CLOSURE.json) | `412ff5cd7543ade59bc733ef509ae8eb278c791c3b935adec0d3da4805ddd11c` |
| [After-failure source check](attempt01/POST-FAILURE-SOURCE-CHECK.json) | `8ea47d6fe2fd2fec3e2c7ec482a3622fe80488bfe56812a4301efe827e40a94e` |
| Original compiled input bindings | `570acfe18140d6b6fb2a9927e5614dd53968e572725297cbcb0c9a8172b78cd5` |
| Actual executable | `276d7f7e13c2fbe1760f1aa9c8636f754b4a965e86c4dee121a09074ee9424e1` |

The retained transport archive `NOAM-ACTIONS5-RAW.tar.gz` on Mac2 is 94,175 B, SHA256 `4adcb470110782f9d1b194c9755acb8778031d319ffae1595dc063ad289337de`. Transfer verified all 37 raw file hashes; [TRANSFER.json](TRANSFER.json) preserves that actual inventory.

The complete bootstrap preflight also included unrelated process paths. Its exact 648,474 B raw receipt remains protected on Mac2 and in a separate private GCP evidence directory; it was not edited. The Git publication contains an explicitly labeled projection with only `process_rows` omitted, plus [RAW-RETENTION.json](RAW-RETENTION.json) with the original SHA256 and retained paths. All other raw results retain their original bytes and statuses.

## Bounded diagnosis

Read-only inspection of the exact executable and two private dylibs found the expected absolute private module paths and system dependencies. The observed environment had no DYLD_LIBRARY_PATH, DYLD_FALLBACK_LIBRARY_PATH or DYLD_INSERT_LIBRARIES override. This is loader metadata inspection, not proof that every runtime path is healthy.

The narrow original launch log for PIDs 15210, 15224, 15230, 15236 and 15242 records CFNetwork/AppSSO initialization before termination. Its target UID 503 is an observation, not an established cause. No exact matching crash report was found by the recorded bounded searches of the user's and system DiagnosticReports directories. A missing report is not a root-cause finding.

The original accepted historical result was read from its preserved Mac1 candidate02 root and verified as SHA256 `6ba076f8906b3aca0e3435b7a10690023f2259cf5ed9a4254f71b1aa062db97b`, dated 2026-12-07, source `f6325a7b7e452c483a6a49324046a3a728bca1f0`. Its three compile argv lists match these three commands after replacing only the private root path. This establishes command equivalence, not equivalence of historical OS/SDK/user context or of the changed manager source. Historical 14/14 was not rerun or borrowed as current acceptance.

The remaining useful diagnostic is a stack or exact launch failure from this closed invocation, then a separately frozen diagnostic if necessary. No cause-specific source change is justified by the receipts alone. The five current selector obligations remain open. Full app/UI, App Group migration, production endpoints, physical devices, signing and TestFlight were not exercised.
