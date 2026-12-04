# Search sidebar selection refresh

## Outcome

The original iPad search sidebar keeps its existing filter controller visible when the sibling **Clear All** button calls `UnifiedSearchSessionController.clearFilter()`. The session updates the model selection without changing the structure trigger. The original wrapper copied the new selected IDs to the controller but did not request an update for its existing cells.

This leaf adds two lines to the existing selection-only branch of `SearchFilterUIKitView.updateUIViewController`: obtain the current snapshot and pass its item identifiers to the existing `reconfigureItems` method. That original helper retains its loaded-view, current-index-path, and empty-item guards and applies the update without animation. The structure-change branch, equal-selection branch, callbacks, and entire modal implementation remain byte-identical.

The sole product change is `Source/Features/Search/iOS/iOSSearchFilterViewController.swift`. Parent is `0a17860d7d27819bc0787024baf5d40d08a01c93`; branch is `otz/completion-search-filter-refresh-20261204`.

## Actual qualification

A matched portable Swift component executed seven verbatim original declarations: the wrapper update method, coordinator trigger check, model selection setter, session clear method, parent reconfigure method, and the controller's selection and callback declarations. Complete original source files and exact extractions are retained with each run.

| Actual phase | Passed | Failed | Compiler exit | Runtime exit | Wrapper exit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original baseline | 45 | 14 | 0 | 1 | 1 |
| Two-line candidate | 59 | 0 | 0 | 0 | 0 |

The same 59 named controls and expected values cover external clear, replacement selection, equal-selection no-op, structure changes, unordered set equality, callback freshness, empty/current/stale snapshot identifiers, and original parent guards. They assert assignment before apply, current snapshot identifiers, one nonanimated reconfigure, and no extra category apply or selection feedback. All source inputs except the sole product file are identical. The runner, interpreter, compiler binary, host, and version output are identical. Compilation and runtime diagnostics are empty. Raw log and retained-input hashes were recomputed after execution.

This is **original-method dispatch/state proof with declared memory-only UI receivers**. The ports record snapshot/index-path/apply effects and do not calculate a visual checkbox result. It is not a UIKit rendering test, a SwiftUI representable lifecycle test, Native/App acceptance, a search engine/database/corpus run, or a performance comparison. No Apple compiler or original native campaign was started.

- Runner: `Tests/HQ/search/SearchFilterSelectionRefreshTests.py`.
- Raw proof: `linux-receipts/{baseline01,candidate01}/`.
- Joined proof: `PAIR-COMPARISON.json`.
- Scope/source/ownership decision: `QUALIFICATION.json`.
- Exact product patch: `PRODUCT.patch`.

The runner refuses an existing output directory and propagates actual compiler/runtime/assertion failure. The retained baseline is an expected product regression, not a setup failure. Both generated Swift files differ only by the exact two product lines.

## Provenance and coordination

The maintained original source at `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`, blob `13653841d4b2eb7715fc5cfeef66cb159ba9cecf`, contains the same original wrapper method. This is a minimal original-wrapper defect correction, not an upstream backport or replacement UI. Existing downstream changes, including the earlier modal lifetime correction, are preserved.

The real caller is `Source/UI/iOS/Views/iPadLayout.swift` (`searchSidebarContent`); the reused primitive is in `Source/UI/iOS/Views/Common/BaseHierarchicalListViewController.swift`. Apple documents [reconfigureItems](https://developer.apple.com/documentation/uikit/nsdiffabledatasourcesnapshot-swift.struct/reconfigureitems(_:)) as updating existing item content while preserving cells.

Root allocated this exact source branch in Asana story `1221163451021359` on task `1220546245946205`; worker acknowledgement is `1221163735923290`. Actual owner-aware HEAD/index/physical/process evidence, direct Heartbeat sessions, current Asana, the historical method variant, and mixed-remote repository classification were reconciled before allocation. Active original owners and metadata exceptions remain protected. A stale report or an unreadable repository was never treated as vacancy.

The retained remote ownership scan is `/mnt/development/projects/evidence/otz-completion-search-filter-refresh-20261204/OWNERSHIP-20261204T104654.json`, SHA-256 `eedaf47b6bbc39ac93d20228c00e117e1814b7598056fe2edd7ca205fe43a198`; final repository join SHA-256 `c80749fb1a4980cb007bc8426e6a0a3461a5c9f9f795bc7f62effff50aa733f9`. Its 463 inspected locations are not all Maktabah: the final classification identifies 173 Maktabah contexts, including 17 mixed-remote originals. The historical intake JSON is preserved as a read-only proposal captured before the later allocation.

## Execution notes

The first clone tool transport returned an error. A separate read confirmed no checkout, receipt, or owned process before one ordinary retry created the isolated checkout. No mutation was inferred from the failed tool response. Before either component run, the runner's compiler path was kept as the original `swiftc` invocation; its resolved `swift-driver` binary is recorded separately. No earlier runner version executed.

Only disposable component output and its own module cache were written. All raw proof files are retained without rewriting their output. The original full application, original engines, user data, and peer worktrees were not executed or changed by this leaf.

The product diff passes `git diff --check`. The whole proof tree reports only original raw patch context whitespace and the original session source blank EOF in both phases; `DIFF-CHECK.json` retains those diagnostics. These evidence bytes were not normalized.
