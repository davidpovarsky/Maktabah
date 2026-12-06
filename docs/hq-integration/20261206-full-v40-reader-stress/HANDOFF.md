# Full-v40 original Reader stress recovery — 6 December 2026

The previously unexecuted native stress gate passed on Mac2 once, on source `bc106ebfed763bcb28a5b2c57456c116d7929754`, over the retained canonical full-v40 corpus. This closes the original source-component stress gap; it is not application UI, signed App Group or physical-device acceptance.

## Recovery and narrow change

The retained 3 December Darwin/v40 driver was restored byte-exact as `tools/hq-full-source-reader-native.py` (SHA-256 `bf94aa967570466b098978bb6247d2b03154d01b7ba14de1c4d9cc3a75604b6e`). Its existing full-v40 fixture target adaptation was recovered. The only new compiler repair places the deliberate blocking pre-cancellation barrier in an explicitly synchronous Sendable operation passed to Task.detached. Strict Swift6 concurrency remains enabled. No production file, timeout, acceptance assertion, SQL workload or oracle was weakened.

The original v40 source pin and large-chapter target are identical to the current input file, which was not changed. The removed old Python environment was recreated as an isolated oracle environment with pinned zstandard0.25.0; installation, wheel digest and version receipts are retained.

## Actual result

- 96 shared-connection reads, maximum overlap8, with overlapping cache clears.
- 24 reads using four independent read-only connections/decoders, maximum overlap4.
- One original large chapter: book8042, `toc:1948815`,52332 source rows.
- All121 output documents and55744 source-row appearances matched independent Python SQLite/dictionary-ZSTD decoding byte for byte, including IDs, references and source anchors.
- Pre-cancellation, active SQL cancellation after354 actual rows, and cancellation while waiting for the SQLite owner all returned CancellationError without content. Observed active/queued latency was0.169ms/12.221ms in this single instrumented run.
- Cache-generation fencing, index/summary budgets,50-entry side-cache LRU,20MiB oversized-unit rejection, clear,100-entry statement eviction and rebinding passed. The actual large unit retained-cost estimate was54989190bytes and it was not retained.
- The full4,355,063,808-byte DB stayed read-only and retained SHA-256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01` before and after.

Sentinel job `job_bcd88541dba6`, compile0/runtime0, driver24.57seconds, AppleSwift6.4 and macOS27 SDK, optimization `-O`. No ordinary sequential reader suite was rerun. The common Swift fixture's old V32 status label remains unchanged; the original profile-aware driver correctly reports `ACTUAL_FULL_V40_STRESS_PASS_NOT_UI` and binds the exact v40 corpus.

## Retained evidence

`NATIVE-RECEIPT.json` binds the exact compiled source, job, metrics, output archive and binary. `native-stress-r1/` preserves all raw logs, result, preflight, resource samples and supervisor exit. `NATIVE-OUTPUTS.tar.gz` retains every input/output, extracted original cache class and compiled binary; all246 archived members were read back and checked against `NATIVE-OUTPUT-MANIFEST.json`. `prior-compile-failure/` retains the genuine3December failure and source export. Source/output verification after execution matched the exact tested commit.

No application/UI, MainActor responsiveness, physical device or p95 acceptance is inferred. Existing original full-v40 DB/index pair publication is separately audited as reused method-bound evidence with `freshPass:false`.
