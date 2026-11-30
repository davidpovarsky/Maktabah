# Unified source and commentary layouts

## Source and scope

Owner task: implement and release one reading interface for `.otzaria`, `.sefaria`
and `.sefariaEmbedded`, using Maktabah's existing controls and real engines.
The owner explicitly authorized implementation, parallel built-in agents, safe
cleanup, Asana updates and TestFlight delivery on 2026-11-29. This is a feature
branch, not an upstream synchronization or a replacement reader engine.

- Integration branch: `codex/unified-study-layouts-20261129`.
- Verified feature base: `df87ef96b941864829ce3d00084e7d0c974ff7fb`.
- Verified maintained upstream: `bismillah-100/Maktabah` at
  `4203de5fd77beb119e5826e039be1a61325f7be0`.
- Merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
- Data integration: `48f6e11f617e2abca10af3e0c5a8d8602de78970`, preserving
  the reviewed data lane commit `5bdacc16be47e88d994c219bc9cc6b50bfbaeadf`.
- Git tree provenance is recorded in `unified-study-source-provenance.json`.

## Architecture

`LibraryStudyReaderHost` composes new content inside the original `iOSReaderView`.
Book mode invokes the original content view. The existing navigation manager,
reader state, toolbars, search, Inspector, annotation editor and workspace remain
the owners of their original behavior. There is no reader ViewModel per paragraph.

The three providers implement one anchored graph contract. `LibraryStudyLink`
retains all actual source and target locators, provider/work identity, relationship
classification and provenance. Unknown anchors are retained as explicit section
sources; they are never attached to an invented verse. Range relationships are
drawn once at the first covered source segment but keep their full coverage for
semantic synchronization. Related text is hydrated only when its selected row is
materialized. Source text appears before link metadata completes.

`LibraryStudyRepository` scopes bounded caches to the actual resource clock,
including backend generation, Otzaria database/mode and embedded runtime state.
It checks cancellation and generation before publishing results. The controller
also binds source blocks and pending UI requests to the current reader identity
and content. Errors are visible and retryable; no sample text is a product fallback.

The original `ArabicTextRenderer` and `iOSCustomIbarotTextView` render selectable
source and commentary text. A downstream wrapper measures native text at the
available width, preserves source/display UTF-16 mapping and applies commentary
font size without mutating global source typography. Only verified ranges into
the original render model or the original Otzaria reading unit are used for
source actions. Target actions retain their own canonical text identity.

## User behavior

The original More menu and ThemeForm expose four modes:

| Mode | Content and behavior |
| --- | --- |
| Book | Original reader content and existing interactions. |
| Text and Commentaries | Each real source segment followed by selected commentaries; optional collapse and measured ordered columns. |
| Page Layout | Source in the center, chosen right and left commentaries; other selected commentaries below their source in the central stream. |
| Parallel | Source and selected commentary stream side by side, with independent manual scrolling and explicit resume synchronization. |

Menus select and reorder commentary groups by stable provider/work IDs. Page
layout selects the first two groups for its side panes by default. Explicit pane
choices override that default; remaining groups stay in the central stream.
The parallel commentary pane shares the persisted left-pane selection. Empty
selection is intentional and differs from automatic default selection.

Dragging or accessibility adjustment changes pane widths within readable bounds.
The source retains a minimum width. A narrow window or an accessibility text size
uses the integrated presentation while preserving the requested mode for wider
space. Physical column placement follows RTL/LTR reading order. Source has the
first accessibility traversal priority, followed by commentary panes. Native
VoiceOver speech acceptance is a separate requirement, not established by these
declarations or static checks.

Source movement drives commentary by exact canonical coverage. A commentary
gesture detaches only that pane; its resume control restores following. No pane
drives the source and no scroll-percent feedback loop is used. Pull-to-navigate
uses actual excess beyond the scrollable extent, including short chapters; one
release produces at most one original reader navigation call.

## State and identity

Optional Codable state preserves layout, group order, pane choices, commentary
font, columns, widths, sync, canonical active source and collapsed paragraphs.
Missing legacy fields retain Book mode and existing session behavior. The same
state travels through tabs, workspace snapshots, backend staging and session
repair. Session repair never substitutes a provider from a matching display title.

