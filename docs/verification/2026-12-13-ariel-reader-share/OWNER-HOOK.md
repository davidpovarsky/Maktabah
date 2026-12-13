# Existing Share consumer and later Meetings boundary

Status: source prepared, not yet published or executed. This document does not grant a host allocation or permission to transmit content. See CANDIDATE.json and acceptance/PINS.json for the exact source under review.

## Existing connected product path

`iOSIbarotTextView.Coordinator.textView(_:editMenuForTextIn:suggestedActions:)` captures the passive Reader and original view/owner observation before the existing range mapper. Its private `captureShareObservation(textView:displayedRange:originalParent:)` retains the actual original session, window observation, manager publications, active Reader/tab/book objects, TextKit render objects, generation and displayed selection. After the mapper and original menu preparation, its one-time bind closure supplies mapped source UTF16 and the original MiniApps menu lifetime. It does not create another lifetime for that owner.

The existing Share with Reference action reads its original citation through the retained witness, prepares the actual activity controller and display-range popover through `read`, and immediately invokes the original same-window present through `perform`. The new implementation is therefore connected to an existing product consumer. Its full UIKit factory and geometry are source-reviewed; the focused fixture executes the exact presentation method with declared UIKit ports.

## Core API, using retained original objects

| API | Producer/consumer obligation |
| --- | --- |
| `observePublishedReader(_ actualReader)` | The original producer calls this before mapper, reference or presentation getters. It accepts the Reader itself, not an asserted text/currentness value. |
| `observeRetirement(on:object:)` | During initial observation only. The original producer attaches actual scene/window notifications before getters. Notification delivery retires the private read lifetime permanently. |
| `bindOriginalView(sourceText:sourceRange:menuLifetime:retirements:capturePresentation:)` | One bind only. The original mapper supplies source UTF16; display UTF16 remains a separate UI value. The factory returns a synchronous read validator retaining the original owner/window/render/frame; it cannot replace an observation from fresh equal values. |
| `read(_:)` | Reads or prepares original values, validates before and after callbacks, and retains observable getter dependencies. Reentrant/concurrent use is rejected. No AnnotationDB access or serialized lock is required. |
| `revalidatedStudySnapshot()` | Optional Otzaria-only async adapter. Uses the already-published original Capture and Snapshot products. Revalidates the same view/menu/source across every await, requires byte-exact displayed-source equality and then adds mapped source selection. Ordinary Legacy/Sefaria Share does not call it. |
| `perform(_:)` | Final synchronous one-use effect boundary. Prepare values before this call; the closure must immediately perform the already-authorized action without another getter or await. It consumes before the effect and does not incorrectly fail after presenting a sheet retires the menu. |
| `retire()` | Original producer teardown retires only this read witness, never the shared MiniApps lifetime or another owner. |

Returned snapshot data is a historical value, not a live capability. If a Meetings consumer suspends after receiving it, it must still validate the retained original witness before its separately authorized side effect. A snapshot's range does not prove all selected characters were visible: the original native helper proves the first selected character only.

## Owner boundary for a later Meetings action

Maya/Tehal retain MiniApps action and NativeBindings/SDK ownership. The current Share change preserves those original bodies byte-for-byte. There is no Meetings UIAction addition in this packet and no new public navigation authority. A future Meetings consumer should receive the original bound witness from its original menu producer; it must not recreate it from a snapshot, scene ID or arbitrary text. The exact handoff point must be agreed with the consumer owner before changing that body.

Orly still owns wire framing and host-follow semantics. The Core adapter supplies the existing source anchor and render provenance only. No canonical bibliographic edition ID, rights grant, private-snapshot policy or host-follow permission is invented. Unknown rights remain unknown. A future wire namespace/version choice must be explicit and acknowledged by that contract owner.

## Acceptance still needed

The prepared component checks real Core/publication/lifetime/citation/manager setter and presentation method algorithms, with declared Reader/backend/corpus/UIKit boundary ports. It does not prove real SwiftUI environment mounting, TextKit glyph geometry, UIKit factory typechecking, multi-scene native action presentation, physical device behavior or TestFlight. Those remain with the original app/native owners. The source syntax parse is also NOT_RUN until an actual approved Apple entry executes it.
