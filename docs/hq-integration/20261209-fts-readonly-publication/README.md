# FTS readonly publication correction

The existing migration could successfully rebuild a writable temporary FTS index and then fail to publish it when the installed derived index was read-only. The original source database remained intact, but retries reproduced the same publication failure.

The narrow production change preserves the installed index metadata on the staged regular file, validates the original and staged owner/group, and atomically publishes the sibling using Darwin.rename. It leaves original file permissions and system authorization checks intact. Original SQL transactions, cancellation, error propagation, connection closure, cleanup and retry behavior remain.

## Actual verification

Tested source: 443b6d73c92bf4593fe3ca42b00cb5c9a4c948a7.
Control source: e74dfaa99067924290658bb267d8aeaf0e084c46.

Both runs compile the original complete migration manager and supporting original database code with Apple Swift 6 strict concurrency and real SQLite. The unchanged nine test cases and two additional publication controls execute 100 assertions each.

| Actual run | Compiler | Runtime | Cases |
| --- | --- | --- | --- |
| Original control | 0 | 1 | 9 pass, 2 fail |
| Candidate | 0 | 0 | 11 pass, 0 fail |

The two original-control failures are readonly migration success and metadata-preserving readonly publication. Candidate verification covers actual source mapping, tokens, migration version, unchanged source data, writable/readonly failure and cancellation paths, retry, original mode/UID/GID/creation date/xattr preservation, inode replacement, and ordinary directory denial. The directory-denial case fails before publication and does not separately exercise rename-time denial.

The independent peer re-bound all 26 inputs against both Git commits, verified 26 generated units and 10 complete original members, all 126 per-run evidence members, both binaries and actual exit records. It did not repeat execution.

## Evidence and intake

HANDOFF.json binds the original results, complete raw packet and independent peer. PACKET-MANIFEST.json records every archived regular file, size, SHA-256 and mode; the full packet was read back and verified. Original physical evidence remains in the native evidence root named in the handoff.

This is component acceptance. Full app/UI, full installed corpus, crash durability, data-protection and later release intake remain open. The first release source 3feda96a214104d7cec345e85f2d075f73aa718b is unchanged. This additional protected source path requires genuine owner approval before coordinated intake.

No original data, accepted evidence, first-release source or original gates were replaced. The bounded native lease is closed and its real process results are retained.
