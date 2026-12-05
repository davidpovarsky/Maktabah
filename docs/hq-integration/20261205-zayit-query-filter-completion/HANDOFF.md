# Production Zayit: completion of three Hebrew query/filter pairs

**PASS — native component.** Four bounded native calls on Scaleway Mac2 at 2026-12-05 18:47:11–18:47:12 UTC completed the combinations missing from the existing original FINAL01 corpus gate. The accepted attempt exited 0 in **1.332 seconds**. Together with commit 93987c3ef18be0e924a6c1a14cbef93349183a82 (בראשית with and without a source-book filter), this establishes current-source native evidence for three distinct known Hebrew terms with and without the original book filter.

## Actual result

| Query | Scope | Total | Returned | Selected book |
| --- | --- | ---: | ---: | ---: |
| משה | Unfiltered | 253,590 | 50 | 3692 |
| משה | Book 3692 | 157 | 50 | 3692 |
| שלום | Unfiltered | 107,255 | 50 | 5990 |
| שלום | Book 5990 | 1,276 | 50 | 5990 |

Each page had unique line IDs and nonempty original reference, stable book key, snippet and matched-term metadata. An independent read-only SQLite lookup verified **all 200 returned locators and references**: line ID, book ID, line index, stable book key and reference. The source projection uses the original helper's schema-aware fallback: this v40 book table has no optional filePath column, so the stable key is 'book:' || b.id; reference is COALESCE(l.heRef, '').

The prior 26-check production run remains the evidence for offsets 0/50/100 with 150 distinct IDs, pointed Hebrew equivalence, configuration failure/recovery, cooperative cancellation and concurrent actor callers. That accepted gate was not replayed.

## Inputs and execution

Product input remains 5a207a7daabf9fe69b1fa9fc657f30819540d450; this handoff changes only a focused test and documentation. The original repository, bridge and models have the same byte hashes recorded in COMPILE.json and the earlier SOURCE-QUALIFICATION.json. Original Rust subtree remains 5a031677b37d05f6777942f9f5b4bcd8322ac047.

The focused Tests/HQ/search/ZayitProductionQueryAcceptance.swift calls the original ZayitSearchRepository; it does not implement a search engine. It was compiled on Mac1 in 3.862 seconds with the already accepted original native library, SHA-256 8d1327b63d026cd3653bc5fe448f741cc081afb1b2f9dbf4b4a3e71c2f6cd511. No Rust library or index was rebuilt. The 45,447,064-byte executable SHA-256 is 8cb1cb66242e66b1d5b5e4c424b3f3cfbc562cfa9e537e0aabcd5cfa6665e282.

The original full v40 DB and lexical DB were reused from the accepted Library managed corpus. The previously qualified private APFS-cloned Zayit index was reused. The subprocess sandbox denied network access and file writes to both canonical and managed corpora; source metadata remained unchanged. RESULT.json retains the exact command, sandbox profile, timestamps, exit code and source verification. Runtime root:

/Users/m1/validation/otz-final01-search-integration-82e3b3e5/query-filter-completion

Direct Mac1→Mac2 transfer verified the executable packet: 12,036,280 bytes, SHA-256 90147ae24ae2d6b1915474c51f1e512ed73cf2ccd6fc405fd7653cc262470ed9. No Google staging occurred.

## First verifier failure retained

The first native call produced its PASS report, but its independent Python verifier incorrectly assumed the optional book.filePath column. That wrapper failed with sqlite3.OperationalError: no such column: b.filePath; its native terminal exit was not retained and is recorded as null, not inferred.

VERIFIER-FAILURE.json and both original raw files are preserved. The verifier was corrected to the original PRAGMA-selected projection. Only the four missing calls were rerun to retain a complete terminal receipt and independent SQLite verification. Both attempts produced byte-identical native JSON pages. These are **four accepted cases**, not eight independent tests, and no product correction was needed.

## Durable evidence and limits

RAW-EVIDENCE.tar.gz is **80,956 bytes**, SHA-256 e27403793b27c6f159005ded76badffca050df858799a08d5b243fccb3fadb26. It retains the first verifier failure, both complete native query outputs/logs, accepted attempt02 result, exact test source and compile receipt. EVIDENCE-MANIFEST.json was verified after direct Mac2→Mac1 transfer. Accepted RESULT.json SHA-256 is 8fe740e1a3f43070791a70e09ec89c8e4c070bd6a8a4460820bea1f4b7d5787f.

This closes the missing native three-query/filter combinations for Asana task 1220539465608963. It does not accept result rendering, source opening in Reader, physical iPad behavior, the separate Otzaria search engine, signed app integration or TestFlight. Those parent requirements remain open. No product Source/Vendor file, ABI, Rust dependency, installed framework or shared corpus changed.
