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
