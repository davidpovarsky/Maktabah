# Original search-result location labels

The original legacy result row displayed fixed Arabic abbreviations for Page and Part. This leaf connects those two existing expressions in SearchResultRow.locationText(for:) to the existing main-catalog Page and Part resources through the String(localized:) API already used in this file.

The current catalog provides Arabic, Hebrew and Indonesian translations for these two keys. Its source language is English, which uses the existing source-key fallback; there is no explicit English localization entry for these keys. No resource value or catalog metadata changes.

## Exact scope and provenance

- Branch: otz/completion-search-result-location-labels-20261204.
- Parent: 716f5f3d506caba45b43863f62d8d4497205b6e6.
- Shared head at allocation: 7eefa1076a38641751dcd349edd8b2b66b661d72; all seven source inputs and the catalog remain identical there.
- Sole product file: Source/Features/Search/iOS/SearchResultsListView.swift.
- Maintained upstream: bismillah-100/Maktabah at 4203de5fd77beb119e5826e039be1a61325f7be0, original row file blob 1ae742e7c369a5797db7c08ed22c36d63bfbe4d5.
- Classification: UPSTREAM_OWNED original row, with existing downstream integration in the current file. The two fixed Arabic expressions originate in the upstream row. The complete current file is not byte-identical to upstream; all pre-existing divergence is retained.
- The two original expressions are the necessary resource connection points. A separate row, wrapper or parallel formatter would duplicate the existing UI to replace two private labels.

The existing Arabic digit conversion, colon, separator, spacing, page/part order and zero-value predicate stay byte-exact. This is label localization only, not a new number-formatting policy. The authoritative locationDisplayText override and existing native/backend-locator branch are unchanged. The original result identity, selection, version controls, copying, snippets, previews, paging and cancellation behavior are unchanged by the exact inverse.

The reviewed original route includes the mounted global SearchModeView, in-book search and compact share row, the original Otzaria row reference, and the saved-result producer that creates legacy items without a display override or backend locator. These callers and the model are read-only.

## Verification actually performed

SOURCE-VERIFICATION.json binds the whole before/after file, current seven source blobs, the original upstream row and catalog identity/resource values. Reversing only the two declared replacements reconstructs every byte of the current original file. The genuine PRODUCT.patch is +2/-2. Product diff-check and one whole-file Linux Swift 6.4.3 frontend syntax parse passed; stdout/stderr were empty and the owned process group was terminal. This is syntax validation, not an Apple SDK typecheck.

No new test fixture or suite, native/SwiftUI/UIKit run, rendered UI, database operation, application build or original campaign was executed. Resource hookup is verified at source level; actual locale rendering, row width, RTL and accessibility acceptance remain NOT_RUN. Historical component/native receipts remain attributed to their original whole-file inputs and do not establish current integrated acceptance after this source change.

Root allocation dee477569a6da58ca8379370540e019745be7cc6ce4bc474291a4ecd6a6ec751; own execution claim 1221187166756289. The final 851-context union and 45-context target refresh preserve all 119 inherited protected identities; 128 common refs and 527 direct Heartbeat aliases were reconciled. Raw ownership, guidance and syntax receipts remain in the worker evidence directory. Root owns normal PR/shared integration.

Rollback is the exact two-site inverse in SOURCE-VERIFICATION.json; there is no data migration, new catalog key or target dependency.
