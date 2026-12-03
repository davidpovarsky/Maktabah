# Original annotation first-save acceptance fixture

## Source adoption

This change adopts exactly `Maktabah-iOSNativeTests/AnnotationFirstSaveAcceptanceTests.swift` from the original Unified Documents donor `c695897f9975adee3a64f6e7684f377283e06c02` onto the supplied OTZ source base `5c17c418c945246506dd87448badd5514088917b`. It is a one-file fixture adoption, not a merge of the donor branch. The donor's parent is `657fa4b701243d0a92de552622fc18b286eb0fe0`; its fixture is byte-identical to the current OTZ beforeimage.

| Fixture | Bytes | SHA-256 | Git blob |
| --- | ---: | --- | --- |
| Current / donor parent | 19,466 | df816d07391a1300374956352d8753338f9118acabf65c977f2e09a5deb4f197 | 299725176e7296661ae8a73febaf13f48fefdd17 |
| Exact donor postimage | 19,964 | 81c05c83d08884a56e1371d2bc2df5c3ace543abc4b06e1ee23ccf8deadc478b | 88ed4a62eb7da23e221b8b897ca4b65ba6f59401 |

## Why the fixture changes

The original ledger validates its schema before writing. Adding triggers to inject test faults changes that schema and can stop a test before the intended persistence or lifetime boundary. The donor uses connection-scoped SQLite callbacks instead: an authorizer denies the real version-row INSERT, and an update hook retires the fixture owner during that INSERT. The assertions confirm the denial happened, reject a schema-mismatch substitute for the intended failure, and retain the rollback, receipt, retry and retired-owner checks. Both callbacks are removed within the fixture lifetime.

The affected selectors are `testFailedRichCommitRollsBackRowTagsPendingAndHistoryThenSameOperationCanRetry` and `testOwnerRetirementBeforeAndDuringFirstSaveLeavesNoPartialAnnotation`. No production persistence, schema, ownership or locking code is changed, and no acceptance predicate is relaxed.

## Scope and evidence limits

The source integration comprises this exact original fixture, this handoff, and an append-only project-board entry. The original source55 commit mechanism authenticates the current base, preimages and postimages, preserves observed regular Git modes, retains the existing modified `Vendor/HanlinSDK` working state, and permits only this exact native-test path to change. Source, Vendor, project and UI-test trees remain protected.

This packet performs no tests, compiler, SDK preparation, installation, source rebind or publication. Root's separate source qualification is required before the commit controller can run. Donor-reported macOS results are not current App or native acceptance. These two cases are outside the reviewed Native116 58/58 source map; its counts and historical results are unchanged. Genuine current-source execution and the existing source/build/native gates remain separate obligations of their original owners.
