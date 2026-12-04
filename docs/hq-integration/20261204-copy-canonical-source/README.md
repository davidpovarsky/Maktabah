# Canonical references in generic result copying

The original macOS search copy route reaches `ReusableFunc.copyResults`, then the generic `Array where Element: CopyableResult` extension. That generic extension statically selects its existing formatter, so canonical `SearchResultItem.locationDisplayText` was lost even though the concrete original model already provided the correct source reference.

## Product change

Base: `d4c7315653fb5b187c31e61616fa742146a156f1`.

Only `Source/Features/Search/Models/CopyableResult.swift` changes: a five-line guarded delegation to the existing original `SearchResultItem.formatForClipboard()` when the result has a backend locator or a supported canonical archive marker, and a nonempty display reference. The protocol declaration, complete localized fallback, Tarjamah behavior, generic ordering and selection flow remain byte-for-byte unchanged. Removing the exact five-line insertion reconstructs the original source.

Adding a formatter requirement to the protocol would also select the concrete model for legacy results, regressing the already accepted localized generic fallback. This leaf deliberately retains that fallback. A whitespace-only nonempty display reference follows the existing concrete helper contract; the new branch does not trim or reinterpret canonical source data.

The upstream-owned connection point remains localized and obvious. Maintained upstream examined: `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`. The localized generic fallback was introduced downstream in `972a7f32e3d9a3e08876146112b7e39b6a7705d4` and carried through `66dfe13b9ffee428da7ac3fe40ba27d04e1a4b58`. No producer, engine, OptionSearchVC, target, package or original runtime owner file changes.

## Actual matched component evidence

Both qualified phases ran on the same Mac2 host, original Apple compiler and SDK, with the identical frozen runner. The runner compiles seven complete original source files; six are byte-identical across phases. It compiles the actual `LibraryPresentationPolicy`, launches separate English and Hebrew processes, and verifies their actual locale behavior.

| Qualified phase | Product controls | Qualification controls | Total |
| --- | --- | --- | --- |
| Original baseline03 | 108 pass / 26 fail | 16 pass / 0 fail | 124 pass / 26 fail |
| Five-line candidate03 | 134 pass / 0 fail | 16 pass / 0 fail | 150 pass / 0 fail |

Each locale has an independently sealed literal inventory of 75 ordered names: 67 product and 8 qualification controls. Both phases use identical expected values; the seal also recomputes exact Unicode code-point string equality. The 26 original failures are confined to canonical generic values, generic array values and the original selected/clicked copy route. Legacy localized results, Tarjamah, empty/nil reference fallbacks, selection ordering, duplicates, bounds and no-selection controls pass in both phases.

Both compilations exit 0 with empty compiler diagnostics. Original runtime/wrapper exits are 1; candidate runtime/wrapper exits are 0. Actual source manifests remain unchanged during each run, and each owned process is terminal. No further native run was used for packaging or review.

## Explicit ancillary boundary and retained setup failures

The complete test copy of CopyableResult changes exactly one ancillary expression, `NSPasteboard.general` to `ClipboardEndpoint.shared`. The runner binds the original bytes, exact replacement and inverse equality. Both formatter algorithms and the complete original generic array/copyResults control flow are otherwise byte-identical. The endpoint is process-local memory with declared getter/clear/set records. An unmounted real NSTableView subclass supplies selected/clicked indices; the alert endpoint is an explicitly declared memory record.

The earlier baseline01 fixture access-control compiler failure and baseline02 unavailable named-pasteboard boundary are retained in the archive. Neither ran product checks, and neither is product RED. No pasteboard service, launchd, GUI session, permission or host configuration was repaired or bypassed.

**Native clipboard/IPC, focus/rendering/UI, full app, engine, provider, database and codec acceptance are NOT_RUN.** The accepted result is original formatter and generic selection/control-flow behavior with the declared ancillary endpoint. The system general clipboard was not read or modified.

## Source-carry and integration limits

The original CopyableResult and SearchResultItem are both present in all seven verified application/extension PBX source memberships. They also compile together in the three existing Reader standalone source closures (21, 23 and 23 files), detailed in `TARGET-AND-SCRIPT-CLOSURE.json`. No standalone missing-type closure was found.

Changing CopyableResult changes those complete input identities. Retained older Reader/native receipts remain evidence for their original immutable inputs; they are **not current integrated acceptance** merely because their tested methods were untouched. Those original runners, owners and active campaigns were not changed or replayed. Root owns normal integration and the remaining original acceptance gates.

## Immutable packet

- `PAIR-QUALIFICATION.json`: exact same-host seal, ordered inventory, split counts, source hashes and declared limits.
- `RAW-EVIDENCE.tar.gz`: 123 indexed raw files plus INDEX.json, 120,565 bytes, SHA-256 `c7cad59c572772b9d1ee34f974a750747e8fa8e35262e9323df84ddef52393a0`.
- `RAW-INDEX.json`: all raw member sizes and SHA-256 values, independently rehashed after transfer.
- `PRODUCT-QUALIFICATION.json`: exact five-line inverse, original/candidate identities and source-carry note.
- `RUNNER03-BOUNDARY-AND-CLOSURE.json`: frozen revised runner and ancillary endpoint boundary.
- `TARGET-AND-SCRIPT-CLOSURE.json`: actual target memberships and standalone compiler-source joins.
- `DIFF-CHECK.json`: actual scoped whitespace-check results; tested bytes are preserved.

The frozen runner is `Tests/HQ/search/CopyableResultDispatchTests.py`, SHA-256 `c8d86ab4b3a8b59ddff32fd9b3a4b752bfda9aeae50b0b4a6c999769963a395f`.
