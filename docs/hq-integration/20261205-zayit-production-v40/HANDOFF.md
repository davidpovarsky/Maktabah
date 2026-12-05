# Original Zayit native queries on production v40

**PASS**, one execution on Scaleway Mac2 at 2026-12-05 18:18:50–18:19:14 UTC, 24.767 seconds. The unmodified original FINAL01 Swift native gate ran in its existing **corpus** mode against the full prepared v40 database/index pair. All 26 checks passed; no fixture checks were replayed and no Rust/Swift binary or index was rebuilt.

## Source and binary admission

Current product source `5a207a7daabf9fe69b1fa9fc657f30819540d450` has byte-identical ZayitSearchRepository, ZayitSearchEngineBridge and ZayitSearchModels inputs to the accepted original native binary. Its Rust subtree is exactly `5a031677b37d05f6777942f9f5b4bcd8322ac047`, identical to native build source `b4dfff4b549cb4639b06fd820dd75c0c103da9f5`; no Rust-file difference exists. SOURCE-QUALIFICATION.json records these comparisons.

The unchanged original `Tests/HQ/search/ZayitRepositoryNativeTests.swift` gate has SHA-256 `5dd08954ce25c8221040ab70108108cba7ef5432de3772ad8c194859d3fa1dea`. Its original native fixture/build custody was published at `1b8a814672e84c76afc72a2b77d6e332af3db1c2`. Native host library SHA-256 remains `8d1327b63d026cd3653bc5fe448f741cc081afb1b2f9dbf4b4a3e71c2f6cd511`.

The 45,486,680-byte binary has SHA-256 `08e13d6790f2ca592484a0541c167804b547efa0d01cdd95c5ca97950dfa25ba`. It was transferred directly Mac1→Mac2 in a 12,058,105-byte packet, SHA-256 `f1fb166691337af666bc6727292cb8cf783bd04a8593fadee391637fc7cf66b3`; packet, executable and source-input hashes were checked before execution. No Google staging occurred.

## Actual production results

- The Hebrew query בראשית returned a stable total of **111,380** hits. Offsets 0, 50 and 100 each returned 50 results, with **150 distinct line IDs** across pages.
- An independent read-only SQLite query checked every returned line ID, book ID, line index, stable book key and source reference. All **150 locators and 150 references** matched the original DB exactly.
- All pages retained nonempty book titles, source references, snippets and matched terms. Book filtering returned only the selected source book.
- שלום and its pointed form שָׁלוֹם returned the same nonempty ordered IDs.
- Failed replacement configuration threw, cleared configured state and left no handle. Reopening restored the same first-page IDs.
- Cooperative cancellation before search/configure threw CancellationError and did not replace the valid engine. Eight callers received stable IDs through the original actor.
- The original read-only validation and leased-search paths closed their handles, including the missing-index failure case.

These are checks within one production native component gate, not 26 independent app tests.

## Read-only corpus and owned index locks

The DB and lexical DB are the original managed pair accepted by Library commit `81d186eb7c18049437d81f4cb8c80d8d4830a77f`. That gate already verified the full DB hash and all 74 compressed index parts and original extracted files. No redundant extraction or full integrity scan was performed.

Original Tantivy0.22.1 opens/creates lock files even for its reader. To preserve the managed pair, only its prepared index directory was cloned into this gate's private directory using `cp -cR` on APFS. The 74-file, 4,108,856,448-byte logical clone took 0.705 seconds; the observed whole-volume free-space delta was 6.62MB during concurrent activity. The original files' sizes matched and cloned inodes were independent. The native run created only `.tantivy-meta.lock` in the private clone.

The native subprocess ran with **network access denied**, and **file writes denied to both the canonical source corpus and the shared managed corpus**. After execution, all 85 managed-file inode/mtime/size/link-count records remained identical. The test output and native lock reside only in its owned runtime root. The working DB/index and this private clone are retained.

Runtime root:
`/Users/m1/validation/otz-final01-search-integration-82e3b3e5`

Shared managed corpus:
`/Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus`

## Commands and raw evidence

RESULT.json contains the exact sandbox profile and native argument array. The native call is the previously built original executable with:

```text
zayit-service-native <managed>/Otzaria/seforim.db <managed>/Otzaria/SearchResources/lexical.db <runtime>/index-owned corpus <runtime>/service.json
```

The orchestration file `run-production-original.py` records the original command, a bounded owned subprocess timeout, independent source-row verification and unchanged-source metadata. It does not implement search, alter the native assertions or write the corpus.

RAW-EVIDENCE.tar.gz is 37,589 bytes, SHA-256 `beddf4f3fe8dbe83fb61d2d7f50aa53f183f71b9e2d447082451281f13fa2531`. It retains complete service pages, command/result, source qualification, admission/copy evidence, original native build provenance and actual wrapper. EVIDENCE-MANIFEST.json lists their exact hashes. RESULT SHA-256 is `7ae6935213600e4b0b6296f0d009503bfc913aa60280db828899590dbb7bc08f`; original service report SHA-256 is `e056183c1ade033813eafc9bfe72c791b16725dbf22474ec36614bf28138f21c`.

## Limits

This closes the current-source native Zayit query/paging/source-identity gate for the prepared production v40 pair. It does not accept UIKit/SwiftUI result rendering, tapping into Reader, physical iPad behavior, signed App Groups, the separate Otzaria search engine, AI or full application/release behavior. The original gate exercises two base Hebrew terms and their stated variants; it is not the complete three-phrase physical-device scenario from the task. Cancellation is cooperative before/after synchronous native calls and does not claim native preemption. The parent task remains open for those original requirements.
