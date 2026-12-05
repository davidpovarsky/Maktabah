# Complete independent v40 SQL oracle

## Actual result

The single readonly run on Scaleway Mac2 finished at **2026-12-05 21:01:29 UTC**, exit 0, with original status:

`COMPLETE_INDEPENDENT_SQL_ORACLE_NOT_ENGINE_QUALIFICATION`

It scanned **all 7,925,185 original row IDs across 8,259 books**, verified each row ID exactly once, and completed **80 checkpoints**. The original runner reported **919.421 seconds**; the enclosing supervisor measured 919.653 seconds. The database SHA-256 before and after was unchanged:

`8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`

| Original query | Occurrences | Matching live documents | Line/multiplicity SHA-256 |
| --- | ---: | ---: | --- |
| בראשית | 148,854 | 107,914 | `cbe98c3a4c01a1b7ba790d1bba1959774621e74f1b902dcff02e98c48019d74e` |
| אברהם | 182,166 | 117,583 | `f5c5453f1358b398fb7bfea47e06099381185cadbdb242eba4f018307153891d` |

The raw partition records retain exact matching line IDs and multiplicities. No old v32 count was substituted for these newly measured v40 counts.

## Source and meaningful checks

The executed QA source was `554df25f83b5fa70bd0aaa6d905a07231a55d483`, driver SHA-256 `91960e171ccfd830331eb90b7abf6fdac9c6b673150b4ba6ef8cb71bd2d75004`. The separate source review preserves the narrow v32-to-v40 input adaptation of the original partition runner; no production source, engine, ABI or installer was changed.

The original producer checkout was `d5d59d1269bdf87fb0a6901cf31941726a0c699b`. Its original Hebrew query implementation and ingestion normalization were source-qualified before the run. Both producer leaf hashes, all four Python source hashes, and the private original zstd hash were checked again after completion and remained identical.

The actual full traversal performed **1,250 scalar parity checks** and **1,007 normalization cross-checks**, including **7 rows containing 37 carriage returns**. LF rejection and coverage assertions remained in the original runner. All 80 stored partition hashes were verified after completion.

The prior fresh platform phase passed **31 original scanner/CR/LF controls** and **32 dictionary decoder controls on actual v40 data**. The full runner also retained its original dictionary byte-parity checks; repeated checks are not counted as distinct new cases. The historical 5,000 grammar controls and 18,879 mini SQL rows remain explicitly reused, source-qualified historical evidence rather than new executions.

The exact original zstd 1.5.7 dependency was loaded privately, SHA-256 `f07bd1a16d06bc648ba2111516487cb6156abacbcc14f995228fcd82fc5dc2d1`, preserving the original version pin 10507. Global Homebrew 1.6.0 was unchanged. The failed first controls attempt remains preserved alongside the successful controls; it stopped before opening the DB.

## Scope and resource use

The connection used readonly/immutable SQLite with query-only assertions. No search engine or index was loaded, and the database was not downloaded, copied or mutated. The observed readonly SQLite mapping was 2,147,418,112 bytes. One Python worker ran sequentially; its peak RSS was **728,170,496 bytes**. The **256 MiB limit was the disk-output budget**, not a claim of a 256 MiB RAM cap.

The total SQL output was **10,005,259 bytes**. The worker exited, its actual OS lock was released, and its remaining 256 MiB growth reservation was released. No wrapper or synthetic managed-build lease was attached retrospectively.

The supervisor's raw `driverPassed: null` remains unchanged because the original RESULT has an explicit status and no `passed` boolean. Actual completion is established by that original complete status, exit 0, full-row coverage, unchanged DB hash and verified checkpoint hashes.

**This is independent full-v40 SQL evidence.** Qualification of the native Otzaria search engine against the original production index and these counts is a separate required step. Application UI, SDK integration, signing and release acceptance are outside this result.

## Reproducible command and custody

```text
/opt/homebrew/bin/python3.12 -u /Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/sql-oracle-inputs/source-attempt02/Tests/HQ/search/OtzariaFullV40SQLOracle.py --upstream-checkout /Users/m1/builds/otz-integration-release-82e3b3e5/source/Vendor/OtzariaSearchEngine/Checkout/otzaria_search_engine --attempt v40-initial --deadline-seconds 3300
```

RESULT.json is 10,904 bytes, SHA-256 `65eb5ae96ed98119afa886dc9eaf640e14d9a5450ceda80e0bf5e7b59d68a2a3`.

RAW-EVIDENCE.tar.gz is **850,933 bytes**, SHA-256 `bfc15f9a7fe1dcc9477eebfa75f442dae378e853bef6410484d87e8eb8a3e074`. Its **97 regular members / 10,107,875 raw bytes** include all 80 partitions, original start/progress/result records, original source files, platform validation, exact command, supervisor, stdout/stderr and source-after review. The 96 payload hashes were verified after direct Mac2-to-Mac1 transfer. There is no database, index or credential payload.
