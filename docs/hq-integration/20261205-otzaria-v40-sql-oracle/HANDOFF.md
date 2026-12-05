# Current status: complete independent v40 SQL oracle

The actual run completed at **2026-12-05 21:01:29 UTC** with all7,925,185 row IDs and8,259 books verified. See [the full result and scope](full-v40/HANDOFF.md), including80 checkpoints and the unchanged original DB hash. Native engine/app qualification remains separate. The earlier source-stage and controls-stage notes below are preserved chronologically.

# Full-v40 independent SQL oracle: source preparation

This is a separate QA driver for the canonical full-v40 database. It uses the three authenticated original SQL qualification sources, keeps the original 100,000-row checkpoints and coverage checks, and reads the existing database in SQLite read-only/immutable mode. It does not load a search engine or read an index.

The first source candidate 009cc683 stopped its focused controls before opening the DB: Mac2 has zstd 1.6.0, while the admitted original Mac1 host dependency is 1.5.7. That actual failure is retained. This successor binds a private copy of the exact original 1.5.7 dylib by SHA and retains the original version gate. Its corrected focused controls and full scan are **NOT_RUN**. A later terminal receipt must report their actual outcomes. Neither these preparations nor a future standalone SQL count constitute native search, UI or TestFlight acceptance.

## Source and input closure

The base is `2251fa9af33be3d688d0ce489606dd217ffbf153`. The new driver is `Tests/HQ/search/OtzariaFullV40SQLOracle.py`. The original files are unmodified:

| Original source | SHA-256 |
| --- | --- |
| tools/hq-otzaria-full-sql-occurrence-partitions.py | `3416b43bc5bf0afea64c54f90b335b12176a9eb61d103a4037f01e55ab66c4e4` |
| tools/hq-otzaria-full-sql-occurrence-oracle.py | `492fff2382d5061fabae15ea39dae75af49800a062cb44e46c444c682faa7dcb` |
| tools/otzaria_original_sql_oracle.py | `9b1fd4d1db7433d0a60a0fa7c05d5861aca1142bd76ecb71d51b9d51fee31c9d` |

These are exactly the hashes in the accepted original v32 partitioned receipt. The first name search missed the `partitions` filename; a complete bounded tools inventory recovered it. Both the old failed attempts and the successful original v32 results remain unchanged.

The historical validation JSON is authenticated at raw SHA-256 `c74d173ab2dc64658ae595c6b1fbeea93e78aecaf24d1ee67d9b886da630da8a`. Its 5,000 grammar controls and 18,879 miniTest10 SQL rows are explicitly reported as reused evidence. They are not rerun or counted as fresh v40 tests. The new platform performs the original 18 scanner controls, 11 CR controls and two LF rejection controls before scanning. Before the full scan, 32 actual canonical v40 compressed rows qualify the private original decoder by comparing its original DDict and dictionary-byte APIs. These are reported separately from the 31 scanner controls. The full scan also retains its own original first-32 decoder check and every sampled scalar check; the two phases are not summed into a larger unique-test count.

The original d5 producer is `d5d59d1269bdf87fb0a6901cf31941726a0c699b`, base `265a14ea54f959a3e266d6e8acfa3a3b98101d68`. Its whole Hebrew normalizer is byte-identical to the qualified base; the only change in search_engine.rs is the original 42-line exact-occurrence API insertion. The ingestion code still splits documents on LF and treats CR as ordinary whitespace. Actual Git/source hashes and the reviewed delta are in SOURCE-REVIEW.json.

## Complete adaptation

SOURCE-DELTA.patch.gz contains the exact diff against the original partition runner. The executable changes are limited to:

1. The QA file's location, canonical v40 input constants (4,355,063,808 bytes, SHA `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`, 7,925,185 rows, 8,259 books), owned output path and original macOS zstd library.
2. Source qualification of the exact d5 engine and three original Python files, an authenticated reuse of the historical broad controls, and fresh execution of the unchanged focused controls on macOS.
3. Explicit reporting of old controls as reused, of fresh platform controls as fresh, and of actual producer identity.
4. An asserted read-only SQLite connection, in-memory SQLite temporary storage, and a 256 MiB output budget. The original 64 MiB SQLite cache and read-only mapping are retained.
5. The new `--upstream-checkout` source input. Original attempt naming, deadline, explicit resume, immutable source identity, and failure/checkpoint behavior remain enforced.

