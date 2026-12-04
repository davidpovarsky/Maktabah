# Preserve the annotation menu context after a swipe deletion

## Product change

The original macOS annotation outline reuses a persistent `deleteMenuItem`.
Its swipe handler placed a row number in `representedObject` and left that
number there after the synchronous `deleteItem` call returned. A subsequent
context-menu deletion could therefore use the old row number instead of the
current selection. This is especially visible after the original outline is
refreshed and the row numbers shift.

The only product change is two lines in
`Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDelegate.swift`:
save the previous `representedObject`, then restore that exact value with
`defer` around the existing assignment and synchronous delete dispatch. This
preserves nil, integer and arbitrary object payloads, including nested calls.
The original weak-owner guard, row eligibility, localized title, style, icon,
assignment and delete call are unchanged. No menu, data-source, Store,
ViewModel, editor, schema or event-processing implementation is modified.

The base is `9d7aa7a6f11d75a425c47ccc6262e1dc4ba1b5c1`. The product SHA-256
changes from `2037fd53d8cbc5ece5434b1f3fc19094b1231dd7910d3bb95fb65ba22cb632ec`
to `cae7a843ca52db9b52f9c4e87352287e655c027254c89fc9a13db745feaee3b7`.
Removing exactly those two inserted lines recovers the complete original file.
The same unscoped assignment is present in the inspected original upstream
`4203de5fd77beb119e5826e039be1a61325f7be0`; this patch is a minimal local
correction, not a claim that an upstream fix was imported.

## Qualified original-source pair

Both phases ran once on the same Mac and used the same frozen fixture,
controller, source closure, catalog, compiler, SDK and control inventory.

| Phase | Product checks | Separate setup checks | Compiler | Runtime / strict wrapper |
| --- | --- | --- | --- | --- |
| Original `baseline01` | 39 pass, 22 fail, 61 total | 8 pass, 0 fail | 0 | 1 / 1 |
| Corrected `candidate01` | 61 pass, 0 fail, 61 total | 8 pass, 0 fail | 0 | 0 / 0 |

All 61 product names and expected values are identical. Exactly 22 actual
observations change, and they are exactly the original 22 failed controls.
All eight setup rows are byte-identical. These setup checks are reported
separately and are not counted as additional product assertions.

In the first sequence, a real unmounted outline contains a book root followed
by notes A, B and C. The original handler deletes A at row 1. The explicitly
declared in-memory refresh then leaves B at row 1 and C at row 2. After selecting
C, the original menu consumer requests deletion of B: its request list is
`[101, 202]`. The corrected handler restores the menu's original nil payload,
so the unchanged consumer follows the actual current selection and requests
`[101, 303]`. The multiple-selection sequence similarly changes the observed
requests from `[101, 202]` to the independent expected `[101, 202, 404]`.

Other controls cover integer and object payloads, object identity, missing
outline, invalid row fallback, nil annotation ID, a thrown Store-boundary error,
successful and failing nested dispatch, a retired weak owner, leading actions,
tag/untagged/date-group eligibility, book-group deletion, repeated swipes and a
tag leaf. The original consumer's synchronous error and early-return behavior
is preserved. The error fixture records the original error text and request
ordering; it does not run database deletion.

## Exact execution boundary

The committed runner is
`Tests/HQ/annotations/AnnotationSwipeDeleteRoutingControls.py`, SHA-256
`61cb6248956c9b3b141b0273fc8602896450d811b2ea70b540d7082aa8165ec6`.
It uses five complete original Swift model/logger files and 24 verbatim
original members plus two original declarations in an explicit class shell.
The original annotation catalog produces actual compiled resources and Swift
symbols. There are 13 original source/reference inputs plus the runner;
the actual Swift command has eight inputs: five whole originals, the declared
original-member component, the control driver and the generated symbol file.

The test-only substitution changes one row-action constructor name to a
factory that captures the unchanged original closure and returns a genuine
`NSTableViewRowAction`. The exact inverse is retained. The driver directly
invokes that captured closure on the main actor. It uses real `NSOutlineView`,
`NSMenu` and `NSMenuItem` objects, actual row/selection APIs and the original
menu/data-source/delete members. All outlines remain unmounted. Seventeen
native outline setups, 20 actual native row-action constructions and two
original menu selector/target checks feed the eight aggregate setup checks.

