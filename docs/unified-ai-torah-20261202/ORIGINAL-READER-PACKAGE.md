# Original Otzaria reader package — PRO-02

## Source and ownership

The root Swift package exports **OtzariaSharedCorpus** for iOS 17 and macOS 14.
It compiles the existing implementation in place. The original app keeps its
existing Xcode source membership and does not import a second reader engine.

The source base is Maktabah `4e7262920401d3cc8766b116f854404f45bf0f63`.
PRO-02's earlier Maktabah provider branch is `c6a1e785aadb48a74a99de44339c6c9ce45bebba`.
The package uses TorahInspectorKit `968893c1eb902b7a78e227cb6df9aa26980f96f2`
and the app's existing Zstd 1.5.7 product `libzstd`
(revision `f8745da6ff1ad1e7bab384bd1f9d742439278e99`).
For an exact local native validation, `TORAH_INSPECTOR_KIT_ROOT` may point at
that already-validated Kit source.

Fourteen original source files are compiled, not copied:

- `Source/Core/Database/ZstdShim.swift`
- `Source/Otzaria/Core/OtzariaSQLiteConnection.swift`
- `Source/Otzaria/Core/OtzariaSQLiteError.swift`
- `Source/Otzaria/Core/OtzariaSQLiteStatement.swift`
- `Source/Otzaria/Core/String+OtzariaText.swift`
- `Source/Otzaria/Data/OtzariaBookSchemaCompatibility.swift`
- `Source/Otzaria/Data/OtzariaSchema.swift`
- `Source/Otzaria/Data/OtzariaSQLiteBookTextRepository.swift`
- `Source/Otzaria/Data/OtzariaSQLiteLibraryRepository.swift`
- `Source/Otzaria/Data/OtzariaSQLiteSourceRepository.swift`
- `Source/Otzaria/Domain/OtzariaModels.swift`
- `Source/Otzaria/Domain/OtzariaRepositories.swift`
- `Source/Otzaria/Reading/OtzariaCategoryPathResolver.swift`
- `Source/Otzaria/Reading/OtzariaRelationshipClassifier.swift`

The additive files are the shared identity/address contract, public reader
facade, and concrete Core registration factory. No SQL statement, Zstd decoder,
search parser, index implementation, importer, or database is duplicated.

The existing app-only SQLiteDatabase/SQLiteRow overloads remain compiled in
the app. Only the package defines `OTZARIA_SHARED_CORPUS` to exclude those
convenience overloads. The category path resolver now accepts the existing
pure OtzariaLibraryCategory model and retains its CategoryData initializer
for the app. Original model values are read-only public outputs.

## Actual use

A host retains one reader for its existing session and supplies its existing
Core access object, including the original index validator and compatible
shared lease provider:

```swift
let reader = OtzariaCorpusReader(access: existingCorpusAccess)
try await registry.register(
    reader.providerRegistration(attribution: actualCorpusAttribution)
)
```

Registration performs no reads. It advertises local text, links, and
commentaries. It does not advertise topics or search, and it does not create
a Zayit engine. A host must keep the reader alive and retire it with the
session:

```swift
let book = try await reader.book(stableBookID: persistedStableBookKey)
let read = try await reader.read(
    book, startingAtLineIndex: 0, endingAtLineIndex: 2, limit: 3
)
let citation = try read.citation()
await reader.retire()
```

The reader also exports actual catalog nodes/books, TOC entries, and linked
source rows. The concrete provider factory maps these original outputs once
for all consumers; Notebook and Anytype/Pinkha should not replicate this
mapping.

The original mapper fills rawProviderPayload with a versioned
OtzariaCorpusProvenance envelope containing the actual source, actual corpus
attribution and actual returned segment references. The original
TorahSourceTransfer(segment:document:) preserves those bytes unchanged.
Consumers decode through OtzariaCorpusProvenance.decode(rawProviderPayload:)
and call source(forCanonicalRef:) for the selected transfer. This retains the
exact profile, canonical generation, stable book and base edition, including
point-vs-range identity. Missing lines in a sparse range cannot be selected
through this helper. Consumers must still re-read the exact source through
the live registry; the envelope is metadata, not a grant or signed receipt.


## Source identity

`OtzariaCorpusIdentity` is compiled by the package and original Maktabah app.
It preserves the existing point reference `otzaria:v1:<bookID>:<lineIndex>`.
An explicit bounded range is
`otzaria:range:v1:<bookID>:<startLine>:<endLine>`; range parsing rejects
noncanonical numbers, reversed/oversized ranges, and missing endpoints.
Rows within a range are the actual database rows, including gaps.

