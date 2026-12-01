# Original VoiceOver diagnostic with pre-test unified logging

## Why one new diagnostic is warranted

The original run46264697965 on iOS27.0/24A434 failed the unchanged Apple speech fixture. The actual test Session log starts enabling VoiceOver at13:00:10.132, finishes enabling at13:00:19.272, calls moveForward at13:00:19.277 and returns from that wait at13:00:22.558. The fixture's original defer then disables VoiceOver; XCTest reports the AXVoiceOverAutomationErrorDomain Code3 error at13:00:28.516.

The retained system.logarchive begins at13:00:53Z. The filtered443 compose-failure messages among545 records are all later. They cannot establish the earlier root cause, and later VoiceOver-off state follows the original cleanup. The original archive and results remain unchanged. Exact hashes and timing are in RETAINED_POSTMORTEM.json.

## New diagnostic boundary

The five original files from151060023534e3ce81bd3e54566359ceb35c851c are preserved by bytes, SHA-256 and Git blob ID. They were independently read from the genuine Oracle Git objects. The new controller accepts only an exact packet of those five files, the unchanged pinned fixture contract, and one freshly created owned iPad Pro11-inch(M5) simulator running the already installed iOS27.0/24A434 with Xcode27.0/27A266a.

Before XCTest, it starts an owned-simulator-only unified-log stream in ndjson/debug mode. The installed runtime has `log` but no `logger`; a separately pinned C instrumentation source uses the public `os_log` API to emit a unique public marker from the owned simulator. It is compiled outside the original app/test targets and never changes the five fixture files. The controller emits that unique marker and must observe that marker in an actual structured log record while the stream is alive. Missing instrumentation produces NOT_RUN. The original single-test selector, assertions and test files are unchanged. The stream remains monitored during the one600-second xcodebuild test invocation, with a second marker after completion. No retry or skip is added.

The source packet, evidence and DerivedData are isolated. Initial phase admission budgets6GiB of total owned physical allocation,1GiB OS margin and768MiB concurrent growth; it uses actual df measurements before staging/run phases and during execution, not a global free-space target. The continuous log is capped at256MiB. Only this invocation's process groups and newly created simulator are stopped/deleted. Foreign simulators, caches and builds remain untouched. Source, raw logs and xcresult remain until durable retention is verified.

This is a diagnostic only. Even a passing result grants no app, SDK, Release114, device-size or TestFlight acceptance. The historical failure and any new failure remain their actual outcomes.

## Measured budget basis

Read-only size observations found an existing iOS27.0 QA simulator at3,248,676,864 bytes(3.03GiB); the protected data-heavy SQLite simulator was11,149,557,760 bytes and was excluded as unrepresentative of this empty fixture. The six-GiB ceiling allows that observed3.03GiB device footprint, an explicit conservative2GiB cold-cache estimate for the dependency-free19,909-byte original fixture,256MiB continuous logging and512MiB xcresult/metadata, rounded up. The existing speech DerivedData directories have already been retired, so no historical cache size is claimed.

The768MiB concurrent-growth allowance exceeds the approximately0.64GB free-space decline observed between the preceding preflights while another build was active. The1GiB OS margin and repeated physical-space measurements guard concurrent growth and possible swap. A later read measured23,714,086,912 bytes free; this increase is an observation, not a cleanup credited to this lane. Actual owned allocation replaces the initial estimate at each phase.

## Source-only preparation

The driver was syntax-parsed locally. Installed log/help output confirms ndjson, debug level and timeout support; runtime log/logger paths were inspected. No fixture/native test ran during preparation. The original five-file hash contract is byte-identical to the prior committed27.0 diagnostic contract. The subsequent real run must provide its own command, source, toolchain, stream-readiness, capacity, cleanup and Apple result receipts.

## First instrumentation attempt and measured correction

Attempt 1 used controller `b69358454477818f24727eb7399aed06c0e19cf7`. It finished as `DIAGNOSTIC_NOT_RUN` with **zero XCTest invocations**. The owned iOS 27.0 simulator booted in 30 seconds and the separate marker executable returned zero, but the log process returned 111 before producing output. Both owned shutdown and deletion returned zero. Exact receipts and the original error are retained in `attempt1/`; the complete 52-file packet is privately retained with its archive digest.

The installed `simctl help spawn` explains that an absolute executable path is interpreted from the **host** root. Actual `vtool` inspection identifies `/usr/bin/log` as a macOS executable; the actual executable beneath the selected Simulator runtime root is thin arm64 with `IOSSIMULATOR` build platform. The continuation changes only this instrumentation path, validates that runtime executable before allocation, and keeps the pre-test marker requirement. It does not rerun a failed speech test: none was invoked in attempt 1. The first instrumentation failure remains its own immutable receipt.

This establishes the instrumentation path defect, not the cause of the historical VoiceOver `moveForward` error. That cause still requires actual failure-window evidence from the one unchanged original test.

## Subscription and capture-volume continuation

Attempt 2 used the correct Simulator executable and captured a live 142,277,370-byte stream. It still finished as `DIAGNOSTIC_NOT_RUN`, with zero original XCTest invocations: its marker finished at 01:55:50.365608Z, before the first actual stream record at 01:55:50.759656Z. The actual source, zero-test outcome, complete raw stream and owned cleanup are preserved separately.

