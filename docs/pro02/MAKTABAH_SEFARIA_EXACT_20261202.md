# Original Maktabah Sefaria exact-source seam

Status: implemented source and focused controls; **NOT_RUN**. This packet does
not claim compiler, live service, app, device, network latency or release
acceptance. The parent PRO-02 agent owns publication and the single Native run;
PRO-03 owns final integration and release.

## Source and ownership

- Baseline: `e9e5a798bf2031c9eaca00e1e6fd8b30da8fb0b7` (public P2 checkpoint
  `541e120f`, tree `b88e2fdee9b89cbc44effe4432b23c1ccc039393`).
- Isolated Google worktree:
  `/mnt/development/projects/worktrees/Maktabah-pro02-sefaria-exact-20261202`.
- Branch: `pro02/maktabah-sefaria-exact-20261202`.
- Actual maintained Maktabah upstream read during intake:
  `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`;
  merge base with this P2 baseline: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
  Its current `Source` tree does not contain `Sefaria`.

| File | Ownership | Bounded change |
| --- | --- | --- |
| `Source/Sefaria/Network/SefariaRemoteStore.swift` | Existing downstream Sefaria engine | Add strict text/metadata search entry points; share its original basic POST request with ordinary search. |
| `Source/Sefaria/Network/SefariaDTOs.swift` | Existing downstream Sefaria wire models | Add exact Ref/version/status views and post-receipt JSON bounds. Legacy DTOs are unchanged. |
| `Source/Sefaria/Domain/SefariaModels.swift` | Existing downstream Sefaria models | Add immutable exact result/edition records and byte-exact validation. Legacy selection/model behavior is unchanged. |
| `Tests/HQ/sefaria-exact` | New focused original-engine control harness | Link original production files in place; exercise the same actor and URLSession client with constructed responses. |

No protected upstream UI, reader state, package pins, original HTTP client,
installer, permissions, dispatcher or App Group path is changed. The consumer
agent alone owns `MaktabahTorahProviderAdapter`, Inspector/composition callsites
and Core registration. Root coordinates this disjoint allocation with the
original OTZ owner. The patch is additive apart from replacing the existing
eight-line basic POST call with a call to the identical shared helper.

## Actual exported app-local ABI

`SefariaBackend.shared.remote` is the existing actor and owns the same original
private `SefariaHTTPClient`, network configuration and disk cache. No second
Sefaria engine, HTTP transport or Core registry is instantiated here.

```swift
func exactText(reference: String, edition: SefariaExactEdition)
    async throws -> SefariaExactTextResult

func exactSearch(_ request: LibrarySearchRequest)
    async throws -> SefariaExactSearchPage
```

| Type | Actual fields |
| --- | --- |
| `SefariaExactEdition` | Required `language`, `title`, `family`. The language is an original en/he direction bucket; it never supplies family. |
| `SefariaExactSource` | `canonicalRef`, `sectionRef`, `bookTitle`, optional `hebrewRef`, `edition`, actual `actualLanguage` and `direction`, optional original-URL-derived `sourceURL` and `license`. |
| `SefariaExactTextSegment` | Actual `canonicalRef`, optional original `hebrewRef`, original `readerPlainText` output, actual one-based `ordinal`. Holes remain holes. |
| `SefariaExactTextResult` | `source`, `segments`, optional `previousSectionRef` / `nextSectionRef`, `rawProviderPayload`. The payload retains original JSON values after bounded re-encoding, not original wire bytes. |
| `SefariaExactSearchHit` | `source`, original title/snippet, optional score. |
| `SefariaExactSearchPage` | `hits`, original `total`, `rawHitCount`, optional `nextOffset`, original optional `totalRelation`. Missing relation is never an exact-total assertion. |

The consumer supplies the required edition from a canonical bound source or
search hit. `expectedSource` and `sourceContext` remain Core responsibilities;
the engine receives the exact selected edition and proves the actual requested
canonical reference. Unbound ordinary reader behavior remains unchanged.

## Exact identity and legacy references

The new consumer references use the agreed sorted JSON edition fields
`language`, `title`, `family`, only after the actual metadata proves one unique
version. `actualLanguage` is checked transient metadata and does not mint an
additional persistent identity field.

The primary Version model at the pinned source below keys a stored version by
canonical index title, `versionTitle` and its original language bucket; its
normalization derives actual-language metadata. A metadata-only correction must
not silently rename a stored version or rewrite an existing opaque source.

The original Maktabah adapter at the baseline emitted a different opaque object:
`language`, `actualLanguage`, `versionTitle`, with sorted keys and unescaped
slashes. It also used nil `sectionRef` for an exact segment. Pinkha/Notebook's
shared source uses the actual section. Those representations are **not**
silently interchangeable. Consumer policy explicitly recognizes and refuses
the old Maktabah shape for bound reads before I/O until a separately proven
compatibility path exists. No legacy bytes are rewritten, no family is guessed,
and no global ref-to-edition map is introduced.

The original persisted `ReaderState.selectedTextVersion` and
`BackendSessionSnapshot.selectedTextVersion` use the separate original
`LibraryTextVersionSelection {title, language}`. They remain unchanged. Bounded
source inspection found no additional direct Sefaria `editionID` store/decoder,
but that is not evidence that externally transferred references do not exist.

