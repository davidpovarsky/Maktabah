# Selected-source tabs, scroll and pointer acceptance

## Result and exact scope

Five focused UI gates passed on the unchanged build `MjVIBoNvwi3t5QJLTngEJ` (build invocation 358653), source commit `46df31dbb738a7fd2bafabb385d1a755e51ba41b`. The run started at `2026-12-13T02:31:02.532Z` and finished at `2026-12-13T02:31:26.333Z`.

This was one newly authorized room on the isolated loopback stack, with two isolated Chromium 160.0.8195.19 contexts. Camera and microphone remained off; the instrumented browser recorded zero device acquisition requests. There were no page errors. The room was ended through the normal authorized API; the response was HTTP 200 and the canonical room state confirmed `ended=true`. Both contexts and the browser closed. PID 376904 was absent at readback.

The test used ordinary UI/API actions. The original capacity, authorization and invitation guards were unchanged. It did not repeat the previous focus, color, media, native SDK or public-internet acceptance suites. No product source or build changed for this task.

## Selected real content

The original files were explicitly selected through the file input, with `text/plain` upload names. Their bytes were not modified. The published manifest hashes and rendered UTF-8 text were checked against those original bytes.

| Original file | Upload name | Bytes | SHA-256 |
|---|---|---:|---|
| `upstream/livekit-meet/LICENSE` | `LiveKit-Meet-LICENSE.txt` | 11,358 | `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` |
| `node_modules/livekit-client/LICENSE` | `LiveKit-Client-LICENSE.txt` | 10,142 | `09e8a9bcec8067104652c168685ab0931e7868f9c8284b66f5ae6edae5f1130b` |

Both selected files are Apache-2.0 license texts already present in the project/dependencies. These fixtures exercise real selected-file reading and synchronization; they do not stand in for acceptance of an Otzaria book identifier, edition mapping, or a native reader.

## Five accepted gates

| Gate | Observed evidence |
|---|---|
| Selected sources and explicit presentation | Both exact sources opened as tabs. The follower opted in. Clicking the presenter's source tab alone produced zero study POST requests and did not change the follower's source. Two subsequent explicit **Present to everyone** actions changed the canonical selected source and the follower's active tab. |
| Presenter scroll | A real 800-pixel wheel input produced canonical fraction `0.10927468925010245`. Both readers measured scrollTop 800, scrollHeight 7924 and clientHeight 603. There was one presenter study POST and zero follower POST requests. |
| Shared pointer | After explicit pointer activation and mouse movement, the canonical coordinates were `(0.42000003908204103, 0.11747570118309143)`. The follower's painted coordinates were `(0.42, 0.117476)` and the marker was visible in the viewport. There was one presenter study POST and zero follower POST requests. |
| Independent reading and return | The follower opted out and moved privately from 800 to 1350 pixels. The canonical sequence and presenter position stayed unchanged. The presenter subsequently changed source and presented a new position; the follower retained its private source/1350-pixel position. Clicking **Follow presenter** opened the latest shared source and restored scrollTop 1200, exactly matching canonical fraction `0.1404494382022472`. |
| Echo and sequence control | All nine presenter study requests returned HTTP 200 with unique event IDs and sequences 1 through 9 in presenter epoch 1. The follower sent zero study requests throughout. Three quiet snapshots retained sequence 9, nine presenter requests and zero follower requests. |

The shared-tab gate means the active reader tab follows an explicitly presented source. Private tab navigation remains private. These events had `tabID=null`; this run does not assert an additional arbitrary tab-ID transport behavior.

The quiet observation used three deliberate 2600 ms waits, a nominal total of 7800 ms. The recorded stable samples were at run-relative 18256, 20862 and 23468 ms. This establishes no observed echo or runaway in that interval; it is not a production latency or throughput measurement. Per-step driver durations likewise include automation and API overhead and are not performance benchmarks.

## Visual review

The following original PNGs were opened and inspected by the Meetings Web owner after the run:

- `03-shared-study-pointer.png`: the second source tab is selected, the LiveKit Client license is rendered, and the shared green pointer is visible in the source text.
- `04-independent-source-preserved.png`: the LiveKit Client tab and private text position remain visible, with **Follow presenter** offered.
- `04-returned-to-shared-place.png`: the LiveKit Meet tab and corresponding source title are selected, with **Read independently** confirming the following state.

The visual review supplements the measured DOM/canonical-state assertions and is not an extra test count. All five raw screenshots are preserved with their hashes in `result.json`.

## Evidence and freeze

- Driver: `tests/e2e/study-sync-ui.mjs`, SHA-256 `3318d975d1720e6e921c4383ebc68c491405a88f2793d63be4bb59eb1d1db047`.
- Raw result: `docs/evidence/ui/study-sync-ui-1797129062529/result.json`, SHA-256 `e1e49964c7f821716e858c4afc392a7c3e0fe689e1a349aaa42f7997fffa6d18`.
- Raw result reports `sourceUnchanged=true`, `buildUnchanged=true`, `deviceRequests=0`, `pageErrors=[]` and `status=PASS`.
- Post-run readback independently confirmed the recorded hashes of `SourceReader.tsx`, `MeetingsApp.tsx` and `communication-core/index.ts`, and the recorded BUILD_ID still matched the live artifact.

Driver and raw evidence are frozen. There is no remaining worker-owned browser or runner from this test. A source-inspection concern about restoring scroll after changing sources did not reproduce: the observed return opened the correct source and restored the exact 1200-pixel target. No product fix or new build is warranted by this run.

Physical devices, other browser engines, the full Otzaria application, public Internet routing, deployment and release remain outside this specific acceptance result.
