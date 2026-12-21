# Internal QA work links

Run Tools/CleanRoom/work_links.py with the CR5 queries.jsonl, catalog.json, its
trusted SHA-256 and an empty staging directory. The tool emits work-links.json
only. It pins the QA matrix, citation pairs, source batch and per-case provider
row hashes from the prior receipt. No raw seven-field provider rows or release
authorization are supplied by this projection. Production issuance remains out
of scope.

The detached Ed25519 signature covers UTF-8 maayanot.work-links.v1 followed by
one zero byte and the exact file bytes, without a newline. Only a separately
trusted host entry supplies the public key, signature, SHA-256 of those file
bytes, sourceSHA256 and enclosing catalogSHA256 and scope. Never load that
entry from the imported folder. With no companion policy and no companion file
the existing mounted reader remains unchanged.

For a fixture, run work_links_fixture.py with the original Catalog14 root,
queries.jsonl and a new disposable directory. This copies only the relevant
verified ZIPs, shrinks the catalog, recomputes its review and signs the test
inputs using separate ephemeral keys. No private key is saved. Compile
WorkLinksCheck.swift with the real SefariaEmbeddedTextAdapter, Linux reader
harness DTOs (without its main), matcher, study support, CEditionFixture,
SQLite3, OpenSSL SHA and ZIPFoundation, defining EDITION_ARCHIVE_CHECKS and
EDITION_SEARCH_CHECKS. Pass the disposable directory to the executable.
The test writes both valid and corrupt companions there. Never run it on a
live installation or on an original signed package.
