# Original Anytype SDK recovery: Darwin metadata repair and real read-only inventory

## Outcome and ownership

The original read-only inventory completed once on the authorized Mac as normal `m1` (UID/EUID501), with source commit `321c2eb1bbd943efee8a80f3be29c54623a45512`. Its original result is `READ_ONLY_INVENTORY_RETAINED`, exit0. The native command started at 2026-12-02T07:46:44.605109Z and completed at 07:46:47.647226Z (3.042 seconds). Sentinel job `job_62b604269eef` finished successfully at 07:46:47.764196Z.

This closes the assigned inventory scope. It does not qualify an SDK, permit installation, establish private restore or settle historical installer/process custody. OTZ-PRO01 retains the original producer, installer, registrar and listener scope. OTZ-PRO03 root retains integration and allocation. The original SYS-R6 assignment is story1221084165187438 on task1221006210943541.

The repair is on isolated branch `otz/pro03-original-sdk-xattr-20261202`, based exactly on original helper commit `fb504b0d00db2a9bb56a9467fb5b6898994c2ded`. The original OTZ-PRO01 worktree and branch were not edited. No push, merge, SDK pin, App source or build dispatch was performed by this worker.

## Minimal source correction

The actual original staging prerequisite failed at `MacMetadata.__call__`, original line85: `AttributeError: module 'os' has no attribute 'listxattr'`. The original module SHA is `f95974d166cbf836da5e47db0c53d35b9c0de22a3cbe6f4e94c3684d54eba282`. Both the approved Homebrew3.12.16 runtime and the hash-verified original Framework3.12.10 were observed to lack these `os` xattr methods. No interpreter was substituted or installed.

Only the original `MacMetadata` implementation changed. Its Darwin `libSystem` calls use the actual installed MacOSX27.0 `sys/xattr.h` ABI, header SHA `60e1518429a9df2501dbec28b09642cc3a67cf1508bef0c6d8e9c1de3e1ef408`. The same ABI was verified in the repository's genuine `producer_preservation.py`, SHA `24372da550343461d9526bc327da1dc24d75495b6e78a95557b31d427edc929d`.

The change uses `XATTR_NOFOLLOW=0x0001`, bounded query/read buffers, exact returned lengths and preserved errno failures. It retains the original 1,024-name and16MiB-per-value limits and refuses malformed/duplicate names and length races. The original physical identity, ACL, scanner, budget, CLI, private backup and failure-retention code is unchanged. All module items outside `MacMetadata` are AST-equal, and the original ACL block through the end of the module is byte-equal.

| Source | SHA256 |
|---|---|
| Repaired original `python_shared_paths.py` (30,774 B) | `f1ed20d9eb5bb7bfac121c970384f5b0924fe0ee36fabb7a3c62bf1fccac9b6a` |
| Unchanged original `source_inputs.py` | `9688d356e0ab98dc41bd9ade556197c06516d2c8eaa9a60506f540e8b62a7380` |
| New focused `test_macos_metadata.py` (12,788 B) | `0fb8b71d12e7f05ff24c031f876ee2e8f82e5331e577f2e41eb33d163dcbb04c` |

## Focused validation, with exact scope

At 07:41:53, eleven focused methods passed on actual Darwin arm64, normal UID501: five methods on newly created owned synthetic filesystem fixtures and six methods with explicitly injected syscall outcomes around that original Darwin reader. There were zero failures, errors or skips.

The actual fixture methods cover binary/empty/Unicode attribute hashes, empty file/directory metadata, physical symlink no-follow, source identity change during a real read, and denied parent traversal. The permission fixture observes real denial at the original `lstat` boundary; it is not evidence of an actual OS-generated `getxattr` EPERM. EACCES/EPERM/ENOTSUP and other syscall errors, malformed/oversized buffers and query/read races are explicitly injected boundary checks.

The new control result SHA is `f25c3e0e2617507319d925bd4287d38bf2eba134f8b0cf2192ffac3b2e0de0c7`; native terminal SHA is `4918e1ba02d21ab54a0a1e542b17c6a6424bf68c756fa66b41e4a55719468b78`. The original20 portable controls were not replayed or relabeled as current native coverage.

The earlier original AttributeError, HTTP403 transfer failure, pre-SSH Python-literal error, detached-worktree wrapper assertion, and pre-execution candidate literal correction are retained. The foreground720-second transport request was rejected before execution; the subsequently accepted background job is the single inventory execution. No failure was overwritten or counted as success.

## Native source/input and private-output custody

