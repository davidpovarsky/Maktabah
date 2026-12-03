# Original annotation native acceptance — 22 PASS

## Qualified source and result

The original `AnnotationFirstSaveAcceptanceTests` (9 methods) and `UnifiedAnnotationLedgerAcceptanceTests` (13 methods) executed once on Mac1 with Apple Swift 6.4 / Xcode 27.0 (27A266a). All 22 distinct XCTest cases passed, with zero failures or skips. Case execution took 1.405 seconds. The final warm compile and test command exited 0 after 85.219 seconds at 2026-12-03T22:43:32.953257Z. Strict source, original-body reconstruction and exact external-pin checks passed both before and after execution.

| Identity | Exact value |
|---|---|
| Tested local consumer | `a7f000545982e5b371e25094add6c4e5d122c4ca` |
| Published equivalent consumer | `c79967bbbc11206f6e9f99acee898bc60b40df64` |
| Shared consumer tree | `35ef6fc3fb8d86407f6038f5eb1bff460b66b514` |
| Tested original provider | `4cfeb1941dbe84778e04e46b2b13fe1a901f9688` |
| Published equivalent provider | `e835feb792f7ab87f4847772fe704e22d08c7878` |
| Frozen source packet | `d780e1f04e95c0e03079eb4e8e8d9a880f32ae78ee98da5cedaacb2b1676a80d` |
| Physical source inputs / production sources | 86 / 32 |
| Native job | `job_d42617eef953` |

`pass/QUALIFICATION.json` enumerates all 22 exact original case names, six provider module trees and the actual ASN.1 1.7.6, Crypto 3.12.3, TorahInspectorKit fc4b0aca and zstd 1.5.7 pins. The authoritative evidence is the original XCTest log. The requested `tests.xml` was not emitted; SwiftPM emitted `tests-swift-testing.xml` containing zero Swift Testing cases. That actual 180-byte report is retained and supplies no evidence for the 22 XCTest cases. No XCTest XML was synthesized. `pass/QUALIFICATION-CORRECTION.json` corrects the initial generic no-XML wording; the initial qualification, raw controller result and archive remain unmodified. Their `xmlProduced: false` flag checked only the requested `tests.xml` filename.

The component directly compiles the original production annotation repository, persistence, envelope store, first-save transaction, exchange ledger, carrier authority, SQLite implementation and original SDK source. It covers first-save inert preparation, atomic commit/rollback, same-operation replay, owner retirement and delivery suppression; retained annotation identity and history; monotonic consent/CAS, account/profile separation, durable reopen, revoked-consent rejection, and actual original Provenance callbacks. It does not substitute a database, native editor or storage engine.

## Actual compiler defects repaired

The first frozen 52d3 source graph reached its 900-second bound during compilation under fleet pressure, before any test case. Its warm build state was retained. A capacity-gated continuation then found an actual component membership omission: `AnnotationCloudEnvelopeStore.swift`. Commit `7a1b012a54d711cb9306c89f7ba8f640e930588c` included the entire existing 70,817-byte original source and updated the frozen inventory.

The next warm compile found the missing original `MaktabahUserDataEnvironment` and its storage/identity dependency closure. Commit a7f000 included the six full original storage and identity sources. It also separated the two existing App Group identifier declarations into the production `ITorahAppGroupIdentifiers` owner, preserved the existing container APIs as forwards and changed only the environment's constant-owner reference. Both original identifier strings remain exact.

The strengthened verifier reconstructs the complete previous container and environment source bytes from their immutable 7a1b Git objects. It does not slice or replace production source and does not import the unrelated SDK-only `ProviderSDKBoundary.swift` fixture.

The final invocation then compiled and executed all 22 original cases. All three earlier invocations had zero entered XCTest cases. They remain in `timeout/`, `missing-envelope-store/` and `missing-storage-owner/`, including immutable raw logs, controller results and explicit scope qualification. The first raw controller's historical `testsRun: true` field means the test command was invoked; its separate qualification records zero executed cases. There was no duplicate passing-case run.

## Evidence custody

Canonical Google evidence is under:

`/mnt/development/projects/evidence/otz-final04-native-20261203/`

Final archive: `annotation-components-a7f000-22-pass/evidence.tar.gz`, 15,806 bytes, SHA-256 `ff55410d87bf556899d7c63d0bfc593f00a458c476b8b3ebce2bdcc9a73585a4`. All 15 members were copied and read back byte-for-byte. The original Mac evidence, genuine Git checkouts and warm scratch are retained. No developer or user data was deleted. The five completed resolver-only caches were audited but not deleted because capacity recovered.

The native log is 13,929 bytes, SHA-256 `8d6189124e11205282971d6a6e403e903d3fab127fb7319970c62cfc3878cef9`. Qualification is 10,375 bytes, SHA-256 `6d3146f6145d98232045780aaeefdfdb59eb05bb9c3c55467f61efc40b6edd10`.

`FILE-HASHES.json` seals every copied receipt/log/archive/controller in this directory. The JSON source-verification receipts intentionally say native tests NOT_RUN because those scripts only inspect source; the separate actual execution qualification supplies the 22 PASS result.

## Scope still open

This is an actual native **annotation component** result with real SQLite. It does not qualify full UIKit editor assembly, the current original renderer ABI/resources, same-host three-application App Group operation, signed entitlements, cloud service/live Heart operation, Native116, Release136+2, Study22, or an app release.

The new production identifier source still needs the existing FINAL03 generator owner's actual app/extension source membership. The original PRO02 native producer and MAIN_SESSION app release owner retain their gates. Later source reuse requires equality of the tested compiler inputs, six provider module trees and external pins; a common filename or SDK version label is insufficient.
