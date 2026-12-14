# Zayit: source review of 48 skipped JVM integration cases

Disposition: SOURCE_REVIEW_COMPLETE_CORPUS_ACCEPTANCE_DEPENDENCY

Completed readback at 2026-12-14T21:34:58.158056+00:00. App 6f82546ad71828c91cb900f7fb3ef7fd416a7e3d; SeforimLibrary 1e503013039fe96e21b122aa7930a1a5a7d0b1f5.

All 48 named cases are real-data integration tests stopped by their original runtime JUnit assumptions. Every original HTML skip exception and source frame was read and matched to the pinned source. No Ignore/Disabled annotation or removed search API was found. No product defect is demonstrated; the 48 remain unexecuted corpus acceptance.

## Original CI evidence

Run49381300104 attempt2, test job151995898333, artifact16806332564. The existing 305,342-byte ZIP was rehashed to b5182cfc842353cb1b7217f286560e62ad0e300707b52a9955f7c4f9398826de. It contains177 members; this review read59 (root summary,10 class indexes and48 skip-case pages). All95 class rows sum to1023 tests,0 failures and48 skipped;975 are executed passes. This was a read of retained HTML, not a new test run.

All48 exceptions are org.junit.AssumptionViolatedException. Their original method names and source guard frames match the pinned source. Search stdout explicitly records the two original data locations and working directory /home/runner/work/Zayit/Zayit/SeforimApp.

## Seven classes

| Class | Skipped | Original exception reason and gate |
| --- | ---: | --- |
| CatalogAccessTest | 7 | org.junit.AssumptionViolatedException: E2E catalog fixture not available (SeforimLibrary/build/{catalog.pb,seforim.db}); CatalogAccessTest.requireAccess(CatalogAccessTest.kt:39) |
| CopyWithSourceE2ETest | 11 | org.junit.AssumptionViolatedException: E2E data not available (SeforimLibrary/build/{seforim.db,catalog.pb}); CopyWithSourceE2ETest.skipIfNoData(CopyWithSourceE2ETest.kt:74) |
| CommentatorGroupingIntegrationTest | 6 | org.junit.AssumptionViolatedException: Generated DB not available; CommentatorGroupingIntegrationTest.skipIfNoDb(CommentatorGroupingIntegrationTest.kt:73) |
| BuildSearchTreeUseCaseTest | 4 | org.junit.AssumptionViolatedException: Test data not available; SearchIntegrationTestBase.skipIfNoIndex(SearchIntegrationTestBase.kt:107) |
| CategoryNavigationUseCaseTest | 9 | org.junit.AssumptionViolatedException: Test data not available; SearchIntegrationTestBase.skipIfNoIndex(SearchIntegrationTestBase.kt:107) |
| GetBreadcrumbPiecesUseCaseTest | 3 | org.junit.AssumptionViolatedException: Test data not available; SearchIntegrationTestBase.skipIfNoIndex(SearchIntegrationTestBase.kt:107) |
| SearchTocUseCaseTest | 8 | org.junit.AssumptionViolatedException: Test data not available; SearchIntegrationTestBase.skipIfNoIndex(SearchIntegrationTestBase.kt:107) |

Total:7 +11 +6 +4 +9 +3 +8 =48. No Ignore/Disabled annotation occurs in these seven classes.

## Required fixtures and scope

### CatalogAccessTest

requireAccess(), lines 38-44: JUnit Assume.assumeTrue(access != null). setup lines 25-36 requires both catalog.pb and seforim.db at one of two original relative paths.

A decodable PrecomputedCatalog next to the matching database, with canonical CatalogPresets category/book IDs.

Bavli/Yerushalmi display titles, Mishneh Torah/Shulchan Aruch exclusions, ancestor-prefix stripping, Tur title and unknown IDs.

CatalogLoader returns null for an absent or undecodable catalog; source alone does not distinguish these failures. The ancestor-prefix case also returns early if the Torah title/books are absent.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/core/catalog/CatalogAccessTest.kt
SHA-256: 532d2c8fd93f61f26915be7d38c103cc72a23e0917ffd656f5a3b96036a87e6e

### CopyWithSourceE2ETest

