# Original public identity witness — 2026-12-02

## Scope and source

This is the independent NativeTests exporter repair on
efccd32cbbb87e993f7e7d5d81ea61a7549016d2. The only existing file changed is
Maktabah-iOSNativeTests/SystemIntegrationRuntimeInputTests.swift.

Preimage SHA256:
3c7b9d1ce60d8e3e261b010ea5b7621b1a5db14f7c48668fc8c02a3fc46ce3db

Candidate SHA256:
7f14b1783b4a709a8bbcbb76ac0f2883a061694aa7758e085491ff76c2d63188

Candidate diff SHA256:
577a46b454bd0a12b42580d893cdce15574b1a0a970b06752208a70c1ed612af

No Core contract, public route codec, provider, mapper, Window, editor, storage,
UI runtime support, acceptance selector, runtime policy or project target changed
in this branch. Integration must preserve peers' changes and intake this one-file
delta against its matching preimage. The root owns publication and native work.

## Why the original witness failed

The original application catalog uses the database book's private backendLocator
(filePath when present). The original Otzaria mapper emits book:<id> for section,
segment and adjacent locators. The original public ActionCore contract accepts
exact numeric book:<id>; its public route codec rejects private file paths.

The preceding exporter sent the private TOC focus to the strict numeric section
Window, and later compared a private canonical reference against a numeric raw
source segment. The corrected exporter proves the alias relationship through the
original database owner and publishes the existing numeric public identity.

Every distinct supplied key is resolved with expectedBookId:0. The actual returned
private root is resolved again, and book:<actual returned id> is independently
resolved once more. All returned IDs and private roots must agree. Positive
expected-ID fallback is never used to prove an arbitrary alias.

The original source fence is captured before the first catalog read. It retains
the actual selection observation, profile, database path and generation, plus
the coordinator generation/backend/transition state. The selection URL must
initially match the bridge database path. Reads and cached proofs recheck that
same fence and cancellation.

## Public/raw contract

CONTRACT.json records the exact eleven-field proof row. The private canonical
root stays in raw evidence; numericRoundTripRoot is the *original returned
private root*, not a fabricated numeric locator.

Public source.workKey and catalog/TOC/reference/related/read expectations use
book:<id>. originalWork, catalogWindow, originalTOC, original normalized/provider
inputs, relationships and sections remain the actual unmodified observations.

The proof cache admits at most six distinct supplied keys: two actual catalog
window keys (including the selected work), the selected numeric source key, and
at most three original numeric related targets. TOC keys must equal the original
selected catalog key. All raw Otzaria section/segment/adjacent keys must equal the
proved numeric public book, with nonnegative legacyLine positions. Duplicate
segment locators are refused. A public book cannot acquire two private roots,
and a private root cannot identify two public books.

For an Otzaria work root, the exporter calls the original coordinator.section at
the raw requested root, retains the returned section unchanged, and takes its
actual section.locator as rawResolved, including a genuine line zero. It never
substitutes a TOC entry, a fabricated line1, or a candidate facade. Non-root
positions remain exact. Other engines retain original navigation resolution;
their actual queried navigation arrays are retained.

The genuine native fixture prerequisites still require at least two distinct
actual catalog books, a nonempty original TOC, and nonempty original relationships.
No missing-TOC substitute was introduced.

The compact witness still observes the original display owner's source mode,
runs the original presentation and directional projection, and binds the exact
bounded raw segment. LibraryTextSegment.sourceText is the original computed alias
of encoded primaryText. Raw, presented and projected bytes keep their separate
digests.

## Executed controls

The decisive run is Sentinel job job_c8fe5563b86c, started
2026-12-02T01:04:02.933154+00:00 and finished
2026-12-02T01:04:20.351998+00:00, exit0, output_truncated=false.

- Original complete exporter body: compiled, 28/33 controls.
- Candidate complete exporter body: compiled, 33/33 controls.
- Five original positive journeys failed invalidLocator; the same five passed
  with the candidate.
- All four SQLite fixture files were opened read-only and retained identical
  file hashes before and after the run.
- Whole NativeTests source syntax passed separately at 01:02:00 UTC.
- Apple/native executions: zero.

ORIGINAL-CONTROLS.json binds the exact source, extracted method, generated program,
compiler commands, logs and fixture database hashes. CONTROL-JOBS.json retains
the real terminal job records. SOURCE-MANIFEST.json binds all original inputs.

The controls compile the complete actual readActionInputs body and execute the
original SQLiteDatabase, schema projection, withDatabase, fetchBook and
resolveBook functions against isolated SQLite fixtures. They also execute the
original mapper, Window, source/plain-text presentation and directional
projection. Provider and UI/source-owner objects are explicit portable doubles;
BooksData's cosmetic text helpers are explicit boundaries. SHA256 uses the
installed Linux sha256sum implementation because this portable harness does not
supply Apple CryptoKit.

These controls qualify the scoped source logic. They do not qualify the production
database contents, full application target, Apple frameworks, native scene
lifetimes or any OS extension/Shortcuts journey.

The first attempt (job_17133fd24dbe) stopped during compilation because the initial
test extractor counted a literal brace in an original comment. Both compiler
diagnostics, the initial driver/fixture and its result remain in the retained
controls-attempt-01 directory. The extractor was corrected to skip Swift comments
and strings; source and behavioral assertions were not weakened. No behavior
test ran in that first attempt.

## Portable producer/consumer sample

PORTABLE-EXPORT.json was emitted by the compiled candidate body using the actual
read-only fixture database. It contains the maximum six proof rows, two private
catalog paths, numeric public outputs and a true zero-start section. It is marked
portableFixtureOnly=true and nativeExecutions=0. It is suitable for a separate
policy schema check; it is never a native execution receipt.

The initial extra portable sample (PORTABLE-EXPORT-INITIAL.json, fc7e71c2...)
encoded its top-level catalog a second time. JSONEncoder key order differed from
the digest already passed into the actual witness, so the root's separate policy
consumer correctly rejected that sample. The production exporter already stores
one digest and passes it through at source lines160/164/457; its bytes did not
change. Only the fixture wrapper was corrected to reuse its captured invocation
digest. The one affected export control passed in job_b10dac5d19f0 at
2026-12-02T01:13:09.219340+00:00 (1/1, exit0, untruncated), retaining the same
compiled readActionInputs hash. EXPORT-CORRECTION*.json records this correction.
The original33-control receipt remains unchanged; that suite was not replayed.

## Reproduction

From a source worktree with the candidate NativeTests file, use a fresh output
directory:

    python3 Tests/HQ/system-integration/original-public-witness-20261202/run_controls.py \
      --repo /absolute/path/to/worktree \
      --output /absolute/path/to/fresh-evidence

The driver refuses an existing output directory. It pins original dependencies
and the baseline to efccd32cbbb87e993f7e7d5d81ea61a7549016d2, retains source hashes
and raw logs, and expects the historical baseline RED plus candidate GREEN.
The installed Google Swift 6.4.3 and SQLite header/library are used; no dependency
installation or network is performed.

## Remaining integration

The separate runtime policy successor must join public expectations to private
raw identities through these source-owned proofs. The historical policy's
private-key equality cannot admit the repaired witness. That successor has a
separate owner and worktree. Native input generation and the selected genuine
Apple host journeys remain required after coordinated integration.
