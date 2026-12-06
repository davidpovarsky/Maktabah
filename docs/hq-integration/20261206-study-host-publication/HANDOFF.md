# Study host publication and retained action ownership

## Result and source

Product commit: dbc04445d3885b68ef400c83b1673d88f0fd7001, changing only
Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift.
The source is 12,454 bytes, SHA-256
9cdd4020a5a55f28687aeec86640a89409ea2e2e5dc1e755d7d5f56aedb78122.
The exact baseline commit is 5526b2aa08a31c628f108bec62f61b40f0ada3ed,
with 11,186 bytes, SHA-256
47b1a0d665b34363092c1f1c5bc6b73807462b77a70def45072ed6008674c500.

Fixture preparation: 18b1bab37bb2139b60663682d365a752b503e687.
Report parsing and continuation only: f94187abd7e1343f61b8c1c9fa06aabdb0dfa275.
The product bytes and all test assertion bodies are unchanged between these two commits.
The branch is otz/reader-study-host-publication-e4c21e0a.
The source checkout is /Users/m1/builds/otz-reader-study-host-e4c21e0a/source on Mac2.

## Concrete behavior

The original host displayed model.blocks, model.error and its context bar before
the existing task for a changed reader source started. The controller retains
the preceding publication until that task begins. Its existing isCurrent(reader)
predicate already compares the complete canonical request key and exact source
bytes; the host now applies that predicate synchronously before displaying these
old values.

This predicate does not encode successful readiness. The controller sets its
request key and source bytes before loading and before reporting errors. Current
source errors, current backend-readiness errors, genuine empty sections, current
loading and current graph errors therefore retain their original presentation
and retry behavior. A stale error is hidden while the existing replacement task
is scheduled.

Retained source/commentary navigation, retry, return-to-book, divider and menu
actions now capture the existing loadKey. Their shared predicate also requires
the current active Study surface and the existing controller identity. Retry
already changes loadKey; an older callback cannot regain authority merely
because retry publishes the same canonical source again.

All four original layout implementations, adaptive geometry, repository/provider
scheduling, model loading, notifications and restoration code are unchanged.
No alternative reader UI, storage engine or source identity was introduced.

## Existing scheduling and observable source binding

The controller's key includes the locator, unit/content ID, reader text mode,
exact UTF8 source fingerprint, backend generation, selected edition, current
request token, published token, readiness and error. The existing host loadKey
reads that key and retry; its existing task(id: loadKey) is unchanged.

The original ReaderViewModel is @Observable. Its current publication properties
and edition invalidation code are retained in the immutable source packet:
Source/Features/Reader/ViewModel/ReaderViewModel.swift,
19,073 bytes, SHA-256
3dc1669b3e1c3380ab01c4c302ada16924fa58e9b3472043157d08b2ab3288ca.
The whole unchanged controller is SHA-256
4d1d0b45f3e1edc8bc4887eb46ccd8940f74759a869eca62b316cb8d9bb61108.
The actual availability/work-identity/set-mode accessors are exported verbatim
from LibraryStudyLayoutControls.swift,
SHA-256 31e5179bc45ddfd4fd329885485b89629f16c92a52366a2fea617dc51eb5e354.

The component explicitly checks that all ten tested source transitions, including
canonically equivalent Hebrew strings with different UTF8 byte representations,
change the original task identity. The exact byte comparison remains the final
authority; no assertion claims mathematical collision impossibility for a hash.

## Native evidence and retained first failure

Mac1 host: 109bcd84-6a7a-475f-9c53-0cf427912d04.
Toolchain: Xcode 27.0 (27A266a), Swift 6.4.0.34.1, host macOS compilation.
Swift flags: -swift-version 6 -strict-concurrency=complete -warnings-as-errors
-parse-as-library. The supervisor pins the host SDKROOT and developer directory.

Attempt01 ran 18:49:44–18:50:17 UTC on 6 December 2026:
- Original baseline: 405 passed assertions and exactly 228 preregistered expected
  failures, total 633.
- Candidate: 633 of 633 assertions passed.
- Both variants compiled without stderr and finished with no pending controlled
  provider callback.
- The 12 original menu action cases also passed, with 48 assertions.
- The combined driver then failed because it read the old action runner's JSON
  stdout as a nonexistent file. The original action runner itself returned zero.
  No original selection case had run yet.
