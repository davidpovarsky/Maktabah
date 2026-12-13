# Ariel — recovered FTS source intake

This isolated branch starts from `61ef2a4e1e7f235116618cf432e9756ec60ccea4` and applies exactly one recovered product file from `1c3e3fbe6d2d26285f33e02970017e25623ca809`.

## Why this change is needed

The release source still drops old derived FTS tables before beginning its transaction and uses a replacement operation that failed for a read-only derived index. The recovered fix moves both drops into the transaction and publishes the staged index with checked metadata and atomic sibling rename.

## Evidence and source identity

The original Apple native run on 9 December passed **11 of 11 cases, with 100 assertions**. Its baseline passed 9 and failed 2. No test was rerun for this recovery. The product bytes, three fixture files, and all nine supporting runtime inputs match the recorded passing candidate. The original runner and five original evidence files are included unchanged. See [INTAKE.json](INTAKE.json) and [the original handoff](../20261209-fts-readonly-publication/HANDOFF.json).

The copied original raw packet retains SHA-256 `2916ec18783a407c5f2983e7bbf05da0d3b0bd40c4e65a9b41edb5ad5f46373e`. Original failure evidence is preserved alongside successful evidence.

## Review scope and remaining work

Only `Source/Core/Database/FtsMigrationManager.swift` changes product behavior. All other release source, SDKs, workflows, source gates and release refs remain untouched. The source is the tested donor, not a reimplementation. Full-app native acceptance on the integrated candidate is still pending; the prior component run does not prove iOS data protection or rename-time failure handling. Eitan and the active Codex owner retain final integration, attestations, build, signing and TestFlight ownership.
