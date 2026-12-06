# Recovered index removal ownership — 2026-12-06

## Change and original evidence

This recovers the exact uncommitted candidate left by OTZ-INTEGRATION-RELEASE-PRO on Mac 2. Base source: `b6d7e15e6e594a9502c04f3cb76c198fc0949249`. No product or test source was rewritten, and no accepted test was rerun.

Removal now reserves the same original artifact-service actor used by installation and recovery. The original caller captures the selected source before the async task is scheduled. Immediately before clearing the index, the original view model validates the selection token, data profile and status generation. A second window cannot remove an index while the current install owns it, and a delayed click cannot remove the newly selected source.

Product changes are confined to three downstream integration files:

- `Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift`
- `Source/Otzaria/Search/OtzariaTextSearchViewModel.swift`
- `Source/ZayitSearch/UnifiedSearchWorkspaceView.swift` (the existing remove-button callback only)

No database/schema/engine, dependency, project, signing or release configuration changes. Existing search behavior and UI components remain.

## Reused native component results

The original baseline compiled and ran on Apple Swift 6.4, with 3 passing and 6 failing cases. The original corrected candidate03 compiled and ran with 9 passing / 0 failing / 0 skipped cases (132 assertions), plus 2 passing supplementary actor/selection-boundary cases. The closed original managed lease ended at 2026-12-06T04:19:12Z.

The new recovery check compared all 13 original source inputs, both Swift fixtures and the Python driver against the original candidate03 input manifest: **16 of 16 byte hashes matched**. It also verified the existing native binary hash. This establishes reuse of that specific component evidence; it adds no fresh runtime pass.

Candidate03 result SHA-256: `8d873dc3fef444c3ff29a136aaa0878133e047fe415f93036c9a722b7cdca909`.
Candidate03 binary SHA-256: `9ab3347d1811495436d5d101173cec95accf2b3e3f29a190dc1f52fdc57bfcce`.

The retained prior candidate01 compiler failure and candidate02 fixture runtime failure were not rewritten. The original fixture repair preserved the nine original cases and 132 assertions byte-for-byte while fixing its supplementary probe's actor isolation.

## Limits and follow-up

These tests execute the original removal, installation-owner and storage-lock boundaries against actual private sentinel files using NSLock/flock/FileManager. Engine installation, real corpus/database admission, bookmark/security-scope UI, full integrated app and physical-device acceptance remain separate. Root owns final source integration and native release gates.

Original pinned workspace and raw binaries:
`/Users/m1/builds/otz-integration-otzaria-remove-owner-82e3b3e5/`.

The receipts and raw text logs retained here reproduce the source identities and both successful and failed terminal outcomes. The original workspace, source snapshots and all private test artifacts remain intact.

Recovery owner: `core_search`, parent conversation `conv-e4c21e0a8b8f441a9f5fa58bd29d4ce3`.
