# Original Notebook saved-note receipt acceptance

The saved-note adapter must distinguish a refusal before writing from a failure to deliver a response after a confirmed write. The original Notebook SDK contract at submodule **7162a75e0c8d5783959aac69b7e049fea2c61165** reserves **NotebookEditorStorageError** for definitive no-write failures. Its original session releases a first pending save when it receives this error type.

## Reproduced behavior and correction

After validating a committed receipt, the original saved-note path could propagate unsupportedProjection or notFound from the original projection. It could also reject a malformed committed snapshot without retaining its already-validated receipt. The host then retained no delivery barrier for the confirmed operation.

Only the saved-note path in NotebookAnnotationStorage.swift changes. Once receipt validation succeeds, projection, response validation and ownership checking share a catch that retains the receipt and the pending original draft, then uses the existing post-commit delivery error. The existing retry guard blocks another submission. Invalid receipts still remain uncertain and may retry the same intent. Definitive first-attempt conflicts still allow correction. The existing FirstSave implementation is byte-identical.

## Run

Initialize the original Notebook submodule at the pinned revision, or provide an existing verified source directory:

~~~sh
python3 Tests/NotebookSavedReceipt/run.py \
  --swiftc /path/to/swiftc \
  --notebook-root /path/to/original/NotebookEditorSDK \
  --output /tmp/otz-notebook-saved-receipt
~~~

The output directory must be new. The runner verifies the three original Notebook files against their pinned Git blob hashes and compiles their unchanged contents. It compiles the exact production saved adapter/ports, projection and body-format value. Only platform/import guards and two concrete production-owner conformance declarations are omitted for the focused boundary fixture; no production method body is rewritten by the runner.

The session/domain boundary objects are explicitly test doubles. They supply committed or uncertain responses to exercise the original consumer behavior. These checks do not execute original SQLite transactions, render Notebook UI, replace an SDK, or establish full-app/three-app/native/signing/release acceptance.

## Results

Base: **e6d694a25cddb5683cdca075777ff71071a580f5**. Swift 6.4.3, x86_64 Linux, Swift 6 mode and warnings-as-errors. The acceptance source is identical in both runs.

| Source | Compile | Tests |
| --- | --- | --- |
| Original saved adapter | exit 0 | 7 passed / 6 failed; exit 1 |
| This post-receipt correction | exit 0 | 13 passed / 0 failed; exit 0 |

The six corrected cases cover an unsupported envelope, unsupported body, missing original source, source-witness mismatch, snapshot revision mismatch and returned-source mismatch after a validated committed receipt. Each corrected case verifies retained receipt/opaque prepared draft bytes, no second dispatch, and refusal to replace the pending operation.

Seven controls preserve successful save and cached acknowledgment; both existing ownership/delivery barriers; malformed receipt and lost-acknowledgment exact retry; a definitive pre-commit conflict; and an uncertain retry whose later conflict cannot erase the earlier possible commit.

The committed evidence contains baseline/fixed input hashes, compiler output, result metadata and raw test logs. Both input manifests identify the common base HEAD; the fixed source ran before its Git commit, so its input hashes bind the tested edits.

The FirstSave suffix SHA-256 is unchanged:
**761787d348b888400501fc69e2770bfb36a2671e6459a1bacf31dc8e0165bd06**.

## Current-head acknowledgment replay (2026-12-10)

Base **fb8e280c7dc06e341b3e81e180441bb2bfef84c1** retained a durable acknowledgment but returned its cached document on an exact retry without reading the original current head. A later writer or source change could therefore be hidden by replaying historical content. FirstSave already rereads its original saved owner.

The saved adapter now retains the acknowledged original snapshot, holds its existing busy guard across an original local.read(), rechecks ownership after the await, and compares the saved identity, source witness, revision and version. It also compares the complete projected document with byte-exact text and opaque data. If readback, validation or ownership fails, the known receipt remains behind the existing delivery barrier; the original write is never dispatched again. Initial Save, uncertain retry, the original SDK and the FirstSave suffix are unchanged.

The same expanded test input ran against baseline and fixed production source on Mac1 using Apple Swift 6.4, arm64 macOS 27, Swift 6 mode and warnings-as-errors:

| Source | Compile | Tests |
| --- | --- | --- |
| Baseline current-head replay | exit 0 | 12 passed / 9 failed; exit 1 |
| Corrected current-head replay | exit 0 | 21 passed / 0 failed; exit 0 |

The eight added cases cover an advanced revision, replacement operation, changed original source witness, changed opaque bytes, canonically equivalent but byte-distinct source, an original read failure, ownership loss during the await, and reentrant load/save while the read is pending. The existing successful replay control now requires a fresh original read. All twelve other original controls remain passing.

Exact input hashes, raw output, toolchain and provenance are in evidence/current-head-replay-20261210/. Both runs used the unchanged runner and the same three original Notebook contract files with their pinned Git blob checks. This is executed source-component verification with explicit boundary doubles, not full application, original SQLite transaction, UIKit interaction, device, signing or three-app acceptance. No new SDK, store, dependency pin, migration or release artifact was introduced.

Current upstream **bismillah-100/Maktabah** HEAD was verified as **4203de5fd77beb119e5826e039be1a61325f7be0**. The changed adapter and test tree are downstream additions and are absent from that upstream tree.