The `AnnotationStore` source is a reference only. The compiled deletion/error
endpoint, ViewModel read values and between-command tree refresh are explicit
memory ports. Unused editor/tag commands fail the fixture if reached. The pure
original member extractor is loaded from its original Python function AST;
the old test module's main routine is never executed.

This is original-member component acceptance. It does **not** claim a mounted
swipe gesture, `NSApplication` action dispatch, rendered cells, editor/nib,
original Store/SQLite/CloudKit persistence, full application, SDK, extension or
release acceptance. No old broad suite is replayed or attributed to this pair.

## Environment, termination and retained diagnostics

The host was `b9c3396a-d75c-4700-870e-9cb7387c97ae`, macOS 27.0 on arm64.
Both phases used Apple Swift 6.4 (`swiftlang-6.4.0.34.1`), explicit macOS 27.0
SDK, the same `arm64-apple-macos15.0` target and a single compiler job at nice 10.
The resolved compiler SHA-256 is
`84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7`;
SDK settings SHA-256 is
`90a738dbf3fd88e7f6d35646e19d3a8a716923b9773ce1b67260466d9ceed370`.
The actual commands, resolved paths, effective environment, private caches,
TMPDIR and source pins are recorded per phase. Apple framework binaries were
not separately hashed.

The reviewed controller SHA-256 is
`05a12114dd76f8962d568e174dcf4dcf5b5a1741cf0173c212fee64cc48abcdb`.
It admitted each phase from fresh actual pressure, memory, disk and process
observations, using exact own cwd/PID/ancestry checks. Available-memory
estimation includes free, inactive and speculative pages; purgeable pages are
recorded but not added again. Both complete owned process groups are empty at
termination. Neither phase timed out or sent cleanup signals. Foreign jobs
and owner scopes were preserved.

Both compiles retain the same test-only warning that the weak `weakOwner`
variable was never mutated. Baseline stderr is 928 bytes and candidate stderr
is 929 bytes; replacing only each phase path makes them byte-identical. Both
runtime stderr streams are empty. The fixture was not cleaned up or rerun to
remove this warning. `PAIR-QUALIFICATION.json` records the raw and normalized
diagnostic hashes.

Native executable hash witnesses are retained in the raw archive. The original
executable is 1,277,336 bytes with SHA-256
`cc3ff9ea9d1c2db0846b9194f7c0f9e6e920c691820baa2437addf51c3999f8f`;
the candidate is 1,277,512 bytes with SHA-256
`16e0e032755634190536fe72f97f9257c298547df42b1a05763fbbe44c6a7906`.
The binaries remain in the isolated native namespace and are not included in
the archive. These are native-host hash witnesses, not a claim that the
packaging step downloaded the binaries again.

## Evidence and independent static binding

`NATIVE-RAW-EVIDENCE.tar.gz` contains 92 raw files plus its index, 93 members
total. Its SHA-256 is
`9fc064dfca066b6480b0d4dc5e7094863eaecdf4bea1aeca046c1ddc5693068b`
and size is 320,167 bytes. `RAW-INDEX.json` has SHA-256
`25c19194d21f513ee67930f9fddb9b8741ad2af25f51caa9f3d64ba0c3c70e3a`.
Every archived and mirrored byte was rehashed. The preliminary 47-file
baseline mirror was preserved byte-for-byte while the final pair was added.

`PAIR-QUALIFICATION.json`, SHA-256
`95b3e854c3959b2e17f3254c925130fa4a6160644ec47156877ead699e96ed94`,
joins 28 input snapshots, 52 member/declaration records, six generated outputs,
compiled resources, original Git blobs, actual command streams and all runtime
rows. Only the allocated product input changes; the other 13 inputs per phase
are identical. All generated code is reconstructed from the frozen original
inputs and declared shell. The whole source and generated component inverses
are checked independently of the runtime assertions.

`qualify_swipe_pair.py` performs this static binding without invoking the
native fixture, compiler or old test main. Its pre-execution draft remains in
the durable working evidence; the final addition only records the retained
warning normalization and executable witnesses. No runtime source, fixture,
control, controller or oracle changed after the paired execution.

`PRODUCT-QUALIFICATION.json` records the source-only scope and provenance.
`DIFF-CHECK.json` distinguishes the actual source/test whitespace check from
any verbatim raw patch-context diagnostics. Raw evidence is preserved as
executed, including warnings and the failing original control values.
