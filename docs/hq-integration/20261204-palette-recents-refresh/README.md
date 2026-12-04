# Retained command palette recents refresh

## Product behavior

The original command palette retains its displayed rows and selected row in SwiftUI `State`. The original shared recent-command store publishes updated IDs, but the view rebuilt that retained selection only when its query or command list changed. An already mounted palette could therefore continue showing a removed recent command, an old recent order, or a Recent section after the store was cleared.

The application has an actual source route for independently retained palettes: its iOS scene manifest supports multiple scenes, the app uses a WindowGroup, and each main view has its own sidebar coordinator while the library palette adapter uses the original default shared recent-command store. This is a source and framework contract observation; this component does not launch the installed iPad app or exercise its scene lifecycle.

The sole product change is a three-line `onChange(of: recents.ids)` observer in the original `CommandPaletteView.swift`. It calls the existing `selection.update(rows: makeRows(), keepingSelection: true)`. The original row identity, fallback selection, command execution, query filtering, count localization and all package dependencies remain byte-exact outside this insertion.

## Source and scope

- Base: `f219511e324caaf2fa99ef06e3a409c01f1ca5e7`.
- Branch: `otz/completion-palette-recents-refresh-20261204`.
- Product: `Source/ChavrusaText/Dependencies/CommandPalette/Sources/CommandPalette/Views/CommandPaletteView.swift`.
- Product preimage: SHA-256 `ea50b43a349cc44e5f69331677a42ccc5cbd2361dc0061b8b0fe36e80b79a665`.
- Product postimage: SHA-256 `b7e73ce9ea0b2a73d409924b3f88a42f06acb382186f997e7c23026ee4ee23db`.
- New runner: `Tests/HQ/search/CommandPaletteRecentsRefreshTests.py`, SHA-256 `211ab1a4e31cb56b2aedc36d41300d2cc023914c41db06793934c33776afeb3e`.

The package is a vendored upstream component with existing application adaptations. The maintained upstream view at `halilozel1903/CommandPalette@9ed36f80b81783433d3e5cc5e75987f71d71bd53` has the same missing recents observer. Application upstream `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0` does not contain this package. This change preserves the vendored implementation and its downstream adaptations.

Root allocation: Asana task `1220036884173010`, story `1221165817049461`; worker acknowledgement `1221165817389065`. The ownership review retained active original engine, reader, native, SDK and producer scopes, all metadata exceptions and the two stripped FINAL03 worktrees. No stale heartbeat row was treated as a vacancy. Full retained receipt identities are in `SCOPE.json`.

## Actual qualification

The same Apple host and compiler executed the qualified baseline and candidate.

| Phase | Compile | Runtime / wrapper | Checks | Classification |
|---|---:|---:|---|---|
| baseline01 | 0 | 2 / 2 | 0 | Preserved fixture setup failure; no product RED |
| policy01 | 0 | 0 | No product controls | Separate, window-free launch-policy diagnostic |
| baseline02 | 0 | 1 / 1 | 71 PASS / 20 FAIL | Qualified original behavior |
| candidate01 | 0 | 0 / 0 | 91 PASS / 0 FAIL | Qualified three-line correction |

The qualified pair contains 91 identical ordered check names. Eighty-one non-identity expected values are unchanged across processes: 79 fixed values and two prior-state continuity controls (beforeDuplicate and savesBeforeDuplicate + 1), anchored by the preceding explicit store/order witnesses. Ten host/probe identity checks compare identities captured within each process; pointer values are not compared across processes.

All nine complete original package Swift files are compiled with real Apple SwiftUI/AppKit. The only test instrumentation inside the copied original view is one passive `NSViewRepresentable` background receiving row values, selected row ID and query. Its removal recovers the original file exactly. It receives no Binding or recent-command store and cannot mutate product State. The original models, recents storage, result builder, selection logic, matcher, components and modifiers are used in full.

Five retained `NSHostingView`/hidden `NSWindow` hosts exercise two independent palettes sharing the original in-memory store, a filtered palette, an empty palette and a positive qualification palette. Before the product checks, the unchanged original query and commands observers must actually run in the retained host. Each passive native probe is created once, and the same probe and hosting objects are observed throughout. The fixture never replaces a hosting root view.

The controls exercise actual original record, reorder, duplicate, removal, unknown-ID, clear and repopulation operations. They verify original store values and memory writes, row/header order, retained valid selections and fallback after a selected row disappears. Filtered and empty palettes remain correct; no command action or dismissal occurs.

All qualified native snapshots before and after policy setup, each run-loop drain and teardown show accessory policy, an inactive app, and no visible, key or main window. The fixture uses an isolated `LSUIElement` test bundle, with no activate, make-key, order-front or HID call. Closed fixture window objects remain registered until process exit; this is not an object-deallocation test. Both owned process groups are absent after their terminal receipts. Foreign compiler/build processes observed in the after snapshots are preserved.

## Preserved setup history

The first fixture treated a false return from `setActivationPolicy(.prohibited)` as setup failure. It stopped before constructing any host or running a product control. It did not record actual policy before and after that call.

Apple documents [the prohibited policy](https://developer.apple.com/documentation/appkit/nsapplication/activationpolicy-swift.enum/prohibited) as unsuitable for creating windows and as the default for unbundled executables. The [setter](https://developer.apple.com/documentation/appkit/nsapplication/setactivationpolicy(_:)) reports whether a policy switch succeeds. A new, separate diagnostic observed unbundled policy 2 before and after the setter returned false, with no windows or activation. That observation does not reconstruct the unrecorded state of baseline01.

The corrected, frozen fixture uses an isolated LSUIElement bundle and checks the actual accessory policy plus actual non-foreground state. Its recorded policy was already 1 before and after the setter returned false. Product bytes stayed unchanged until baseline02 passed the original-observer qualification and produced the genuine 20 failures.

## Retained evidence and rerun boundary

`RAW-EVIDENCE.tar.gz` contains 101 exact raw source snapshots, generated probes, phase results, native cases, compile/runtime diagnostics, command manifests, launchers and capacity/after receipts. `RAW-EVIDENCE-INDEX.json` identifies every member. The archive includes the failed setup and separate diagnostic. `MIRROR.json` records the exact Mac-to-GCP byte join and post-terminal retained binary hashes; caches and binaries are omitted from the archive. `PAIR-QUALIFICATION.json` binds the baseline to its Git base, the candidate to its exact checkout bytes, the passive-instrument inverse and every check result.

For a deliberately scheduled component run on an admitted Apple host, the runner accepts:

```sh
python3 Tests/HQ/search/CommandPaletteRecentsRefreshTests.py --source-root /absolute/isolated/source --out /absolute/new/owned/output
```

It refuses to replace an existing phase directory, uses its own module caches and returns the actual failed-control or setup exit. No additional run is needed to review this delivery.

Acceptance covers retained original SwiftUI observation and row/selection behavior. Installed-app or iPad scene lifecycle, visual appearance, focus/HID, persistent preferences, original native engine campaigns and performance are outside this component evidence.

## Frozen runner format diagnostic

The staged whitespace check reports one trailing blank line at EOF in the new Python runner (line 611). Product and all other publication paths are whitespace-clean. The tested runner is preserved byte-for-byte; the exact nonzero whole-tree diagnostic and separate clean-path check are recorded in DIFF-CHECK.json. No whole-tree whitespace PASS is claimed.