Defaults resolve in this order: tab, book, category, global, built-in. Book/category
keys include backend identity. General presets omit source positions and specific
commentary identities. Per-book and category stores are bounded. A captured native
source character index is transient and never survives a text revision on disk.

Changing layout reads original viewport/selection snapshots without calling
`saveCurrentState()`, whose existing event-clearing semantics are unsuitable for
layout metadata. Entering a layout prefers the actual captured source viewport.
Returning to Book requests semantic restoration through the original reader.
Native Otzaria book/line IDs are converted to its established canonical locator
form only at the downstream study boundary; no surrogate book record is invented.

## Ownership and minimal upstream seams

Upstream origin for every `UPSTREAM_OWNED` row below is the pinned maintained
upstream above. The exact original tree/blob records are in the provenance JSON.
Existing divergence outside these new hunks is not declared reviewed by this task.

| Path | Ownership | Necessary delta; alternative considered | Verification scope |
| --- | --- | --- | --- |
| `Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift` | DOWNSTREAM_OWNED, new | Neutral anchored graph, exact coverage and provider isolation. | Data contract/decoder checks. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift` | DOWNSTREAM_OWNED, new | Bounded resource-aware metadata/text cache. | Cancellation, generation, version and cache controls. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyRepository+Backend.swift` | DOWNSTREAM_OWNED, new | Existing provider adaptation, no second engine. | Actual Otzaria SQL and embedded decoder checks. |
| `Source/LibraryBackend/StudyLayout/Rendering/LibraryStudyTextBlock.swift` | DOWNSTREAM_OWNED, new | Native renderer adapter and local typography/range mapping. | Native compile/selection/annotations pending candidate. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift` | DOWNSTREAM_OWNED, new | Additive Codable model and bounded defaults. | 29 Foundation persistence controls. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift` | DOWNSTREAM_OWNED, new | Original ThemeSection/Menu controls, read-only entry snapshot. | Original reader integration/restore. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift` | DOWNSTREAM_OWNED, new | Current source fencing, exact native ranges, canonical follow. | Real-provider app and stale-completion controls. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift` | DOWNSTREAM_OWNED, new | Measured contiguous partition, paragraph ranges, adaptive/RTL/pull math. | 1,447 independent portable assertions. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyColumns.swift` | DOWNSTREAM_OWNED, new | Native Layout and ScrollView geometry plus divider. | Native measured frames and actual gestures. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift` | DOWNSTREAM_OWNED, new | Four-mode composition inside current reader. | Modes, adaptive layout, theme, original Book regression. |
| `Source/LibraryBackend/StudyLayout/LibraryStudySourcePane.swift` | DOWNSTREAM_OWNED, new | Canonical source list, collapse, source events. | Exact locator/selection/search/restore. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift` | DOWNSTREAM_OWNED, new | Side selection and detachable one-way follow. | Native detach/resume and persisted selection. |
| `Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift` | DOWNSTREAM_OWNED, new | Visible-row text hydration with bounded concurrent requests. | Cancellation, exact text/provider and source opening. |
| `Source/LibraryBackend/BackendCoordinator.swift` | DOWNSTREAM_OWNED | Register shared study capabilities and preserve optional staged tab state. | Existing backend transition plus shared data tests. |
| `Source/Otzaria/Reading/OtzariaLineSourcesService.swift` | DOWNSTREAM_OWNED | Anchored batched SQL in the existing service; retain aggregated API. | Actual SQL: forward/inverse/suppression/noncontiguous coverage/401 rows. |
| `Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift` | DOWNSTREAM_OWNED | Expose anchored results through existing provider. | Same actual service/graph controls. |
| `Source/SefariaEmbedded/Adapters/SefariaEmbeddedRelationshipsAdapter.swift` | DOWNSTREAM_OWNED | Preserve genuine expanded anchors in the current decoder. | Actual embedded decoder fixtures. |
| `Source/Features/Reader/Models/ReaderState.swift` | UPSTREAM_OWNED | Optional study state in original Codable/equality; a side store alone would lose tab/session identity. | Old JSON, copy, equality, session repair and persistence. |
| `Source/Features/Reader/ViewModel/ReaderViewModel.swift` | UPSTREAM_OWNED | One observation-ignored viewport source-index closure; a guessed text/pixel ratio would lose the actual anchor. | Native viewport and entry/return restoration. |
| `Source/Features/Reader/iOS/Toolbar/iOSReaderBottomToolbarView.swift` | UPSTREAM_OWNED | Insert downstream native layout menu in original More menu. | Existing toolbar and all four mode entries. |
| `Source/Features/Reader/iOS/ViewOptionsView.swift` | UPSTREAM_OWNED | Insert downstream options section in original form. | Original typography and new commentary options remain independent. |
| `Source/Features/Reader/iOS/iOSReaderView.swift` | UPSTREAM_OWNED | Wrap original content in additive host; keep original tap-hiding in Book and controls visible in study. | Book-mode parity plus all study modes. |
| `Source/UI/iOS/Managers/iOSNavigationManager.swift` | UPSTREAM_OWNED | Preserve optional state through existing tab/session copies. | Duplicate/restore and backend isolation. |
| `Source/UI/iOS/Wrappers/iOSIbarotTextView.swift` | UPSTREAM_OWNED | Supply viewport-to-source closure from existing TextKit mapper, guarded for current render/window. | Real native range mapping and restoration. |
| `Source/UI/iOS/Managers/iOSReaderSessionManager.swift` | DOWNSTREAM_OWNED, legacy co-location | Optional session capture/hydration field. | 29 actual model persistence controls; native relaunch pending. |
| `Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift` | DOWNSTREAM_OWNED | Preserve qualified state through repair/copy. | Backend mismatch/quarantine controls. |
| `Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift` | DOWNSTREAM_OWNED | Preserve state in actual workspace model. | Actual workspace round-trip. |
| `Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift` | DOWNSTREAM_OWNED | Include state when adapting original sessions. | Actual adapter/restore integration. |
| `Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift` | DOWNSTREAM_OWNED | Checkpoint on optional layout state changes. | Per-scene original session restoration. |
| `Maktabah.xcodeproj/project.pbxproj` | SHARED_INTEGRATION_SEAM, upstream origin | Register additive source files in correct iOS/shared targets; no SDK/build setting change. | Xcode project validation and actual target compile. |
| `Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift` | DOWNSTREAM_OWNED, new | Exact document/fragment coordinates and canonical selection draft. | Unicode/range and real Exchange identity controls. |
| `Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotationActions.swift` | DOWNSTREAM_OWNED, new | Original annotation storage/editor with verified global or canonical segment coordinates. | Actual alias transaction and native notes round-trip. |
| `Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotatedText.swift` | DOWNSTREAM_OWNED, new | Existing annotation editor, MiniApps, Hanlin composer and reference sharing for the exact selected text. | Stale callback guards and native actions. |
| `Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift` | UPSTREAM_OWNED | Merge verified segment notes into existing read projection; translate edits back to stored local coordinates. | Whole-document digest and exact selected range; original/source notes unchanged. |
| `Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift` | DOWNSTREAM_OWNED | Strict persisted document-scope parser and identity resolve through the existing uniqueness-checked alias registry. | Actual SQLite alias, collision, rollback, idempotency, UUID controls. |
| `Source/ChavrusaText/MiniApps/OtzariaMiniAppsCoordinator.swift` | DOWNSTREAM_OWNED | Existing picker accepts an exact canonical study selection draft. | Selection document offsets remain distinct from saved annotation offsets. |
| `Source/ChavrusaText/MiniApps/OtzariaMiniAppsPersistence.swift` | DOWNSTREAM_OWNED | Register local-scope alias in original transactional insert path. | Atomic note/alias persistence and original receipt semantics. |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift` | DOWNSTREAM_OWNED | Seed the existing reviewable composer with quote and canonical reference. | No automatic send or expanded read-consent scope. |
| `Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift` | DOWNSTREAM_OWNED, new | Native real-provider cases through the existing original bootstrap/harness. | Source-sealed oracles, four modes, identity, tabs/restore, adaptive/RTL, sync and stale work. |
| `Maktabah-iOSUITests/NativeRoutingAcceptanceTests.swift` | DOWNSTREAM_OWNED, existing | Pass the original SQL loop column and use the existing async XCTest waiter API at two inherited call sites. | Actual Apple compiler diagnostics; original predicates, inverted expectation and 15/5-second bounds preserved. |
| `.github/workflows/ios-testflight.yml` | DOWNSTREAM_OWNED, absent from pinned upstream | Set only process-scoped canonical Git attributes for exact source verification. | Parsed workflow equality after removing the single environment entry; original jobs, signatures and acceptance gates retained. |
| `.github/workflows/sefaria-embedded-validation.yml` | DOWNSTREAM_OWNED, absent from pinned upstream | Propagate the same canonical Git context through existing native validation. | Original full Mac source/dependency preflight passes in that context. |
| `Scripts/CI/hq-stage2-focused-apple.py` | DOWNSTREAM_OWNED, absent from pinned upstream | Copy and filter only the actual xcodebuild child environment, excluding GitHub download credentials and their simulator/test-runner aliases. | Actual child-process controls preserve authenticated preparation, parent state, original arguments and nonzero-exit rejection. |
| `Scripts/CI/run-faithful-production-release.py` | Existing downstream CI integration | Apply the same compiler environment boundary to the original Release build call. | Exact inverse retains all original arguments, provisioning, complete matrix predicates and nonzero-exit behavior. |
| `Scripts/CI/build-faithful-prototype-reference.py` | Existing downstream CI integration | Apply the shared environment boundary to the isolated original prototype compiler. | Original prototype source, immutable dependency pin and compiler arguments remain intact. |
| `Tests/HQ/study-layout/*` | DOWNSTREAM_OWNED, new | Focused production-code checks and source-bound receipts. | Executed results report their own limited scope. |