## Exact text admission

The original client fetches real Ref metadata, real version metadata, and v3
text. Text requests contain exactly one `family|title`,
`fill_in_missing_segments=0` and the original `return_format=text_only`.

The engine requires byte-exact requested / normalized / returned canonical ref,
canonical index, actual section, one unique named version in metadata, and one
matching returned version. Original bucket/title/family and the observed actual
language/direction must agree. Nonempty warnings, errors, companion versions,
alias changes, duplicate metadata, fallback versions and inconsistent indices
are refused. It never enters the legacy default/selected section cache or
redirects a segment into a different section.

An exact segment uses its actual canonical API ref and actual one-based index.
For a section, the body must be a flat array of at most 100 cells. The original
Ref API's `first_subref` and `next_segment_ref` supply every emitted segment
address. Their real indices map into the selected version's cells. The engine
requires the same book/section and increasing indices, accounts for every
nonempty cell, and keeps missing cells absent. A cycle, missing hop, cross-section
reply or limit refuses the whole read. No suffix parser invents canonical refs,
and no partial section is reported as complete. Cross-section and range shapes
without this exact witness remain unavailable.

Actual v3 / Ref navigation supplies previous and next sections; conflicting
returned navigation is refused. Text and previews use the unchanged original
`String.readerPlainText` formatter.

## Search and resource bounds

The strict page calls the same basic `/api/search-wrapper` POST helper as the
ordinary search. It does not reset the original OR/CONTAINS continuation, hydrate
a catalog, write a disk cache, fetch full text, change a foreground backend or
alter the reader. Existing Boolean/default branches retain their original work.

- Query: at most 4,096 UTF-8 bytes. Page size: 1–100; service window: 10,000.
- Original phrase/near, match, sort and authoritative path filters are retained.
  Unsupported Boolean/work-scope fallback is refused in the exact entry point.
- Failed shards, timeout, malformed totals or missing version identities refuse
  the provider page; Core may still publish successful other-provider pages.
  An empty page is also refused when the original `eq` total or `gte` lower
  bound proves rows remain after its offset; it cannot publish terminal success.
- Pagination advances by **raw service rows**, including duplicate hits. Preview
  deduplication uses exact UTF-8 ref/title/bucket data and cannot alter the offset.
- One Ref and one version-list request per distinct page ref, shared for all its
  editions. At most four reference groups run concurrently. Unrequested version
  records are discarded inside the child operation; there is no persistent
  reference-to-edition cache.
- The same original transient-state generation is checked before publication.
  Original task cancellation reaches the original URLSession requests and is
  checked throughout metadata/segment work.

The unchanged HTTP client returns **already decoded JSON**. Additional bounds
apply after receipt and decoding, before further processing/publication:
262,144 bytes for Ref metadata, 2,097,152 for a version list, 4,194,304 for text or
search JSON; at most 512 versions, 16,384 JSON nodes and depth 32. These are not
a streaming limit or a bound on the client's original receive/decode allocation.
The raw payload is re-encoded and checked against the same limit. Individual
text cells are at most 262,144 bytes, preview input 65,536 bytes.

## A11: bounded address walk is not latency qualification

A strict segment read needs three original requests and no segment walk. A
full section can need the three initial requests plus up to **100 sequential Ref
metadata hops**, with the original client's retry/timeout policy. Cancellation
is honored; reaching a cap never silently truncates. This is a material latency
and availability risk. No full-section online A11 performance claim is made.

The verified primary source does not provide a suitable complete address batch:

| Primary source at `Sefaria/Sefaria-Project@c2d97b2ddba032999f402cebc8ca584204b0c404` | Exact blob | Finding |
| --- | --- | --- |
| `api/views.py` | `6315f0c961a2c56a8bd7721d9bd07b906b3e0a90` | RefView returns real normalized/index/ancestor metadata, first/last subref and next segment. |
| `sefaria/model/text_request_adapter.py` | `73ac8602fb1897662e24dbe4cdcbde30dc262e13` | v3 publishes section/ref and spanning refs. `all_segment_refs()` is internal; debug linker output includes only existing linker records, not a complete address witness. |
| `sefaria/urls_shared.py` | `63b3cfffb3859b1a2f5713d14edd78c78f37e9b0` | Individual Ref and bulktext routes are real. No batch Ref route was found in this inspected routing closure. |
| `sefaria/views.py` | `213a2037ac90c54ce78162daece44825143b4275` | `bulktext_api` / `bundle_many_texts` require already supplied refs, return one identity per input and can flatten/default direction text; they do not enumerate a section's exact child refs. |
| `sefaria/model/text.py` | `c51aeac3fd6a61a3981554954d4fce812561d80c` | Original Version keys / duplicate checks retain title, version title and direction bucket; actual-language normalization is ancillary metadata. |
| `reader/views.py` | `de3ceb37c21d83f07b4f5f14ad266faea35e8e24` | The original versions endpoint obtains the actual Ref's version list; the search wrapper delegates to the original search service. |

