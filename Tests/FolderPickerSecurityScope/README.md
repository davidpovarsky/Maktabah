# Folder-picker access lifetime component

This focused component compiles the complete original DocumentPickerCoordinator class, the exact original chooseAnnotationsAndResultsFolder, changeAnnotationsBaseUrl and validateNewDirectoryURL methods, the full original StorageError file, and the original migration-resolution/database-name declarations. Extraction is byte-bound to immutable input snapshots. The surrounding SettingsActions shell and unexecuted UI/storage dependencies are declared test ports.

The process-local Objective-C recorder observes public NSURL start/stop and FileManager directory-query dispatch from actual Apple Swift Foundation. Its Boolean grant responses are simulated API outcomes; it neither creates nor bypasses a kernel sandbox grant. It calls the original FileManager query for actual disposable directories, a regular text file and a missing path. A separate qualification process must prove those dispatches and restore the original method implementations before any product cases execute. Setup or compiler failure is never product RED.

Product controls cover the delegate's success, denial, cancellation, empty/multiple/repeated selections, reentrant selections and an independently retained grant. The original chooser/helper runs through explicit memory-only configuration, bootstrap, bookmark, migration and annotation-tree ports. No database, migration, provider, UI presentation, entitlement, app or full native acceptance is claimed.

The retained-collision cases keep the selected URL but begin retry with ZERO external grants for that URL. A baseline leak is asserted first, then explicitly drained by the fixture before retry; the trace identifies that drain. An unrelated URL's grant remains active to verify isolation. Validation must occur under the retry helper's own acquisition. Denied access intentionally precedes invalid-directory validation when both would fail; granted invalid directories retain the original invalidDirectory result and release the acquired grant.

Run on the authorized Apple host, in an isolated source and module-cache namespace:

    python3 Tests/FolderPickerSecurityScope/run.py --root <exact-source-root> --output <new-immutable-output>

The runner preserves all input bytes, generated exact members, compiler invocations, actual runtime checks and per-URL event traces. It returns nonzero for qualification, compilation, missing/invalid cases, runtime failure or any failed assertion. Baseline and candidate use identical cases and recorder bytes. Platform UI and genuine security-scoped bookmark/sandbox journeys remain separate acceptance gates.
