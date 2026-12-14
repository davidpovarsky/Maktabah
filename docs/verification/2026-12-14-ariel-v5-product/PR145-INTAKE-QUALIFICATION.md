# PR145 — V5 intake qualification

## Decision

**CLEAR for a normal history-preserving merge into the approved development branch.**

Reviewed PR145 head d156becd7b1be1148d9a5b80a80712c35e1d3dfa against development 2967e776b7f5843110169d3c7b70e0da08fadc68. The live PR metadata reported draft/open, four commits, 71 added files and no deletions. The merge base is bac73d06ff259e82f985f1448f8faeb51e98a897.

The four commits add historical evidence only. They preserve a distinct failed V4 execution and its original preparation, carrier correction, closure and follow-up observations. This has retention value alongside the separate successful V5 execution. Closing the PR as merely superseded would leave that distinct history outside the development ancestry; normal intake is justified.

This is a review decision, not a claim that a merge or push has already happened. No merge, push, root worktree edit, compiler, test, debugger or native phase was performed by this review.

## Change boundary and size

All 71 paths are under docs/verification/2026-12-14-noam-actions5. Their combined size is 592,806 bytes. Every file has Git mode 100644; there are no binary artifacts, symlinks, executable-mode additions, product files, dependency changes, build hooks or CI changes.

Each of the four commits stays within that directory. The product Source tree equals the merge-base Source tree. The development branch has no intervening change under this directory, so the reviewed additions have no overlapping path change with the current target. A fresh target change, if any, still needs normal integration review.

Git whitespace checking reports exactly three preserved blank context lines in REVIEW-DIFF.patch. Excluding that original patch, the check is clean. Do not rewrite that raw patch merely to remove its context markers.

## Source and carrier pins

All 18 input paths match mode, Git blob, byte count and SHA-256 in each of these trees:

- Original product 4d0d4305913813133af8b64cdf1ed5768a57fc5d.
- Original reference ab9cd74cd4d4fc37e4333110427c751adf93c022.
- Merge base bac73d06ff259e82f985f1448f8faeb51e98a897.
- PR145 head d156becd7b1be1148d9a5b80a80712c35e1d3dfa.
- Current development 2967e776b7f5843110169d3c7b70e0da08fadc68.

The declared V4 carrier repair was reapplied to each retained historical file and reproduces the successor byte-for-byte. It changes the incorrect runner mode expectation to the actual 100644, actual owner/run/conversation/private-path bindings and their derived hashes. The original Git runner differs from the executed rebound runner only in the original ZIP donor path and three reporter identity strings; the dependency revision is unchanged. No new runtime permission is created by preserving these scripts under documentation.

The pinned ZIPFoundation revision remains 22787ffb59de99e5dc1fbfe80b19c97a904ad48d, tree a0d183ff207d67bec63856c91e4788d03df9a8c2. Its 26 recorded dependency entries agree with SOURCE-BINDINGS and with the current Package.resolved pin.

All 12 compiled Swift input units were reconstructed from the immutable original Git sources using the recorded slices, appended read-only observations and single explicit HTTP-decode observation. Their bytes and hashes match COMPILED-INPUTS exactly. No Swift compiler was run.

The entire 44-entry SOURCE-BINDINGS.json is byte-identical to the already accepted V5 attempt02 binding file, SHA-256 570acfe18140d6b6fb2a9927e5614dd53968e572725297cbcb0c9a8172b78cd5.

## Historical outcome remains a failure

V4 attempt01 remains:

- Three compilation exits 0.
- Five selector exits -5 (SIGTRAP).
- Zero accepted selectors, zero Swift behavioral receipts and zero HTTP requests.
- Original inner status FAIL and outer status REFUSED_OR_ABORTED.

The driver's recorded five checks are empty-traffic HTTP-contract wrapper checks. They are not five installer assertions or acceptance. Initial BEFORE snapshots show some Swift setup executed; this is not described as a failure before any Swift code.

The original inner result digest is 97c3ecde9ef34e047257da086a251f74056af12a9fef9f45db8fc3a3a2b6c69e. The independently closed original outer result retains digest a54ab968ba6f6350beb76ab873cb1957c4a33d383ad915716bef1b3f0c75bdb6. Closure digest 412ff5cd7543ade59bc733ef509ae8eb278c791c3b935adec0d3da4805ddd11c records two empty PID/birth/group observations, both locks available and no signals.

All 275 resource samples agree with the reported peaks and remain within the original 1GiB RAM / 512MiB NEW / 600s bounds. This is historical receipt validation, not a current resource reservation.

## Raw retention and privacy

All 37 entries in TRANSFER.json were checked against their retained bytes. Thirty-six are represented by the PR's raw evidence files; the broad bootstrap receipt is retained privately on GCP at the declared location. It remains exactly 648,474 bytes, SHA-256 54288734a1f4b37887a98c3819b623c722eb37cf6e6809fce41a58d78714f95b.

The public bootstrap projection differs only by removal of process_rows and addition of the explicit projection note. The original broad process data was not copied into this review or proposed for additional Git publication. No matching private-key, token, literal bearer credential or persistent crash-identifier pattern was found in the reviewed final files. This is a bounded content check, not a general certification of arbitrary future data.

The Fleet source snapshots retain two original scripts and four scoped process rows per host. They are historical evidence explaining the old forecast gap. They are not installed tools, new cleanup permission, current resource limits or instructions to replay storage retirement.

## Relationship to accepted V5 evidence

Current V5 qualification is already preserved separately under docs/verification/2026-12-14-noam-v5-actions5:

- Five of five original selectors accepted.
- 48 checks, 18 HTTP requests and three successful original compiles.
- Original authenticated SSH execution, without product source, oracle or permission changes.
- Qualification SHA-256 9a4693d41861612e6be610e6e56af7229b056ab1bf5d801428eef538c3ae84b8.
- Successful inner result SHA-256 93ee0cfe9c4d365383384d98923d69a5f30ee0e59ec3d0971d9d1ccaed5e9757.
- Independent closure SHA-256 6d05e7649a5ceb8c15bb6c5d0793db76ecc036a9052befa52d4b9c44eef4c223.

V5 supersedes the historical request for another Actions5 startup diagnostic as a current execution obligation. It does not erase or relabel the failed V4 result. The historical frozen LLDB proposal and old Mac routing/forecast notes remain archived and inactive. The old Mac1 constraints are not current infrastructure constraints.

This intake accepts evidence preservation only. It does not add full application, UI, corpus, App Group, device, signing, release or TestFlight acceptance.

## Recommended disposition

Preserve all four PR145 commits through an ordinary merge into the authorized development branch and retain this qualification alongside the historical packet. Verify the resulting Source tree is unchanged and keep the V5 success links separate. Do not normalize the original raw records or execute archived proposals.

If repository policy elects not to merge evidence-only history, the alternative is an explicit superseded-by-V5 disposition citing both immutable PR145 head d156becd7b1be1148d9a5b80a80712c35e1d3dfa and the separate V5 qualification, with the private raw-retention receipt kept protected. There is no technical blocker requiring that alternative.

Reviewer: Maya /root/maya_sdk; conversation conv-7f1757a35c5a4a8eb58c62eff20d30ae. Machine-readable verification: REVIEW.json (154 checks, zero failed) and TARGET-CHECK.json. Review only; the earlier Maya execution Heartbeat remains closed.
