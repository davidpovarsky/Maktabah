# Current-book annotation read lifetime

## Outcome

The original book-annotation list now accepts only its current load, current book, and original annotation-database connection. The same 26 controlled groups and 110 assertions changed from 8 PASS / 18 FAIL to 26 PASS / 0 FAIL. Both runs compiled successfully on the Scaleway Mac, and neither run had a fixture failure.

This is a next-wave consumer change. It does not alter the frozen first-release execution copy.

## Source and ownership

Base: b87628ddbfacf89e2efa38df3621a5105b460e39.
Branch: otz/integration-book-annotations-lifetime-82e3b3e5.

Only product file:
Source/Features/Reader/ViewModel/BookAnnotationsViewModel.swift.

Before: 9e6028ee52ece87263b84b6ab86b5adcea7e6d1642573ca5f6b118ba94a1bd9b.
After: 2f3656998359feea728c7fc6085df4d56d1874349c2cea2ada234b938865d40a.

The upstream file has four narrow changes: a changed-book observer, a private load generation, request/connection capture before the original await, and current-request/connection validation before the original publication. PRODUCT-INVERSE.json reconstructs every original byte outside those exact replacements. No SDK, store, repository, tree builder, project, dependency lock or release input changed.

## Concrete failure and behavior

The original detached read could finish after a newer same-book reload and replace the newer rows with older data. This could hide a newly saved annotation or restore a deleted annotation in the displayed list. It could also publish after cancellation, a book change, or retirement/replacement of the annotation connection.

Each admitted read now captures its generation and the original repository's existing connection. The original capture method obtains the SQLite handle and one-way AnnotationLocalEditorLifetime under the existing state lock, without opening a database or migrating anything. Completion requires that the task is not cancelled and that the request generation, book ID, handle and lifetime still match.

Changing the book retires pending reads and clears only the old book's list, filtered projection, scroll target and loaded flag. Assigning the same book preserves accepted rows and scroll state. The original tree lookup, store fallback, filter, current-query application and successful publication statements remain unchanged. A disconnected store cannot be treated as a current owner merely because a cached tree still contains rows.

A task cancelled before entry does not claim a book or supersede an already-admitted live request. Cancellation after entry prevents publication, and a cancelled newer request does not revive an older superseded completion.

## Verification

| Run | Original/product SHA | Compile | Groups | Assertions | Fixture errors |
| --- | --- | --- | --- | --- | --- |
| baseline01 | 9e6028ee… | 0 | 8/26 PASS | 110 | 0 |
| candidate01 | 2f365699… | 0 | 26/26 PASS | 110 | 0 |

Baseline finished 2026-12-06 03:41:12 UTC; candidate finished 03:43:54 UTC. Original mac-storage 512 MiB reservations and workspace locks were used independently and closed in finally. Candidate admission accounted for the live root preparation reservation. The compiler was Apple Swift 6.4 with the installed macOS27.0 SDK, through /Applications/Xcode.app; no simulator or app compiler was started.

Both runs use the same fixture (60c6bd4a48a51b994dd5adb57bf03233d83cb99768ac987fb87485d2806cab8d) and runner (89215873bc0a57da6a2dfc00241eee02776455e1d56f14e0c1055a770169a712). The complete original BookAnnotationsViewModel is compiled verbatim. The original AnnotationLocalEditorLifetime, AnnotationLocalEditorConnection and captureLocalEditorConnection declarations are also compiled verbatim from their committed source. Their hashes and compilation input bytes are recorded.

Store/tree reads, annotation records and SQLite installation are explicit controlled external boundaries. The tests cover reversed same-book/store/tree completions, empty/new/deleted-row results, different-book and ABA changes, pre-entry and in-flight cancellation, preserved accepted state, original connection retirement/replacement/disconnection/same-path reopening, current-owner loading, original filter behavior, tree fallback, and actual Combine event delivery.

No real SQLite read, Store cache validation, native editor, UIKit/SwiftUI mount, full-app or cross-app acceptance is claimed. This is returned-read validation before synchronous MainActor publication; it does not claim atomicity against a repository retirement on another thread immediately after the last check. The queued observer Task admission is unchanged. These boundaries are explicit in the independent Core source review.

## Reproduction

Use a new absolute output directory whose physical parent already exists:

    DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
    /opt/homebrew/opt/python@3.12/libexec/bin/python3 -B \
    Tests/HQ/unified-editors/book_annotations_lifetime_controls.py \
    --source . --output /absolute/new/output

For the original source add:
--source-ref b87628ddbfacf89e2efa38df3621a5105b460e39.

Do not repeat these tests for unchanged inputs; the captured pair already supplies component evidence. An independent Core review read the actual delta and original ownership source without rerunning the matrix.

## Retained evidence

RAW.tar.gz preserves both real test binaries, all controlled source inputs, every case output, compile commands/logs and storage/supervisor records. The two generated module-cache directories are excluded from transport and remain physically retained in the owned workspace. No product binary, raw result or original input was deleted.

Physical source and evidence:
 /Users/m1/builds/otz-integration-book-annotations-lifetime-82e3b3e5

The initial source-preparation call failed the original mac-storage precondition because the workspace directory did not yet exist. That failure occurred before clone, source creation or native work. The corrected source-only preparation and its receipt are retained; it is not a product RED result.

## Remaining Unified Documents scope

This work protects the existing app's list of original annotations; it creates no document ID, editor, store, serializer or new shared contract. The shared Notebook/Anytype borrower/drain requirement remains a separate original-producer handoff. The actual f34/50b source and existing native02 public/SPI graph review did not find the four named symbols; a semantic review of capabilities under other names is in progress. The downstream unavailable annotation remains preserved pending an authenticated original handoff. UD-G5 source navigation and the full UD-G6 app matrix remain open.