- RESULT.json remains FAIL, SHA-256
  d1954a862c74cf4c98f0fe363c3b37166abeeee95a6e4c71b3398fc9958e2793.

Attempt02 ran 18:53:15–18:53:31 UTC:
- The report parser was corrected to read the actual original stdout.
- All earlier product, fixture, exported source, binary, compile/run log and
  observation identities were checked before reuse.
- The complete original host pair and 12 action cases were not rerun.
- The remaining 12 original selection XCTest cases executed and passed.
- The continuation confirmed all retained production inputs were still unchanged.
- RESULT.json is PASS_WHOLE_CONTROLLER_AND_EXACT_HOST_COMPONENT_WITH_ORIGINAL24_MENU_CONTROLS,
  SHA-256 764a8ba4abaab81a75d33d852775e2dd69d50203e96f77484bc3c9d617602e6f.

The original action and selection assertion bodies are byte-identical to their
pre-change versions. Only their explicit key/state boundary was extended to
supply the actual loadKey and current-source helper dependencies.

## What the component proves

The entire original controller, repository, preferences and model closure is
compiled. Host conditions and retained callbacks are copied verbatim with exact
byte offsets and SHA-256 witnesses. The explicit host boundary remains a
SwiftUI.View value with shared state storage and nonmutating state setters.

Controlled section/relationship delivery exercises actual controller and
repository loading, failure, graph and retry paths for all three BackendID cases.
The reader publication fields and navigation sink are explicit fixture boundaries.
The native Otzaria bridge boundary traps if unexpectedly called.

The 633 assertions cover current positive actions, ten source changes before
task execution, stale text/metadata/error suppression, callbacks before and
after replacement publication, same-source retry, genuine current failures,
retry-in-progress, empty sections, graph errors and inactive Study states.
The separate 24 unchanged menu cases retain their original detailed behavior.

This is component acceptance. The View-builder branch projection does not
instantiate rendered controls, and no real provider or corpus is executed here.
There is no credit for the complete iOS host file, the full app, Study22,
hardware keyboard traversal, two actual scenes, SDK release or TestFlight.
The prior accepted snapshot proof 5526 and full-file iOS27.2 proof 95d74 are not
rerun and do not expand this host component's qualification boundary.

## Resources, custody and closure

Attempt01:
- Original mac-storage admission, workspace lock, peer and RAM guards passed.
- Free 26,969,403,392 B; own forecast 536,870,912 B; OS reserve 4 GiB;
  reclaimable RAM 4,647,665,664 B; no peer lease or live compiler frontend.
- The additional future 10 GiB app and 6 GiB Xcode-copy reservations were notified
  after dispatch. A separately retained arithmetic check against the actual
  original admission shows the 22,011,707,392 B combined requirement also fit.
  This supplemental check is not represented as an original pre-launch guard.
- Lease f0ac09c1893ae2795fe84501 finished exit1, estimate0, childnull.

Attempt02:
- The original fresh admission explicitly included 6 GiB future Xcode copy,
  10 GiB future app, 4 GiB OS, actual peer reservations and 0.5 GiB own forecast.
- Free 25,697,304,576 B; total required 22,011,707,392 B;
  reclaimable RAM 4,011,868,160 B; no peer lease or live compiler frontend.
- Lease 25ef3b807c34e509a66111c4 finished exit0, estimate0, childnull.
- Original owned PIDs 47323/47341 and 48765/48777 were observed absent afterward.
- Foreign xcodebuild processes and all simulators were untouched.

Raw workspaces:
- /Users/m1/builds/otz-study-host-publication-native01-e4c21e0a
- /Users/m1/builds/otz-study-host-publication-native02-e4c21e0a

All source inputs, preparation, exact commands, raw logs, observations, resource
admissions and closures are preserved in this Git packet. The retained compiled
binaries remain at those raw workspaces, with their hashes in the native results.
SOURCE-PACKET.tgz binds the complete initial source packet (75,002 bytes,
SHA-256 77e53c4bef8d35d4cfa07fe75bde7e752021ba5a208f529788dc4a5f5a406960).
No worker, lease or further native attempt remains open in this lane.