skipIfNoData(), lines 72-79: JUnit Assume if repository or categoriesById is null. setup lines 39-62 requires seforim.db plus catalog.pb.

Matching real Book/Line/category corpus, Hebrew heRef values, Tanakh/Talmud/Halakha roots and suitable multi-line samples; stress case requires at least 100 sampled books, capped at 12 per root.

Root parent walk, citation rules and ranges, Talmud in-page trimming, fallback reference/title, identical references, and cross-root payload invariants.

Several missing-sample branches return normally without reaching the final assertions. These are not the 11 reported JUnit skips and cannot be counted as exercised scenarios merely because a partial corpus passes.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/core/CopyWithSourceE2ETest.kt
SHA-256: d5e7f73debbf321a87f32a468d5122d4a24098ce767d2d58085a7c4a2c2abfe2

### CommentatorGroupingIntegrationTest

skipIfNoDb(), lines 71-75: JUnit Assume if repository is null. setup returns when neither original seforim.db path exists.

Canonical generated database: Bereshit book 1 / line 3; Berakhot book 103 / line 28957; commentary links, category hierarchy and expected editorial metadata.

Tanakh/Talmud Rishonim, canonical ordering, collapsed Targum/Midrash groups, editorial rank and cross-corpus exclusions.

An existing but incompatible database does not become a silent missing-file skip: buildUseCase errors if the book is absent. Some optional group comparisons remain conditional. Cross-corpus assertions also depend on producer generation of COMMENTARY versus RELATED links.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/features/bookcontent/usecases/CommentatorGroupingIntegrationTest.kt
SHA-256: 5cb73646325d0ca670e05df7381fc69d3f6cb00e8ed438549b6667d0efb1a23a

### BuildSearchTreeUseCaseTest

Every case begins with skipIfNoIndex() inherited from SearchIntegrationTestBase.

Both seforim.db and seforim.db.lucene at the same original base directory; real hits/facets for the Hebrew query בראשית.

Empty input, hit-derived tree counts, facet-derived tree and category ordering.

Even the empty-input control uses the real-data gate. Null/empty hits and insufficient facets cause normal early returns after admission.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/features/search/domain/BuildSearchTreeUseCaseTest.kt
SHA-256: a67373d03071f029ebfdca906b1e0fda6575a0d7d62546ffc84eb0fb21248e81

### CategoryNavigationUseCaseTest

Every case begins with inherited skipIfNoIndex().

Same SQLite/Lucene pair, category hierarchy and books; only one case actually uses a search session to choose a book.

Paths, category lookup, descendants, cache reuse/invalidation and nonexistent category behavior.

The shared fixture overgates repository-only cases. This is an existing test-fixture dependency, not evidence of a production search requirement or product failure. Missing sample categories also permit normal early return.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/features/search/domain/CategoryNavigationUseCaseTest.kt
SHA-256: 353e696a87ab266ea3d83766e10dc40975c9b4aa141bd9ccc8d76f38d829ca5b

### GetBreadcrumbPiecesUseCaseTest

Every case begins with inherited skipIfNoIndex().

Same SQLite/Lucene pair; matching hits, book/category/TOC data and at least two hits from one book for the cache scenario.

Book/category/TOC breadcrumb projection, cache use and an invalid-book result.

Insufficient matching hits or books may return before the assertions. The invalid-result control also inherits the real-data gate.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/features/search/domain/GetBreadcrumbPiecesUseCaseTest.kt
SHA-256: 834583d7c23670d7445477911df6dc6a33732564c825a1017b9a1e29a4fa0e54

### SearchTocUseCaseTest

Every case begins with inherited skipIfNoIndex().

Same SQLite/Lucene pair, a matching hit book and TOC/line mappings.

TOC tree, nonexistent book, index caching and mappings, subtree lines, ancestor counts and cache invalidation.

Only this class's 8 cases are part of 48. The same file also declares TocLineIndexTest with 8 synthetic cases and no real-corpus guard. A missing search result/TOC may return normally within admitted integration cases.

