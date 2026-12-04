# Original R6 workspace lifecycle registration — restored

Product commit: `19adc3dfc0872240a5593729a0c3e5e794165dae`.
Base: `807af91f4a3cb0d7fbd3abada47edea22a69b1c8`.
Donor: `cf1557d2e4a6a5509a0b5ad17c324709058ea6b2`.
Branch: `otz/final03-r6-observer-20261203`.

## Corrected source finding

The original observer protocol was not missing. It lives in `Source/ChavrusaText/StudyWorkspace/StudyWorkspaceStore.swift`, not LibraryBackend/StudyLayout. The current complete Store is byte-identical to cf155, SHA256 `22d20126a623b7593080a8a1f17b59a1003c821ecf0c25426df2ffc476a20aea`. It already contains the MainActor protocol, weak observer registration/removal, original will/did publication ordering and owner-retirement notification. This file was not edited.

The real missing connection was the lifecycle registration immediately after successful original `store.attach` in `Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift`.

## Exact restoration

Only the original ten donor lines were restored, protected by `#if !MAKTABAH_EXTENSION`. The actual attached Store is passed to `MaktabahHanlinConnectionLifecycle.shared.start(observing:)`; failure keeps original workspace restoration running while the original lifecycle/form retains an error and retry. There is no new Store, observer mechanism, SDK, producer, action engine or persistence path.

The registration uses the already restored original lifecycle, whose per-owner Registration retains the original weak observer token and removes it on retirement. It is registered only after successful attachment, including actual DEBUG Store owners.

The entire adapter outside that exact hook is byte-identical to the current807 preimage. Current `focusLocator`, `selectedTextVersion` capture and `applyTextVersion` restoration remain preserved. Other differences in the old donor would remove those current reader fixes and were deliberately not imported. `LibraryStudyModels.swift`, `LibraryStudyReaderHost.swift`, StringExt, Store, PBX and FINAL02's Study code were untouched.

## Verification and limits

`SOURCE-RESTORATION.json` records actual before/after/donor/hook SHA256, complete Store equality and outside-hook byte preservation. `PRODUCT.patch` is the exact committed one-file/+10-line diff. `git diff --check` passed and the isolated worktree was clean after the source commit.

Google has no `swiftc` on PATH and its existing swiftly toolchain directory is empty. Root explicitly requested no optional Windows parse or further Mac compilation because both Macs were severely loaded. No new compiler or runtime test was launched for this hook. This source identity proof is not Apple SDK or native acceptance.

Remaining acceptance: the original full application must build with the already registered original Hanlin lifecycle and run current real owner attachment, profile/group membership publication, scoped revocation and explicit retry/retirement cases. Missing/error snapshots and owner retirement must not be treated as group deletion. Original Store and lifecycle semantics were preserved, not reimplemented.

## Coordination

Root's existing inbox coordination story1221149228760792 covered FINAL02/05. The corrected actual owner and precise source scope were reported to root before editing. Root retains integration/publication and the existing release owner; no competing release path was created.

Google worktree: `/mnt/development/projects/worktrees/Maktabah-otz-final03-r6-observer-20261203`.
Evidence source: `/mnt/development/projects/evidence/otz-final03-r6-observer-20261203`.
Conversation `conv-a17972e58b3f4b00815952b2d4f3f805`, agent `agent-9cfe628a7d434a29944cf9cbcd0c11db`.

## Final availability alignment

At root882e6b3a44a39dd272357c30de3816d9f6f996fe the adapter and lifecycle are both registered only in Maktabah-iOS. No current macOS undefined-type failure was established. The adapter has no whole-file platform guard, so the restored caller guard is now explicitly #if os(iOS) && !MAKTABAH_EXTENSION, exactly matching the callee. This changes one guard line; the original hook body and all other adapter bytes remain unchanged. iOS behavior and extension exclusion are equivalent.

Root807's new ChatSession/View references were checked narrowly: both complete files already have #if os(iOS) and only Maktabah-iOS membership. They require no source changes. PLATFORM-AVAILABILITY-REVIEW.json records actual source hashes and target context. No compiler or runtime test was launched.
