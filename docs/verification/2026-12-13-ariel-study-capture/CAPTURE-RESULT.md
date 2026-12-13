# Reader publication capture — actual component result

Owner: Reut, agent-990c0444b34b44ecadac47683823483d, under Ariel's conversation conv-1e6cdadff974452ebeaf152dab0f0728. Ariel operated the one approved dispatch; Reut owns the product and fixture and independently verified closure.

## Result and scope

SOURCE REVIEW completed. The actual Swift component passed 25/25 cases. Compilation exited 0 with an empty diagnostic log; execution exited 0. The existing Apple Swift 6.4 compiler used explicit Swift 5 language mode and the original macOS 27 SDK. The entire product capture body was executed after removing only its outer `#if os(iOS) && !MAKTABAH_EXTENSION` pair; exact reconstruction was verified before compilation and all input hashes remained unchanged afterward.

The fixture executes the original load coordinator/request lifetime, BooksData, Reader retention predicates, renderer and capture control flow. It declares ports for the app Reader shell and physical backend/source-observation boundaries. The 25 cases cover correct publication and Unicode bytes, root0 after render-mode token reissue, focus membership, publication mismatch, pre-token pending requests, non-consumption of Reader requests, content/book/render ABA changes, source-epoch changes, cancellation, generation/token replacement, permanent handle retirement, same-observation reuse, concurrent validation and provider failure.

This does not establish app/iOS typecheck, app BUILD, managed-corpus/manifest/WAL acceptance, NATIVE, PHYSICAL or TestFlight. All of those remain NOT_RUN. The API is publication-only and carries no Native scene, visible selection, rights or share authority. The retained handle must be revalidated after suspension; a consumer must separately validate its original scene/menu/view and action at its commit boundary.

## Actual execution

- Mac2 root: `/Users/m1/builds/otz-reut-capture-670e481e-20261213-attempt01`.
- Entry: 2026-12-13 05:30:16.579 UTC; completion: 05:30:25.979 UTC.
- Controller PID 71461; driver PID 71489.
- Peak observed aggregate RSS: 373,342,208 bytes, below the 536,870,912-byte limit.
- Maximum observed new disk allocation: 35,590,144 bytes, below the 134,217,728-byte limit.
- Whole component limit: 120 seconds; compile limit: 45 seconds; execution limit: 10 seconds.
- All 20 admitted inputs remained exact. This was the first Capture runtime, with no assertion changes or retry.

Independent physical closure sampled 05:32:23.721 and 05:32:23.805 UTC. Both checks found all 63 PID/birth identities and 16 known process groups absent. Current future RAM/new-disk allocation is zero; retained artifacts occupy 34,201,600 allocated bytes. This releases only this component's forecast and makes no claim about another owner's allocation.

## Exact evidence

| Artifact | SHA256 |
| --- | --- |
| Product OtzariaReaderStudyCapture.swift | `670e481e798ec70a1973ae93e9019bfc2b26d937d0ce537050c13b0e79f649d0` |
| RESULT.json | `e031ad7fcfe437136b326a92d3425b7700e1e4c5688f0b4668319a349a3497fc` |
| ADMISSION.json | `98cfc378c9e8dfa0353956e600b63202242320a97946bf2f7b03b15a8cfb06cd` |
| INDEPENDENT-CLOSURE.json | `e8385fe325dd53b546734b4960809df94345a11ab80a0f19354faf06959a7eb9` |
| evidence/result.json | `086cad1324b1c8fb16c44dd45e9e5efd6eb6b157c59858dabb6f3a9adc17aff2` |
| evidence/run.log | `1f9076bebcff8bcc730d478695b05b2a3fb6a6c4a409f666b07fc9c84cfe1cc9` |
| evidence/compile.log, empty | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |

The run log contains 25 individual PASS records and `SUMMARY passed=25 failed=0`. The raw operator receipt is retained in `raw/capture-attempt01-tool.json`. The packet contains no binaries or module cache.

## Integration and remaining acceptance

The new API is `await OtzariaReaderStudyCapture.capturePublishedContent(from: actualReader)`, followed by `await handle.revalidatedSnapshot()`. It returns a Snapshot with selection absent. `fetchSelectedRange` belongs to display UTF16 and cannot be used as source UTF16 without the original Native mapper. Native ownership remains with Maya/Tehal; Meetings framing and producer ownership remain with Orly. Ariel alone publishes PR138 and its narrow PBX registration. Eitan/Codex retain app integration, Native testing and release ownership.

For reproducing the component in a newly authorized isolated root, preserve the exact relative input paths listed in `raw/capture-attempt01/ADMISSION.json`, copy the two current product files from repository `Source/Otzaria/Reading/`, and use the recorded compiler/SDK and immutable fixture. Do not execute the archived entry/guard without a fresh authenticated resource join. Preparing or reading this packet is not a runtime grant.
