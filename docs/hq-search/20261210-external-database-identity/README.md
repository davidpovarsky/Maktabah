# External database identity for managed Zayit packages

The original package compatibility path accepted an external database solely because its byte count matched, when it had no managed installation manifest. Different database content with the same byte count therefore inherited another database generation's package admission.

The existing service now computes the canonical checksum with the existing streaming digest helper, checks the original file observation again, checks cancellation and the captured selection/current profile, and requires the package's canonical database SHA-256. The managed manifest path is unchanged. No database, index, user content, engine, or shared SDK is rewritten.

## Executed regression evidence

The frozen baseline fd0a51372122d6f0cca06f78289330b1923a5a86 produced 7 PASS / 7 FAIL. The candidate produced 14 PASS / 0 FAIL with Swift 6 strict concurrency and no compiler diagnostics. Original cases include same-byte-count wrong content, failed storage lookup, source/profile changes during hashing, replacement at the same path, hash cancellation/read failure, correct external bytes, case-insensitive SHA representation, and the unchanged managed missing/valid/wrong-release controls.

The runner compiles the complete original validation method and original file identity struct byte-for-byte. Active selection, profile, managed storage, corpus admission, and digest transport are explicit fixture ports. File bytes and inode observations are real; the digest port invokes the host SHA-256 utility. This does not execute production CryptoKit, the complete actor/service, Tantivy, app installation, rendered UI, or a physical device. Those acceptance gates remain open.

`EVIDENCE.json` binds the complete raw source projections, binaries, results, and logs in `original-executions.tar.gz`. Failed baseline results remain retained. No historical suite was replayed.

## Operational limit

An external database without a trusted managed manifest now needs one streaming hash each time this compatibility path is invoked. The method belongs to the existing service actor, and the existing helper observes cancellation per chunk. No unverified hash cache is added. Full app latency with a multi-GB external database remains part of native acceptance. Manually imported folders that bypass this package service are a separate runtime admission path and are not certified by this fix.