Eight exact original helper/static input files totaling2,514,898 B were staged from the verified packet. The archive is303,778 B / SHA `f0cea0b8ea44e2ac667ebb79ada31ef519c8092e325a849112199b8cc54123d4`; its manifest is3,478 B / SHA `f1101acc388753dbdcfbded13a91cc3b5ebdbf42336285e38cad3958455dcbce`. The repaired helper and controls were staged separately, preserving the original failed source.

The seven-field context is390 B / SHA `a3e732ef64d5410bb24039a44aca6a8b8a75d04cfcfc9ec1551377ef12465b22`, bound to actual normal-m1 source observation `da3c1972d5ce22552f810629b32f7132bd18ee740825f1417a829705d810979a`. Its CA path comes from the actual hash-verified Framework3.12.10 read expression in the original certificate script. The certificate script itself was not executed. This context does not establish privileged package-postinstall USER/HOME/SHELL.

The actual private parent was physical UID501, mode0700, zero ACL. The inventory file is physical UID501, mode0600, zero ACL and no xattrs. The original100,000-entry,8GiB-read and600-second limits were retained. Current user-visible process/footprint-reference observations found no selected conflict, and exact maintenance-file handle observations found no active holder; the inventory did not acquire or replace locks. Those observations do not establish global process custody. Source, static and context bytes were equal after execution.

Private inventory, retained only on the Mac:

`/Users/m1/builds/otzaria-original-sdk-python31210-inventory-20261202/private/inventory-01/INVENTORY.json`

5,725,091 B; SHA `0b0c128b8e11d0dd63489479f2502979a88b3dd1ae5a892db2f22c8a5f3aeddf`.

Original result:289 B / SHA `d24da5e40e451d0c68e501a96557cdd71d9ff3c46ba7d8a2a47cd8e0cff30609`. Execution terminal:3,666 B / SHA `efe550a5930acb0a249a860bed84cd4fdea782612d3f8d76664c6f122e0018d3`. Raw profile contents, per-profile hashes, xattr values and raw private inventory were not exported.

Seventeen nonsecret native receipts (34,431 B) were transferred and rehashed on Google. Their custody file is9,318 B / SHA `4f4b793d1e726bd3b2674efb8cb1c7742e54dde3a86d203d2e0d0980e9810a8a`, under this worktree's `build/original-sdk-xattr-20261202/closed-native-receipts/CUSTODY.json`.

## Concrete original footprint

The inventory has7,574 entries:7,057 files,447 directories,24 symlinks and46 absent entries. It read203,476,139 regular-file bytes. The framework contributes7,518 entries and202,041,925 file bytes. Five entries have47,789 xattr-value bytes; the context-home group has one ACL entry.

The expected3.12.10 toolcache version, its arm64 directory and arm64.complete marker are all absent. The Python3.12 application scope is absent. The selected Unix-link scope is absent. The six-package receipt scope has two files and ten absent receipt files. These are inventory observations, not a complete installer-history reconstruction or package trust result.

The exact original private-backup formula on this snapshot is:

`2 * (203476139 + 47864 + 4096 * 7573) + 16 MiB = 485863238 bytes`.

Adding the unchanged original2GiB reserve gives2,633,346,886 B. This is an estimate for private archive/probe work on the selected snapshot, not an installer or SDK-build budget. No backup was executed.

## Next original-owner phase

`NEXT_PHASE.json` contains the exact original private-backup argv for this currently observed normal-m1 context and a proposed, uncreated root-owned private output. The original backup requires Darwin EUID0 and a new physical parent owned by that effective UID, mode0700, zero ACL. The present UID501 private parent must not be reused as a root-owned output parent.

Before any installer mutation, the original owner still needs the actual installer/postinstall account and CA context, current shared-path/process custody, native trust/default choices for the exact pkg, actual registered receipt review, verified local private restore, and a separately measured installer budget. If its actual context differs, it must bind the correct context and inventory; this normal-m1 snapshot cannot substitute for it.

Reuse original `prepare_payloads.py::maintenance_locks` (SHA `c06ae786d8c6e0a42aa8e42bf202f4cca095f2b609208ca9ce391a39eefc315f`): first `/Users/m1/.local/state/mac-storage/maintenance.lock`, then `/Users/m1/caches/.scaleway-cache-maintenance.lock`, original exclusive/nonblocking acquisition with120-second contention, reverse-order close. Do not create a new locking scheme or remove a holder. The inventory helper itself does not acquire those locks.

A reviewed one-role Debug replacement controller, actual replacement registration ID and new source/descriptor/listener bindings remain separate original-producer dependencies. The historical all-three registrar must not be replayed. This work made zero installer, backup, registration, listener, workflow or App invocations.