Canonical segment notes retain the original opaque CloudKit record-name field,
with a strict versioned text-digest/UUID scope witness. Creation registers its
UUID in the existing transactional Exchange alias registry, so the original
editor remains compatible. A note is projected into the normal reader only
when its provider/work/segment, complete text representation and selected bytes
match; there is no occurrence search. Unknown scopes or changed editions keep
their durable note but do not become a false highlight. Editing a projected copy
does not overwrite stored segment coordinates with whole-reader coordinates.

Relationship IDs remain opaque identities. `LibraryStudyGraph.orderedLinks`
preserves the provider's original order within each selected commentary work,
while applying the user's order between works. Duplicate selected work IDs do
not duplicate content. An independent read-only observation of Psalms 119:46
found six Mesilat Yesharim targets whose original line order is
220, 230, 235, 781, 797, 799; sorting their relationship IDs would change that
order. The controller now delegates to the shared Foundation selection method.
The exact original SQL witness and a regression with fixed expected target
positions are retained under `Tests/HQ/study-layout`.

## Evidence and remaining gates

- Data contract, actual Otzaria SQLite and actual embedded decoder suites passed
  under Windows Swift 6.3.3. Their compile/run receipts are in
  `Tests/HQ/study-layout/receipts`. Exact data semantics are reused, not rerun as
  duplicate validation when only composition changes.
