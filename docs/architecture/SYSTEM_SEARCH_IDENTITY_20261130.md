# Original Otzaria search identity correction

## Source and ownership before edits

- Isolated branch: codex/system-search-identity-20261130.
- Base: 1a555712e5a8c204ea6c7bc1edd3f2046bc39159; worktree clean.
- Actual maintained upstream HEAD/main, read with git ls-remote on 2026-11-30:
  4203de5fd77beb119e5826e039be1a61325f7be0.
- Actual merge base: a0ed0df908a6cb38bc459d4baaeb400f447b2fc4.
- No upstream sync or baseline rewrite.

| Path | Ownership and original source | Necessary change | Alternative / preservation | Verification |
| --- | --- | --- | --- | --- |
| Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift | DOWNSTREAM_OWNED; introduced by 60310c56c5ae6e26b74d49869c1a5b451dc2b06e, absent from actual upstream; before blob 1d9e6a16c9a5ca556dd9e35c62acf100c370cb74 | Normalize original search work identity through the existing original resolver, preserve numeric book and line authority, fence the original DB generation | Do not weaken ActionLibraryProjection catalog/scope checks, infer identity from titles, replace provider, or change original model/store | Original SQLite / BooksData controls and actual production projection |
| Tests/HQ/system-integration/search-identity/** | DOWNSTREAM_OWNED new component evidence | Actual original-record controls for stable path, numeric fallback, scope, unknown/wrong identity and exact line | Disposable owned SQLite only; no user corpus or replacement engine | Exact committed inputs and raw control result |
| Scripts/CI/system-search-identity-check.py | DOWNSTREAM_OWNED new focused runner | Compile unchanged original SQL/model owners and exact production identity/projection bodies | Explicit app-bootstrap boundary only; no full native runtime claim | Source hashes, compiler output and execution receipt |
| This file | DOWNSTREAM_OWNED new provenance | Record the actual source boundary and limits | Existing original contracts remain unchanged | Review with final diff |

## Observed defect and intended behavior

The original catalog owner returns the nonempty book.filePath as its work key,
falling back to book:<id> only when there is no stored path. Both original search
paths currently manufacture book:<id>, so the strict generic Action projection
rejects a valid hit or a scoped query when its catalog work uses a stored path.

The correction belongs in the existing Otzaria adapter. Resolve the actual raw
search key independently with expectedBookId: 0, check that its original record
has the declared numeric book ID, and use the record's actual backend locator.
Require the canonical work key to resolve uniquely to the same original record.
Preserve the exact original line, snippet, display reference, count and cursor.
Keep source generation checks before and after the original read/projection.

No upstream UI, original database owner, generic Action projection, catalog or
renderer is changed. Existing native R2-R5 receipts remain tied to their actual
earlier sources. Component evidence alone does not establish iOS dispatch,
full-production corpus readiness, UI acceptance, signing or TestFlight success.


## Executed verification

All nine original-record component groups passed on the actual Mac at
b01e5d425b15edc30bd9a6197654b79a33dfc729. The product file is byte-identical to
the independently reviewed 14e7d349ae7792e0825cfa55d57b312fc801cc28 source.

The controls execute the complete original SQLiteDatabase and BooksData models,
verbatim original fetchAllBooks/fetchBook/resolveBook/withDatabase/schema methods,
the new exact identity helper and the unchanged original Action projection.
The only application boundary supplies a disposable SQLite handle instead of
launching the application or selecting a user database. The actual Core package
compiled in 14.393 seconds, the component in 4.279 seconds, and all nine groups
ran in 0.347 seconds with Xcode27.0 / Swift6.4 / macOS SDK27.0.

Coverage includes the original numeric-key rejection, stable-path and numeric
fallback records, exact line preservation, canonical scoped output and original
cursor/snippet preservation, wrong or unknown book refusal, backend/line checks,
a real SQLite canonical-path collision, unchanged generic catalog/scope rejection
and retirement of the original observed database generation.

An initial test harness run built the original Core successfully but assumed
an obsolete SwiftPM intermediate directory. The test-only b01 follow-up uses
the original SwiftPM --show-bin-path and the actual module/object product.
The earlier harness failure is retained; it caused no product or predicate edit.
The exact successful source, extraction hashes, compiler/run logs, all check
results and prior diagnostic have been verified after transfer to Windows.

No Tantivy/RPC engine, installed production corpus, iOS app/extension host,
OS dispatch, signing or TestFlight execution is claimed by this component proof.
Full native product and OS acceptance remain in their separately owned phases.
The narrow product correction can be rolled back independently by reverting
14e7d349; no persistent database, catalog or stored identity was rewritten.