Source: /mnt/development/projects/zayit-ariel-v5-dependencies-7f1757a3/SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/features/search/domain/SearchTocUseCaseTest.kt
SHA-256: ff277a50e9d84a266f0689f9b245ed499c5624f27171457d043f4f41dc0ef73b

## Shared search fixture

SeforimApp/src/jvmTest/kotlin/io/github/kdroidfilter/seforimapp/features/search/domain/SearchIntegrationTestBase.kt
SHA-256: 5951de9f86ebafea7231f62d2a0304815a7859bf52e55b1df9454e986c55152d

34-54 find both paths; 68-85 admission and original LuceneSearchEngine/JdbcSqliteDriver/SeforimRepository construction; 103-108 JUnit assumption.

It checks both seforim.db and seforim.db.lucene under SeforimLibrary/build or ../SeforimLibrary/build. Its lazy resolvedPaths is reused for the process. All24 search cases explicitly call this guard before their product assertion.

## Producer/API inspection

- The producer gitlink is 1e503013039fe96e21b122aa7930a1a5a7d0b1f5. The local submodule is empty; producer files were read at that exact revision through the original GitHub connector, saved separately, and each UTF-8 body was checked against its original Git blob SHA and size.
- LuceneSearchEngine(indexDir, optional snippetProvider/analyzer/dictionaryPath) exists and implements the original SearchEngine. openSession and computeFacets signatures used by the tests are present. The fixture is a JVM Lucene/SQLDelight path, not a Tantivy/native test.
- LuceneSearchEngine opens DirectoryReader on use. An invalid existing index would produce a runtime error rather than the missing-path assumption. lexical.db is optional: absent or invalid dictionary continues without expansions, so it does not cause these skips.
- CatalogLoader.loadCatalog reads catalog.pb beside the supplied DB and returns null for missing/undecodable content. The catalogue suites require decodability as well as path presence.
- The original CI test job checks out submodules, sets up Nucleus and invokes jvmTest/Kover. It contains no explicit real-corpus restore/generation step. Generated build outputs are not the source submodule checkout.
- No demonstrated mismatch was found between the inspected app use cases and their relevant original fixture/producer contracts. This source inspection is not execution acceptance of the 48 cases.

## Separate existing controls

- Original HTML confirms CopyWithSourceTest 21/21 passed, 0 skipped; these synthetic controls do not replace real-data CopyWithSourceE2E coverage.
- Original HTML confirms TocLineIndexTest 8/8 passed, 0 skipped, separately from the 8 skipped SearchTocUseCaseTest cases in the same Kotlin file.
- Original HTML confirms CommentariesUseCaseReapplyTest 12/12 passed, 0 skipped; its source explicitly limits these cases to state management rather than actual repository/grouping acceptance.

## Disposition and limits

- Original Gradle HTML independently confirms 1023 total / 975 executed passes / 48 skipped / 0 failures across 95 classes. All 48 skip records are assumptions, not normal early returns. This readback created no new test execution.
- Classify the 48 as dependency/acceptance for a qualified generated corpus: matched database, catalogue, Lucene index, canonical IDs, commentary relationships and scenario availability.
- No new independent product edit is justified solely by these skips. Do not remove assumptions, change Ignore settings, fabricate a corpus, or run tests to inflate the count.
- If an existing corpus acceptance task resumes, preserve these original assertions and record exact corpus/index/schema digests plus the scenarios actually reached. Source early returns require qualification; directory presence alone is not scenario acceptance.
- No tests, compiler, native job, product patch, checkout, submodule initialization, corpus generation, repository/CI mutation or Ignore change was performed. Only review artifacts and the scoped Heartbeat state changed. The unrelated untracked PRODUCT.diff was preserved.

All48 reported skips were positively traced to assumptions. The additional early-return branches are source-level conditional coverage, not evidence that those branches ran in this CI attempt and not an automatic new product-fix task.

Exact source/test names, Git blob IDs, SHA-256 values, original skip frames and all59 HTML member hashes are in SOURCE-MANIFEST.json, REVIEW.json and CI-HTML-READBACK.json. Producer source snapshots are byte-exact to their GitHub blobs. SOURCE-ONLY-README.md/REVIEW.json preserve the earlier phase before the CI artifact was supplied.
