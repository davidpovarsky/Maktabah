# Full v42 publication: APFS capacity and identity assessment

**The original full-corpus gate remains NOT_RUN.** No large corpus copy or installation was started. The current search baseline has a known Unicode normalization defect; the gate waits for the corrected closed package and a fresh coordinated allocation. This note changes neither product nor test code.

## Original operations and identity

At frozen root `f2d19c93442d5f5eceae1a8c015d5d9524265ed3`, the unchanged gate SHA256 is `0161085e38ed23008377b9ee180108cb6a08c0d826dd27ba7878a4f79b3bbf7c`. It uses original `FileManager.copyItem` for the initial database and lexical file, original streaming extraction for every index part, and original `copyItem` for the independent second database/index pair before the rollback injection. Its original transaction, child-process and admission checks remain intact.

[Apple Foundation documentation](https://developer.apple.com/documentation/foundation/about-apple-file-system) specifies that the existing file-manager copy methods clone files and directories on an APFS volume. Unchanged blocks can share storage; modifications require private blocks. The [original Apple XNU clonefile manual](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man2/clonefile.2) describes separate attributes and private writes, and notes that later writes can still fail for lack of space. Thus a clone is not a hard link, and subsequent writes require actual headroom.

The original installer identity records device, inode, size, modification date and type, then rechecks identities, absent members, profile and manifest bytes under the existing contract. Distinct clone inodes preserve the intended independent-file comparison. The full gate must still demonstrate its real rollback behavior; filesystem properties alone cannot establish it.

## Actual small observation

On Mac1 at 17:29:28 UTC, the owned directory was on APFS disk3s5, device16777232. Direct clonefile and actual Foundation `NSFileManager.copyItem` created distinct one-link files with equal initial bytes. Independent writes left the other files unchanged. A recursive Foundation directory copy also retained independent file/directory identities. All11 filesystem-only checks passed. Original result SHA256: `9b38150a93c4f654ee316d3762c88228c80b7bd8a158357142f7c2872a972154`.

The 1MiB file and 64KiB nested-file probe used 3,282,001 logical bytes including its metadata and invoked no compiler, SDK build, simulator, app or corpus gate. The initial diskutil invocation incorrectly named a directory; its setup failure is preserved. The successful observation queried the device obtained from df. Original small logs are retained in the fcb8eee2 backend custody documentation. The synthetic files remain in the owned Mac directory. No exclusive block allocation is inferred from stat_blocks or concurrent changes in global free space.

## Capacity arithmetic before a future admission

| Retained input | Bytes |
| --- | ---: |
| Real v42 database | 4,623,663,104 |
| Closed baseline Zayit index (must be replaced with corrected final size) | 4,134,469,052 |
| Original lexical database | 57,122,816 |
| Sum D + I + L | 8,815,254,972 |

With all original inputs and gate staging on the same APFS volume, the planning expression is **D + I + L + P + metadata/copy-on-write growth + reserved headroom**. P denotes the closed compressed index parts. The initial DB copy and second pair are distinct logical files; the original same-volume file-manager operations can share unchanged storage. Index extraction still allocates its actual expanded bytes. Transfer closed parts directly once; retaining an enclosing transport archive and a second unpacked copy adds another P.

The observation reported14,677,966,848 free bytes. Subtracting the baseline payload total and an illustrative2GiB reserve leaves3,715,228,228 bytes for P before extra metadata/growth. This is a conditional calculation, not a reservation or current admission. Corrected package/index sizes and actual fresh free space must replace these values. Root retains release-resource coordination and the original gate admission must pass without relaxing its requirements.
