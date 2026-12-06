# Retained Study pane controls and pull gesture ownership

## Source and outcome

Product commit: 4774fd43a0ba483da95cd837577e2a10d9aeb95b.
Fixture/source preparation: 160d253290184e7d6d2f8ba970aff84f959160ae.
Baseline: 20ad470a24e50d522dc579a2a0a6f518915cefe3.
Branch: otz/reader-study-pane-authority-e4c21e0a.
Mac2 checkout: /Users/m1/builds/otz-reader-study-pane-authority-e4c21e0a/source.
The source was clean when committed/pushed and when prepared for the native pair.

The matched native component ran once on Mac1, 19:18:41–19:18:56 UTC,
6 December 2026. Baseline: 267 passed assertions and exactly 180 preregistered
expected failures. Candidate: 447 of 447 assertions passed. No provider callback
remained pending. The exact assertion names and baseline-failure flags match.
Both compilations and runtimes returned zero; compile stderr is empty.

RESULT.json SHA-256:
6e5692a8ac53a865838f9f9da597ae16ab11f4058295a97cd3edcb08679c3bee.

## Actual product gap

The accepted host already bound its own controls and navigation callbacks to
loadKey and the existing current-source predicate. Child panes did not receive
that captured authority. A retained collapse or scroll callback could still
change reader preferences or clear current search/annotation events. The
commentary picker could regain authority after retry restored the same controller
request key. The pull modifier could move the current reader to another page
using overscroll from a previous publication.

The host now passes one captured authority closure to both original panes.
SourcePane forwards that same closure to its existing pull modifier. The
closure uses the unchanged host loadKey/isCurrent predicate and active Study
availability. Existing model/request/group checks remain in place.

SourcePane applies the authority to collapse, tap, manual-scroll cleanup and
semantic visible/focus callbacks. CommentaryPane applies it to picker,
manual-pause, resume and follow callbacks. Geometry, group ordering, provider
loading, text/navigation identity, native annotation lifetime and synchronization
scheduling are retained.

## Gesture state and closure replacement

LibraryStudyPullNavigation now captures the authority that was current when
interaction began. It checks both current authority and that captured original
authority before accepting geometry or navigating on release.

This matters when SwiftUI replaces a callback while preserving @State: a new
current callback cannot authorize an old drag. Failed authority, release and
disappearance reset only the modifier's interacting/overscroll/captured-owner
state. A valid same-publication closure replacement still preserves the original
gesture. A fresh gesture after retirement remains usable.

The complete original column layout and divider, overscroll transform,
+/-110-point release thresholds and original previous/next methods are
byte-identical. No second reader model, global gesture registry or provider
scheduler was introduced.

## Four product files and exact bytes

| File under Source/LibraryBackend/StudyLayout | Bytes | SHA-256 |
| --- | ---: | --- |
| LibraryStudyReaderHost.swift | 12,660 | e1e56550cdfb47ffa1e79269557f5baf4c8fdb8bf194df0f04d94f1d6a983e59 |
| LibraryStudySourcePane.swift | 8,081 | 3dc0e8bfe2a4f18efe59ce8e22e2731156dd6e992bb3666eabe6ea3eb45a26c6 |
| LibraryStudyCommentaryPane.swift | 6,408 | 5612428ebfb757e37382d582c48fb519a5c83de8480a3a78795bb7f1efa085d8 |
| LibraryStudyColumns.swift | 5,894 | d53dcf9df599beafc0718ef517e781bd9296113438f281b81e124832db741d0e |

The original pane exporter received only three explicit boundary-context lines.
All 13 original assertion bodies remain byte-identical. They were not rerun or
claimed as fresh candidate acceptance.

## Focused proof and limits

The whole original controller, repository, model and preferences source closure
is compiled. The exact host authority, pane actions/binding/follow methods and
pull phase/geometry callbacks are exported verbatim, with byte-offset witnesses.
SwiftUI.View value semantics and shared nonmutating state are preserved.