- After the provider-order correction, all four suites whose compiled inputs
  actually include the changed model were executed again on clean candidate
  `1372dd51dcd86e87ca2cbbae2b49ede0f26e520d`: data, SQL, embedded decoder and
  annotation actions. All passed. Their 44 actual input bindings match that
  candidate with only recorded LF/CRLF normalization. Exact results, compressed
  logs and the audit are in `Tests/HQ/study-layout/receipts-order-1372`.
- The neutral repository suite was extended and passed again for transient
  graph/text failures, genuine empty metadata, retry/cache recovery and a
  dangling link's empty target. This verifies data-contract failure semantics,
  not the native retry interface.
- 29 actual preferences/session controls passed again on the exact `dd12809e`
  production model, including the Foundation locale selection used by the
  existing macOS targets. The controls cover Codable, bounds, isolation, copies
  and defaults behavior; they do not execute the native settings interface.
- 1,447 planner/paragraph/RTL/geometry controls passed on production source hash
  `dd13870ae4fa1ef4e64db2a509878948b3fc6e582eb940a4b148cf7f58317eb8`.
  Those controls check Foundation arithmetic only. A later independent review
  found that the SwiftUI Layout also inherited the platform RTL transformation,
  so its own manual column reversal would mirror twice. The Layout now places
  logical column coordinates and relies on SwiftUI for one RTL transformation;
  the outer physical-side HStack remains explicitly LTR. Actual 2/3-column
  rendered-frame regression is a separate native check. Native scrolling,
  rendering and app lifecycle are not inferred from the Foundation result.
  Apple contract: https://developer.apple.com/documentation/swiftui/layoutsubviews/layoutdirection.md
