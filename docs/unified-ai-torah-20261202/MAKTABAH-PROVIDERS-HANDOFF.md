# PRO-02 Maktabah original provider adapter — 2026-12-02

Task: https://app.asana.com/0/0/1221075583825090

## Exact scope and provenance

- Isolated Google worktree: /mnt/development/projects/worktrees/Maktabah-pro02-torah-20261202.
- Branch: pro02/maktabah-torah-20261202.
- Application base: 4e7262920401d3cc8766b116f854404f45bf0f63.
- Current maintained Maktabah upstream HEAD observed by GitHub GET: 4203de5fd77beb119e5826e039be1a61325f7be0.
- GitHub compare reports merge base a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. No upstream sync/merge was performed.
- Required new TorahInspectorKit source: 968893c1eb902b7a78e227cb6df9aa26980f96f2.
- This isolated feature branch adopts that Kit revision in its existing Xcode package reference and Package.resolved. The frozen original application references remain untouched. PRO-03 owns final coordinated integration and release.

The upstream recursive tree at the observed SHA includes the Xcode project, but
does not contain Source/Otzaria, Source/ZayitSearch or Source/LibraryBackend.
These integrations are downstream-owned, not renamed upstream reader code.

| File | Ownership | Change and reason |
| --- | --- | --- |
| Source/Otzaria/Reading/MaktabahTorahProviderAdapter.swift | DOWNSTREAM_OWNED, new | Bridges the current original session/coordinator and original Zayit controller to the shared registry. |
| Source/Otzaria/Reading/MaktabahTorahInspectorAdapter.swift | DOWNSTREAM_OWNED | Retains one registry adapter with the actual reader session, retires it on generation replacement/deinit, and exposes its already-attached registry in native source observation. |
| Source/Otzaria/Reading/OtzariaReaderSourcesInspectorHost.swift | DOWNSTREAM_OWNED | A registration-only task attaches the original retained session to the same scene's existing Zayit controller. |
| Source/ZayitSearch/ZayitSearchSessionController.swift | DOWNSTREAM_OWNED | Retains the repository already passed to its existing view model and exposes a query-only method; no extra repository/engine instance. |
| Maktabah.xcodeproj/project.pbxproj | SHARED_INTEGRATION_SEAM | Four membership lines add the new source to the same original app source phase/group. Build settings, signing and other memberships remain as in the base. A separate feature dependency commit adopts the required Kit revision. |
| This handoff and PROJECT_BOARD.md | DOWNSTREAM_OWNED | Records source boundaries, exact dependencies and remaining acceptance. |

No changes are made to MaktabahNativeRoutingComposition.swift, original reader
rendering/navigation/search UI, original database schema, source decoder, Rust
engine, storage layout, installer, vendored engine code or original tests.

## Live call site and authority

The original OtzariaReaderSourcesInspectorHost attaches its actual
MaktabahTorahInspectorSession using the retained repository identity and
navigationManager.unifiedSearchSession.zayitSession. This runs only provider
registration. It does not fetch text, configure a model connection, prepare an
engine, access a network service or grant document/tool permission.

The retained session exposes providerRegistry and NativeNavigationSource's
providerRegistry for the existing Hanlin composition owner. The registry is
available for the current selected backend; when Otzaria is selected it also
registers Zayit as a search provider whose source corpus is Otzaria. The adapter
never changes BackendCoordinator's selection to satisfy a request.

The host must still use the original unified tool registry, per-session consent,
document revision checks, cancellation and native editor mutation paths. A
provider registry is content access, not a model turn or document-write grant.
The reserved Hanlin composition file remains with its original owner, so this
source does not claim that an original Hanlin view/tool connection is already
mounted in every app.

## Actual engines and source mapping

Text and relationships use the exact retained TorahInspectorRepository.
The current native mode owns the text language; unsupported nondefault
TorahTextRequest options fail instead of silently reconfiguring the original
reader. Named Sefaria/Embedded editions preserve actual document version metadata
in a deterministic identity (language, actual language and original version title).
Otzaria base line content uses the shared canonical edition defined below.
Citations are produced by TorahProviderRegistry through those real text reads;
a search snippet is never quotation text.

Generic search calls BackendCoordinator.search on the current registered
original provider. Its original pagination nextOffset is retained. Otzaria
search returns stable work locators; these are resolved independently through
the original bridge before formatting the Inspector's numeric book/line address.
The legacy resolver is not given an expected ID that could bypass the actual key.

Otzaria's stable key follows the existing Zayit builder's declared identity:
ordinary-space-trimmed original filePath, or the original book:id fallback when
the source has no path. It does not fold case, strip niqqud, normalize Hebrew or
invent a title-based book alias. Zayit hit keys must byte-match the actual
resolved text source. A mismatched key, edition, range or generation is rejected.
A section's range comes from actual returned original locators. A segment does
not acquire the containing-document cache shape as persistent identity.

Search hits are resolved through actual point/section reads for exact edition
and source metadata. The original search title and snippet remain display
content. This is execution after host tool admission, not automatic AI context
loading on sheet appearance.

Sefaria and Embedded Sefaria are conservatively marked online because a
registered capability does not prove that the requested source is installed
offline. No network-capable original provider is called by a default-offline
registry request. Otzaria and Zayit are local. Otzaria/Embedded topics are not
advertised from the links capability alone.

## Generation, leases and cancellation

Otzaria and Zayit use one canonical installation identity:
TorahCorpusSnapshot.generation.id. It is obtained from the actual shared paths
and validated original manifests, checksums and index metadata. The adapter
does not replace it with a timestamp, process counter or invented publication
transaction. One metadata verification actor is shared for current paths across
retained readers; it owns no source database or search engine.

