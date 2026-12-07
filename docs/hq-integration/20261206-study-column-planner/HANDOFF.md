# Preserve original column cuts with bounded partition cost

## Source and production scope

Candidate product source **b8626f99562bce590e45e18264535b9f706878fb** is published
on **otz/study-column-planner-e4c21e0a**. The isolated Mac1 root is
/Users/m1/builds/otz-study-column-planner-e4c21e0a/source.
The immutable original baseline/fixture source is
**373704c31a72cca6a255e8ad8aafa43c17115093**, descended from frozen app source
**7e9909992589ce51a06dc3937a110fb9235f3a84**.

The only production change is
Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift:
**6,621 bytes**, SHA256
**a37d9ec06b7e0b2464960ac35ff7817fe119e343e11ff3f474f27f7c8346bc19**.
Its exact original preimage is 3,795 bytes, SHA256
dd13870ae4fa1ef4e64db2a509878948b3fc6e582eb940a4b148cf7f58317eb8.

The original Layout calls this partition function synchronously after native
height measurement. Its previous nested scan was O(k*n*n), including the ordinary
one-column case. Nothing was changed in measurement, text rendering, column
placement, spacing, typography, source identity, provider behavior, annotations,
geometry, RTL, hydration or UI event scheduling.

A single column now returns its same complete range directly. For finite prefix
sums and a monotone previous cost row, the code finds the crossing between
increasing prefix cost and decreasing suffix height, then finds the earliest
exact equal-cost cut. It checks that cut's original score before accepting it.
The complete original scan and strict tie comparison remain the fallback for
nonfinite sums or nonmonotone floating-point costs. No rounding tolerance, greedy
cut or approximate height is introduced. Multiple-column ordinary work is
O(k*n*log(n)); the original O(k*n) matrix storage remains. Extreme fallback work
retains the old behavior and cost. The ordinary single-column path is O(1).

All code after partition, including adaptive widths, direction/pull geometry and
paragraph ranges, is byte-identical. PRODUCT.diff.json is a lossless raw patch
wrapper; the exact raw patch is also in the archive.

## Actual original baseline and exact candidate proof

Baseline02 completed on 2026-12-06 at 23:54:00 UTC; candidate01 completed at 23:58:16.
Both use the exact same actual Xcode 27.2/27B52, Swift 6.4.2
(swiftlang-6.4.2.1.9), macOS 27.2 SDK, arm64-macos15 target, Swift 6 strict concurrency
and -O optimization. DEVELOPER_DIR and SDKROOT are scoped to each child process;
the global Xcode selection is unchanged.

| Actual component coverage | Baseline | Candidate |
| --- | --- | --- |
| Original affected partitions() assertions |1040 PASS|1040 PASS|
| New assertions on frozen vectors |201622 PASS|201622 PASS|
| Total assertions in each native phase |202662 PASS|202662 PASS|
| Frozen vector outputs |51676|51676, byte-identical to baseline|
| Failures / skipped runtime cases |0 /0|0 /0|

The exact output is 5,340,590 bytes, SHA256
**13511e55569c5b2f0550e73de89e1ff40ef09a96101a1f7dfe9a76d86fe1f335**
in both phases. The candidate comparison reads the preserved baseline outputs;
it does not rerun the baseline.

The 16,090,349-byte input file has SHA256
**06f27da0eb68a803eace52aa372c7be8b54e0a5b0d93789e79e14cf0c8007806**.
Its 51,676 vectors comprise 49,086 exhaustive small dyadic vectors, 644 explicit
floating-point extreme cases, 1906 deterministic floating-point stress cases,
four exact retained native-frame height inputs and 36 controlled benchmarks.
Zero/negative values, fractional ties, signed zero, subnormals, infinity, NaN,
overflowing sums and requested column bounds are retained in exact Double bits.

The original StudyColumnChecks file and every assertion/helper body remain exact.
Only its test entry declaration changes from @main to @MainActor when composed
with the new driver, so its mutable static assertion counters have the actual
Swift 6 isolation required by this component. The original partitions() entry
runs; adaptiveColumns(), readingDirectionAndPullGeometry() and paragraphs() do
not. The inverse declaration transform is checked and source-bound.

