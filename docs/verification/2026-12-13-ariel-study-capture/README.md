# Reader publication capture component

Owner: Reut / agent-990c0444b34b44ecadac47683823483d, under Ariel's conversation conv-1e6cdadff974452ebeaf152dab0f0728.

## Product boundary

`OtzariaReaderStudyCapture.capturePublishedContent(from:)` accepts the actual original ReaderViewModel. It retains the original initial-content observation and loaded token, captures the completed publication, and observes it with a passive one-way Observation latch. Its original source observation surrounds the original provider read, renderer preparation and SourceAnchor capture. Each suspension is followed by currentness, cancellation and byte checks. A retained handle checks the same original source observation again; it cannot acquire new authority by silently refreshing that observation.

The API does not navigate, start or cancel a Reader request, alter the saved source anchor, allocate a legacy registry ID, or expose a decoded capability. It captures no selection. `fetchSelectedRange` contains display UTF16 offsets, whereas the DTO's optional range must be source UTF16. Native scene/selection mapping remains with Maya/Tehal's original current bindings. Their newer d7c032f6 source must not be overwritten from the ab9 review.

Reading the captured destination through the original provider is deliberate: a render-mode token can name the resolved section while the existing destination still names root0. The provider must resolve root0 freshly to the same currently published section. A nonzero focus must belong to that section. A zero focus without an original root read is refused. The original `hasCurrentBackendContent` predicate still decides whether the loaded token belongs to the publication; the capture does not weaken it.

The returned snapshot is historical data, not a scene/visibility/permission grant. A caller must revalidate its own original action and scene at the real consumer's commit boundary, as well as this publication handle after suspension.

## What this fixture executes

The candidate capture body is byte-for-byte the product, except that this macOS component removes its single outer `#if os(iOS) && !MAKTABAH_EXTENSION` / `#endif` pair. The driver verifies exact reconstruction before compilation. This is not an app/iOS typecheck.

The fixture includes the full original `ReaderContentLoadCoordinator`, `ReaderInitialContentRequest` and `BooksData`. It uses the original `canRetainBackendContent`, `matchingBackendBookContent` and `hasCurrentBackendContent` bodies inside a declared Reader shell. The original render model, text preprocessing, mode selection, `preparedRenderModel` and `offMain` logic are used. `prepare_inputs.py` pins the original sources and preserves extracted bytes. The original SourceAnchor file is compiled whole under its original platform guards; its shared DTO/hash code is exercised.

Declared ports are the Reader's publication setup, BackendCoordinator's corpus-provider boundary, SourceAnchorService's physical-source observation/capture boundary, TextViewState/bridge containers and BooksData's unrelated title normalization dependencies. A deterministic epoch is used only inside the test port. It is not production permission and does not prove physical corpus admission. Source/corpus/manifest/WAL behavior and actual Reader+Content publication need separate original-path acceptance.

The real Swift Observation registrar and original load coordinator enforce the exercised lifetime boundaries. Finite NSCondition gates hold a detached test boundary for at most one second while the MainActor makes a controlled change. A timeout is a test failure, never an accepted stale-state rejection. The fixture launches no background service, simulator, network call, app or continuing process.

## Affected checks

25 cases cover ordinary publication and the original renderer, root0 after a render-mode token reissue, focused-line membership, root misuse, mismatched provider results, canonically equivalent Unicode with different UTF8 bytes, edition bytes, a same-work initial request before a loaded token exists, non-consumption of the original request, content/book/mode ABA changes at suspension boundaries, token and backend generation changes, cancellation, non-observable locator checks, unit-mode changes, source-epoch replacement, permanent retirement, same-observation revalidation, a concurrent contender and provider failure propagation.

Compilation uses the existing Apple Swift compiler in explicit Swift 5 language mode. The compile limit is 45 seconds and runtime limit is 10 seconds, within the coordinator's finite 120-second / 512 MiB aggregate RSS / 128 MiB new-disk envelope. These files grant no resource window. Any further run needs a new owner/capacity join and independent physical closure.

## Current status

SOURCE REVIEW completed by Ariel and Shahar. This Capture component executed once on 2026-12-13 at 05:30:16.579–05:30:25.979 UTC: compile exit 0 with an empty diagnostic log, runtime exit 0, 25/25 cases passed. The product, assertions and all 20 admitted inputs remained unchanged. The compiler was Apple Swift 6.4, in explicit Swift 5 language mode, with the original macOS 27 SDK.

Independent closure at 05:32:23.721 and 05:32:23.805 UTC found all 63 recorded PID/birth identities and 16 process groups absent. No future RAM or new-disk allocation remains. See `CAPTURE-RESULT.md` and the exact raw evidence in `raw/capture-attempt01/` at this packet's root.

Resource timing needs a separate owner reconciliation. The recorded entry join still included Cherri Native2 at 4 GiB RAM / 2 GiB new disk and did not include the newly announced Main55 6 GiB / 12 GiB phase. Main's announcement was created at 05:31:04 UTC and cited an admission issued at 05:30:12.749 UTC; its actual process-start timestamp/PID was not supplied in that announcement. The Capture component ran 05:30:16.579–05:30:25.979 UTC. Ariel requested Main's original actual-start receipt to establish whether the two executions overlapped. See `RESOURCE-TIMING-ADDENDUM.md`. No retrospective shared RESOURCE ADMISSION PASS is claimed. The immutable component's 25/25 result and exact logs are preserved separately from this unresolved ownership-timing question.

This is a component PASS. App typecheck, app BUILD, managed-corpus acceptance, NATIVE, PHYSICAL and TestFlight remain NOT_RUN. Snapshot36 is a separate component and cannot be used as evidence for this capture. The original Native scene/menu/selection consumer and Meetings framing remain with their existing owners.
