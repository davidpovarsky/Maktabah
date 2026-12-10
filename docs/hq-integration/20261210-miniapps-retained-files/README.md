# Original MiniApps retained-file reference repair

The original bridge accepts multiple result items referring to the same attachment UUID. The host retention code keeps one path per attachment, named from its first result item. Previously, saved-note enumeration returned every alias. Sharing that note then tried to reopen a later alias path which had never been retained.

The original `OtzariaMiniAppsPersistence.retainedFiles` now returns the first validated file reference for each attachment within each original result receipt. Each request keeps its own folder identity. Distinct attachment UUIDs remain distinct even with equal display names. Validation still runs before duplicate suppression, so malformed later references remain errors. No receipt, transport, document, migration, storage schema, or SDK code changed.

## Executed component evidence

- Base Maktabah: `fb8e280c7dc06e341b3e81e180441bb2bfef84c1`.
- Original Hanlin bridge source: `284b54803ab9708526cb19afcd5b89f36b72b141`; its three source files compiled unchanged once.
- Apple Swift 6.4 (swiftlang-6.4.0.34.1), arm64 macOS 27 SDK, strict Swift 6 concurrency, warnings as errors.
- Exact same nine assertions: **baseline 5 PASS / 4 FAIL → corrected 9 PASS / 0 FAIL**.
- Only the original persistence implementation changed between the qualified pair; the bridge object, test source, original SQLite source, original write guard, and explicit repository/model fixtures were identical.
- Real original bridge enqueue/complete/pending delivery; real SQLite WAL receipt reads and a fresh database connection; duplicate aliases, identical duplicates, distinct request folders, distinct attachments with equal names, byte-preserved receipt JSON, and malformed duplicate rejection.

Run only this added focused check with the existing runner's new optional `--case retained_files` selector. The runner's default three existing suites are unchanged.

## Limits and retained setup failures

This is an Apple-hosted Foundation/SQLite component check. The full original persistence file is compiled with only its outer iOS conditional removed by the existing runner. Existing explicit repository/model/sync fixture boundaries remain; compressed-book decoding is a fail-only boundary. This is not original iOS UI, file-sharing presentation, signed App Group, full MiniApps, current whole-app, or TestFlight acceptance.

The initial sparse-checkout preparation failed because this Git version does not accept `add --no-cone`; the full existing pattern list was then used with `set`. The first compile lacked the existing Linux-only text-fixture compression boundary on Darwin. The next fixture called row-returning WAL PRAGMA through execute and failed before assertions; it was corrected to use the original fetch API. All original failed logs remain alongside the qualified red/green pair. Neither setup failure is counted as causal product RED.

Parent conversation: `conv-b1d564284a25480897fa233d908265cf`.
Worker: `agent-a85d54ae352a428e9812fbf137c8b576`.

Source, test, runner, and authored evidence metadata pass `git diff --cached --check`. The only whole-evidence whitespace diagnostic is the original blank line at EOF in `raw/red-driver.stdout`; that raw process output is intentionally byte-preserved.
