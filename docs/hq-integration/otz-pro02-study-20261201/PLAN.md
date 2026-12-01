# Study presentation index: scope and evidence

Base: e4982e89c08ac558dea43d34b2ff733715e50916
Branch: codex/otz-pro02-study-20261201
Maintained upstream HEAD observed directly: 4203de5fd77beb119e5826e039be1a61325f7be0
Worktree: /mnt/development/projects/otz-pro02-20261201/study
Parent conversation: conv-8ee4e669cfa2426aafa1bfd16c76c588

## Ownership and necessary changes

| Path | Origin | Scoped change | Validation |
| --- | --- | --- | --- |
| Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift | Downstream addition 48f6e11f617e2abca10af3e0c5a8d8602de78970 | Add immutable presentation lookup; original graph/order and provider mapping untouched | Exact original-controller oracle, independent literal cases and full-v40 memberships |
| Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift | Downstream addition d476c7d6f71a7131aabbfd6f9f3948f4d4d3e688 | Construct/reset index with graph publication; retain request/generation guards | Focused source integration check; full app acceptance remains open |
| Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift | Downstream addition d476c7d6f71a7131aabbfd6f9f3948f4d4d3e688 | Indexed row-presence lookup | Minimal diff; controls and gestures unchanged |
| Tests/HQ/otz-pro02-study-20261201/* | New downstream tests | Real original-data projection, equivalence and timing | Google Foundation/model execution; root owns Apple execution |
| docs/hq-integration/otz-pro02-study-20261201/* | New downstream evidence | Source/receipt hashes and scope | Coordinator review |

No upstream, PBX, navigation, SDK, gate, signature, workflow, annotation storage or original renderer file is modified.

## Behavior preserved

Original paneTarget scanned every source block, then the complete relationship graph for each displayedLinks call, including additional source-anchor searches. CommentaryPane.rows also reconstructed link arrays just to check row presence. The new index performs this membership work once per graph publication.

Preserved: provider order within each work; selected work order; duplicate selected-work suppression; opaque duplicate link IDs; complete range coverage; first actual visible anchor; sparse fallback; provider/work identity; repeated source locators. The index does not hydrate text, change data providers or persist additional state.

## Validation boundaries

The original full-v40 capsule and member bytes are hash-verified, then its complete natural100/500/2006 metadata memberships are reused. This is an in-process component comparison; it is not a rerun of the original service, installed-app acceptance, UI frame-rate or memory measurement. Existing 1447 planner, 29 preferences and 79 owner-gate receipts retain their original scope and are not rerun.

The migrated ARM64 Linux Swift 6.4.3 binary was tried once and returned Exec format error. The existing native x86_64 toolchain at /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc was then verified and used successfully on Google with -j1. No toolchain installation or change was made. The focused Foundation/model execution passed 10,505 assertions across 106 graphs. Root alone dispatches Apple compilation/execution; OTZ-PRO-03 owns final app/runtime/release acceptance. See README.md and google-01/RESULT.json for the actual measurements and boundaries.

## Rollback

Revert the three downstream product edits. No persisted data, preferences, identifiers, content engines or renderer migrations are involved.