- The actual corrected column Layout and unchanged Foundation plan passed one
  hosted XCTest on an iOS 27 simulator with four measured configurations:
  two/three columns in LTR/RTL. Actual UIKit frames, gaps, ordering, nonoverlap,
  inherited direction and unchanged Hebrew text were checked. The component
  target uses the exact Layout prefix and only changes the test's module import;
  it does not build the complete application. The receipt retains source hashes,
  native frame attachments, toolchain, warnings and the earlier failed test
  oracle. See `Tests/HQ/study-layout/native-columns-component-receipt.json`.
- Sixteen native UI cases are authored, including original source and
  commentary annotation/editor persistence for all three backends. The Embedded
  observer records the original runtime replies rather than deriving its
  expected values from the new study adapter. Authorship and syntax checks do
  not establish a native runtime pass.
- Authentic source approval was signed using the existing guarded Windows
  DPAPI identity: 23 unchanged attestations were verified and 56 exact reviewed
  patches were signed. The original immutable owner gate then verified all
  79 protected paths on `a11dff58cb36254bb52cfdd95338b23f377ed23d`. Its receipt
  records the actual local Python 3.12.5/cryptography 46.0.7 runtime separately
  from the canonical hosted CI dependency pins. Source approval is not native
  feature or release acceptance; the exact original gate evidence is retained
  in `Tests/HQ/study-layout/owner-gate-a11dff58`.
- Native candidate build, real backend UI checks, annotation/action round-trip,
  lifecycle, accessibility, archive/export/upload and Apple processing remain
  separate recorded gates. Only genuine execution can change their status.
- Physical iPad/VoiceOver requirements cannot be marked passed by a simulator.

The original Mac preparation initially rejected a historical Objective-C patch
whose actual blobs were unchanged. Apple's implicit system Git attributes added
75 bytes of function-heading context to its diff. Process-scoped
`GIT_ATTR_NOSYSTEM=1` reproduces the frozen patch exactly while preserving tracked
repository attributes. Both existing validation/distribution workflows carry
that environment entry. No source manifest, verifier, signature predicate or
job condition was relaxed. The unchanged Mac preflight then passed, restored
the genuine pinned engine frameworks and rebuilt the current Metro bundle.
The independent reproduction is retained in
`Tests/HQ/study-layout/git-diff-driver-diagnosis.json`.

### Final source identity and actual Apple UI compiler evidence

The unchanged full source verifier and `reviewed_vendor_source_plan` passed
on metadata commit `394bf069865ee358b54b8b9e7445d61e3e895842` in an actual
432.89-second Windows job. This commit changes only the three existing source
binding JSON files. All 90 historical component pins remain intact; the final
UI test attribution is the 91st. The production Source tree remains
`fb2029be363196850e524c50c686245ce74eac01`, identical to the four-suite candidate
`1372dd51`. `native_qualified` remains false. The exact verifier output and
job result are `source-binding-46ff-verification.json` and
`source-binding-46ff-job.json` under `Tests/HQ/study-layout`.

Apple Swift 6.4 typechecked all 37 actual original UI-target Swift files against
the real iOS 27 arm64 simulator frameworks on candidate
`46ff01884809489a7f046f8c2c6ee712da23431b`: exit 0 in 15.978 seconds,
zero errors and 1,599 retained warnings. No host/API stubs were substituted.
The earlier checks found three inherited NativeRouting errors and then three
Study UI errors. The fixes preserve the existing assertions and timeouts:
the SQL column argument, the original asynchronous XCTest waiter API, an
explicit local MainActor annotation, and two concrete-element existence checks.
The source hashes, actual target settings, command, previous failed result,
and full log digest are retained in `apple-ui-typecheck-46ff0188.json`.
This is UI module typechecking only; it does not compile/link the complete
application, execute UI tests, or admit an SDK.

The unchanged immutable owner gate also passed on the final integrated
`a97ce0d3d9b16a4c167c5ecc09fa2486564b1021` candidate: all 79 protected paths,
exit 0 in 20.094 seconds, with a clean worktree afterward. No new signing or
registry modification was performed. `owner-gate-a97ce0d3/RECEIPT.json` records
the actual local runtime and immutable verifier identity. Its accompanying
archive preserves original receipt bytes, including their original line
endings. The normal release workflow must still verify its own exact candidate.

