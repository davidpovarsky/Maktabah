# Unified study data

Base: `df87ef96b941864829ce3d00084e7d0c974ff7fb`.
Pinned upstream: `4203de5fd77beb119e5826e039be1a61325f7be0`.

The UI uses `LibraryStudyRepository.graph(for:)` and `text(for:version:)` for
the registered `otzaria`, `sefaria` and `sefariaEmbedded` providers. A graph
retains canonical source anchors, canonical target spans, provider-qualified
work groups and separate unanchored section sources. Titles never supply IDs.

## Ownership

All changed production paths are downstream-owned and absent from the pinned
Maktabah upstream tree: `Source/LibraryBackend`, `Source/Otzaria/Reading`, and
`Source/SefariaEmbedded/Adapters`. No upstream renderer, UI, dependency lock,
project manifest or vendored engine source is changed by this data lane.

The coordinator gains narrow dispatch methods over the existing registration.
Otzaria's existing SQL/classifier/decoder remain the authority: the new batch
projection keeps each source occurrence and the opposite side's real coverage.
The existing aggregate API still deduplicates by its historical identity.
Sefaria's existing section relationship cache supplies anchor refs. The embedded
decoder now retains `anchorRefExpanded`, which the existing JS facade already
passes through unchanged alongside the original engine's work identity.

The reader-owned repository bounds metadata/text retention and fences both
backend generation and engine resource witnesses. Otzaria database/mode changes
and embedded runtime epoch changes invalidate cached data. Explicit edition
requests keep the existing version capability semantics; an engine without an
exact-edition provider reports unavailable rather than substituting an edition.

## Focused checks

Run with the existing Windows Swift toolchain:

```
python Tests/HQ/study-layout/run.py --suite data
python Tests/HQ/study-layout/run.py --suite sql
python Tests/HQ/study-layout/run.py --suite embedded
python Tests/HQ/study-layout/run.py --suite actions
```

`data` compiles the actual neutral models, ref coverage, repository and bounded
cache. It exercises both Sefaria identities, numeric/daf/complex-node ranges,
unknown anchors, foreign source rejection, exact target selection, edition
isolation, invalidation, stale replies and deterministic cancellation.
It also distinguishes a valid empty relationship graph from loader failure,
checks graph/text recovery after a transient failure, and rejects a dangling
link's empty target while keeping the next genuine target load retryable.

`sql` compiles the actual SQLite wrapper, schema, content decoder, relationship
service, classifier and Otzaria neutral graph mapper against a small SQLite
fixture. It covers forward/inverse/suppressed/same-work relations, noncontiguous
coverage on both sides, sparse windows, the 400-line chunk boundary, aggregate
compatibility and lazy selected-target decoding. Host bridge lifetime, logging,
telemetry and two data-only DTOs are explicit boundaries. The fixture contains
ordinary TEXT rows; production zstd code is linked but compressed corpora are
not requalified by this check.

`embedded` compiles verbatim decoder methods extracted from the production
adapter plus the actual ActionJSON contract. It checks expanded/single/empty/
missing anchors and malformed/foreign identities. It does not launch Hermes.

Receipts retain exact source hashes and actual exits. These are portable data
checks, not Apple SDK compilation, native interaction, physical iPad, live
engine, release or TestFlight acceptance. Those gates belong to the integrated
candidate's validation owner.

## Native study text actions

`LibraryStudyAnnotatedText` wraps the original native text renderer and annotation
editor with an exact `LibraryStudyTextContext`. Visible paragraph coordinates
translate to the complete canonical document. Source paragraphs use the original
reader coordinates only after byte-for-byte verification of `readerRange`.
Commentary paragraphs retain their own provider and locator, never writing their
offsets into the parent reader. MiniApps receives the actual annotation draft and
document selection. Hanlin opens its original composer with a referenced quote
for user review; current-work read consent is unchanged and nothing is sent.

Segment-local annotation coordinates carry a versioned scope and full text digest
in the original CloudKit record name. The name is below the existing 512-byte
budget and stays unchanged throughout persistence. Exchange aliases are registered
explicitly during creation using its original uniqueness-checked transaction;
read-only lookups do not migrate anything. The same alias hook runs when a MiniApp
creates the attached note. Malformed or newer scope names are never interpreted
as legacy reader offsets. Existing UUID and legacy records keep their behavior.

The two narrow hooks in upstream `Reader+Annotation.swift` merge canonical local
notes into the real reader, and restore stored coordinates when saving an edited
projected note. Projection requires the actual rendered segment or cached native
line anchor, exact document digest, exact selected text at the saved offset, and
the same provider. A different edition remains saved without a guessed highlight.
Original bidi controls have an explicit monotonic mapping; occurrence searches
are not used. Projection retention is bounded to four documents / 2 MiB and
invalidates with annotation events, backend resources and presentation mode.

The `actions` suite compiles the actual Foundation context, strict scope parser,
Exchange identity and SQLite wrapper. It exercises Hebrew combining marks,
repeated paragraphs, emoji UTF16 boundaries, clipping, bilingual bidi mapping,
provider identity, strict record names, mutation-free lookup, alias registration,
reverse lookup, collision rejection, idempotency, nested rollback and existing
UUID lookup. The envelope's unchanged contracts are extracted verbatim; the
production Apple digest remains an Apple-platform responsibility. This suite
does not compile SwiftUI/UIKit, execute MiniApps/Hanlin or qualify CloudKit
transport. The `sql` suite additionally verifies that target paragraph conversion
uses Otzaria's original native plain-text implementation.

## Hierarchical canonical reference ranges

`python Tests/HQ/study-layout/run.py --suite ranges` compiles the complete
Foundation model/repository sources and checks chapter, verse/comment, daf and
complex-node ranges against deeper canonical segments. The range retains its
original depth and both boundaries; a shorter parent, reversed range, wrong work,
wrong node, neighbouring target or other provider is never admitted. Both Sefaria
provider mappings preserve the original relationship identity, edition metadata,
Hebrew/translation bytes and complete source/target locators.

The focused regression has 44 checks (32 coverage cases and 12 graph/target
checks). On source `1642d47a25b9ea34d6743b71fad3f046654dcbc4`, 21 failed and
23 passed. With the range-depth comparison fix, all 44 passed under the Google
Swift 6.4.3 compiler with strict concurrency. The unchanged `data` suite also
passed, including explicit-edition isolation, cache generation, retry, stale
completion, cancellation and the original six-target order witness. The tested
`LibraryStudyModels.swift` postimage SHA-256 is
`235520d7d9d2e9926055f1bb550e87f21a68237c2fdaf28c19cd5cc2f9487d1a`.

The immutable baseline and candidate receipts are under
`/mnt/development/projects/evidence/otz-final02-study-convbd7fa161/`
(`range-baseline/RESULT.json`, `range-candidate/RESULT.json` and
`range-candidate/DATA-RESULT.json`). Inputs retain exact source hashes and the
baseline Git blob identities. These executions qualify the reference mapping
and repository regression only. They do not exercise live Sefaria engines,
Hermes, SwiftUI/UIKit, VoiceOver, Study22 or product release acceptance.