The exact-token grammar, normalization, dictionary decoder and scalar oracle are imported unchanged. AST review checks the original helper functions, complete row traversal/final coverage/finally block (with only v40 literal inputs and the output-budget check normalized), resume checkpoint validation and count aggregation. No native result contributes to an expected SQL count. A result is emitted only after all row IDs have been independently reread once in order and the database's SHA remains unchanged.

## Execution and capacity

Root authorized one sequential worker and at most 256 MiB of new output. No compiler, corpus copy, index extraction or iOS process is required. The original v32 scan took 2,697.859 seconds; that is a historical planning measurement, not a prediction or claim for this Mac/v40 run.

The exact database is `/Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db`. Output stays under `/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/sql-oracle`. A controlled runner creates only the owned parent directories and runs:

```text
python3.12 Tests/HQ/search/OtzariaFullV40SQLOracle.py --upstream-checkout <actual-original-d5-checkout> --validate-only
python3.12 Tests/HQ/search/OtzariaFullV40SQLOracle.py --upstream-checkout <same-checkout> --attempt v40-initial --deadline-seconds 3300
```

If the original deadline or an explicitly requested pause ends the process, completed partitions remain internal checkpoints. Resume requires the same source/validation/database identity and the original `--resume` flag. Partial results are never a publishable oracle. App/editor work retains resource priority.

## Private original dependency correction

Mac2’s global library resolves to zstd 1.6.0 (815,456 bytes; SHA-256 91b46027de259efcb7c77c3fd1c482304912d501edf360d1364c9f346bc80ad7). It is left untouched. The QA driver instead binds the actual Mac1 host dependency, libzstd.1.5.7.dylib (635,280 bytes; SHA-256 f07bd1a16d06bc648ba2111516487cb6156abacbcc14f995228fcd82fc5dc2d1), at an owned private input path. Both exact bytes and version 10507 must pass. No version gate is removed or generalized. PRIVATE-ZSTD-INPUT.json records the source Mach-O identity and dependencies. The initial error logs are retained in FAILED-CONTROLS-ATTEMPT01.json; no database was opened and no count was produced.

## Actual native controls, 2026-12-05 20:38:47 UTC

The corrected original dependency run on Scaleway Mac2 passed **31 focused original scanner controls and 32 original dictionary decoder controls on real v40 rows**. It exited0 in55.195433209 seconds (Sentinel job2198790c21ee). The current candidate source is554df25f83b5fa70bd0aaa6d905a07231a55d483; the unchanged driver SHA is91960e171ccfd830331eb90b7abf6fdac9c6b673150b4ba6ef8cb71bd2d75004. The private libzstd1.5.7 has SHA f07bd1a16d06bc648ba2111516487cb6156abacbcc14f995228fcd82fc5dc2d1 and preserves the original10507 version assertion. Global Homebrew1.6.0 was not changed.

The canonical DB SHA8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01 was freshly verified. The decoder sample digest is3f2a466738dd9be161de728247cc3788c154a3433b3b307e3c60943e6b1713b9. Python3.12.16, Unicode15.0.0 and SQLite3.54.1 were observed. The original broader5000 grammar/18879 mini rows remain explicitly reused historical controls, not new run counts. The first failed controls attempt is preserved in controls/ alongside the passing command, raw stdout/stderr, validation and exact hash manifest.

A single full-v40 readonly SQL scan was subsequently started with --attempt v40-initial --deadline-seconds3300, one Python worker and original100000-row checkpoints. **It is RUNNING; no full-v40 SQL acceptance is claimed by this controls-only handoff.** Neither search engine nor an index was loaded. The preserved admission initially mislabeled the live3GiB owner and used a1GiB margin; the explicit correction records the true foreign Hanlin3GiB + SDK1GiB + shared4GiB margin + QA256MiB, which fit the fresh capacity before traversal progressed.

The10-file direct Mac2→Mac1 packet is3331 bytes, SHA4cd2c577e56fb552738c210b888f764f8cfbbc80aa81168d0bccb5930586c97b. All9 payload records were verified after transfer. No product source, original engine, ABI, installer or original broad test was changed or replayed.