Before full app compilation, the existing `logged()` launcher now passes a
copied environment to actual `xcodebuild` children, excluding `GH_TOKEN`,
`GITHUB_TOKEN` and their `SIMCTL_CHILD_` / `TEST_RUNNER_` aliases. The original
authenticated parent, download helpers and fixture installer retain their
environments. Explicit versus inherited environments, all other flags, command
arguments and the existing nonzero-exit gate remain unchanged. Applying the
exact inverse of this small change reproduces the entire previous helper
byte-for-byte. Seven actual child-process controls passed on Linux; the same
controls reject the unmodified helper in three credential-boundary cases.
These use only explicit artificial credentials and executable test witnesses,
not Apple compiler or application substitutes. Exact source hashes and logs
are retained in `compiler-credential-boundary`. No native qualification is
inferred from these process controls.

The same seven controls also passed on the actual Mac with Python 3.12.16:
2.343 seconds overall, seven tests and no failures. This ran executable process
witnesses only, not an Apple compiler. The source-bound Mac result and log are
retained in `compiler-credential-boundary/mac-914ac2`.

The original production Release helper also runs inside an authenticated
preparation step. Its actual compiler call and the isolated prototype compiler
now reuse the same environment boundary. Their command arguments, original
source/dependency pins, nonzero-exit behavior and all acceptance predicates
remain byte-identical after the recorded exact inverse. Four additional actual
process controls passed on Linux; the unchanged two original launch sites fail
three corresponding credential controls. The exact extracted function and
prototype statement are tested with artificial credentials only; surrounding
native pipelines never run in these controls. Evidence is retained in
`release-compiler-credential-boundary`.

### Genuine provider cases and capacity limits

The final UI schema contains 16 authored cases. The prepared Otzaria and legacy
Sefaria inputs use independently observed original relationships, complete
canonical text, source ordering, beginning/middle/end positions, two actual
commentary works, and literal long-text tails. All 21 original evidence files
were copied byte-for-byte into a flat input directory to satisfy the original
loader's adjacent-basename contract. The packaging audit is retained in
`Tests/HQ/study-layout/original-provider-pack-46ff`. The package intentionally
contains only those two independently observed providers. Embedded Sefaria
requires its own original Expo/Hermes RPC observations before three-provider
runtime acceptance can execute.

Otzaria's current miniTest10 long commentary case uses the existing source-only
whole-document representation. That miniTest corpus has no original segment that
both exceeds the production paragraph threshold and contains the required
paragraph boundaries. Its native later-fragment scenario is therefore not
exercised by this source shape. Legacy Sefaria's case uses the existing `both`
representation of the source and translation of the same real segment, with
the original presentation newline. Its nonzero fragment offset is independently
fixed by those original bytes. Embedded Sefaria must establish its own bytes
and relationships; legacy evidence cannot qualify that engine.

A bounded read-only aggregate of the immutable miniTest10 database examined
10 original books, 18,879 rows and 4,096 original TOC units across paragraph
and chapter modes, following the original unit and usable-relationship rules.
It completed in 0.155 seconds without text decoding or new downloads. The
largest genuine readable unit is Psalms 119, book 28 / TOC 718: 177 source
lines, 80 distinct usable relationships and eight target works. The previous
77-entry witness deliberately covered cross-work relationships; exactly three
genuine same-book forward relationships reconcile that subset to the complete
80-entry result. Both observations and the explicit identity reconciliation
are retained. No available original unit reaches 100, 500 or 2,000 relationships;
those stress levels are not qualified by this corpus. Metadata aggregate time
is not native rendering performance evidence.

A separate bounded review of retained original legacy Sefaria bytes found
11,022 relationship identities in the Genesis 1 response. Of these, 10,990
have genuine anchors in its 31 source segments, reaching 9,501 distinct target
references across 757 works. Thirty-two out-of-section anchors are explicitly
retained as exclusions rather than assigned substitute positions. Complete
selected-work metadata combinations reach 114, 526 and 2,052 relationships,
but their distinct target counts differ, and complete text hydration is absent.
Existing text responses conservatively cover only 246 relationships / 202
exact nonempty primary target leaves. The original full-v40 Otzaria performance
harness requires its own pinned full database and cannot qualify these Sefaria
inputs. `retained-legacy-performance-applicability.json` records original
identities, exact candidate membership and these limits; it is not a benchmark.