The previous 1,447 receipt is retained as historical portable evidence. Its 407
unaffected assertions are not replayed or relabelled as current Mac 27.2 execution.
The four retained UIKit frame height vectors are consumed as Foundation inputs;
the old native frame test itself is not replayed or promoted to new UIKit
acceptance. The new exhaustive-cut oracle is the existing independent enumerator,
not another implementation of the optimized dynamic program.

## Measured computation cost

Each benchmark executes three timed calls in the same process and records all
samples. These are controlled vectors from the original long-height pattern,
a fractional pattern and equal 44-point heights. Their sizes count fragments;
they do not claim real provider hydration or full-v40 rendered workloads.

Representative medians for the original long-height pattern:

| Fragments | Columns | Original | Candidate | Observed speedup |
| --- | --- | --- | --- | --- |
|500|2|0.439959ms|0.045166ms|9.74x|
|500|3|0.753625ms|0.068084ms|11.07x|
|2006|2|7.043041ms|0.216292ms|32.56x|
|2006|3|11.953875ms|0.339625ms|35.20x|
|4096|2|29.199292ms|0.495500ms|58.93x|
|4096|3|49.633459ms|0.769333ms|64.51x|

All 36 raw measurements remain in the archive. The report's automatic ratios use
a one-nanosecond denominator floor. The one-column candidate calls measure at or
below this clock's resolution (including zero), so their huge raw ratios are NOT
a valid quantitative speed claim. PERFORMANCE-INTERPRETATION.json preserves the
raw medians but marks all one-column ratios unqualified; only two/three-column
observations support the ratios reported here.

Baseline compile 5.307 s/runtime 1.885 s; candidate compile 3.666 s/runtime 0.939 s.
Those whole-harness runtime numbers include input decoding, assertions and output
serialization and are not the partition benchmark. Nor are these -O component
measurements a Debug app frame-time or perceived scrolling measurement.

## Actual admission and closure

supervisor-baseline01 is preserved as HELD before any lease/compiler/runtime:
free 5,295,345,664 bytes versus 5,905,580,032 required, including 4 GiB OS margin,
0.5 GiB own forecast and this lane's explicit 1 GiB remaining-output estimate for an
observed unleased warm compiler. It was a capacity deficit, not a global process
cap or a foreign owner's declared reservation.

The observed compiler subsequently exited. A fresh original workspace flock,
peer-growth/disk and 1 GiB reclaimable RAM admission allowed baseline02. Candidate01
has its own fresh admission. No foreign process, cache, device or source was
modified; all native receipts retain their actual process/resource snapshots.

Baseline owner 91959/driver 91972, lease
**742178f760cb02699f9955c1**, closed 23:54:00.669342 UTC, exit 0,
remaining growth 0 and child_pid=null.
Candidate owner 92858/driver 92871, lease
**02826874d95295275bd2828e**, closed 23:58:16.263678 UTC with the same terminal state.
No native test is queued in this lane. Core was notified of both actual closures.

## Evidence and acceptance boundary

Baseline RESULT SHA256:
**e02bae4474a293b27d17bdca0f2eb2541f97a08d0eef4541cd4cffb1fc5af828**.
Candidate RESULT SHA256:
**fbaba1844eba056d31cc34a8217140c28b61fba071aafbe74fac4c14eebaeb34**.
Original packet PREPARATION SHA256:
**7a38edb0343e290d5f52552fa254d6cb50bc94769a81a033793a8eff116e8a97**.
Candidate packet PREPARATION SHA256:
**d73739874d50157c12788e277bc03cafc926a37f4a0c35db0a54b5365a0748c7**.

COLUMN-RAW.tgz and RAW-MANIFEST.json preserve both complete production sources,
unchanged original test source, exact transformed declaration, new fixture/driver,
all frozen inputs and range outputs, raw measurements, commands, binaries, logs,
admissions, closed leases, the original HOLD, source preparations and operation
scripts. Reproducible compiler module caches and temporary compiler files are
explicitly excluded; no source, test output or runtime receipt is excluded.
The archive is read back member by member with exact byte/hash checks before Git
publication. FINAL-SOURCE-BINDINGS.json binds all source inputs and receipts.

The frozen 7e9 consumer remains untouched. This is a later LibraryBackend tree
change and needs the normal reviewed source binding before a future app freeze.
No old provider/original-pack receipt is relabelled for this source. Original
app/SDK, live native geometry, all three providers, Study22, physical-device
performance, signing and TestFlight remain under the release owner's gates.
