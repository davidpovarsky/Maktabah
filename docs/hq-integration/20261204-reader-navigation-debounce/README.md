# Original reader navigation debounce

Dragging either original macOS navigation slider away from the current page or part, then back before its 200 ms deadline, left the old work item pending. The early return also left the NSTextField displaying the abandoned target. The old jump request was still emitted.

The sole product edit moves each existing current-value guard after its existing label assignment and work-item cancellation. It preserves the original controls, nib connections, independent page/part slots, 200 ms DispatchQueue deadline, weak captures, reader endpoint calls and every other byte of the original file. A source-level wrapper would need to duplicate or bypass this private original state; the two guard moves fix the existing implementation directly.

## Immutable source

- Base: a576da485e8fe9d2a2f8d7fb0572374611eff426.
- Product: Source/Features/Reader/macOS/Navigation.swift.
- Maintained upstream: bismillah-100/Maktabah at 4203de5fd77beb119e5826e039be1a61325f7be0; preimage is byte-identical.
- Original blob: 9ba1136184f18daa008962f131cc9a52beea3255.
- Candidate SHA256: b3ff28711a720e1c85c7ca3995c1513ac416fa4433e3e1ca69c5627ae8e8a202.
- Runner: Tests/HQ/reader/ReaderNavigationDebounceControls.py, SHA256 c2b3b6d26902b8b0e2dc4c4701ee334acc259ea182e934a1445a6c9fcd8e7335.

## Actual original-component evidence

| Phase | Nib / Swift compile | Runtime / wrapper | Controls | Qualification |
| --- | --- | --- | --- | --- |
| baseline01 | 0 / 1 | not run / 1 | 0 | Test-only nested Axis helpers lacked explicit MainActor annotations. Retained setup failure. |
| baseline02 | 0 / 0 | 1 / 1 | 44 PASS / 12 FAIL | Genuine unchanged original controller. |
| candidate01 | 0 / 0 | 0 / 0 | 56 PASS / 0 FAIL | Only the two original guard moves. |

The same Mac, compiler, ibtool, original nib, two read-only caller/endpoint references, reader receiver, driver and runner were used for the qualified pair. Actual compiled nib bytes are identical. All 56 ordered control names and expected values are identical. The separate ten setup records each verify all 16 original nib/lifecycle properties; these setup qualifications are not added to the 56 product-control count.

The controls cover both axes' away-and-return cancellation and immediate label restoration, single target dispatch, latest-target coalescing, current-value no-op without pending work, and cancellation of one axis while the other proceeds. They observe the original retained DispatchWorkItem identity and isCancelled, the real NSTextField values and the exact emitted jump-request trace after draining the real main run loop.

The complete original controller is compiled, with only a read-only two-accessor appendix. Removing that exact appendix recovers the source byte-for-byte. The original Navigation.xib is compiled unchanged and loaded with its original Maktabah module and action/outlet connections. Actual NSSlider.sendAction dispatches through those connections. The driver invokes the original viewDidAppear lifecycle method as component setup, allowing the original callback and syncSlidersWithViewModel implementation to initialize controls.

The explicitly declared ReaderViewModel receiver provides only the stored navigation values and records the original jump endpoint requests. It implements no database, page loading, debounce, queue or original reader model. Therefore the evidence establishes which request is emitted, not completion of a book query or rendering of a destination page.

No fixture window is created or presented. Every controller has no attached window; both processes remain inactive/accessory with zero visible windows and no key/main window. There is no HID, foreground activation, mounted popover, installed App, iOS, full lifecycle or original Native116/Study22 acceptance claim. The timing controls verify behavior after the original deadline, not performance.

## Retained evidence and review

PAIR-QUALIFICATION.json binds 12 original/reference source snapshots across all three phases to the base or exact candidate; reconstructs all generated files; validates all control results and process exits; and verifies the exact two-guard inverse. The candidate and qualified baseline have empty resource, compile and runtime diagnostics.

RAW-EVIDENCE.tar.gz and RAW-EVIDENCE-INDEX.json preserve 75 exact files, including both qualified phases, the initial setup failure, original source/reference inputs, generated driver/receiver/controller, actual compiled nib, bundle plist, toolchain/source hashes, invocations, actual stdout/stderr, fit observations and terminal own-process records. Executable bytes and module caches are excluded; executable and compiler hashes remain in the receipts. The three launcher scripts are retained separately.

Archive SHA256: c0ff6fff4bc983f1f41cfbf79c2ff5f177393dec89f340dd85cb14f3d92593cd.

Original scope/owner checks and the allocation are recorded in SCOPE.json. The original shared application/native campaigns remain with their owners. This leaf does not close those broader gates.
