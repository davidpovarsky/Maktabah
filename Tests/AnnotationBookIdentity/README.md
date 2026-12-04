# Original annotation book-group identity

## Problem and change

The original full tree groups annotations by book ID, but its view projection previously identified a group using only kind and title. Two books named “Shared title” therefore produced one distinct root section identifier. The existing UIKit snapshot consumes these projected identifiers; this component proves the duplicate input, without claiming a mounted UIKit crash or UI acceptance. The incremental missing-book path also created multiple “Unknown Book” groups with the same identifier.

This change backports the original optional bookId mechanism from bismillah-100/Maktabah at 4203de5fd77beb119e5826e039be1a61325f7be0:

- AnnotationNode carries a defaulted, optional bookId.
- All three original book creation sites populate it; the original incremental lookup checks an existing matching bookId before its legacy child fallback.
- All three original filter copy sites retain it.
- The original value projection identifies a book with group-book-<bookId>, retaining the upstream first-child fallback for legacy nodes without metadata.

Only four product files change, with 15 insertions and one replaced line. The Node class, full book population member, ID member and entire filter match the original upstream implementation exactly. Current “Unknown Book” fallback text, nil fallback title metadata, book.normalizedBook, locks, queue/event wiring and native routing hooks remain unchanged. The accepted DateBucket correction and descending comparison are byte-identical to the parent.

Existing non-book and annotation ID behavior remains unchanged. Node equality and hashing still use object identity; this is not a schema, persisted ID or migration change.

## Actual component result

| Phase | Host | Symbols / compiler | Runtime / wrapper | Checks |
| --- | --- | --- | --- | --- |
| baseline01 | Mac2 | 0 / 0 | 1 / 1 | 66 passed, 80 failed |
| candidate01 | Mac1 | 0 / 0 | 0 / 0 | 146 passed, 0 failed |

Both runs took about 6.1 seconds. All symbol, compiler and runtime diagnostics are empty. Baseline and candidate execute the same 146 named assertions. The 18 input paths are identical; 14 hashes are unchanged and only the four allocated product paths differ. The Cases, metadata boundary, runner and generated string symbols are unchanged.

Mac2 candidate admission did not start because free memory was 20%, below the 30% admission threshold. Its fit and explicit no-execution receipt are retained. The candidate ran once in a separate namespace on Mac1 after a fresh fit showed 54% free memory, ten logical CPUs and only the retained idle original Markdown endurance process. The candidate's final owned-process list is empty.

This is an explicitly attributed cross-host pair. Both actual compiler binaries hash to 84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7. The manifests have identical macOS 27.0, Swift 6.4, Xcode 27A266a, macOS 27 SDK, arm64 macOS 15 target and one-job settings. OS framework binaries were not hashed.

## Source qualification

Eleven complete original production files are compiled: AnnotationNode, Annotation, LibraryBackendModels, BooksData, AnnotationTreeFilter, AnnotationSortOption, AnnotationChangeTypes, RandomAccessCollection+Insertion, String+Arabic, String+ArabicDigits and StringInterner. String symbols are generated from the actual original Annotation catalog.

The runner extracts eleven entire original TreeBuilder members byte-for-byte, including populateBookTree, handleAddBookGrouping, findOrCreateBookNode, the original sorting/comparator chain and displayTitle. These run inside an explicit test-only class shell that supplies sort options, actual Combine.PassthroughSubject and access wrappers. The original initializer, event subscription, Store and dispatch queue are outside this fixture.

The whole original AnnotationSearchScope and SwiftUIAnnotationNode declarations are extracted without changes. The only ancillary text helper extracted is the exact original String.removingHarakat member, needed by the full original Arabic normalizer. No replacement grouping, identity, sorting, filtering or normalization algorithm is supplied.

MetadataBoundary.swift is the sole dependency port: a read-only in-memory LibraryDataManager.getBook returning complete original BooksData values. It does not execute a database or claim real backend availability. The incremental original producer publishes real AnnotationTreeDiff values through Combine.

Raw manifests retain the complete original source hashes, original Git blobs, extracted member hashes, generated source hashes, compiler commands and toolchain. Thirteen extraction records are compared; ten are unchanged. The three changed extraction records are the two allocated book producer members and the complete value declarations containing the allocated ID branch.

## Coverage and limits

The controls exercise full and incremental creation of same-title known books and distinct missing-book IDs; original annotation insertion, sorting and diff values; empty group reuse; title changes and child reordering; all three filter-copy paths, combined filtering and an empty self-matching group; original legacy nil-metadata fallback; and unchanged tag, date, root, annotation, reference equality/hash, normalizer, digit conversion and filter behavior.

The deliberately changed-child controls prove ID projection and reuse when existing book metadata matches the request. They do not establish rejection or repair of contradictory mixed-book groups. The original upstream child fallback remains intact for lookup requests without a matching metadata branch. No actual original producer/filter path creating contradictory groups was established.

This accepts the original component behavior only. It does not accept the full tree queue/event lifecycle, storage/database, annotation import, SDK, mounted UIKit/SwiftUI, physical device, backend metadata or full application. The unavailable AnnotationImportSafety execution was not retried.

## Reproduction and retained evidence

On an authorized Apple host with an independent output directory:

    python3 Tests/AnnotationBookIdentity/run.py \
      --source-root /absolute/path/to/checkout \
      --output-root /absolute/path/to/new/own-output \
      --phase candidate \
      --source-sha <immutable-parent-or-commit>

The runner rejects existing output directories, generates the original symbols, compiles with one job and its own module cache, preserves all streams, and propagates symbol/compiler/runtime failure. It rejects missing/empty check rows, inconsistent pass/fail counts and duplicate check names.

The receipt directory contains both original runs, exact generated members, direct wrapper exits, original and candidate host-fit records, the declined Mac2 admission, the matched compiler binding and PAIR-COMPARISON.json. BASELINE-SOURCE-QUALIFICATION.json proves all original source inputs matched the immutable parent before any product edit. PRODUCT-DIFF-QUALIFICATION.json records preservation checks and the exact upstream matches.

Parent: bbc02bed5f7349450ea3a97f7301714af2ad8f99.
Branch: otz/completion-annotation-book-identity-20261204.
Asana allocation: 1221159129545323 under UD-G4 1221057624104943.
Canonical GCP evidence: /mnt/development/projects/evidence/otz-completion-annotation-book-identity-29cba681.

Rollback is confined to reverting these four product changes; retain the prior DateBucket and comparator corrections and all other owner work. Broader original editor and application acceptance remains open.