Official contracts inspected: [Ref metadata](https://developers.sefaria.org/reference/get-ref),
[version metadata](https://developers.sefaria.org/reference/get-versions),
[v3 text](https://developers.sefaria.org/reference/get-v3-texts), and
[search wrapper](https://developers.sefaria.org/reference/post-search-wrapper).

The existing Maktabah `SefariaRef.segmentRef` appends a colon/index; that is not
used as a proof of actual canonical segment identity. This inspection is not a
live deployment/API probe. Root retains the real network benchmark gate.

## Focused qualification handoff — NOT_RUN

`Tests/HQ/sefaria-exact/Package.swift` compiles 13 **original production source
files through relative symlinks**. It imports no Hanlin, Core registry, app UI or
third-party dependency. Swift language mode matches the original `swiftc`-based
Sefaria native harness. This qualifies an engine boundary only.

Parent's focused command, from this exact repository snapshot:

```sh
swift test --package-path Tests/HQ/sefaria-exact --filter SefariaExactSourceTests
```

| New method | Constructed invocations | Actual boundary exercised |
| --- | ---: | --- |
| `exactSegmentUsesOnlyTheVerifiedNamedEdition` | 1 | Original client receives one family/title query, fill=false; actual source/ordinal/formatter/provenance survive. |
| `strictReadRejectsUnprovenReferenceOrEdition` | 10 | Canonical/index/edition/family/bucket/duplicate/warning/classification mismatches, including canonically equivalent but byte-different title. |
| `sectionFollowsActualAddressesAndRetainsVersionHoles` | 1 | Actual first/next refs skip a missing selected-version cell without fabricating its address/text. |
| `incompleteSectionIsRefusedWithoutPartialPublication` | 4 | Missing/cyclic/cross-section navigation and over-limit body cannot publish a partial section. |
| `searchUsesMetadataOnlyAndAdvancesByRawRows` | 1 | Duplicate raw hits share metadata, omit full text, retain raw-offset pagination. |
| `exactPagePreservesOriginalBooleanContinuation` | 1 | Real original OR page, strict page, second original OR page; prior term streams are reused rather than reset/requeried. |
| `partialServiceResponseCannotBecomeExactHits` | 4 | Original timeout/shard failure/missing edition is not a complete preview page; the added empty-positive-total invocation checks both `eq` and `gte` service responses. |
| `originalCancellationStopsHeldTransportAndPublishesNothing` | 1 | Real original URLSession cancellation stops the held metadata request. |
| `originalTransientInvalidationRefusesLateMetadata` | 1 | Original `clearTransientState` invalidates an in-flight exact operation. |
| `postReceiptCapsAndRequestCapsRefuseResults` | 1 | Oversized received metadata is not published; invalid window does not enter transport. |

Total: **10 methods / 25 constructed invocations**, authored and **NOT_RUN**.
The old native test cohorts are not duplicated. The fixture uses an isolated
URLProtocol on `.invalid` hosts and never accesses the live service. The source
inventory binds every real engine file, the test and manifest, and every link.

Rollback is the inverse of this isolated source commit: the original default
reader and Boolean search remain intact; consumer code must omit exact capability
when this seam is absent. Do not substitute default content for a bound source.

## Original source-closure correction — 2026-12-02

The parent’s first Native attempt on public source `c3313f751e07360097a112cc90161a3ab057b08a` (the exact e10 tree `2b35f6bf6421968cfd01c8f8831b4a18ff318f10`) failed compilation before any test executed. The retained raw log SHA-256 is `612fc63b6ccfb6f5a781b822f3aff1f7f50c4f01a5dbe58a793aa92c9d755adc`. The original navigation parser requires two production declarations omitted from this new harness.

This successor adds relative source links to the actual unchanged files:

| Original production input | Bytes | SHA-256 | Transitive closure |
| --- | ---: | --- | --- |
| `Source/ChavrusaText/Localization/ChavrusaTextLocalizationResolver.swift` | 5,433 | `929cbb3052f7ef57b9ef3d2d8827f2ef5fbb8e43c81449d4210a001cf2808a17` | Foundation and the existing linked `LibraryBackendModels.swift` declaration of `BackendID`. |
| `Source/ChavrusaText/Localization/TalmudHebrewAddressFormatter.swift` | 2,831 | `8fbe763b1c4393c67c14a5b1887ac29b5531315940b5f8f6b619650647628ec2` | Foundation and its own original methods. |

Both files are already explicit inputs of the original `Scripts/CI/sefaria-toc-apple55.py` and the original SefariaNativeTests command in `.github/workflows/ios-build.yml`. Those historical runners were read only; their tests were not replayed. No copied/stubbed declarations or additional engine were introduced. The complete harness now has 13 original production symlinks. All source bytes, the existing `Package.swift`, language mode, filter and 10 methods / 25 invocations remain unchanged. The reported `compactMap` diagnostic is not independently patched.

Qualification of this corrected closure remains **NOT_RUN**. The source owner verified original Git bytes, link targets, exact physical input names and inventory hashes only; no Swift, compiler, resolver or Native command was executed. Parent retains the failed attempt and owns the next exact-source Native gate.
