# Saved-book annotation update integration

## Behavior

This change repairs the existing `iOSReaderView` saved-book annotation sheet's `onUpdate` callback. The previous callback used `ReaderViewModel.updateAnnotation`, whose validation is tied to the currently displayed reader source. A saved-book list can edit an annotation on another page or outside that viewport.

Ordinary saved annotations now use the existing annotation store update operation, reload the reader annotation state, and notify the existing refresh coordinator. Study annotations load the current cached store record, check its identity and both ranges, merge only note, tags, color and type, then call the original `LibraryStudyAnnotationActions.update` helper. Errors still propagate to the existing editor. This introduces no new persistence engine, editor, SDK, projection layer or storage contract.

The sole product change is the `onUpdate` hunk in `Source/Features/Reader/iOS/iOSReaderView.swift`. The inverse hunk restores the entire original file exactly.

## Provenance and integration base

- Original author and accepted run: OTZ-COMPLETION-PRO, `conv-29cba681280745669204bb615df8dbb9`, 4 December 2026.
- Integration owner: OTZ-INTEGRATION-RELEASE-PRO, `conv-82e3b3e5c46a40c0b1fb8f431a3bba27`.
- Isolated publication base: `2a2193d3d0d004499e6385fd795b111ae68e867a`.
- Branch: `otz/integration-reader-update-82e3b3e5`.
- Native publication workspace: Mac1, `/Users/m1/builds/otz-integration-reader-82e3b3e5`.
- Original tested workspace retained on Mac2: `/Users/m1/builds/Maktabah-f1f916fb-book-annotation-update-29cba681`.
- Read-only archived evidence: `/mnt/development/projects/evidence/otz-completion-reader-book-annotation-update-29cba681`.

The upstream file belongs to `bismillah-100/Maktabah`. Its live HEAD was checked as `4203de5fd77beb119e5826e039be1a61325f7be0`, with current integration merge base `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. The upstream file does not provide this saved-book-list callback. This minimal correction uses the existing downstream composition callback, preserving the upstream reader implementation and all existing helpers.

## Reused native component result

The original paired run used the same 322 literal product expectations and 11 setup checks. The original baseline had 247 passes and 75 failures; the candidate had 322 passes and zero failures, with all 11 setup checks passing. The candidate compiled and ran successfully with Swift 6.4, complete strict concurrency and warnings as errors on the native Mac. All 36 observed original task handles joined with zero pending tasks.

The original evidence is copied here without modification:

- [Candidate result](candidate01/RESULT.json).
- [Candidate source and dependency inventory](candidate01/INPUTS.json).
- [Paired baseline result](baseline02/RESULT.json).
- [Original pair qualification](PAIR-QUALIFICATION.json).
- [Original candidate execution gate](ROOT-CANDIDATE-GATE01.json).
- [Original candidate wrapper](candidate01-WRAPPER.json) and [baseline wrapper](baseline02-WRAPPER.json).

The new [source equivalence receipt](SOURCE-EQUIVALENCE.json) records why that result applies to this publication. All 30 other original source/reference Git blobs equal the tested inventory. The current original reader file equals the tested baseline, the applied full candidate file equals the tested candidate, and the recovered regression runner is byte-for-byte identical. These 32 inputs therefore have the same candidate contents. No new native test run was performed or claimed for this transplant.

| Input | SHA-256 |
| --- | --- |
| Whole original reader file | `5e4eb29c6369a03d04aeb8c01ced2103a45ca2699c191c66a1a78cd3e5a39e08` |
| Whole candidate reader file | `21e82827702b9be37ef6d288b731b7b9aea209ed86bddff646e488703c4c2be4` |
| Original regression runner | `3cc5298650d27fcc590bfc9726386924e4df81434edb268fcabc490a6cf89c1b` |
| Original raw native archive | `c1ee97d7d82d3698ae94dedc67fba546b93a6e9e582be4ae784528b2e973ed6b` |

The original `NATIVE-RAW-EVIDENCE.tar.gz` (1,192,205 bytes), its 232-file index, and all native executables remain in their original custody locations above. This handoff references that archive rather than duplicating it. Its digest and executable digests are recorded in the unmodified pair qualification.

## Scope of acceptance

This is accepted source-dependent component behavior: original annotation models/helpers, the complete book annotation view model and study catalog, exact extracted callback/editor members, Foundation notifications and Combine subscribers, with explicit memory store and UI boundaries. The tests cover other-page and outside-viewport edits, Study updates, empty notes, refusal/retry behavior and stale changed-range rejection.

It is not database or CloudKit execution, atomic database freshness/CAS, SDK editor execution, mounted SwiftUI/UIKit, navigation, rendering or full-application acceptance. The integration owner retains the full-app build, native smoke, signing and TestFlight gates.

The unchanged runner is at `Tests/HQ/reader/ReaderBookAnnotationUpdateControls.py`. If a source input changes and invalidates equivalence, run it only in an authorized Mac checkout containing its original source inputs:

```bash
python3 Tests/HQ/reader/ReaderBookAnnotationUpdateControls.py \
  --root /absolute/path/to/checkout \
  --output /absolute/path/to/new-isolated-output \
  --source-ref ACTUAL_SOURCE_COMMIT \
  --swiftc /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc
```

Do not edit the literal expectations or original acceptance inputs to obtain a pass. Preserve the existing source-dependent result and record any newly required native run separately.
