# Bulk provider cancellation recovery

Product: f3b64192d2e9a06c9e16a7ae29e569eff8c2875a.
Parent: f2f0769d2a3b240ab4d2e0e62d5ce8d840b2b8da.
Branch: otz/bulk-download-cancellation-recovery-492f9042.

The original provider-backed bulk download caller displayed an error alert when a provider returned URLError.cancelled or the bridged NSURLErrorDomain/-999 form. It handled only Swift CancellationError. The two-line change adds a typed cancelled-URL catch and uses the same original completion. Other domains sharing code -999, offline errors, corrupt data, and genuine errors following caller cancellation still retain their actual localized error text.

## Source and ownership

| File | Ownership and origin | Delta | Alternative considered |
| --- | --- | --- | --- |
| Source/Features/Library/ViewModel/Extensions/BulkActionLibrary.swift | Upstream-owned file with existing downstream provider hook. Upstream HEAD4203de5fd77beb119e5826e039be1a61325f7be0 was verified with ls-remote; this file is unchanged since integrated a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. | Two added lines inside the existing downstream provider catch chain only. | Translating errors in the Sefaria provider would change the provider's public error contract and would not cover other conforming providers. |
| Tests/HQ/bulk-download-cancellation | Recovered original untracked fixture authored by the prior core-search worker. | Preserve both Swift fixtures byte-for-byte; parameterize runner identity and replace the obsolete no-native-peer condition with existing measured disk/RAM admission. | No replacement caller, navigation implementation, or assertions. |
| docs/hq-integration/20261208-bulk-download-cancellation-recovery | Downstream evidence. | Exact raw pair, source binding verification and this handoff. | Existing baseline retained; no baseline rerun. |

The native runner retains its exact original source extraction, source hashes, worktree lock, lease, measured peer disk growth, memory reserve, child process deadlines and cleanup. Native processes remain recorded; their mere presence no longer prevents an independent bounded compile, following the current dual-Mac routing policy. Reports use this conversation's true reporter identity.

## Executed evidence

The prior baseline03 compiled on Apple Swift6.4 and executed10 cases/140 assertions:7 cases passed and3 failed. Those source inputs were verified against the frozen current product6567494e91280ca8a3e397f04e325963961e039a:12 of12 match. The baseline was not rerun.

candidate-recovery01 compiled and ran the7 affected cancellation/error cases:7 passed,98 assertions, compiler0 and runner0. The3 previous unchanged success/structured-cancellation cases are explicitly reused (42 assertions), not counted as a new run. Distinct supported caller cases:10.

Both Swift fixture files are byte-identical to baseline. All12 captured source inputs remain identical except the intended caller change. Both original source methods are extracted byte-for-byte; model/provider and side-effect ports are declared in Boundary.swift. Both leases closed with no child process remaining. RESULT.json contains exact input, result and archive hashes. SOURCE-BOUND-RAW.zip contains96 raw files and passed per-member SHA256 readback.

## Limits and release handling

This proves the original caller and navigation completion behavior with explicit compilation ports. It is not rendered app UI, a production download, Sefaria installer acceptance, signing, or TestFlight evidence. The already accepted installer tests were not repeated.

The canonical release worktree and frozen6567494 source were not changed. Root may cherry-pick the product commit into the next product wave; the source-bound owner registry and release inputs must then be refreshed through their existing mechanism. No owner signature is reused for a changed source. Rollback is the exact inverse of the two added lines.

Reporter: agent-bbebad9d4f57466785da1305ba515f44.
Conversation: conv-492f9042dcb94bc081e99d97a1aba144.
