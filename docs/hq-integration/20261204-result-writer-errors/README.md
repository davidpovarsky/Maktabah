# Original saved-results error messages

The mounted iOS saved-results form stored two English error sentences in a String that it displayed directly. This leaf connects those two existing catch-message assignments to the existing main-catalog resources `errorCreateFolderTitle` and `errorSaveResultTitle`, using the same `NSLocalizedString` convention as the original macOS companion.

The existing resources contain English, Hebrew, Arabic and Indonesian values. Their generic error wording covers the errors caught here. The separate description resources describe duplicate names and would incorrectly narrow other caught failures, so this leaf does not use them.

## Exact scope and provenance

- Branch: `otz/completion-result-writer-errors-20261204`.
- Parent: `a29da3080481e69fc6c7bb2890355d22f578e06c`.
- Sole product file: `Source/Features/Bookmarks/iOS/iOSResultWriterView.swift`.
- Maintained upstream: `bismillah-100/Maktabah` at `4203de5fd77beb119e5826e039be1a61325f7be0`. The complete original writer is byte-identical to that upstream file, blob `4d5f9f9821d85af239bcba6f5be32eda9da5fe1a`.
- Classification: UPSTREAM_OWNED. Two original catch assignments are the narrow resource connection points. A separate form/wrapper would duplicate original UI merely to replace these private strings. No parallel behavior is introduced.
- The actual `SearchModeView` sheet mounts this writer. The original success-only dismissal, failure alert, form state, folder/result calls, menu, native adapter, catalog and storage source remain byte-exact.

## Verification actually performed

`SOURCE-VERIFICATION.json` binds the complete before/after source, two-site inverse, current catalog identity and existing four-locale resource values. Reversing only the two declared assignments reconstructs the entire original file. The recorded `PRODUCT.patch` is the actual zero-context Git diff, +2/-2. Product diff-check and the one whole-file Linux Swift 6.4.3 frontend syntax parse passed; stdout/stderr were empty and the owned process group was terminal. This is a syntax check, not an Apple SDK typecheck.

No new test suite, native/SwiftUI/UIKit run, UI rendering, storage operation, application build or original campaign was executed. The lookup resources are verified at source level; displayed locale/UI acceptance remains NOT_RUN. Earlier native evidence remains attributed to its original complete input files, not to this new writer identity.

Root allocation `d668aa7fc0c54c4af619d8c4ad558be95c495be2cd7308b1056cf955123b3a58`; own Asana claim `1221186203403424`. The completed 837-context intake and final 34-context refresh preserve all 119 previously protected identities. The proposal, raw ownership metadata and compiler receipt are retained in the worker evidence directory. Root owns the ordinary PR/shared integration.

Rollback is the exact two-site inverse in `SOURCE-VERIFICATION.json`; no data migration or new resource is involved.
