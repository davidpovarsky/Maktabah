# Refresh the original TOC search after its source changes

The macOS reader can retain a contents search while opening another book. The original `SidebarVC.updateTOC` replaced `tocTree` and `flatNodes`, but the active outline data source still used the previous `filteredTree`. This left old rows, old node identities and old navigation targets in the retained search, or left a previously empty search empty after matching contents arrived.

The sole product change is four lines in `Source/Features/Reader/macOS/SidebarVC.swift`. Immediately after publishing the new flat nodes, an already active filter invokes the existing `searchContents(searchField)` action and returns. That original action performs the existing query trimming, matching, row refresh and lookup-cache work. All other original controller bytes, original nib, models, reader routes and ordinary unfiltered behavior are preserved.

## Verified result

| Qualified phase | Behavior checks | Separate setup predicates | Exit status |
| --- | --- | --- | --- |
| Original `baseline01` | 54 passed, 31 failed | 171 passed | Nib/compiler 0; runtime/runner 1 |
| Candidate `candidate01` | 85 passed, 0 failed | 171 passed | Nib/compiler/runtime/runner 0 |

The 85 ordered check names and expected values are identical across both phases. The 171 setup predicates are additional fixture prerequisites and are not included in the 85 behavior checks. The nine behavior groups cover replacement by a matching tree, replacement retaining IDs but using new objects, a tree without matches, an empty tree, a late Hebrew match, the existing padded-query action, clearing the retained query, ordinary hierarchy and cleanup, and unchanged source.

Both phases executed on the same Mac2 with the same compiler, original nib bytes, compiled nib bytes, driver, helper members and runner. Eleven complete original Swift files were compiled in each phase. The mechanical qualification joins 42 retained source/reference/resource snapshots to Git and reconstructs all 28 generated compile inputs. Only the complete original Sidebar file differs, by the allocated four-line hook.

## Actual component boundary

The runner compiles and executes the whole original Sidebar class with its original nib, original NSOutlineView, original search action, original data-source/delegate methods, original TOC models and lookup cache. It checks actual row items, object identities, lookup results and selection delegation. The original search-field target/action comes from the decoded nib.

Three helper members are extracted verbatim from the original ReusableFunc and MainWindow sources into explicitly declared containers. The macOS platform-font alias is NSFont. Unused application/provider ports fail immediately if called. No copied filter or controller implementation substitutes for the original component.

The fixture creates no visible, key or main window and does not activate the app or send HID events. The original nib is unchanged. The test records the nib's original TOCSearchField recents autosave name, then sets that decoded test-instance property to nil before actions. It runs in a dedicated bundle/defaults domain, which is empty before and after both phases. This is a declared fixture seam and makes no claim about the application's search-history behavior.

## Retained diagnostics

Both phases emitted exactly nine identical NSOutlineView warnings that a reentrant reloadData call is unsupported. The raw timestamp/process prefixes are retained. The warning messages, count and line positions match across the two qualified phases; neither phase had other runtime stderr lines. These warnings were not fixed or silenced. No stack trace or per-group timestamp was collected, so this evidence does not attribute a warning to a particular callback or group.

All 171 setup predicates passed in both phases, and the candidate passed all 85 behavior checks with the same warnings. Resource and compiler diagnostics were empty. The warning context remains visible for independent review rather than being reported as an empty runtime diagnostic.

## Evidence and reproduction

- `PAIR-QUALIFICATION.json` records exact source/compiler/nib/input hashes, all binding decisions, raw result hashes and warning qualification.
- `RAW-EVIDENCE.tar.gz` contains 115 exact files from the two runs, including input snapshots, generated sources, original member fragments, commands, raw cases and logs, compiled nib, Info.plist, capacity observations and terminal-process receipts.
- `RAW-EVIDENCE-INDEX.json` provides per-file bytes and SHA-256 values. Archive and unpacked copies were rehashed together.
- `PRODUCT.patch` is the exact four-line original-file diff.
- `QUALIFY.py` is the already executed read-only qualification script, retained with its original environment paths. It validates the retained proof; it does not launch native tests.
- `PROVENANCE.json` distinguishes actual host execution, transport failures, ownership evidence and root-executed preparation.

The runnable focused control is `Tests/HQ/reader/ReaderTOCFilterRefreshControls.py`. Its actual command, output directory and module-cache arguments are retained in the native launchers and receipts. Do not repeat an original App/native campaign to reproduce this bounded component.

This proof establishes the retained original AppKit component's source-refresh contract. It does not establish full-app, device, rendered reader-page, foreground interaction, database, backend-provider or release acceptance. The separate existing matched-parent/child duplicate semantics are unchanged and are not claimed fixed. The original macOS structure-picker callback path was not changed or claimed covered.
