# R03 — pin Otzaria continuation to its accepted first page

## Source preparation only

Base: ef56aa2107fa8c240929a89f9aa036d3f4750b14.
Task: 1219602829324283 (R03), related original search tasks 1219602829324347 and 1219603004720303.

The original VM previously took a new repository resource witness for every
continuation. A repository invalidation, lexical refresh or installed index
replacement between accepted pages could therefore append a different source at
the old consumed offset. The existing original repository already supplies the
publication revision (including A→B→A) and raw resource fingerprint.

The sole product change, Source/Otzaria/Search/OtzariaTextSearchViewModel.swift,
retains that original witness after first-page resultStore.apply succeeds,
before published rows/hasMore. Every continuation compares against the same
accepted witness before repository.search and before store publication.
Mismatches use the existing clear + invalidateSourceReadiness route and revoke
the original ledger; they never count as an accepted empty page. Search and
clear discard the pin. Original queries, raw consumed offsets, stable IDs,
metadata, error/retry paths, repository locks, engine and ledger remain intact.

## Ownership and provenance

Fresh 2026-12-06 20:06 UTC scan covered 49 Mac1 and 52 Mac2 registered/known
Otzaria trees. No dirty target file or active lease claimed this path. Historical
broken-alternate fixtures have no target file; their exact failures are retained.
This new isolated worktree has one owner, /root/core_search.
Upstream actual HEAD/main was pinned at 4203de5fd77beb119e5826e039be1a61325f7be0.
Its complete 711-node tree has neither this path nor Source/Otzaria. Fork path
history traces the original addition to a96cdf9839a07aae9b36eae272b53e3216940891.
The sole product file is DOWNSTREAM_OWNED; no upstream UI, SDK, repository/FFI,
installer, lockfile, project registration, ledger or sibling-owned path changes.

## Focused acceptance plan

24 fixed matched baseline/candidate cases in CASES.json are frozen before any
native invocation. Expected baseline: 16 pass, 8 fail; candidate: all 24 pass.
The fixture compiles the entire original VM with actual Apple Combine,
Foundation, original result/model/store, original locator types and page ledger.
Private task/cursor observation is appended in the same copied source file;
no original method body or visibility is rewritten.

Repository/source response scheduling, installer/index/database/profile
selection, and clipboard conversions are explicit controlled ports.
The repository's full original source is retained as a witness, not executed.
No live index, FFI, database, download or user data is used. This is new component
acceptance for the source pin, not replay or replacement of accepted engine150,
legacy updater suites, full application, iOS UI, AppGroup or TestFlight gates.

Preserve all failed commands, compilation and runtime attempts. Native execution
uses genuine Xcode27.2/Swift6.4.2 on Mac1 with its original fresh storage/RAM/peer
admission and child-only DEVELOPER_DIR. No global Xcode selection change.

Current status: PREPARED, native NOT_RUN.
