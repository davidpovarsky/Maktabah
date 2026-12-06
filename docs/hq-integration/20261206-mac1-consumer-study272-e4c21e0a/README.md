# Original Mac1 app consumer and exact 27.2 Study compiler observations

## 18:31 UTC follow-up: exact iOS compiler and linker qualification

The one-line Sendable repair8e4b660 and the complete final snapshotdc8d72b013f2205c5438eaa526620f00f16eb26e both compiled and linked successfully on genuine Xcode27.2 build27B52 / Swift6.4.2.1.9 / iOS27.2 SDK. Actual vtool output identifies IOSSIMULATOR, minimum OS27.0 and SDK27.2 for both generated Mach-O libraries. Per-compile stdout and stderr are empty. Execution times were4.394865s and3.673409s, with unchanged production dependencies/controller/UI boundary and all concurrency/compiler flags preserved.

The original failure baseline was not replayed. The earlier candidate03 did resolve the Swift compiler error, but its linker inherited macOS SDKROOT from the SSH Apple-Python environment and the binary recorded SDK27.0. Its actual driver -### output, warning and Mach-O observation are retained. Candidate04 stopped before lease/compiler because original disk admission did not fit. Candidate05 explicitly set SDKROOT to the same genuine iOS27.2 SDK already passed to Swift; it resolved this observed linker defect without suppressing warnings or modifying product source. The metadata-only swiftc --version probe retains a host-target SDK warning in supervisor05.log; neither actual compile invocation emits a warning, and both actual linked platform records are verified.

Fresh candidate05 admission at18:31:32.068873Z observed8,372,387,840 free bytes against4,831,838,208 required, no peer leases or actual compilers, and4,668,997,632 reclaimable RAM bytes. Lease53d9e07f34ff868e5db6357c closed at18:31:42.522982Z, exit0, childnull, estimate0. The final source bytes are SHA256d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325,6,560 bytes, matching reader source/proof tip5526b2aa08a31c628f108bec62f61b40f0ada3ed. Reader's separate568/568 host state assertion evidence belongs to that source tip; it is not silently substituted for iOS UI acceptance here.

All three generated diagnostic libraries are retained locally and losslessly compressed in this evidence packet with complete SHA256 readback. This qualification concerns the complete original changed SwiftUI source files under explicit dependency boundaries; runtime/rendering, complete app, Study22, SDK integration and TestFlight gates remain required.

## Original staging and initial diagnostic scope

The independent Mac1 consumer at /Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer is staged at published candidate 7972b2499ced3dc80b8339a8dba8ab280a6776a2. Its branch is otz/app-mac1-e4c21e0a. It has its own Git metadata and uses the existing integration object store read-only. The exact original Debug SDK archive, exact manifest, and seven original public local/ABI/source receipts were copied with SHA-256 verification. The original producer remains the genuine Mac2 execution; no native SDK acceptance or host credit has been transferred.

The original application route explicitly permits this consumer provenance: the selected Debug03 admission uses otzaria.original-archived-native-application-input/1. Its original validation authenticates the recorded Mac2 producer. The different saved-body route's current-host restriction is not selected and has not been changed. The unchanged original installer and its complete physical source proof must still run on Mac1. Its source-relative installation receipts contain no consuming hostname. Historical absolute paths inside the immutable qualified profile are retained as original provenance.

Mac1 source staging did NOT run the original installer, CocoaPods, SwiftPM resolver, app compiler, simulator, UI tests, or signing. The original SDK requires exact Xcode 27.2 build 27B52, Swift 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1), and SDK 27.2. Mac1's observed installed Xcode was 27.0; root separately owns installing the actual matching toolchain. Global Xcode selection has not been changed by this lane.

The stage01 lease closed at 2026-12-06T17:59:04.987045Z, exit 0. Its admission retained 2 GiB stage growth, a separately reserved 10 GiB future compiler, 4 GiB OS margin and every live peer. Stage02 copied 5,638,925 bytes in seven original receipts and closed at 18:01:04.149232Z. Both reservations returned to zero. Neither stage depends on root's expanded backup restore or encrypted-archive readback directory; the consumer's independent ZIP and original receipts are the future original inputs.

## Exact required-toolchain Study comparison

Mac2 executed the original whole LibraryStudyLinkedTexts.swift and the separate explicit-inout trial from published evidence b56ba26f5c84f505f14f577667ebf3de3e129bca. The eight production inputs, original controller identity boundary, whole iOS/SwiftUI view file and explicit UI dependency declarations were preserved exactly. The original command was retained, with only physical evidence paths and the SDK changed to actual 27.2. The deployment target remained arm64-apple-ios27.0-simulator, as in the actual app command. Swift 6, complete concurrency and DebugDescriptionMacro remained enabled.

Admission on 2026-12-06T18:04:03.964764Z observed 5,851,328,512 free bytes against 4,831,838,208 required (512 MiB original component forecast plus 4 GiB margin), no peer leases or actual compiler processes, and 3,941,728,256 reclaimable RAM bytes. No source, project, lock or active app DerivedData was changed.

Both files failed with the same region-based isolation checker diagnostic at group.addTask. The original whole-file SHA-256 is 4a7332a5c5a1a2c465667fd4d8a3abb0a6fa9705811885666cc53f1f0c7118f5; its actual compilation took 4.915706 seconds. The failed explicit-inout trial's SHA-256 is e4a3cef59973aef2962b5521d06de4204f3b941540534b317d06d5356da78834 and took 3.712224 seconds. That three-line trial is NOT an accepted fix. All commands, stderr/stdout, immutable provider bindings and the exact closed lease are retained. The diagnostic supervisor exited 0 because it successfully captured both actual nonzero compiler outcomes; that does not turn either compile into PASS.

The new source candidate 8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6 changes one original line to an explicitly Sendable MainActor closure. Candidate attempt02 stopped before lease creation and before any compiler because an actual foreign HanlinLauncherLab xcodebuild was present despite an empty shared lease list. This HOLD is preserved. The original baseline has not been rerun. At the initial publication, candidate compilation was pending. The dated follow-up below records the completed qualification.

These component observations grant no runtime, rendered SwiftUI, full app, Study22, SDK route, signing or TestFlight acceptance. The previous full app HQ05 failure and its exact Clang repair remain recorded in the separate published packet. All original full application and distribution gates remain required.

## Resource forecast

HOST-PREPARATION-FORECAST.json records measured completed Mac2 preparation allocations, exact original compressed native inputs, and observed package caches. The separate preparation forecast is 12 GiB, with the original 10 GiB compiler forecast and 4 GiB OS margin preserved. These are forecasts, not a measured hosted-install peak. Runtime availability and the original full-v40 hosted application capacity gate require fresh actual admission later. Existing 11301 remains the last independently verified TestFlight build; this packet grants no new build or distribution.