Controller f9784d9 waited for a real structured subscription record before emitting up to three bounded, individually recorded readiness probes. Every accepted marker must match the original child-reported Simulator UUID, child PID, exact executable path, logging subsystem and nonce. The UUID is observed from the child's actual environment, never injected. A fresh matching marker is also required after the original test. The original single-test budget remains unchanged.

The predicate preserves the marker, VoiceOver/Accessibility/AXRuntime, original app and runner, testmanagerd, and explicit target XPC/lifecycle records. A read-only projection over the retained startup stream retains 84 records/131,227 bytes instead of 85,800 records/142,277,370 bytes. It also retains 164 historical records, including all 136 records explicitly identifying VoiceOver/Accessibility; the 381 excluded historical records belong to unrelated calaccessd/deviceaccessd/voicebankingd/featureaccessd traffic. The exact original bundle, observed `vot` process and `com.apple.VoiceOverTouch` service were added from those actual records. This projection is not an Apple predicate execution or native test pass: the real stream and genuine markers must still validate before XCTest.

## Quiet-stream readiness correction

Attempt 3 kept a running filtered log process but observed no output during the 45-second subscription wait. Because the instrumentation waited for an unrelated record before it would emit its own marker, no marker was sent and no original XCTest ran. The attempt remains `DIAGNOSTIC_NOT_RUN`; both owned cleanup operations returned zero and its complete 51-file packet is privately retained. No ready subscription is inferred from that process merely running.

The current controller permits up to three genuine, individually recorded readiness emissions directly. Only a captured nonce with the exact subsystem, original child PID, executable path and original child Simulator UUID proves subscription and readiness. This supplies the evidence itself instead of depending on unrelated activity. No extra bootstrap cycle is required. The final marker, unchanged original assertions and maximum one original XCTest invocation remain mandatory. The predicate is byte-identical to the previously projected filter; its retained-data scope result is reused exactly, without another execution.

## Observed original test result and separate finalization failure

Attempt 4 used controller `d505ad1a747a802582bc907a5e7194acdbb1d67a` on the same installed Xcode 27.0 / iOS 27.0 runtime. Its third bounded readiness marker was genuinely captured before XCTest, with the exact nonce, executable, child PID and original child Simulator UUID. The two earlier emissions are retained as emitted but not observed. This attempt made **one original XCTest invocation**; the earlier three setup attempts made zero.

The unchanged original test started at 02:25:58.301 UTC and XCTest reported **passed** at 02:26:17.719 UTC, with one test and zero failures. The original Session log independently records `didFinishWithStatus:passed`. Its original keepAlways attachment survived in the partial result bundle: 39 bytes, SHA-256 `75d40b8c9c7550497be3b48f965de76fb1d782076b0d73d0db1c26234b81177a`, containing `Probe button Button` followed by `Native speech probe`. No label-only replacement assertion, skipped step, or modified original test was used.

The continuous owned-simulator log covers 02:24:14.412 through 02:27:31.853 UTC. It records the forward navigation transaction at 02:26:11.243–11.756, the actual VoiceOver output request for “Probe button” and “Button”, the backward transaction at 11.757–12.279, and the actual output request for “Native speech probe”. The original application process path includes the created Simulator UUID; the stream was launched inside that same device. These events corroborate the real speech attachment.

The controller later timed out while running its repeated `du -sk` capacity observation. It terminated xcodebuild during result-bundle finalization at 02:27:31, after the original test had reported its pass. The driver therefore correctly remains `DIAGNOSTIC_ABORTED_AFTER_TEST_START`, its supervisor returned 1, and xcodebuild returned -15. No final marker was emitted. The incomplete xcresult lacks its final Info.plist and the installed xcresulttool refuses to read a normal summary. Those facts are preserved; no result metadata was manufactured and no test was repeated.

`attempt4/OBSERVED_ORIGINAL_TEST_RESULT.json` separates the observed original-test pass from the aborted diagnostic. Both original shutdown and deletion succeeded for the single owned device; foreign devices and caches were untouched. The complete 1,440-file packet, including the incomplete xcresult, complete Session log, live stream, source and original attachment, is privately retained with an exact file index and two independent archive readbacks. The raw archive is 63,034,769 bytes, SHA-256 `077789f56c1720f0a1acb99792c3bcdc3fd12ae55de1ddee993bad3bd727b6f7`; `attempt4/RAW_RETENTION.json` records its private Oracle location. No full extraction, public raw upload, original packet deletion or cache deletion was performed.

The result demonstrates that these unchanged VoiceOverAutomation speech assertions can succeed on the observed iOS 27 Simulator without a new OS setting, security change or physical device. It does not establish the cause of the earlier Code 3 failure, whose retained system log starts too late. The later `du` timeout is a separate instrumentation/finalization defect, not a new speech failure. Any future controller should avoid blocking result finalization on a recursive size scan while keeping genuine capacity checks; that observation does not justify relabeling this attempt as a fully completed diagnostic.

Application Release114, SDK and TestFlight acceptance remain ungranted by this independent diagnostic. The final qualified app still needs its own original native acceptance tests and normal result evidence.
