# Native StudySharingTransport RTC/RPC acceptance

## Result

The exact selected XCTest **passed once**, without skips, on Mac1 using two actual LiveKit Swift 2.21.0 clients and the existing authorized LiveKit **1.13.11** server in normal mode. XCTest measured **4.127 seconds**; the `swift test --skip-build` command measured **8.832 seconds**. No new SDK build, server download, camera capture, microphone capture, simulator or release process was started.

This is a native RTC/RPC component acceptance result. The canonical service and content reader are controlled test adapters. It does not verify public identity integration, a complete native reader, Native ↔ Web, physical devices, AV hardware or TestFlight.

## Exact inputs

- Mac1 arm64, macOS 27.0, Xcode 27.0 (27A266a), Swift 6.4.
- Package: `/Users/m1/builds/itorah-meetings-contract-f3696f61/SwiftPackage`.
- Existing scratch: `/Users/m1/caches/managed/derived/93895103be7be6895a15d172/SwiftPM`.
- Existing cache: `/Users/m1/caches/managed/packages/3dc5b2d02f026cb189bc2482`.
- Source receipt: SHA-256 `22df75fedd4108f974b699996a44fa386a56f104d70bd0395af31fa95f6a5173`, matched the preceding successful compiled test receipt and reverified before/after this run.
- Existing binary: `/Users/m1/builds/itorah-communication-kit-pilot-20261209/bin/livekit-server`; measured version 1.13.11; 53,693,650 bytes; SHA-256 `e206308e6b2743e176fb1709c87aaad719684cfcaab5e698f1a20f15c3b1a9d4`.
- Job `job_373441a5c114`, UTC 2026-12-13 00:05:57–00:06:06. The timestamps in the XCTest log use the Mac's own local display timezone; the JSON receipt is UTC.
- Loopback signaling/TCP/UDP ports 18490/18491/18492; freshly random, short-lived test keys and two room-bound credentials. Media publishing was forbidden; data publishing and subscription were permitted.

The helper now requires explicit `--server-binary` and `--expected-server-version`. It does not silently download or change the expected server. LiveKit 1.14.0 native acceptance was **not performed**.

## What ran

Only `StudySharingTransportTests/testOriginalNativeRoomV2PersistenceFollowAndCapabilityRPC` ran. The exact test checks:

1. Two original clients join, discover one another and start the sharing adapter.
2. The presenter commits a selected source to the controlled canonical store before RTC invalidation can navigate the receiving reader.
3. A consented capability RPC returns availability for that selected source.
4. Follow opt-out permits shared state to advance while preserving the participant's own reader location; resuming follow returns to the shared location.
5. A canonical write refusal prevents publication and clears sharing access.
6. Stopping the sharing adapters unregisters RPC handlers while preserving the original call; camera and microphone remain disabled.

No per-step latency was measured. The previous 25 unit passes and 3 skips belong to a different full package run and are not counted again here.

## Preserved failures and cleanup evidence

The original attempt `job_4962d164ef29` failed before server startup because its helper requested a Darwin asset from the LiveKit 1.14.0 release that was not present. Its unmodified `first-failure-result.json` remains in this directory. That failure did not exercise native RTC.

In the subsequent actual RTC run, the native XCTest returned exit 0 and passed, and both owned processes exited. The helper nevertheless returned overall **FAIL** because its immediate exclusive bind check reported a port as unavailable. The unmodified `native-rtc-raw-result.json` preserves this result; it has not been relabeled.

A separate post-run check confirmed that the recorded server PID no longer existed, no TCP/UDP listener owned any of the three test ports, and all three ports could be bound. The evidence is `cleanup-postcheck.json`.

The helper's port check was corrected only for post-shutdown TCP TIME_WAIT. Five bounded socket lifecycle checks on the same Mac passed: both strict and reusable binding refuse an active TCP listener, closed TCP can be reused, active UDP remains refused, and closed UDP is reusable. The fixture reproduced the original pattern: an immediate strict TCP bind failed with errno 48 while reusable binding succeeded. That supports TCP TIME_WAIT as the explanation for the first immediate cleanup probe; the original process's transient socket state was not captured at that exact instant.

The final helper SHA is `249f03a003990368d30144a4efbe0015fd2099c559e9ecae1bfafdf4291438ea`; the helper used for the actual RTC run was `5417febb466bf6ce290208bb19a5bf9debb68c699bbb9d8b230c7b6138a3e599`. The correction changes only how cleanup rebinding is checked. The already valid RTC test was **not rerun**. `harness-port-check.json` records the distinct helper verification.

## Ownership and remaining gates

Root explicitly handed over this one test in the existing isolated workspace. Its storage pin and source receipt were verified, and there were no active build/test processes or occupied test ports in preflight. Free space before the actual run was 41,719,033,856 bytes; after it was 41,723,056,128 bytes. No cleanup of another owner's files or caches was performed.

Production canonical authorization, persistent self-hosted JWT revocation, public network acceptance, native app/reader integration, Native ↔ Web, physical devices and distribution remain open. This evidence does not change those gates or the existing release owner's authority.

## Preserved preceding full SDK run

The parent-owned `job_ed4dc898219f` full package run is also copied byte-for-byte into `resource-test.log` and `resource-test-result.json`. Its source is the same `source-receipt.json`. It exited 0 after 88.882 seconds overall and reports 28 test cases: **25 passed, 3 skipped, 0 failed**. The three RTC cases lacked credentials in that run. The later bounded native run above executed only the selected study sharing RTC/RPC target; the two hardware-related `NativeRoomTests` were not run. These are distinct acceptance records; no full SDK test was repeated for this evidence transfer.
