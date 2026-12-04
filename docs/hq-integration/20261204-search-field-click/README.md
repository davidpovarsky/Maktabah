# DSFSearchField mouse dispatch correction

The original application override returned without forwarding incoming text-area mouse events. This leaf forwards that same event exactly once to `NSSearchField.mouseDown(with:)` in the existing non-search-button branch. Every other product byte remains unchanged, including the MIT notice, original recent-search menu, direction handling, cancellation, bindings and callback implementation.

## Source and scope

- Base: `dbe965f7048db81ff3aea7448f3da0decdcd2439`.
- Sole product: `Source/UI/macOS/Add-On View/SearchField/DSFSearchField.swift`.
- Original blob: `144b81dfda92fabbdec7798f4e25294940b7e5f9`; SHA-256: `356fad937d38a19df99052fa27e540fcad9bbd9d644e5701842fa951646e2553`.
- Candidate blob: `59317683e15359c5e65dad215c8fc5e238998b46`; SHA-256: `3b3eb0d9fd8278f2c2e48cb9f8e6e997418b488a55a03c9ca3f9bd3bf2abdad9`.
- Dedicated runner: `Tests/HQ/search/DSFSearchFieldMouseDispatchTests.py`; SHA-256: `95ced513bf3ecc820d6bf3ed82dc8b9b05a9eda1e3e47c82cc73bc2aa2cb55ae`.
- Classification: UPSTREAM_OWNED application adaptation of the MIT DSFSearchField control. This is a bounded application fix. The maintained application source at `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0` has the identical original file. The maintained vendor at `dagronf/DSFSearchField@8f118439e1e74b3afb8dc8cbdc049d7979aa045e` has no mouseDown override.

The actual LibraryVC nib and programmatic SplitVCAccessoryItem instantiate this original class. LibraryViewManager connects its original search callback. This establishes a live consumer of the control; it does not claim that every field-editor click is delivered through this override.

## Actual qualification

| Phase | Recorder compile | Whole original Swift compile | Runtime / wrapper | Passed | Failed |
| --- | --- | --- | --- | --- | --- |
| baseline01 | 0 | 0 | 1 / 1 | 63 | 18 |
| candidate01 | 0 | 0 | 0 / 0 | 81 | 0 |

Both phases ran on the same Mac2 host and actual Apple Swift 6.4 / Xcode 27.0 toolchain. The runner, all three generated fixture files, case order and independent expected values are byte-identical. Only the allocated product guard differs. The 18 baseline failures are the exact-event/receiver/one-forward observations for six text clicks (LTR/RTL, single/double/shift). The existing cancel, missing-cell fallback, and original RTL/LTR menu paths pass in both phases. All original endpoint implementations are restored before exit, and each owned process group is absent afterward.

The complete original class compiles and executes with real AppKit NSEvent, NSSearchFieldCell geometry, NSView coordinate conversion and NSMenu objects. Two declared process-local recorders replace the superclass mouseDown and native menu presentation endpoints; they record the exact incoming event and receiver and prevent an interactive field editor or popup. MainWindow.rtl is a declared value port. The fixture uses nil recents autosave and no application-defaults API, foreground window, HID or event posting.

This qualifies incoming event dispatch and preserves existing branch behavior. It does not qualify field-editor focus, rendered UI, full application/native gates, search engines, persistence or performance. No full application build or original owner campaign was rerun.

## Evidence

- `PAIR-COMPARISON.json` and `QUALIFICATION.json` contain the source, case, command, diagnostic and boundary joins.
- `RAW-EVIDENCE.tar.gz` contains exactly the 56 actual UTF-8 native source/log/receipt files listed in `RAW-MANIFEST.json`. Compiler binaries, object files and module caches are excluded.
- The archive is deterministic; extract it into a new disposable directory and validate each file using its byte count and SHA-256 from the manifest.
- `PRODUCT.patch` is the exact source diff.
- `PROVENANCE-AND-OWNERSHIP.json` identifies the current caller/upstream witnesses and accepted exact-file allocation. Full private worktree and live-owner receipts remain at the recorded coordination evidence path.

Compile and runtime diagnostics are empty. Both actual Swift --version stderr files contain only the retained driver-version metadata; no compiler diagnostic was waived. A too-large initial read of the receipts was truncated by the connector and is not evidence. Seven bounded reads recovered all 56 immutable files with exact hashes; there was no test rerun.

Primary behavior reference: [Apple NSResponder.mouseDown(with:)](https://developer.apple.com/documentation/appkit/nsresponder/mousedown(with:)). Vendor provenance: [dagronf/DSFSearchField](https://github.com/dagronf/DSFSearchField).
