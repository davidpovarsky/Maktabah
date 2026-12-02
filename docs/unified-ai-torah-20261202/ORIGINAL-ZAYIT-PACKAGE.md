# Original shared Zayit product — PRO-02

## Source boundary

The root package now exports the optional product **OtzariaSharedZayit**.
Notebook and Anytype/Pinkha can use this product to create one original native
Zayit repository and one shared Core access owner per retained app session.
The original Maktabah app continues to use its existing scene-owned repository;
it must not add a second runtime beside that instance.

The product compiles these original files in place:

- `Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift`
- `Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift`
- `Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift`
- `Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift`

The additive facade is
`Source/Otzaria/SharedZayit/OtzariaSharedZayitRuntime.swift`.
The original match-mode enum is public. The original bridge is unchanged inside
a package-only availability guard. The repository adds two synchronous actor
methods that call its existing configure/search/reset functions without an
intervening suspension. The original app's default compilation and existing
methods are preserved.

No Rust, SQL, index implementation, query parser, lexical engine, original C
header, or binary artifact is copied or rebuilt. The optional search target does not modify the original reader, SQL or decoder
implementation. The separate provenance-envelope mapper delta extends the
existing five-test facade suite; it does not duplicate original engine tests.

## Explicit original artifact

The product builds without the optional native artifact. In that configuration,
or on macOS, `isNativeArtifactAvailable` is false and initialization throws
`nativeArtifactUnavailable` before creating files or registering providers.
There is no placeholder search implementation.

The native build owner may supply a verified package-relative copy using:

```text
OTZARIA_ORIGINAL_ZAYIT_XCFRAMEWORK=Vendor/ZayitSearchPort/build/MaktabahZayitSearch.xcframework
```

The manifest checks a bounded relative path and the artifact's existence.
That structural check is not provenance verification. The build owner must
establish original producer provenance and verify the copy before enabling it.
The binary target is used only on iOS. The package-side
`Vendor/ZayitSearchPort/Rust/include/module.modulemap` references the unchanged
original C header; it never edits the retained XCFramework.

Original source provenance at Maktabah base
`4e7262920401d3cc8766b116f854404f45bf0f63`:

| Input | Exact value |
| --- | --- |
| Original Rust tree | `13cb3a06c609b05ad6e48c630d8d2cbb18bdfde8` |
| Original Swift vendor tree | `00aabe50c78247e0809a07c5bb907d8b76b83c10` |
| Original C header SHA-256 | `e2708de44e7f6cb43d656b1fe7824a6febf6729a19e6a0789311930b528acbba` |

Root found a retained original artifact at:

```text
/Users/m1/builds/otzaria-system-integration-20261130/native-r6-6b1a7b943132/Vendor/ZayitSearchPort/build/MaktabahZayitSearch.xcframework
```

Root's read-only observations were iOS arm64 plus arm64/x86_64 simulator slices,
no macOS slice and no embedded module map. The tracked original C header exactly
matches both retained headers. The Info.plist digest is
`7ba1ef00316a26af92c556e8319fda3d4f5a4c58694da30da8c23e48ad7f661e`;
the device library digest is
`d69d4f5f0f6a79617deaa559762c1612e259982bec5081c8f429e2d5d54225ef`;
the simulator library digest is
`02955b2f1a6752d05f7ae31243f01c7eac52e015932ed4b335b2ba5fca1e7c26`.
The parent subsequently joined all five current members (123,720,582 bytes) to
original source `99f7927e4da72f2463417f5c2de2c4d20c6aa168`, run `44661774024`,
job `136041463406`, artifact `14595389912`. The sealed binding is
`/mnt/development/projects/evidence/torah-pro02-20261202/zayit-existing-binary-binding.json`
(2,711 bytes), SHA-256
`0ceaab9d4790a50c225cc8c13cb3378c9f307703ef8342eb5b880f2ac06970a9`.
The original Rust/Scripts/Upstream build inputs match that producer; the package's
only later Rust-tree delta is module-map metadata. The binary is attributed to
its original build inputs, not to that modified packaging tree. The archived
artifact bytes were not altered or rebuilt. This provenance join does not prove
an installed paired corpus or a successful live native query.

## Consumer construction

Use the real App Group resolver and the actual installed profile:

```swift
let paths = try TorahCorpusPaths.resolveAppGroup(
    profileID: actualProfileID, profileVersion: actualProfileVersion
)
let runtime = try await OtzariaSharedZayitRuntime(
    paths: paths, attribution: actualCorpusAttribution, mode: .exact
)
for registration in try runtime.providerRegistrations() {
    try await registry.register(registration)
}
```

