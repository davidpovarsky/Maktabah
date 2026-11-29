# Private transport for the original Release handoff

The original build packet includes all original DerivedData Build/Products, including the application framework closure. With the qualified SDK restored from private drafts, those same bytes must be transported privately. This change preserves the original archive, inventory, source identity, xctestrun and acceptance checks while changing only the transfer mechanism.

## Implementation

- The original pack-build and pack-native produce their same exact archive and receipt.
- publish-build and publish-native retain those archive bytes as bounded private draft-release assets. A closure index is published last; it has real release/asset identities and no Actions artifact identity.
- Consumers require the same immutable source, workflow run and attempt, the original successful predecessor job, a still-private unpublished draft, exact asset metadata, upload timestamps within that actual job, byte digests and ordered complete parts. Reassembly uses the original archive bytes. The unchanged extraction, product inventory and original xctestrun checks run before the original native or production stages continue.
- The explicit environment selector is RUNTIME27_HANDOFF_TRANSPORT=private-release-assets. Active hosted SDK admission refuses downgrade to the legacy public Actions-artifact transport. Legacy artifact IDs and private release/asset IDs have separate arguments.
- stage-gate-evidence validates the original full report, then copies only the exact JSON, UTF-8 test logs and Podfile.lock files consumed by the unchanged final release gate. It excludes products, archive packets, raw xcresult stores and visual captures. It validates the staged reports again.
- The existing generic byte-transfer primitives are reused byte for byte. Their MiniApps-specific identity, inventory and acceptance routines are not invoked. Actions jobs use the real wrapped jobs response, not release-list pagination.

## Workflow integration

Set the explicit transport selector on all three Release jobs. After original pack-build / pack-native, call publish-build / publish-native. Each producer emits release_id, index_asset_id, index_sha256 and archive_sha256.

The native stage receives --build-private-release, --build-private-index, --build-private-index-sha and --build-archive-sha. The production stage receives those plus their --native-* equivalents.

After genuine production success, run stage-gate-evidence and upload only build/runtime27-public-gate/ under the existing runtime27-evidence artifact name. Root owns disabling public DerivedData cache restore/save and replacing old broad artifact steps. The separate W2 retainer owns private raw results/captures/failure diagnostics. No workflow file is changed by this commit.

## Validation

Twenty focused portable controls pass. They use actual tar/filesystem/Git/OS pipes and the real original acceptance-report parser with an explicit GitHub API double. They cover build and native packet round trips, bounded multipart reassembly, source/run/attempt/job identity, private draft and upload-time checks, missing/replaced/extra/corrupt assets, metadata drift during download, conflicting existing output, transport identity separation, exact public metadata selection and rejection of binary/raw/incomplete reports.

The original 29 handoff controls and 26 stage controls also pass unchanged: 75 distinct final passing controls. Their first execution is reused because their source and all product Python helpers remained byte-identical while two new tests were added. The 20-control follow-up supersedes the original 18-control result.

The intermediate attempt-2 failure is retained. Its new binary-log fixture appended data after the original final-success marker; the original report validator correctly rejected that fixture before the intended NUL guard. The fixture now prepends its binary marker and preserves the authentic final-result ending. No product source changed for that correction. Exact earlier test sources, logs and result JSON are retained.

AST comparison confirms all 20 other original handoff functions remain identical; the workflow and successful-producer predicates were extracted verbatim. Eleven other stage functions and every native/production acceptance statement after transport remain identical. The final release gate, original test files and accepted MiniApps byte-transfer implementation remain byte-identical.

## Scope limits

These are portable transport and report-boundary controls. No live draft upload, Apple build, original app native/UI acceptance, CloudKit service call, final Release acceptance or TestFlight upload was performed by this change. Actual end-to-end success still requires the original workflow and release gates. All four product trees are unchanged.
