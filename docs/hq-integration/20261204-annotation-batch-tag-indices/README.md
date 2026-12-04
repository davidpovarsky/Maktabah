# Original annotation batch tag removal indices

The existing batch tag path removed empty root groups while visiting them from the front. Later removals therefore reported shifted indices. The original outline consumer groups those values into an `IndexSet` for the pre-update outline; two distinct roots could collapse to one index or remove the wrong root.

The product correction changes only the outer loop in `processBatchTagUpdates` to visit `root.children.reversed()`. Removing a later group first preserves the original indices of earlier groups. Original child-removal semantics, retained node updates, additions, consumer methods and prior accepted annotation fixes are unchanged. This is a minimal correction to the current immediate-removal implementation; it does not import the upstream implementation's different whole-parent semantics.

## Immutable source and scope

- Base: `877845cfb528f0681daf3d2273968db26a2cf31f`.
- Branch: `otz/completion-annotation-batch-tag-indices-20261204`.
- Product: `Source/Features/Annotations/Database/AnnotationTreeBuilder.swift`.
- Source SHA-256: `de5174027b0961dd0636bbee8c8c4c338706c61c1ac120cb7ea354bf7ac63bbd` → `d669cbad3c2bd336d1d376bdf5a27242f1b1b0f56d094d7132621a4c5d54dac6`.
- Focused controls: `Tests/AnnotationBatchTagIndices`.

The whole-file inverse proves that all other product bytes are preserved, including the previously accepted single-delete reverse traversal, comparator, book identity and untagged update fixes.

## Actual matched component proof

| Phase | Product controls | Setup controls | Symbol / compile / runtime / wrapper |
| --- | --- | --- | --- |
| Original `baseline02` | 255 pass, 30 fail | 36 pass, 0 fail | 0 / 0 / 1 / 1 |
| Fixed `candidate01` | 285 pass, 0 fail | 36 pass, 0 fail | 0 / 0 / 0 / 0 |

Both phases used the same 285 ordered product assertions and the same 36 separately counted setup assertions on the same observed Mac2 host and Apple toolchain. Compiler and runtime diagnostics are empty. No owned process remained after either phase.

The 30 original failures are exactly the original root indices, the consumer's resulting `IndexSet`, and the independent projection of the captured pre-event roots, across ten scenarios. The other controls verify original event envelopes, metadata and title updates, surviving identities, child removals, additions and the consumer's phase sequence. The tests exercise both `.updated` and `.batchUpdated`.

Fourteen explicit scenarios cover single and multiple annotations; adjacent and nonadjacent emptied groups; groups with multiple children; mixed retained updates/removals/additions; existing expanded or collapsed destinations; new and existing destinations; untagged transitions; metadata-only edits; partial child removals; the original sanitizer; and a real tag whose title is the localized Untagged title. Additional controls retain nil-diff, large-diff, empty-batch and nil-ID behavior.

## Execution boundary

Twelve complete original Swift sources, including the whole builder and its actual Combine subscription/serial queue, are compiled. Eleven exact original members are retained in four explicit declaration shells: the pure sanitizer, original defaults, original normalizer and all three outline update/removal/addition consumer methods. The original string catalog generates its actual symbols. The command contains twenty Swift inputs.

The Store event/read endpoint and book metadata are explicit memory-only ports. Original Store and Repository initializers, database/import operations, CloudKit and disk storage are not executed. Only the process-local volatile defaults domain is temporarily set and restored.

The original consumer constructs real Foundation `IndexSet` values and invokes recorded `NSOutlineView` methods. Fixed pre-event rows and expansion state are declared receiver fixtures; two real AppKit columns supply the column count. The recording overrides do not call super for update/removal/insertion. A separate captured root list is projected with real `NSMutableArray` operations. This proves API inputs and the model/consumer contract, not a rendered or mounted outline transaction, App, SDK, device or release acceptance. No window or HID operation is used.

Original multi-child semantics are preserved: earlier removed children produce child entries and the last remaining child produces the root entry. Reversing the outer loop changes cross-parent visitation order; the assertions deliberately preserve identity/value sets, final sorted state and consumer phases without claiming the old cross-parent sequence.

Every retained group key in these fixtures keeps an original child. **An emptied root recreated under the same tag key during additions, such as swapping sole annotations between two tags, is outside this proof.** No claim of coverage or repair is made for that distinct case.

## Preserved setup failure and evidence

`baseline01` is an unqualified compile failure: the first fixture attempted to call the original private initializer. The only fixture correction was `AnnotationTreeBuilder()` → `AnnotationTreeBuilder.shared`. It ran no product assertions. The original sources and all assertion logic remained unchanged; its diagnostics and immutable inputs are retained.

`PAIR-QUALIFICATION.json` binds 130 raw files, all 131 archive entries, 46 matched input snapshots, 22 exact member extractions and eight reconstructed declaration shells. Only the allocated product input changes across the qualified pair's 23 inputs. `RAW-EVIDENCE.tar.gz` retains all three attempts, commands, inputs, generated files, output, result, wrapper and actual capacity/process receipts. It excludes compiler caches and the executable.

The same observed host, OS/toolchain strings and compiler bytes are recorded; individual Apple framework binaries are not separately hashed. Prior App/native receipts remain attributable to their original inputs. No existing full App or release gate is replaced or claimed as passed.

The committed runner propagates symbol, compiler and runtime failures, validates the exact assertion inventories, rejects setup errors or changed inputs, and keeps product and setup totals separate.
