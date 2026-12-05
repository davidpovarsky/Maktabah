# Full-v40 independent SQL oracle: source preparation

This is a separate QA driver for the canonical full-v40 database. It uses the three authenticated original SQL qualification sources, keeps the original 100,000-row checkpoints and coverage checks, and reads the existing database in SQLite read-only/immutable mode. It does not load a search engine or read an index.

At this source commit the focused macOS controls and full scan are **NOT_RUN**. A later terminal receipt must report their actual outcomes. Neither these preparations nor a future standalone SQL count constitute native search, UI or TestFlight acceptance.

## Source and input closure

The base is `2251fa9af33be3d688d0ce489606dd217ffbf153`. The new driver is `Tests/HQ/search/OtzariaFullV40SQLOracle.py`. The original files are unmodified:

| Original source | SHA-256 |
| --- | --- |
| tools/hq-otzaria-full-sql-occurrence-partitions.py | `3416b43bc5bf0afea64c54f90b335b12176a9eb61d103a4037f01e55ab66c4e4` |
| tools/hq-otzaria-full-sql-occurrence-oracle.py | `492fff2382d5061fabae15ea39dae75af49800a062cb44e46c444c682faa7dcb` |
| tools/otzaria_original_sql_oracle.py | `9b1fd4d1db7433d0a60a0fa7c05d5861aca1142bd76ecb71d51b9d51fee31c9d` |

These are exactly the hashes in the accepted original v32 partitioned receipt. The first name search missed the `partitions` filename; a complete bounded tools inventory recovered it. Both the old failed attempts and the successful original v32 results remain unchanged.

The historical validation JSON is authenticated at raw SHA-256 `c74d173ab2dc64658ae595c6b1fbeea93e78aecaf24d1ee67d9b886da630da8a`. Its 5,000 grammar controls and 18,879 miniTest10 SQL rows are explicitly reported as reused evidence. They are not rerun or counted as fresh v40 tests. The new platform performs the original 18 scanner controls, 11 CR controls and two LF rejection controls before scanning. The actual new v40 scan retains the decoder's first 32 dictionary byte-parity checks and all original sampled scalar checks.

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
