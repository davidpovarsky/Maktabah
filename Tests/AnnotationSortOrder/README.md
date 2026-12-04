# Original annotation sort ordering

The original AnnotationTreeBuilder comparator negated its ascending Boolean for
descending order. When two annotations had equal effective sort keys, both
directions, including a self comparison, returned true. The comparator is used
by the existing recursive children.sort and original insertionIndex helper.

This leaf changes only Source/Features/Annotations/Database/AnnotationTreeBuilder.swift
(+3/-2). It reverses the input operands for descending, then uses the entire
original field/tie comparison body unchanged. Equal keys now return false in
both directions. No tie-break by annotation ID, title, stored note or another
field was added.

## Actual checks

| Run | Compilation | Result | Observed behavior |
| --- | --- | --- | --- |
| Baseline, 2026-12-04 06:00:09–06:00:20 UTC | Swift 6.4.3, exit 0 | 34 passed, 16 failed | All four descending fields returned true for self/equal comparisons. Real sorting changed IDs [2,1,3,4] to [4,3,1,2]; the original insertion boundary was 4 instead of 0. |
| Candidate, 2026-12-04 06:01:29–06:01:38 UTC | Same compiler, exit 0 | 50 passed, 0 failed | Strict self/equal comparisons, original equal-row sorting/insertion behavior and all original field/tie precedence controls passed. |

The 50 checks comprise 32 self/equality/actual sorting/original insertion checks
across createdAt, context, page and part in both directions, plus 18 explicit
primary/secondary/tertiary precedence controls. The case-equivalent context
strings and differing annotation IDs/notes ensure ties remain ties.

Both runs use strict Swift 6 mode on Linux and one compiler job. The exact same
Cases.swift, runner, class shell, compiler binary and four complete production
files are used. Only the extracted production comparator changes. Raw INPUTS,
RESULT, compiler stdout/stderr and case results are under evidence/.

## Exact source boundary

The runner extracts the original private compareAnnotationProperties method
byte-exactly, between its declaration and the following maxCreatedAt method.
It does not replace the method's visibility or any expression. A declared
OriginalAnnotationComparator class shell holds its original sortOption and
calls that method. No tree store, queue or lifecycle is substituted.

Four original production files compile unchanged and in full:

- Source/Features/Annotations/Models/Annotation.swift
- Source/LibraryBackend/LibraryBackendModels.swift
- Source/Features/Annotations/Models/AnnotationSortOption.swift
- Source/Extensions/RandomAccessCollection+Insertion.swift

The body containing every original comparison field/tie rule is identical
before and after: SHA256
6d3449060e88be30ef69dce5e1926a94cec2a6ab9ed8e3a0496917f6ee24f83f.
All bytes outside the comparator in AnnotationTreeBuilder are also unchanged.

This establishes the pure comparison contract and its behavior in actual
Swift sorting and the original insertion method. It is not compilation or
acceptance of the full AnnotationTreeBuilder, Combine event flow, database,
annotation store, UI, native App, physical device or complete product. No
database, UserDefaults, SDK, Apple job or filtered AnnotationImportSafety
execution occurred.

## Ownership and provenance

Base: 0b97393ad2d811304d54f3ba49497e0554eeafd2.
Base tree: 1fdec9737d122306fe043193d81003f3a7929d2c.
Branch: otz/completion-annotation-sort-20261204.
Asana allocation: 1221156736565114, under UD-G4 1221057624104943.

The affected method is UPSTREAM_OWNED: its baseline bytes are identical to
maintained upstream bismillah-100/Maktabah at
4203de5fd77beb119e5826e039be1a61325f7be0. Its method SHA256 is
c018fa02e75630d2107875ca2d2592392422453b138b1acde51fbcfe55630c23.
The full current fork file contains other historical differences from that
upstream; all are preserved. No upstream sync or general tree refactor is
included. The new Tests/AnnotationSortOrder directory is downstream verification.

The comparator is private and used by the original tree's sort/insertion
routes, so correcting its direction handling is smaller than adding a parallel
comparator/adapter and changing callers. Field semantics, grouping, visibility,
storage, source identity and persistence are untouched.

Fresh 05:53:53 UTC owner-aware checks covered 128 actual GCP worktrees:
117 exact paths clean, nine existing historical read failures, and two already
documented FINAL03 bulk-absent/empty-index checkouts. No matching cwd processes.
Current Asana/Heartbeat and Reader/UI confirmation established a disjoint scope.
Original OS/SDK/native/release and all other annotation owners remain reserved.

Rollback is only the three-line method delta; there is no data migration or
persistent-state rollback. Re-review the narrow correction at the next upstream
sync. Root owns independent review and normal integration.

## Reproduction

Use an unused output directory and the installed Swift compiler:

~~~sh
python3 Tests/AnnotationSortOrder/run.py \
  --repo /absolute/path/to/checkout \
  --output /absolute/path/to/new/sort-proof \
  --swiftc /absolute/path/to/swiftc \
  --label candidate
~~~

The runner refuses an existing output directory, records exact source/extraction/
shell/test/compiler hashes, and uses an isolated module cache. Running the same
harness against the immutable baseline reproduces the 16 failures.

Original executed GCP proof:
/mnt/development/projects/evidence/otz-completion-annotation-sort-29cba681.