The reader publication fields, section/relationship delivery, event delivery
and native reader method effects are explicit test boundaries. The model and
repository receive controlled inputs for all three BackendID cases. This is
not execution of the three original providers. Annotation focus fields in the
fixture are controlled event inputs; this does not qualify native annotation
storage, quotation matching, UIKit menus or the retained annotation lifetime.

The fixed assertions cover:

- Current source and commentary actions with their original effects.
- Old controls before a replacement task starts and after a replacement source
  publishes with the same visible source identifiers.
- Retry that restores an equal canonical source under a new host request.
- Exit to ordinary Book mode.
- Gesture release at, below and beyond both original thresholds.
- One release per interaction, cancellation by returning within the edge, and
  ignored geometry outside interaction.
- A current replacement closure sharing the same gesture state.
- Old callbacks, new release callbacks and new geometry callbacks after source
  replacement or retry while the old interaction state is retained.
- Fresh gestures after rejection and local retirement on disappearance.

No accepted Host633 or original menu suites were replayed. The current host
identity helpers, four layout implementations, pane geometry/group properties,
complete column/divider prefix, original geometry transform and 13 prior pane
assertion bodies have exact unchanged-fragment witnesses in PREPARATION.json.
Their older receipts do not count as new native executions.

This proof does not instantiate rendered panes, drive UIKit scrolling, execute
the full application, qualify the complete iOS files under Xcode27.2, satisfy
Study22, or constitute a TestFlight release. Those native gates remain with
the app owner.

## Ownership, admission and closure

The actual caller scan examined all 991 tracked physical original Source Swift
files and the Source changes through the baseline. Host is the sole product
caller for both panes; SourcePane is the sole product caller of PullNavigation.
The original and owned worktrees had no overlapping edits on these paths.
The exact observations are retained in CALLER-OWNERSHIP.json.

Host: 109bcd84-6a7a-475f-9c53-0cf427912d04.
Toolchain: Xcode27.0 /27A266a; Swift6.4.0.34.1; explicit host macOS SDKROOT.
Flags: -swift-version6 -strict-concurrency=complete -warnings-as-errors
-parse-as-library, using the recorded actual argv in RESULT.json.

Fresh original mac-storage workspace lock, lease, peers, disk, RAM and compiler
checks passed before Swift. Free space was 17,880,195,072 B; required was
14,270,197,760 B; reclaimable RAM was 4,493,656,064 B. The forecast was 0.5 GiB,
with 4 GiB OS and 1 GiB minimum reclaimable RAM guards. The real root Xcode-copy
lease 11a428c7cf181a43ffff2426 was counted at its actual 9,438,359,552 B estimate.
No obsolete idle Mac1 app/copy reservation was substituted for actual leases.
No foreign compiler frontend was live at admission. Foreign xcodebuild and all
simulators were left untouched.

Baseline compile/runtime: 7.508007 s /0.271322 s.
Candidate compile/runtime: 6.442045 s /0.222226 s.
Supervisor duration: 15.089925375 s.

Lease a5a23d2949aa81e157bdbb65 finished exit0, estimate0, childnull.
Owned PIDs61058/61072 were observed absent after completion.
No compiler, worker or lease remains open for this component.

## Durable evidence and continuation

This packet contains the original source archive, preparation, exact commands,
environment, stdout/stderr, fixed observations, admission, closure and supervisor.
The immutable source archive is 93,474 bytes, SHA-256
360de65582a221d548eb096c799a5a4db5972733d184551df8ffd44b99c32bd7.
The preparation SHA-256 is
60f4c8090f96eda40fdb1d7f8124d2946bca07e1bbcd4fb8c1519870ec6e43ff.

Raw Mac1 workspace:
 /Users/m1/builds/otz-study-pane-authority-native01-e4c21e0a
Compiled binaries remain there with hashes in the result.
Root owns review/integration into the next source tranche. The current frozen
app source72a11731 is independent of this change.
