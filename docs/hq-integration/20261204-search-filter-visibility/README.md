# Search result filter visibility

## User-visible correction

The original search header keeps a local `showsFilter` flag while its search
session can retain a nonempty book-title filter. A newly mounted header therefore
already displays the field even though its local flag starts as `false`. The
original toggle and accessibility-label expression used only that local flag:
the first click did not close or clear the visible filter, and the label described
opening it.

`GlobalSearchResultsHeader.swift` now uses one computed `isFilterVisible`
predicate for the field, the toggle's next state and its accessibility-label
argument. This is a seven-line addition and three-line removal. The original
clear-before-focus-request order, Done and submit actions, strings, identifiers,
sort controls, query and selected-book values remain intact. `PRODUCT-DELTA.json`
records the complete four-substitution inverse to the original source.

The branch starts at `877845cfb528f0681daf3d2273968db26a2cf31f`. The allocated
product scope is only
`Source/ChavrusaText/Search/UI/GlobalSearchResultsHeader.swift`.

## Actual qualified component result

| Phase | Compiler | Product checks | Separate qualification | Runtime / runner / outer wrapper |
| --- | ---: | ---: | ---: | ---: |
| Original `baseline03` | 0 | 65 pass, 22 fail | 26 pass, 0 fail | 1 / 1 / 1 |
| Corrected `candidate01` | 0 | 87 pass, 0 fail | 26 pass, 0 fail | 0 / 0 / 0 |

Both phases ran on the same Apple host and actual toolchain. The ordered 87
product names and expected values, 26 qualification names and expected values,
driver, session boundary, original model inputs and normalized compiler commands
match. Only the allocated header source differs. The 22 changed actual product
values are exactly the original failing checks. No further native run was used
to produce the delivery packet.

The checks cover manual opening and closing, retaining nonempty text through a
test-root header identity replacement, first-click closing, reopening, whitespace,
Hebrew combining marks and emoji, Done, submit, and externally clearing the text
while the field remains manually open. They also preserve query, selected books,
sort order and reverse-sort values and exercise the exact original filter
property observer's automatic-paging flag.

## What the component executes

The test compiles the complete original header with explicitly reversible
instrumentation, the complete `OtzariaSearchMode.swift` and
`LibraryBackendModels.swift` files, and a declared session projection. That
projection carries six exact original fragments from
`UnifiedSearchSessionController.swift`, including the entire
`resultKitabFilter` observer and `allowsAutomaticPaging` declaration. The
invalidation hook records calls in memory; it does not implement provider or
native-continuation behavior. The application's background-color extension is
also an explicit native-color boundary.

The actual `NSHostingView` mounts the original SwiftUI header in a hidden,
nonkey, nonmain native window. The driver observes actual native receiver
creation and field mounting. It performs a deliberate test-root `.id` replacement
while retaining the session and hosting view. It does not claim execution of an
entire application/adaptive-layout journey.

The frozen instrumentation adds a **test-only stable `@State` UUID** to identify
each original header instance. It never writes any original state. Passive
witnesses select the latest actually created native receiver; snapshots,
original-return-unchanged action closures, label values and field sets are kept
per instance. The full old/new observation history and retired receiver updates
remain in the raw evidence. This prevents late updates from a retired witness
from replacing the current observation or callback. Four explicit qualification
gates establish the remounted receiver, fresh local state, current actions and
current field before those assertions are accepted. The whole instrumentation
has an exact inverse to each phase's source.

Button, Done and submit actions are the original closures. Immediate action
traces are captured before the run loop drains, while the complete later trace
is retained separately. Both slices are checked against the chronological raw
event stream. Thus the original clear-before-focus-request ordering is directly
observed, including the original observer call. This is a focus-request argument
observation; real focus behavior and the rendered accessibility tree are outside
this component's acceptance boundary.

All recorded native states remain inactive, nonkey, nonmain and without a visible
window. This is hidden-window hosting, not a windowless test. There is no
foreground activation, HID, UIKit, full-App, provider paging, search-engine or
corpus acceptance claim. Earlier project-wide native receipts retain their
original source tuples.

## Retained rejected fixture attempts and diagnostics

`baseline01` compiled successfully but failed a preparation trace expectation:
the fixture sampled after a later same-value TextField binding echo rather than
immediately after the original callback. It executed zero product checks and
passed 21 of its 22 qualification checks. The revision records immediate and
post-drain chronology separately.

`baseline02` had raw counts of 63 pass / 24 fail and 22 passing setup checks.
Detailed review exposed a retired witness overwriting the current snapshot after
remount. Those setup gates were insufficient, so this phase is explicitly
**unqualified** and is not pooled into the accepted pair. The final frozen
runner adds instance-aware passive observation and the four remount qualification
gates. All 87 product expected values remain unchanged; the new-probe control
uses stable per-header identity rather than relying on pointer reuse.

Every phase recorded an `NSXPCSharedListener` warning for
`ClientCallsAuxiliary` ending in `Connection interrupted`. The first two
warnings are 248 bytes each; the qualified baseline and candidate warnings are
249 bytes each. Their exact text and hashes are retained in the pair report and
raw archive. Compiler diagnostics are empty. The runtime diagnostics are not
described as empty, and no system service or host configuration was repaired.

## Evidence and provenance

| Artifact | SHA-256 |
| --- | --- |
| Candidate original header | `5197130122c34523b886f19b1beb66b0e30ff4fa95e3ec023f660b8b90327a9e` |
| Frozen runner | `f0696fd97cd66c99614dff72ea2db84d7ecf492564c8e6309a0bf12b39c01cd7` |
| `PAIR-QUALIFICATION.json` | `7a44dcda0d19d929c04531a123730d2d6911327a8e1ea4e764ddb3b032884c0b` |
| `RAW-EVIDENCE01.tar.gz` | `d8f641e39ffdfd29a6c0faa6a61341c4a006b19a8572d78fdf5d8aef297fd13f` |
| Raw file index | `0132d804df39a90b2759d68598d67cd67b6292ebd80242300693269f7f14c4e5` |

The archive contains 122 indexed original evidence files and the index itself.
All bytes were rehashed after mirroring. The packet binds 16 source snapshots
(15 original-base Git blob matches plus the candidate canonical postimage), two
qualified runner snapshots, 12 exact original fragment instances, six generated
file reconstructions, and five actual Swift compiler inputs per qualified phase.
Executable identities are retained in the raw index; the executables and owned
caches remain in the original isolated validation namespace.

`PREPARATION.json` records the exact allocation and ownership evidence pointers,
the downstream source lineage, the original mounted caller route, and the
transport/fixture qualifications. The full original header is a downstream
ChavrusaText file; it is not represented as a maintained-upstream backport.
`TEST-FIXTURE-REVISIONS.json` retains the two rejected fixture boundaries and the
final passive-identity correction. No original owner scope was taken over.

The standalone test entry point is
`Tests/HQ/search/GlobalSearchFilterVisibilityTests.py`. On an appropriately
admitted Apple host it accepts `--source-root <checkout> --out <new-owned-phase>`.
The output must be new. `--prepare-only` reconstructs and checks source boundaries
without compiling or executing native code. Reuse the retained qualified pair for
review; a new run would require its own current host and ownership admission.