Normal original text, link and coordinator-search operations perform optimistic
validation: snapshot before the operation, original coordinator/session/mode,
database generation/selection/profile (or Embedded RPC epoch) checks, then a
fresh snapshot and the same original witnesses before publication. The shared
lease is released before original calls that may acquire exclusive installer
locks. This avoids nesting the new shared lease around bridge restore/migration
or Tantivy's existing exclusive query/preparation wrapper.

This optimistic path is NOT a continuous cross-process shared read lease.
Its full acceptance depends on adoption of the original checked writer and a
producer-owned prepared-reader export. A pre-existing cached/open original
reader and another process's replacement require the original owner's source
lifecycle guarantees. A03 is not closed by these adapter guards.

Every local provider first validates the canonical snapshot, then requires the
SAME original Zayit controller's actual engine open/configure readiness. Necessary
preparation runs outside the shared lease, with external-folder fallback disabled.
A second canonical snapshot must match and the original preparation token must
remain current. Reusing that token for the same generation avoids rehashing the
original lexical file for each hydrated search hit. File-existence validation
alone is never treated as engine readiness.
Zayit's direct already-configured repository query runs inside withSnapshot. The
controller verifies its original preparation generation/stamp, paths and state
around the actor await. Engine-open acceptance is not a complete index-file checksum or physical A02
corruption/repair acceptance. It does not change the visible UI query, results,
filters or continuation state. Source changes retire the result rather than
switching backend or installing private fallback data.

Each provider callback has a cancellable owned task. Session retirement cancels
owned tasks, and all publication paths recheck the original source. An engine
that is already executing synchronous native work may finish before it observes
cancellation; no cancellation/drain guarantee is invented. Its late result is
rejected.

Continuations are bound to adapter UUID, provider, exact-query SHA-256, page
size, canonical generation and Embedded epoch. The original offset must
advance; malformed, stale, cross-query and oversized cursors fail. Explicit
provider filters retain the shared registry's documented semantics.

## Public engine export dependency for Notebook and Pinkha

At application base 4e726292, ZayitSearchRepository, ZayitSearchDataValidator,
ZayitSearchModels and ZayitSearchEngineBridge are internal Swift sources compiled
directly into Maktabah, beside MaktabahZayitSearch.xcframework. The app's
OtzariaMaktabahBridge and MaktabahTorahInspectorSession are likewise internal;
they depend on original app reader/catalog types. They are not public products
that Notebook or Pinkha can import.

A bounded repository inventory also observed:

| Original source | Observed pin | Existing packaging |
| --- | --- | --- |
| Google otzaria_search_engine.git | 3ce8839501d39db362dda1f993b9e26597b80385 | Dart/Rust, rust/Cargo.toml and rust/core/Cargo.toml; no Swift package or pod export. |
| Google otzaria.git | 1041e2b8fe6808579576eaa03e727d2b5ead38db | Flutter. The only inspected Package.swift is an unrelated macOS download assistant. |
| Maktabah Vendor/ZayitSearchPort | Application base above | Original engine Swift files and native binary linked by Xcode, not an importable public Swift SDK. |

PRO-02 has now exported the original read-only SQLite source closure in place as
OtzariaSharedCorpus, with one concrete Core provider factory; see the new reader
handoff below. The original Zayit binary/validator and checked-writer dependencies
remain separate adoption gates. Shared paths alone do not establish live
cross-app engine adoption; consumers must use this actual source product.

## Validation and remaining acceptance

Mechanical checks: exact scoped source diff, single Xcode membership and
git diff --check. No native build, test job, simulator, installed-corpus benchmark
or physical-device test was dispatched from this worker. Root owns the single
native validation route. The shared Kit's independently recorded native results
do not validate this new application adapter.

Required original-source checks include real Otzaria and Zayit read/search/citation
round trips, source mutation during suspended reads, old-cursor rejection,
same-instance original search UI state preservation, permission-controlled
Hanlin use, and the unchanged native reader. Physical three-app App Group and
checked-writer update/crash/rollback acceptance remain open.

Rollback is the inverse of this scoped commit: remove the adapter, the four
membership lines and the narrow session/host/controller hooks. No user data,
corpus install, schema or stored reader preferences are migrated.


## Shared reader identity and original range adoption

The additive root OtzariaSharedCorpus product now compiles the original reader
and classifier in place. See ORIGINAL-READER-PACKAGE.md for the exact closure,
lease lifetime, public factory and focused native test target.

Maktabah compiles the same OtzariaCorpusIdentity.swift file in its original app
target. Its local point/unit reader uses base line/line_content through the
same original decoder. Local version titles are display metadata, so Otzaria
now uses the shared `otzaria:base-line-content` edition and actual start/end
line for points. Real named Sefaria/Embedded identities remain unchanged.

The original session now accepts the bounded explicit range address
`otzaria:range:v1:<bookID>:<start>:<end>`. It delegates to the original
`fetchStudyText(bookID:lineIndices:)` (400-item SQL batches, unchanged decoder)
and original `getLinksMetadataForLineIndices`. Missing endpoints fail.
Actual point locators are remembered in the original navigation session;
there is no replacement reader or engine instance. This allows a source from
Notebook/Pinkha's concrete shared provider to reopen through the original
Maktabah Inspector.

These original app reads still use the previously documented optimistic
generation checks around the original exclusive-lock paths. The package's
direct read-only repository path holds its Core shared lease continuously.
Neither path is credited with checked producer adoption until that actual
producer dependency is integrated.

The new range/identity connection changes only the original downstream adapter
and four project membership lines. Reserved Hanlin composition remains untouched.
App native compile/device evidence is still required; package tests do not
substitute for an original app build.