The complete original full-v40 corpus was subsequently staged on Windows only
and verified against its original release manifest: the 4,355,063,808-byte
database has SHA-256
`8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`.
Immutable read-only integrity and original counts passed: 8,259 books,
7,925,185 source lines and 7,001,824 relationships. The initial staging failure
was a progress-recording parameter collision; its evidence is retained, and
the already verified first part was rehashed and reused rather than downloaded
again. No native installation or benchmark follows from staging success.

Only the original three pinned workloads were then verified, preserving their
complete SQL/service memberships and order:

| Original full-v40 unit | Complete relationships | Anchored occurrences | Works | Distinct target heads |
|---|---:|---:|---:|---:|
| Yoma 3a, book 107 / TOC 2448 | 100 | 104 | 46 | 99 |
| Joshua 6, book 6 / TOC 199 | 500 | 564 | 171 | 456 |
| Genesis 38, book 1 / TOC 39 | 2,006 | 2,185 | 307 | 1,860 |

These remain original full-Inspector workloads. With the current 128-work
Study selection limit, the largest 128 complete works cover only 457 Joshua
relationships and 1,792 Genesis relationships. Neither the original totals
nor the metadata counts prove that those complete workloads were selected,
hydrated or rendered by Study. Real native measurements must report the actual
selected works, relationship occurrences and distinct hydrated targets.

A bounded inspection of 24 commentary heads already in those memberships
found seven genuine long targets with paragraph boundaries. One is Pardes
Yosef, book 3263 / line 1325, linked by original relationship 7899758 to
Genesis book 1 / line 1182: 10,564 UTF-16 units and ten nonempty paragraphs.
Its complete original text and provenance are retained. It is an additional
full-corpus candidate; the existing miniTest UI16 remains unchanged and does
not gain retroactive later-fragment qualification. Full receipts and the
compressed exact review capsule are in `full-v40-preparation`.

The original embedded observer now records nine data payloads between its two
existing resource fences. Labels 01–07 remain intact; additional original RPCs
capture `catalog.toc`, `navigation.textToc` for Genesis, and `text.load` for
Sforno on Genesis 1:11. The final fence is label 11. Actual second-work text
must be nonempty, and the same original Genesis relationship response must
prove its Genesis 1:11 anchor. Original catalog/navigation fields and target
references must supply the eventual oracle; missing or inconsistent data cannot
be replaced with legacy Sefaria values. The observer extension is authored;
its genuine native execution remains a separate gate.

### SDK producer diagnostics

The original hosted SDK producer has not yet qualified this release. Run
`46315565457` was cancelled on source `1023bc665e2f5810e472adb424bcf73eebce813d`.
Its log observes cancellation at 22:45:41 UTC on 29 November 2026; the job
completed at 22:46:47, and the separate watcher observed the terminal result
later. The actual cancellation cause remains unresolved. No inferred user
action, watcher timeout, or successful SDK acceptance is recorded.

Reviewed source `a0e6cdf60d56a71c0fad67bf53b5c1d0ce595803` adds bounded live
phase diagnostics and failure-artifact retention around the original producer.
The original controllers, all 19 inverse-control files / 72 edits, workflow
conditions, timeouts and acceptance rules remain intact. Seven actual Mac
process/signal/disclosure controls passed with no failures, errors or skips.
The preliminary failing controls are retained separately; the production
wrapper was not changed to hide their result. These tests qualify only the
diagnostic wrapper, not the SDK. Original first-attempt run `46322771839`
was dispatched once from that reviewed source. Its eventual Debug and both
Release results remain required. Exact local evidence and scope are retained
under `Tests/HQ/study-layout/sdk-observability-20261129`.

## Rollback and merge risk

Book mode remains the direct original-reader path. Reverting feature commits
removes the downstream composition plus the listed small upstream hooks. Old
session files ignore an absent optional study field; no destructive migration
is part of the feature. Keep saved user annotations and existing database data.

The largest future merge seams are the original reader content host, Codable
state, navigation/session copies, native TextKit closure setup and Xcode source
membership. Resolve those hunks against upstream behavior, not by taking a whole
file from either branch. New graph, layout, typography and synchronization logic
remain downstream and can be reviewed independently of those seams.
