# Isolated R3 Action source

This stage starts at exact R2 commit
`cb1194b7111e4a64c0f3d44279c61a46e43ddda9`. Its only
system extension products are MaktabahSystemIntents and MaktabahAction.

The Action host composes the original result row, original library catalog,
original study paragraph renderer, original selection mapper and original
backend read operations. Its search, catalog, contents, related-source and
copy controls stay inside the compact host. It does not create an app scene
or change the selected app backend. The shared service owns the cold engine
composition and request cancellation inherited from R2.

The three original R3 commits are retained with cherry-pick provenance.
The later cumulative branch contributes only the common hosting containment
helper, selected text mode bookkeeping, byte-exact source selection check,
and passive selection accessibility witness. Native writes, Share save UI,
Spotlight indexing, Quick Look and their lifecycle hooks belong to later
stages. The Spotlight-only commit 4606ba674 is excluded.

## Target ownership and interop

The two business Intent declaration files have moved from the shared engine
source list into MaktabahSystemIntents membership. The Intents compiled source
set is unchanged by that move; Action does not declare the same operations.
The app retains those Intent declarations and its existing shortcuts.

Both system targets explicitly request Swift Objective-C interop. Action's
additional Swift files import Foundation, Observation, SwiftUI, UIKit,
UniformTypeIdentifiers, CryptoKit in DEBUG, and OtzariaActionCore. They do
not import a C++ or Hanlin Swift module or product. The shared original engine
closure remains the R2 closure; inactive platform and foreground routing
imports are listed separately in the assembly receipt. Native C++ Pod
implementation settings and the app's original objcxx requirement remain.

## Read correctness and bounds

The original service returns a bounded text preview with an explicit
truncation flag and retains the requested focused source segment. The compact
reader displays the shared truncation label and passes the stored original
reader mode into the original text renderer. Selection accepts only the exact
displayed source bytes and uses the existing range mapper. The DEBUG
accessibility witness reports that same selection without changing it.

The original provider's contents and related-source metadata are loaded in
bounded pages of 25, up to 100 entries in this compact host. A localized label
states that bound. Opening an entry uses its original backend-qualified
locator. Request generations and cancellation fence superseded results.

## Evidence boundary

`r3-source-assembly.json` records the selected source, original renderer
hashes, complete lexical import map, target ownership and phase boundaries.
The historical `action-target-assembly.json` is preserved as historical
source assembly evidence; it is not execution evidence for this new head.

The existing `Scripts/CI/system-share-input-check.py` is the focused
Foundation input contract and actual extension SDK loader check. It must be
run against the frozen source, with its raw logs retained. Neither that check
nor project generation proves a real host extension launch, original engine
runtime, OS dispatch or TestFlight delivery. Those remain separate native
acceptance and release steps.

## Retained focused execution

The unchanged focused input check passed at exact source
`4457de8ec012d165d3e855f88fa30901d7df958a` in 5.24 seconds.
The retained raw logs and source bindings are in
`input-controls-4457de8ec-sdk/`. It executed the original Foundation
contracts and typechecked the original loader with the actual iOS 27
extension SDK. All three component Git blob hashes still match after
the shared native closure correction.

The subsequent shared correction `4c3aea0f6` moves the existing
CleanedTextResult declaration verbatim into its own Foundation model,
includes the unchanged original study-layout preference model, and corrects
the actual imported React factory argument label. The project at that correction
has 141 Intents sources and 156 Action sources. The earlier plutil receipt
correctly remains bound to the earlier 139/154 source project; it is not
relabeled as a native build of this updated target.

## Original read owner follow-up

Shared correction 38ea83e3f includes the original
ReaderDestinationResolver and moves the unchanged original
OtzariaDatabaseStorage value into its own Foundation source. The installer
body and storage behavior are preserved. That source checkpoint has
143 Intents sources and 158 Action sources, with 140 shared engine entries.
Its original focused input files are unchanged; the historical input and
project receipts above retain their original exact source bindings.

## Complete original text closure

Shared correction a23a45e8b registers eight existing original source files:
the Zstd decompressor, context and C symbol owner; TextStorage; Rowi and
TabaqaGroup; and the two original navigation localization helpers. No Swift
implementation is changed. TextStorage already belongs to the Action source
set, so the resulting counts are 148 shared entries, 151 Intents sources
and 165 Action sources.

The separate exact R2 Intents target built and linked successfully with
normal extension flags on iOS 27 arm64 in 110.66 seconds. That unsigned
product is evidence for the R2 target only. The Action target and genuine
OS extension dispatch still require their own native execution.
