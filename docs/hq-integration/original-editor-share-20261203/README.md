# Original annotation Share close and drain

## Scope and immutable source

- Parent: 8f3efc5b57e77c8924a7416e9a8b8e6ae3914b10, including the separately verified inspection-race correction.
- Product commit: 85d1c1cafaf99bcf1656491f231ddf07a8f04215.
- Focused fixture commit: 61a4bc8fa648bc7da484e3249d8c741399809bd0.
- Branch: otz/final04-annotation-exchange-20261203.
- Worker: agent-2794cfb79e2d42389d858e1c46750315, run chat-6b0ed2a827804fd5ba51081665c57f59, conversation conv-536328b5b96e4f86af982f669bb036df.

Both product files are existing downstream integration code under
Source/ChavrusaText/Annotations/LocalEditor. No upstream renderer, repository,
schema, provider pin, entitlement or standalone application changed.

| File | Ownership | Correction |
| --- | --- | --- |
| AnnotationOriginalEditorProductionUI.swift | Downstream consumer | SharePresentation only: retain and join admitted startup/operation; monotonic close fence; retain actual late receipt; close account after drain |
| AnnotationOriginalEditorImport.swift | Downstream consumer | Distinguish attempted local dispatch from actual native invocation; join callback and independent durable receipt; preserve unverified outcomes |

The existing ReceivePresentation close/drain pattern is the reference. The
earlier inspection-race fix and Notebook choice-row changes belong to separate
hunks and remain intact.

## Reproduced failure and correction

Share previously closed the original account while an admitted read, local
runtime Stop, import invocation, callback or durable receipt write was pending.
Late send completion then changed a closed presentation to copied or failed.
A durable-write error could also be followed by successful account close.

The correction retains the actual startup task, cancels and joins all admitted
workers at close, and fences later UI publication. Native import is one-shot.
Its close barrier waits only after the actual native invoke boundary; rejected
local preparation/dispatch has no callback to await. A genuine unverified
callback remains unknown and returns no receipt. A durable-write error remains
an error and preserves the account owner in closeFailed. Close retry reuses the
original presentation and never repeats a native mutation.

## Executed component checks

Apple Swift 6.4 (swiftlang-6.4.0.34.1), Xcode 27.0, Mac1. No simulator,
full application or SDK producer was started.

The entire production Share class, including Observation, is extracted
byte-for-byte. SDK, account, SQLite and UI boundaries are explicit controlled
doubles. Same-file test accessors join the original task handles without
rewriting production visibility or method bodies.

| Scenario | Baseline | Corrected |
| --- | --- | --- |
| Close joins admitted local read | FAIL | PASS |
| Close joins original local runtime Stop | FAIL | PASS |
| Close joins invoke, callback and durable write | FAIL | PASS |
| Thrown native await still joins real unverified drain | FAIL | PASS |
| Cancellation before native invoke cannot await a nonexistent callback | FAIL | PASS |
| Verified copy retains original receipt | PASS | PASS |
| Current preparation error remains visible | PASS | PASS |
| Durable write failure preserves account owner | FAIL | PASS |
| Close retry reuses original presentation | PASS | PASS |

Baseline: **3 PASS / 6 FAIL**, compiler exit0, execution exit1,
job_90f38b88a481490e9f8bbc8cd02ea1fb.
Corrected: **9 PASS / 0 FAIL**, compiler and execution exit0,
job_a822b328bf33409faf2d3f72952c7e9c.

Eight additional checks execute the original ImportHistory and
ImportAttempt constructor/invoke/drain bodies; only the unrelated static prepare
factory is omitted and original SDK/SQLite/persistence boundaries are doubles.
All **8 PASS**, compiler and execution exit0,
job_8a09b8258d0b45099b69728b02d40c04:

1. Prepared without invocation returns without waiting.
2. Failed local dispatch transition never waits for native callback.
3. Cancellation during rejected local transition makes no native call.
4. A thrown native await joins its genuine unverified callback.
5. Verified callback joins its independent durable write.
6. Durable-write failure remains an error.
7. Wrong-attempt receipt never persists.
8. Unverified single-shot outcome cannot become verified through a later callback.

The first baseline harness compile failed before execution because its nested
Presentation double lacked MainActor isolation. That fixture-only correction
was applied on Google. The original failure and corrected baseline are both
retained. Baseline and candidate use the identical final Share fixture:
000e43b46f455d33a191c065e05727577bba4e1259fe7afe281d28e383c87fe5.

## Retained evidence and reuse

Full original packet, including generated Swift, executables, compiler logs,
stdout/stderr, source snapshots and 41 verified manifest members:

- Google: /mnt/development/projects/evidence/otz-final04-share-lifecycle-20261203/original-share-lifecycle-evidence.tar.gz
- Mac1: /Users/m1/builds/otz-final04-share-lifecycle-20261203/original-share-lifecycle-evidence.tar.gz
- Size: 316305 bytes.
- SHA-256: 23d30dcd7be2ba123a332182c91c888a218cdbc710409ca4b887f8742a68a725.

Both archive bytes and all 41 members were read back and verified after
transfer. No source, database, older acceptance evidence or Mac artifact was
deleted. An already observed encrypted-archive quota failure is left with the
parent's archive owner; both original copies remain available.

Source hashes:

- Candidate whole ProductionUI: 9ad089ebce689564d901f0701fdac9d566dfe39a5339c70d2cc3b83ec601e09e.
- Candidate extracted Share class: afedf8fd020b2454531f26a0ce96349d199b95a621fcd32d05db6989a4207d2f.
- Candidate Import.swift: 3444275efe37c05edff98583c1564af4a24cc22491b41a5e5938312158162581.

Independent changes elsewhere in ProductionUI change its full-file hash.
Reuse of this narrow component result requires the extracted Share class and
all fixture/dependency bytes to remain identical; it does not qualify those
other changed methods or the combined app.

## Remaining real qualification

The source binding of the historical AnytypeOriginalAnnotationImportAttempt
first-invocation drain guarantee is being retrieved from its original owner.
The newer AnyNative branch is a different owner and supplies no evidence for
that guarantee. The existing RevisionAttempt uses the same callback contract,
but that consumer comment is not producer proof.

**Full original SDK compilation, actual SQLite/native runtime, installed
three-app behavior, cloud/device ACK, background/relaunch, entitlement/signing
and physical-device acceptance are NOT_RUN by this fixture.** G4/G5 and the
three-application acceptance gate remain open. Existing 5,000-note migration,
linked/local suites and source-anchor tests were not repeated or relabeled.

The current app-host read/prepareSave/save/CAS contract and extension boundary
were delivered to FINAL03 at Asana coordination story1221148501821320.
FINAL03 retains captured-connection repository/extension helpers; no duplicate
storage or original-editor implementation is introduced here.
