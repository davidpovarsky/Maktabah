# Immutable API source, candidate V4

V3 and its manifest e3d33e242ae472144d31f1c2a000dc33a4bba1ec4ed00dfcd89e62a730a26d2a
remain retained in ../source-api-v3. All API contracts and dependency closure in
that API.md remain unchanged.

V4 adds one pure guard at both bulk boundaries: trim the canonical key, parse the
optional book: suffix or full key as Swift Int, before any slash handling. A
nonnil result must equal the actual original book row ID. Nonnumeric and overflow
keys remain private paths. /2 is not parsed as numeric. Selected input still
requires actual original supplied, canonical and numeric roundtrips with
expectedBookId: 0. There is no per-row resolver lookup in catalog projection.

Base c908ff2c24f0b78e2317949f293da373f472e2cd. Only the two manifest product files
changed. Original Core, codec, DB, providers, models, Window and pure identity
bridge remain unchanged. The exact files here are immutable source inputs for
Menus' actual SQLite/provider consumer harness. This lane has not run controls
yet. Menus' V3 compile passed the corrected initializer and then found only a
fixture navigation-structure declaration mismatch; that separate attempt is
retained by Menus. V4 does not change any API shape.

A future source change must be retained as a new snapshot; do not silently
replace these bytes or claim this manifest is evidence of native acceptance.