Stable book identity follows the original Zayit builder:
trim only U+0020 from filePath; use `book:<id>` only when that value is empty.
No niqqud removal, Unicode folding, or fallback from a mismatched stable key
is performed.

The base edition is `otzaria:base-line-content`. Both the original app point
reader and the exported reader select line/line_content through the original
OtzariaLineContentCompatibility and OtzariaLineContentDecoder. The original
app's local unit mapper supplies literal display metadata and no translation.
These display labels are not separate editions. Named Sefaria editions retain
their actual separate identities. Explicit book_version/version_line selection
is not claimed or silently substituted.

Every source uses the canonical `TorahCorpusSnapshot.generation.id`, actual
profile, actual stable book, and actual first/last line. Public book tokens have
no public initializer/Codable conformance and are bound to one reader and the
exact validated generation. Citations contain actual decoded text and the
host's supplied corpus attribution. They never use search snippets.

## Lease and lifetime

The facade opens the original read-only SQLite connection only inside
`TorahCorpusAccess.withSnapshot`. The original connection's serial work is
awaited and its queue-synchronized close finishes before Core releases the
shared lease. No original bridge, installer, or exclusive-lock entry point
is called inside this scope.

Retirement marks the reader inactive, cancels all tracked work and waits
for each task to finish closing its handle and releasing its lease.
Already-running SQLite work is drained; no forced C cancellation is claimed.
Caller task cancellation is forwarded and late values are rejected.

The original producer must still adopt the checked writer locks reviewed
at `65d0a2625b2aec09d8478b97ba9fc77d751742af`. This package does not repair
the older fail-open writer in frozen app source or invent a paired
installation transaction.

The concrete legacy relationship callback re-resolves the incoming source,
fences each original link query, and rechecks that same source after awaits.
It uses the original classifier and bounded output. It does not claim that
the legacy TorahLinkedSource type independently carries generation metadata.

## Focused new validation

`Tests/OtzariaSharedCorpusTests/OtzariaSharedCorpusTests.swift` contains five
new tests for the newly exported facade:

1. A real SQLite split line_content Zstd BLOB is decoded through the original
   decoder; niqqud, canonical generation, actual sparse range and citation
   are verified.
2. The concrete Core factory reopens that source; the original per-segment
   transfer retains exact provenance and reopens the selected point; empty
   payloads and missing range gaps fail closed. Original TOC and relationship
   queries return actual rows; no unsupported search/topics are advertised.
3. A missing start/end and invalid canonical address fail instead of
   substituting a neighboring line.
4. Another reader's book token and a changed canonical generation fail closed.
5. Retirement cancels and drains an operation holding the real shared lease
   across a validator suspension.

The synthetic fixture supplies metadata only for the Core index contract.
These tests provide no Zayit/Tantivy validation evidence. Root is the sole
native runner. The existing original reader thirteen-test acceptance is
reused as provenance, not rerun. No native result is claimed by this source
handoff.

## Optional original Zayit artifact

The original artifact path is
`Vendor/ZayitSearchPort/build/MaktabahZayitSearch.xcframework`.
The unchanged original Rust tree at the source base is
`13cb3a06c609b05ad6e48c630d8d2cbb18bdfde8`; the Swift vendor tree is
`00aabe50c78247e0809a07c5bb907d8b76b83c10`.

Root located a retained artifact on Mac with iOS arm64 and combined
arm64/x86_64 simulator slices, without a macOS slice. It has not been
adopted or relabeled: exact original Rust provenance still needs matching.
The reader product builds without requiring that optional artifact.
This reader product itself still advertises no search. The separate optional
OtzariaSharedZayit product now provides the actual original index opener, query
bindings and the same reader/access owner; see ORIGINAL-ZAYIT-PACKAGE.md.
It fails closed without the explicitly supplied original artifact. Native
artifact provenance and actual consumer composition remain acceptance work.

## Remaining acceptance

This is a source export and integration component. Actual App Group
entitlements, checked producer adoption, actual original Zayit validator,
cross-app/device flows, original Hanlin tool mounting, durable document write
receipts, and PRO-03 final integration/release remain separate acceptance
work. Real-corpus latency is not established: stable-key lookup currently
uses the original full catalog loader. No A11 performance claim is made.
