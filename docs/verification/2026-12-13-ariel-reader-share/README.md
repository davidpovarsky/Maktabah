# Original Reader Share and view witness

**Status: implementation and source review; all new runtime checks are NOT_RUN.**

Reut owns the three product deltas under Ariel's coordination. The source task is [R05–R08](https://app.asana.com/0/0/1219602987688812/f). Maya's exact ownership expansion is shared story `1221443599531261`, acknowledged in `1221443614371494`. Ariel remains the only publisher of PR138; Eitan/Codex own app integration, native acceptance and release. No Mac resource allocation follows from this packet.

## Product changes

The existing **Share with Reference** action captured a payload when the menu was built, then presented it without rechecking the original Reader, selection, render, menu or window. Its presentation helper chose a controller from the application's global connected-scene lookup.

The new `OtzariaReaderStudyViewWitness` observes the original Reader before mapping and reference getters. The original UIKit producer retains its actual window/session, renderer, displayed selection, manager publication and one-way menu lifetime before those getters, then binds the original mapper's source range once. Original parent, render, selection, window and dismantling callbacks retire preparation that is still pending. The existing annotation menu can close its previous interaction without constructing a replacement read observation.

The Share callback prepares the activity controller through a guarded read and presents once immediately after a final synchronous check. Its presenter comes from the original window's controller tree and must still contain the original text view. No validation after `present` reclassifies an effect that legitimately closes its own menu. No AnnotationDB connection, annotation `perform`, SQLite lock or new scene lookup is used by the read witness.

The original manager now publishes passive invalidation first in its two existing `openTabs` / `activeTabId` setters. The consumer retains that exact publication before getters. This covers equal writes and replacement of a Reader behind an unchanged tab ID in legacy layout, where no workspace adapter may exist. The original mapping hooks, `didSet`, equality, fallbacks and restoration/session methods remain unchanged.

Canonical book metadata refresh can return another cache object for the same book. The tab's book and the Reader's current book are retained separately. Initial identity requires the same ID and byte-exact qualified backend/work key; two unqualified legacy books can match by ID. Each original object and its own locator bytes are checked thereafter. This comparison is data validation, not navigation authority.

## Boundaries that remain explicit

- Native routing/Meetings action authorization remains with the original consumer owner. Local Share does not require or fabricate an authoritative workspace, and does not borrow `captureHistoryReaderWindow` admission.
- The renderer's mapped **source UTF16** range goes to the witness. The original **display UTF16** range is retained separately for the popover. The original visibility helper proves the first selected character is visible, not the entire selection.
- Legacy and Sefaria ordinary Share do not call Otzaria's managed-source capture. The optional `revalidatedStudySnapshot()` adapter uses the already published Capture/Snapshot APIs, retains the same original view/owner across each await, and adds mapped selection only after exact source bytes match.
- Returned Study data is historical value data. It is not a content-rights grant, wire edition ID, scene capability, host-follow permission or consent to transmit. No CommunicationKit/NativeBindings/SDK contract is changed.
- Missing routing/manager environment omits this Share action safely. It does not instantiate a manager. The manager environment is optional using Apple's documented [`Environment.init(_:)` optional-observable initializer](https://developer.apple.com/documentation/swiftui/environment/init(_:)-8slkf.md), which returns nil when absent. The nonoptional overload can terminate when no object is injected; see [Apple's corresponding contract](https://developer.apple.com/documentation/swiftui/environment/init(_:)-7pint.md).
- The original `iOSIbarotTextView` representable is app-only under `!MAKTABAH_EXTENSION`; the shared custom text-view class above it is separate. The new witness uses `#if os(iOS) && !MAKTABAH_EXTENSION`. Ariel registers it only in Maktabah-iOS. No extension gains a new dependency.

## Exact source bases

| Product | Base |
| --- | --- |
| `Source/UI/iOS/Wrappers/iOSIbarotTextView.swift` | Maya/Tehal `2e73b673dddf78f9c400c0e364ed2a7876da6d63`, blob `517ff7b0463edf01bf407c8d1de4c095c6286ebd`. Ariel subsequently adopted that exact donor subset in `c8c24f139695e7368722f7e3840e22630aa1e191`. |
| `Source/UI/iOS/Managers/iOSNavigationManager.swift` | Ariel `c3cabbb31a720868fe12a5182107c61112850159`, blob `e8e0a494d7659c5c79983ad8b48d3886fc640464`, unchanged in that donor intake. This is not the older `8a03` manager. |
| `Source/Otzaria/Reading/OtzariaReaderStudyViewWitness.swift` | New downstream file. The existing Snapshot `0c208217` and Capture `507c6377` products are unchanged. |

`CANDIDATE.json` records current product hashes. `MANAGER-DIFF.patch` and `UI-DIFF.patch` are reviewable deltas. `acceptance/verify_preimages.py` checks the full manager inverse and the unchanged MiniApps/annotation source bodies. These checks do not replace the repository's genuine source-approval mechanism or protected-source manifest.

## Focused acceptance

The prepared Apple Swift fixture has **55 cases**, including three controls that exercise the exact old `presentShareSheet` body and expect its stale/global presentation effects. Candidate cases exercise one-way original publications, equal/same-ID Reader replacement before/during getters, citation dependencies, menu/window retirement, callback reentry, concurrent snapshot reads, cancellation, Unicode source ranges, canonical-cache book objects and the actual new Share presentation method. Every pending async task is released and awaited on success and failure.

The fixture compiles the full original portable observation/publication and lifetime algorithms; the original Reader load coordinator/request; original BooksData, SourceAnchor, Snapshot, Capture body and renderer dependencies; the full original citation implementation; and exact original manager setter / Share presentation members. The new Core body differs only by removal of its outer platform guard for this macOS component.

The Reader shell, physical managed corpus, backend access and absent-workspace adapter callbacks are explicit boundary ports. The UIKit ports record actual calls made by the exact presentation method bodies, including the original display range passed to rectangle preparation. They do **not** reproduce TextKit geometry, SwiftUI environment mounting, actual windows or the full UIKit capture factory. The latter has source review and a planned syntax parse only. This distinction prevents a component result from becoming an app or Native claim.

`acceptance/run_checks.py` uses an existing approved Apple compiler with explicit Swift language mode 5. Its finite child limits are product parse 10 seconds, component compilation 45 seconds and fixture execution 10 seconds, inside a separately reviewed resource guard. There is no compiler install, SDK download, simulator, network access, UI automation or repeated run. The proposed resource scope is 512 MiB aggregate RSS / 128 MiB new disk / 120 seconds whole controller; **it has not been granted**.

| Gate | Status |
| --- | --- |
| Source implementation and peer review | SOURCE REVIEW PASS, scoped to Shahar's receipt `review/SHARE-CANDIDATE-REVIEW.json`; no execution |
| New source syntax parse | NOT_RUN |
| Swift component 55 cases | NOT_RUN |
| App/iOS typecheck and app BUILD | NOT_RUN |
| NATIVE / PHYSICAL-device / TestFlight | NOT_RUN |

The already published Snapshot36 / Capture25 results remain separate evidence and are not rerun or relabeled here. The previously adopted MiniApps44 packet is preserved; this work does not claim it passed. An integrated owner run must cover the new shared UIKit/manager deltas together with the affected original UI acceptance.