The async initializer constructs one `TorahCorpusAccess` with the existing
`TorahCorpusFileLeaseProvider`, the canonical manifest/generation checks,
and a validator that actually opens and closes the original native engine.
It returns a usable owner only after that validation succeeds.
`runtime.reader` is the concrete `OtzariaCorpusReader` using that same access
object, decoder and generation. Consumers do not supply a no-op index validator,
invent file paths, or duplicate the source mapper.

Registration performs no reads and returns the existing original-reader
registration plus local search provider `zayit`. Both declare corpus
`otzaria`. Search hits target the shared `otzaria` text provider and canonical
`otzaria:base-line-content` edition. Unsupported topics and edition selection
are not advertised.

The host retains the runtime for its actual session, surfaces unavailable or
invalid-corpus state honestly, and calls `await runtime.retire()` when that
owner is retired. Initialization or registration does not grant tool consent.

## Original validation, query and identity

The existing `managedPaths` preflight checks file existence. The new validator
then invokes the actual original engine open, which opens the Tantivy index and
reader, lexical dictionary, source database and line decoder. No file-existence
check is presented as native index validation.

For each validation or query, the existing Core shared lease is acquired first.
The original repository then opens, optionally queries, and closes the native
engine in one synchronous actor method. No engine handle survives the lease.
No original installer, prepared-app query path, or exclusive mutation lock is
nested inside that shared lease.

A query captures the canonical snapshot generation. Each returned native hit
must match an actual original catalog book by numeric identity and exact UTF-8
stable book key, then the exact original source line by line index and line ID.
Hydration uses the existing public reader and the same canonical generation.
A final snapshot check rejects generation drift. Snippets are sanitized with
the original formatter and never become citation text.

Opaque cursors bind this runtime instance, exact query digest, original match
mode, requested page size and canonical generation. Cursor size and offset are
bounded. A changed query, owner, generation or page size cannot reuse a cursor.
Missing or mismatched source rows fail closed instead of becoming another book
or a neighboring line.

Retirement revokes the lifetime fence before canceling tracked search work,
retires/drains the original reader, and awaits all query tasks. Synchronous
native work already underway is drained. No forced native interruption,
transaction rollback or continuous single-lease guarantee across separate hit
hydration operations is claimed.

## New focused validation

`Tests/OtzariaSharedZayitTests/OtzariaSharedZayitTests.swift` adds:

1. An absent-artifact case proving runtime construction fails without creating
   corpus files or exposing a fake production provider.
2. An original iOS binary case that searches an existing paired fixture,
   resolves the exact hit through the shared provider, checks actual decoded
   text and citation identity, then verifies retirement rejects later work.

The iOS case requires the original artifact plus the existing fixture and exact
expected source supplied by the native owner:

```text
OTZARIA_ZAYIT_TEST_CORPUS_ROOT
OTZARIA_ZAYIT_TEST_PROFILE
OTZARIA_ZAYIT_TEST_PROFILE_VERSION
OTZARIA_ZAYIT_TEST_QUERY
OTZARIA_ZAYIT_TEST_BOOK
OTZARIA_ZAYIT_TEST_LINE
OTZARIA_ZAYIT_TEST_TEXT
```

The test never creates a replacement Tantivy index. A skipped iOS case provides
no original-engine acceptance. Root is the sole native runner. Parent job
`882db82320c5` tested public source `f09c1c68a26b95e036b2bf380025c2c74d872db2`
(tree `e05c47f4ac68401589cc62009dae249bcfd01ea3`): the five exported-facade tests
and absent-artifact case passed; the actual iOS engine fixture was explicitly
skipped. All 322 admitted input files were unchanged. The original thirteen-reader
evidence remains separate; this source lane did not rerun it.

## Remaining acceptance and limits

The original checked producer locks at
`65d0a2625b2aec09d8478b97ba9fc77d751742af`, paired producer publication,
real App Group entitlements, iOS native validation and
actual consumer adoption still need their own acceptance evidence.
Opening the original engine is not a full hash of every index byte.
The old frozen app writer is not credited as repaired.

Each operation currently opens and closes the original engine to keep handle
lifetime within the shared lease. Stable-key lookup uses the original catalog
loader. Real-corpus latency and A11 performance are not established.
PRO-03 remains the only owner of final integration, merge and release.
