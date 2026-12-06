# Original reader annotation menu source ownership

Prepared source on base `72a11731c222f971bcaab29d75892924459401a9`. Component and native UI acceptance are pending.

The original native edit menu captured a text/range but later looked up `Coordinator.parent` again. A delayed add, edit or delete could therefore use a replacement reader callback, page or annotation profile. The two-file change retains the original callbacks, reader/source/selection/render/window and original annotation connection before exposing those actions. Source publications and native lifecycle retirement are one-way. A menu dispatches at most one original action under the captured SQLite serialization; no lifetime mutex is held across original Store callbacks. An original write's own post-COMMIT publication does not manufacture a failure.

Existing annotation values are re-read from the original repository and matched byte-for-byte for textual metadata; original coordinate-only Study presentation remains allowed. Original range mapping, annotation calculation, Store/persistence, public V2 URLs, SDK contracts, rendering and focus quote semantics are unchanged.

## Scope and provenance

Both affected paths are upstream-owned. The actual maintained upstream HEAD was observed as `4203de5fd77beb119e5826e039be1a61325f7be0`; GitHub's actual compare identifies merge base `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. This is a scoped bug fix, not an upstream sync. Prior complete per-file divergences are retained in evidence.

| Original file | Necessary change | Alternative considered |
| --- | --- | --- |
| Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift | An iOS-only source owner alongside the original annotation entry points. Original operation bodies stay unchanged. | A new source file would need separate target membership; the existing extension keeps this general original-reader guard within the agreed two-file scope. |
| Source/UI/iOS/Wrappers/iOSIbarotTextView.swift | Capture original callbacks at native action construction and revoke them at original selection/render/window/dismantle boundaries. | A later callback wrapper cannot recover the original parent after it has been replaced. These native construction/lifecycle hooks are necessary. |

The helper is excluded from the two macOS targets by its platform guard. The iOS wrapper is in the original main iOS target, not the four system extensions. No project membership or package file changes.

Fresh target-path scans covered 42 Mac1 and 41 Mac2 worktrees. Eight old Mac1 fixture repositories have missing historical alternates; neither affected target file exists in those workspaces. They remain untouched. The reader/study lane confirmed disjoint ownership.

## Verification status

- Source and exact upstream lineage: observed.
- Product delta: prepared.
- New original-menu/actual-Store/SQLite component controls: being prepared; not run.
- Apple UIKit/SwiftUI app acceptance: not run for this delta.
- Existing G4/G5 and original native-focus tests: not replayed.
- Current warm full-app owner remains on its immutable candidate.

The first broad provenance read timed out before source changes; its original tool receipt remains retained. A bounded independent upstream lookup, exact source snapshots and actual GitHub compare completed afterward.
