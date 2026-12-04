# Original macOS annotation RTF book titles

The existing native export route, AnnotationMenu.exportToRTF, calls the original
AnnotationRTFExporter. Its metadata previously looked up only booksById by the
legacy integer. A valid annotation with a qualified Sefaria/Otzaria locator or a
negative registry surrogate could therefore export "<Unknown Book>". A qualified
locator alongside a colliding positive legacy ID could export the wrong book.

## Product change and ownership

The single production change is in
Source/Features/Annotations/macOS/OutlineView/AnnotationRTFExporter.swift:

~~~swift
let kitab = annotation.resolvedBookTitle
~~~

This hooks the upstream exporter into the existing downstream title-resolution
extension. It preserves the complete exporter, metadata format, tree traversal,
AppKit serializer, note/context text, colors, underline/highlight and RTL styles.
No new title resolver, editor, storage, schema, provider or SDK was created.

| File | Classification | Provenance and scope |
| --- | --- | --- |
| Source/Features/Annotations/macOS/OutlineView/AnnotationRTFExporter.swift | UPSTREAM_OWNED; necessary minimal integration hook | Baseline blob a74c9ded9b86bc6c8c06cf0bbe49398acf545017, identical to live upstream bismillah-100/Maktabah main 4203de5fd77beb119e5826e039be1a61325f7be0. Exactly one title-expression substitution. |
| Tests/AnnotationRTFBookTitleExport/ | DOWNSTREAM_OWNED verification | New focused harness, declared metadata ports, raw evidence and this record. |

Immutable downstream base: 8aa65263ab2d903798e36c7d353e766ad4fda128
(tree ec3f3cce2bc2813b933abed5ddff98806e21536e).
Branch: otz/completion-annotation-rtf-title-20261204.
Asana scope: 1221156415085727, under UD-G4 1221057624104943.
Fresh owner-aware worktree/Heartbeat/source checks preceded allocation. Original
FINAL03 OS/App, FINAL05 SDK, PRO03 producer/release and peer Reader/Core paths were
excluded. Root owns integration and review.

An additive replacement exporter would duplicate original AppKit behavior. The
existing private metadata builder has no injection point, so one call to the
already-established downstream helper is the smallest connection. Restore the
previous one-line lookup to revert this hook; there is no migration or data
rollback. Re-review the hook when syncing upstream.

## Actual execution

Both runs used Xcode 27.0 (27A266a), Apple Swift 6.4
(swiftlang-6.4.0.34.1), macOS 27.0 SDK, arm64 macOS 15.0 deployment target,
strict Swift 6 mode and one compiler job. No package resolution or App build ran.

| Run | Compile | Behavioral checks | Result |
| --- | --- | --- | --- |
| Baseline, 2026-12-04 05:43:29–05:43:36 UTC | Exit 0 | 22 passed, 10 failed | Nine decoded metadata titles were "<Unknown Book>"; a colliding legacy ID returned the wrong book. |
| Candidate, 2026-12-04 05:44:45–05:44:51 UTC | Exit 0 | 32 passed, 0 failed | Correct qualified titles and the existing missing-source fallbacks. |

The same cases, ports, compiler and seven complete production source files ran
twice. Exact input comparison proves only the exporter changed. The baseline and
candidate input, result, stdout and stderr records are retained under evidence/.
The real AppKit rtfData result was decoded by
NSAttributedString(data:options:documentAttributes:) in every title scenario.

The eleven title scenarios cover a normal positive legacy ID, cached Sefaria and
embedded Sefaria titles, Sefaria work-key fallback, Otzaria "book:" and numeric work
IDs, negative surrogate lookups with/without cached titles, qualified-source
priority over a colliding legacy ID, and missing positive/negative sources.
The checks also retain Unicode context, optional notes, Arabic metadata labels,
Hebrew tags, original spacing, RTL paragraph style, highlight/underline and
nested node ordering. Eleven additional roundtrip checks compare decoded RTF
text with the original attributed output.

Missing-source text intentionally follows the existing resolvedBookTitle
policy used elsewhere in the original UI: "ספר #404" or
"ספר לא מזוהה (-404)", instead of the exporter's independent English fallback.

## Exact qualification and limits

Compiled unchanged, in full, alongside the baseline/candidate exporter:

- Source/Features/Annotations/Models/Annotation.swift
- Source/Features/Annotations/Models/AnnotationNode.swift
- Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift
- Source/LibraryBackend/LibraryBackendModels.swift
- Source/Extensions/Date+Formatting.swift
- Source/Extensions/PlatformColor+Hex.swift

MetadataBoundaries.swift explicitly supplies only in-memory library/registry
metadata. The original resolver body executes; these boundaries do not prove
database lookup, registry persistence or catalog loading. The real
LibraryDataManager.getBook first checks its cache, may fetch missing books using
its original database, then returns the requested records; that implementation
was read, not executed or replaced in production.

Compile-only repository/index ports for an unrelated sibling in the complete
resolver file terminate if invoked. No repository, SQLite, UserDefaults, CloudKit
or SDK is opened by this test. Compile-only generated localization accessors let
the complete original AnnotationNode build without Xcode; DateBucket
localization is outside this test.

This is native AppKit component acceptance, not a mounted annotation menu,
application build, OS share sheet, external RTF application, physical-device,
full-project or three-editor acceptance. The existing App/native owners retain
those gates. No filtered AnnotationImportSafety execution or underlying database
operation was retried.

## Reproduction

On macOS, with the actual Xcode SDK and an unused output directory:

~~~sh
python3 Tests/AnnotationRTFBookTitleExport/run.py \
  --source-root /absolute/path/to/this/checkout \
  --out /absolute/path/to/your/unused/rtf-proof \
  --label candidate
~~~

The runner copies the exact seven production files and two Swift test files into
that new output directory, records hashes/command/toolchain, compiles with an own
module cache, and runs only the native RTF component. Existing directories are
refused. No shared compiler or package cache is used. An unchanged baseline
checkout can run the same harness to reproduce the ten failures.

Original executed Mac namespace:
/Users/m1/validation/otz-completion-annotation-rtf-title-29cba681.
