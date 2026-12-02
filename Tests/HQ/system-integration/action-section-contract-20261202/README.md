# Focused source-section contract — OTZ-PRO-01

## Source and ownership

- Source commit: `1f0ef0e481aedf9581b362ad86fee00c4e25d880`.
- Base: `0cf84851f062f0d689a718665907fa5419ee7f5a`.
- Agent: `/root/intents_extensions`; independent source reviewer: `/root/security_acceptance`.
- Sole production file: `Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionExecutor.swift`, a downstream ActionCore implementation.
- Original SHA256: `68c395ff948c5734a3f5f3fc21030b86ecc6092be0841f3e0ef69b1cf9f3701a`.
- Candidate SHA256: `68524bf1f9cc8d2326af32b29a9ed6f7d0d9681070b01b4be46c62b5df2a7be7`.
- The entire original Core source tree `5981740ebfe7a4733c0c7f63df610b0d89c8725a` matches at the base, `c908ff2c24f0b78e2317949f293da373f472e2cd`, and `4e7262920401d3cc8766b116f854404f45bf0f63`.

## Observed defect and narrow correction

The original `LibraryTextSectionWindow` selects a suffix beginning at the requested focused segment. For source positions `[3, 7, 11]`, focus `7`, and maximum `32`, it returns `[7, 11]` and truthfully sets `isTruncated=true` because the preceding source segment was omitted.

The original Core validator rejected this legitimate result because it required every truncated section to contain exactly the requested maximum. The correction removes that implication. It retains nonempty/count-at-most-limit, bounded display reference, unique segment references, UTF-8 text budget, backend/work identity, and requested catalog/data revision validation. The original Window remains byte-identical at SHA256 `91544eb636cf643eb975734aa186f2e476d9a4055aab2915aa48f7d5d46ee591`. No source text is padded, discarded, or rewritten; the original truncation value is retained.

## Actual execution and limits

The complete original SwiftPM ActionCore target was compiled **once** on Google using Swift 6.4.3. Build job `job_a2fd8fbc9edb` ran 01:27:55–01:28:46 UTC on 2026-12-02. Subsequent controls and the independent provider retest reused the exact compiled object and module.

The focused executable invokes the real public `ActionExecutor.execute`, complete original Library models, original Window, and original app identity bridge. Provider/authority ports are explicit fixture boundaries. The fixture supplies three distinct Hebrew source segments and verifies exact output bytes, positions, order, truncation, and refusal behavior. It does not claim live SQLite or Apple execution.

The first 24-control run `job_d32fc87e60ce` completed 01:32:32 UTC. Candidate: 22 passed; original: 19 passed. Two control failures were fixture errors, retained in full:

1. The Embedded fixture omitted the original required RPC epoch, so original Core correctly refused before the provider read.
2. The missing-content-rights case expected `permission_denied` instead of the original `content_rights_required` code. Its zero-read and no-data requirements remain intact.

Only these two controls were corrected and rerun. Job `job_1da94595c9ce` completed 01:34:42 UTC: candidate 2/2 passed; original 1/2 passed, with the Embedded focused suffix still reproducing the real contract defect. No Core rebuild and no replay of the other 22 controls occurred.

The precisely combined evidence is **24 distinct candidate controls passing**. The original passes 20/24; its four real failures are focused shorter suffixes for two Otzaria cases, Sefaria, and Embedded. `COVERAGE.json` binds every case to its actual receipt and fixture revision. This is not represented as a new single 24/24 run.

Negative controls retain rejection of empty/oversized/duplicate output, invalid display references, foreign section/segment/work/backend, negative source positions, catalog/data revision changes, UTF-8 budget overflow, changed source generation, cancellation, denied work, and missing content rights. Refused results expose no partial source data; denied access never invokes the source port.

## Original SQLite/provider verification

The sole provider retest belongs to `/root/menus_spotlight`. Its existing actual SQLite/reading-unit/mapper/public-consumer fixture was recompiled and executed once with this exact Core object and the unchanged original BackgroundCore object. It passed 1/1 at the actual default bound 32, retaining original section start 3, suffix positions 7/11, both original text rows, and `truncated=true`.

Receipt: `ORIGINAL-PROVIDER-RETEST.json`, SHA256 `d5268e14bc40da710978191a74aa414718cdb77833537cc612b1507454aed032`. It validates that only ActionExecutor differs in the reused Core source manifest. This agent did not rerun that provider fixture.

## Artifact reuse

Candidate Core object SHA256: `dedf26a556bbf2f601bb72a5762bb2e00055e136ffe9b02401a3ce89f0865197`.

Candidate Swift module SHA256: `cb0738e5b096c2e69195d8828536bd5567a0fbc8da3c520716567f94f8404ca0`.

Complete build command, full source and resource hashes, artifacts, logs, source reviews, correction history, and actual job timing are retained in the adjacent JSON receipts. The original Core object is reused from the already completed baseline build; its exact source and artifact receipt are verified before each focused executable is linked.

Native executions: **0**. These controls establish the portable contract correction and original provider integration. Apple app, real host, signing, and release acceptance remain with the coordinated native/integration owners.

## Reproduction

`build_core.py` builds the exact source once in a new owned output directory and refuses to overwrite an existing attempt. `run_controls.py` accepts the source, that completed build directory, the original baseline products/receipt, and a new evidence directory. It verifies that only ActionExecutor differs, then links original and corrected Core modules without rebuilding either. Optional repeated `--only` arguments select actual named controls.

The original command arrays are authoritative in the receipts. Retain failed attempts; use a new output directory for any justified future execution.
