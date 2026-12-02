# SYS-00 / SYS-R2 — Otzaria public identity boundary

## Outcome and scope

This candidate keeps original numeric `book:<ID>` identities in public Action
references and joins them to the original private catalog/provider identity at
the app-owned boundary. It changes exactly two existing production files:
ActionBackendCoordinatorFacade.swift and ActionLiveBackendBridge.swift. The
base is c908ff2c24f0b78e2317949f293da373f472e2cd.

Original Core, UIRouteCodec, ActionAppIdentityBridge, LibraryTextSectionWindow,
DB, provider, storage, editors, native fixture exporter and runtime admission
files are unchanged by this candidate. The product source remains frozen at
the V4 hashes in MANIFEST.json and source-api-v4/MANIFEST.json.

The initial canonical-path approach was incompatible with the unchanged public
contract. The original public resolver accepts numeric Otzaria book IDs, and
the public route guard rejects private paths. Independently, the original
section mapper returns numeric section/segment/previous/next identities even
when the original catalog and TOC use private file paths. The repair joins
these representations; it does not rewrite the Core or privacy contracts.

## Implementation

A catalog operation obtains the actual original fetchAllBooks identity
snapshot once and joins it with the current original catalog. It validates
positive unique IDs, unique canonical roots, source catalog membership,
contradictory numeric canonical aliases and obvious cross-book public path
collisions. The join is local to the invocation. It introduces no persistent
index and no per-book DB resolution loop.

The numeric-alias check uses the original resolver's exact ordering: trim the
outer key, parse an optional book: suffix or the full key as Swift Int, then
perform SQL-path ambiguity screening separately. A nonnil parsed ID must equal
the actual book row ID. /2 and overflow strings remain private paths. Both
the live acquisition and injected facade boundary apply that guard.

Selected input requires original resolveBook calls with expectedBookId: 0 for
the supplied key, the returned canonical key, and the original numeric
book:<ID> key. The three results must have the same actual positive ID and
canonical root. Public numeric input must agree with the resolved actual ID.
The original selection, profile, path, DB generation, invocation, cancellation
and deadline fences apply across the asynchronous calls, including failures.

Public catalog, TOC/navigation, references, supported relationships/commentary,
search hits and text output retain numeric public IDs. Provider reads receive
the source representation required by their original contract. Text projection
checks every returned section, segment, previous and next locator against the
admitted source work before applying the unchanged strict Window. It preserves
positions, ordering, exact source and translation text, display metadata,
versions, links and origin. It rejects foreign or malformed locators even when
they occur outside the requested text window.

The existing facade exposes four conversion APIs:

| API | Purpose |
| --- | --- |
| publicCatalogWorks(_:invocation:) | Project supplied original catalog records with one bulk identity join and exact source membership. |
| publicReference(for:invocation:) | Prove an original canonical or numeric provider locator and return its public reference, preserving line zero. |
| sourceLocator(for: ActionTextRef, invocation:) | Join an admitted public reference to the original private provider locator. |
| sourceLocator(for: ActionWorkRef, invocation:) | Join a public work to its original root without guessing its first readable unit. |

The foreground ActionLiveBackendBridge forwarding API uses the already shared
facade; it creates no second backend session. Empty or past-end supplied catalog
pages return empty after the original invocation/backend/count guards, with no
catalog or DB read and no implication of completeness/deletion authority.

## Validation and retained failures

The controls compile the entire actual facade, unchanged extracted live
identity proof, original mapper and normalizer, original public codec guard,
original models/Window/reading units, ReaderDestinationResolver and relationship
classifier. They call the real original public CatalogActionResolver. The
immutable 31-input Core dependency is reused and hash-checked before and after;
no original Core suite is rerun.

The DB rows, lookup outcomes, coordinator callbacks, readiness and publication
boundary are explicitly synthetic. These controls therefore establish source
behavior under controlled inputs, not a real corpus/provider or native result.
The Menus agent independently owns actual SQLite/provider consumer validation.

| Retained execution | Actual result | Interpretation |
| --- | --- | --- |
| Peer public-resolver receipt de33118f… | Compile passed; one call failed invalidResponse before any identity lookup. | Reused original regression evidence; not rerun. |
| controls-attempt-01 | Harness compile failed on six fixture references to a nonexistent app BackendID.sefariaLegacy case. | Fixture corrected to the original app enum case sefaria. No control executed. |
| controls-attempt-02 | Compile passed without warnings; 53/55 new controls passed. | Two expectations disagreed with unchanged original capability/precision contracts. |
| controls-attempt-03 | Compile passed without warnings; only the two affected controls ran, 2/2 passed. | The original relatedRefs notSupported guard and search precision unknown are now asserted. |

COVERAGE.json binds the 53 retained passing cases and the two focused corrected
cases to their actual receipts. This is composed evidence for 55 authored
controls, not an invented single final 55-case run. All final production and
original dependency inputs are byte-identical across the successful executions.
Only the two fixture expectations and strict exact-selector runner support
changed. Their full diff and all prior logs are retained.

The historical peer control's private-path expected value is preserved
verbatim as diagnostic history. It was inconsistent with the original public
Core/codec contract. The new positive controls explicitly expect the original
numeric public identity; they are not described as an unchanged replay of that
old oracle.

The new assertions cover public Core work/reference/TOC resolution, source
roundtrips, constant catalog lookup cost, empty pages, source metadata,
original mapper and strict Window behavior, supported relationships/commentary,
numeric search scopes, original public privacy guard and non-Otzaria bypass.
Inverses cover canonical/numeric roundtrip failure, duplicates and impossible
aliases, both bulk boundaries, foreign section/segment/adjacent identities,
malformed positions, source mutation and error precedence, unsupported
revisions, catalog-record tampering, cancellation and deadlines.

No original15 suite, peer baseline, Apple SDK build, App IntentsTesting,
Shortcuts UI, extension host or native acceptance was run by this lane.

## Integration dependencies

The old c908 product must not be treated as complete public resolver acceptance.
This source delta is based on c908 and is intended to supersede its private-key
projection at the app boundary.

Menus owns the BackgroundLibraryService, SpotlightRouter and native menu
consumer changes using the pinned API. The native exporter owner independently
derives genuine public/raw witness joins from original provider data. Root owns
the corresponding runtime admission successor. None is silently included in
this two-file product patch.

A separate original ActionExecutor contract defect was found by actual
SQLite/provider testing: Window can truthfully mark a short focused suffix as
truncated because an earlier prefix was omitted, but the old executor demanded
a full requested count whenever truncated was true. This candidate preserves
the original Window result. The separate Core owner is fixing that exact
predicate and Menus owns the original default32 provider retest. This source
suite does not establish that whole-action case.

Final Apple type checking, native runtime, full-v40 witness admission and
integrated phase acceptance remain separate gates. No release task is marked
complete by this handoff.

## Custody

The source-api snapshots preserve V1/V2/V3/V4 evolution and exact hashes.
The fixture compilation failure, original 53/55 execution and targeted2/2
execution remain immutable with generated inputs, raw logs and receipts.
Compiled executables and dependency binaries are not copied into Git; their
actual retained host paths and input/output hashes are preserved in the
receipts. The source dependency bytes are recoverable from the retained input
copies and the original Git base.

The lead agent owns publication and Apple allocation. This worktree performs no
push, signing/account change or native dispatch.
