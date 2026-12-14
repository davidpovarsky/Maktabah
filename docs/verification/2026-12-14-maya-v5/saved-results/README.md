# Saved Results original component acceptance — Maya V5

The original PR146 product change keeps the applied search query and refreshes its cached tree after inserts, removals, renames, moves, sorting and reloads. This packet preserves the original product source from PR146 `12b668206b111c1698357a556f28748c650428c4` (product change `9a5c570d4166b8913bb21cafca6baf3c81a39d3d`).

## Actual result

Mac2 attempt04 finished on 2026-12-14 at 17:24:13.756 UTC. The original 24-case oracle reproduced 16 failures on the baseline (8 passed), and the candidate passed all 24. All four qualifications passed in both binaries: the actual main-thread observations at entry and after async cases, no mounted windows, and the explicit nib port. Both Swift 6 / complete strict-concurrency compilations exited zero.

This is a source component comparison using the complete original ResultsViewManager and its original search/tree/model helpers, AppKit NSApplication/NSOutlineView, and explicit memory/resource/UI-request ports. It does not claim a mounted native UI, database integration, full application build, physical-device acceptance or TestFlight.

- Baseline manager SHA256: `290e1328be1614fd7e19335ff569254a1b90e062da10014c2795348def0b14cb`.
- Candidate manager SHA256: `f773846ed19946a2c896d0396ea426bc97776a3d9eb66e07fe395730fbd36157`.
- Original oracle SHA256: `3d3ad348fcb4ceca97bc05e847afb49d39db7c40e0868d14ca4292062b5b7429`.
- Actual RESULT SHA256: `a0d898e442544cdfe25924d95cdeae786d28a12897750e3c0be6878cb72e3745`.
- Independent closure SHA256: `62a448f93312b75a74477607deb85a21911720e2bea0cafe3580bdad7fc40798`.
- Actual controller SHA256: `375cdd104eff640586d06f620ca0d7f611ae0a350deaa5bfdc2882267454e84e`.
- Actual manifest SHA256: `6b6501946543eee6891192592b84240711cc71678073dcf233b9e0259aeddaa5`.

## Narrow harness and carrier corrections

The original 24-case oracle and all four qualification names/conditions were retained. SDK27 disallows direct Thread.isMainThread from an async context, so a synchronous helper on the existing MainActor performs the same real observation. The parent independently inverted that delta back to the original Controls.swift byte-for-byte.

The carrier's peer join now requires a live PID plus birth identity and follows PPID ancestry in that same snapshot. It admits a real compiler descendant in a different process group, refuses a foreign sibling merely sharing a group, and refuses a reused anchor PID. The original carrier passed one of those three focused controls; the corrected function passed all three. All other resource, unknown-peer refusal, owned-only signalling and closure functions remain unchanged.

The owner/conversation/private paths were rebound to Maya's actual V5 identity. Original scripts and the inverse-diff reviews remain here. The carrier's own RAM limit was tightened, with explicit parent approval, from 1 GiB to 640 MiB based on the observed original compiler. No OS, provider, unknown, disk or original-work reserve was lowered. The successful attempt's sampled combined owned RSS peaked at 451,690,496 bytes, below its 671,088,640-byte cap.

## Preserved attempts and physical closure

Mac2 attempt01 failed in the harness compile before any product runtime because of the async thread-observation restriction. Attempt02 was prepared but never entered. Attempt03 retained the corrected harness and ancestry join, then refused because its remaining RAM did not cofit the unchanged 1 GiB model; no product comparison is claimed for it. Attempt04 completed the comparison with the stricter own cap. Original failures and provider records are preserved separately.

Attempt04's two original closure observations were empty. A separate observer after provider terminal checked the controller, all recorded PID/birth identities and process groups twice at 17:29:25 UTC; none remained. Future RAM and new growth are zero. Retained source, logs and test artifacts are not claimed to have been deleted or freed.

The actual baseline/candidate raw stdout/stderr, all 21 input payloads plus manifest, admission/join/bootstrap, provider result and independent closure are in `mac2-attempt04/`. The source worktree and original PR146 history remain intact. This commit makes the tested correction and evidence ready for the development merge; release integration remains with Codex.
