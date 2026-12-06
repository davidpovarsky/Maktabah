## Guard-only fixture correction

Native03 compiled both source variants and executed the unchanged14-case pair: directory-only eacd5ad3 produced6PASS/8expected missing-retryFAIL; combined97289b88 produced14PASS/0FAIL with119 assertions. Overall RESULT remained FAIL because the separate directory guard source called DispatchSemaphore.wait from async Task closures, rejected by strict Swift6 before any of those4 guards ran.

This continuation changes only that fixture start barrier to the already-declared async Signal actor. The four guard predicates and both concurrent original file writes are unchanged. No production change and no14-case replay. run_directory_guards.py verifies exact prior receipt SHA, source hashes, full generated pair bytes and actual outcomes before compiling/running only the four previously unexecuted guards.

Original failed RESULT a91a3a76bbf38e7436e445d3ae3a9dccbc6fb57099bb49eba43c64bd23d66e9c and compiler stderr remain immutable.
