# G5 — original revision history directory and explicit close recovery

## Delivered behavior

Two defects in the existing downstream original-editor consumer are repaired.
Preparing an original revision writes its request witness into the captured
database/annotation/attempt directory. The drained result reuses that directory.
The old single-component mkdir rejected it with Cocoa516/POSIX EEXIST before
result.json or linked completion could run. The narrow repair accepts only the
existing-file Cocoa error and then always applies the unchanged original
directory/type/symlink guard. Other I/O and permission errors propagate.

Once a real drained callback exists, History retains its exact local writer.
An explicit Receive Retry Close may repeat that same failed immutable result and
captured linked completion. Concurrent callers share one successor per observed
failed generation. Normal awaits do not retry; completed writes are not rewritten.
No native reinvocation, new attempt ID, new source/current owner lookup or
replacement receipt is introduced.

## Exact product scope

Only two downstream product files changed:

- Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift
- Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift

Original complete AnnotationLocalEditorSession, AnnotationLocalEditorPersistence
and AnnotationExchangeLedger remain byte-identical. Their sealed receipt/source
checks, prepared storage identity, original database serialization/lifetime and
transactional exact-digest replay still decide whether completion can succeed.
No SDK, database schema, public route, PBX, target, lockfile or release input changed.

## Actual source and result chain

| Phase | Source | Actual result |
|---|---|---|
| Original flow in native01 | Original7972b249 generated from immutable retry-only f6b71e8a checkout | Both variants compiled; original14 cases produced3PASS/11FAIL, so candidate runtime held |
| Diagnostic02 | Exact original declarations from native01 | Cocoa516/POSIX17, witness present, result absent, linked completion0; diagnostic only |
| Directory-only isolation, native03 | eacd5ad3d10c21c8b8ad6d53dd322f19c2a073cd | 6PASS/8expected missing-retryFAIL,45 reached assertions |
| Combined candidate, native03 | 97289b88aeb476a6a8fc810323357550728d8087 | 14/14PASS,119 assertions |
| Extra directory safety, native04 | 96b886b07bf6ae6176c0037c7538b116f5f6f98b; production unchanged | 4/4PASS,16 assertions; exact14-case pair reused with freshPass:false |

The14 predicates and external boundaries stayed byte-identical, SHA256
4eff327b1d598ae9035fb1bffde8180cabb2963ed6ca3b2a667f098a982e8e57.
The extra four cases test regular-file refusal, symlink refusal before target
mutation, exact original permission-error propagation and two concurrent genuine
file-writer calls preserving both witnesses.

Native03 overall RESULT remains FAIL because those four additional guards first
failed strict Swift6 compilation at a fixture semaphore wait in async context.
The fixture alone changed to the existing async Signal actor. Native04 verified
all full generated pair hashes and the actual prior results, then executed only
the four previously unexecuted guards. No accepted14-case or G4 suite was replayed.

## Evidence and limits

Final guard-only RESULT SHA256:
d0b6f7b1c5983f9f26ac8402ba2b528e14fb7344e2562cb4dfd13d7ed063dd4d.
Paired runtime RESULT SHA256:
a91a3a76bbf38e7436e445d3ae3a9dccbc6fb57099bb49eba43c64bd23d66e9c.
Original failed RESULT SHA256:
26e9116d35216a1f20938a5a7ec69e4238ceaea639132807fe0cf0082e555a9d.
Diagnostic RESULT SHA256:
077760e39af7e7140d5fd5ac64c017c5c5cd17bc828135d6c0e1d00edb58c08a.

NATIVE-EVIDENCE.tar.gz retains311 payload members, including every original failure,
exact inputs, generated programs, executed binaries and owned filesystem fixtures.
Its 1,413,951 bytes have SHA256
4600532a4b10512ada3412b104ea78b18d3aebee4f61f48f3470a2d5f4822819.
All regular-file bytes, symlink targets and modes were read back on both Macs.
The manifest includes the original symlink as evidence; review copies do not
materialize that symlink. Originals and compiler caches remain on Mac1.

The actual toolchain was Apple Swift6.4, macOS27.0 on arm64. Exact full History and
RevisionFile declarations, exact Attempt drain and Receive close methods, and real
Foundation filesystem operations executed. SDK DTOs, prepared session, UI/account
handles and linked-completion failure/identity probes are explicit boundaries.
Their counters are not an SQLite transaction, sealed SDK receipt, remote ACK,
native account, mounted UI, AppGroup or application acceptance. The original
f34d0ffe account close source was read: retryClose delegates to the same owner and
may perform its initial close when no prior SDK stop failed.

UD-G5 remains open for original live provider, exact reader selection attachment,
reversible shared storage, cross-app behavior and full app/device acceptance.
The original27.2 application gate and TestFlight remain independent.

## Reproduction and custody

The source-bound generator and runners are under
Tests/HQ/annotation-revision-close-recovery. Each native attempt requires a fresh
original mac-storage plan/lock/lease, own forecast plus4GiB OS and all live peers,
and RAM admission. Never replay a passed suite for documentation changes.
The guard-only runner accepts only the exact prior pair receipt and unchanged
whole generated pair bytes. Native jobs01, diagnostic02,03 and04 are terminal;
the last owner44317 closed lease02bbd8a126b36c1714d17beb at18:46:07UTC with
estimate0 and childPIDnull.

This archive is component evidence custody, not authorization to delete original
filesystem state or a full metadata restoration claim.
