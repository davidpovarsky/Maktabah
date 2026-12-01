# Independent review of migration successor a7c8f415

## Result and scope

Two concrete recovery gaps require follow-up. The root assigned the Library
agent sole implementation/reproduction ownership after receiving these findings.
This report is a read-only source review: no additional test, compile, corpus
access, native job or runtime result was produced by this reviewer.

Reviewed commit: 13944a1d004d1cf19d2402660dabf3ec84a2617f.
Parent: 9cd6e1d5e853317c498364fd1751290e91d4933f.
Product file: Source/Otzaria/Storage/ITorahSharedContainer.swift.
Complete file: 71,390 bytes, SHA256
a7c8f41542589c8179b2ae85dda9ec167c82b521bca0b7c937ec0bef0e4207bb.
Complete source diff: 38,069 bytes, SHA256
2aff35cae9ee80d3159880d9edf611060337175211d15b8b3698b8588e50c46a.

The review also read the original validators, original migration entrypoint,
candidate ACCEPTANCE/CLEANUP-AND-RECOVERY reports, checkpoint C source,
run-boundaries.py and MigrationRecoveryBoundaryControls.swift. The reported
46 actual checks belong to the Library worker's existing receipts; they were
not rerun and are not new independent runtime evidence.

## Finding 1 — partial recursive backup retirement can prevent every retry

**Classification: process-interruption/error recovery gap, filesystem-dependent
trigger. Not an observed Linux or Darwin failure in this review.**

Relevant exact source lines:

- 759–764: MigrationFileIdentity includes device, inode, type and size in its
  synthesized equality.
- 808–820: directory identities capture FileManager attributes, including size.
- 930: migrationPublicationState rejects any remaining payload backup that is
  not exactly equal to the recorded previousPayload identity.
- 941–960: the committed-publication branch comes after that rejection.
- 1046–1048: retireCompletedMigration removes previous metadata, recursively
  removes previous payload and only then removes the pending record.
- 1097–1100: recovery checks this state before validating its candidate.

The concrete phase predicates are:

1. Incoming payload is already canonical and validates.
2. Canonical metadata matches the retained original incoming bytes or the
   recorded genuine absence.
3. Staged payload is absent, and the pending record remains.
4. The previous payload backup is a directory with the same device/inode/type
   as recorded.
5. Recursive removal has deleted some of that backup's entries but has not
   removed its root directory.
6. That actual filesystem's reported root-directory size has changed.

A kill or removal error in this phase leaves a transaction created by the
implementation itself. On retry, line 930 rejects the remaining directory
before candidate validation or cleanup can resume. The canonical new pair
remains safe, but automatic cleanup/recovery cannot converge; the component
continues returning incomplete and the profile is not memoized.

The size-change predicate must be measured. Directory size behavior differs
between filesystems; this report does not assume that a small ext4 fixture
changes size after an unlink, or claim an APFS result from Linux. An actual
unchanged size in one fixture would not exercise this predicate.

The existing published-incomplete-prior case does not cover this phase. It
moves previous database metadata out of the transaction and corrupts the
incoming canonical database in place. It verifies refusal to restore an
incomplete prior pair. The checkpoint shim stops immediately before or after
the final incoming-payload rename; it does not interrupt recursive retirement
inside the old directory tree.

Any fix must distinguish an already-committed, verified incoming pair's
interrupted backup retirement from an untouched previous payload that could
still be restored. Do not globally discard size checks or allow a partly
deleted previous directory to become a rollback candidate. Unknown
device/inode/type, unknown paths, invalid incoming candidates and incomplete
prior pairs must continue to fail closed.

## Finding 2 — outer source-root shortcut bypasses all pending recovery

**Classification: public-entrypoint recovery integration gap. Static control-flow
finding; this reviewer did not execute its reproduction.**

Relevant exact source lines:

- 677–702: public migrateLegacyDataIfNeeded derives destination and legacy roots.
- 704–706: if any legacy root equals destinationRoot, it returns immediately.
- 709–717: the component migration calls are reached only after that shortcut.
- 1189, 1249, 1295 and 1354: the new component pending-recovery calls therefore
  never run in the equality case.
- 199–240: the existing macOS resolver uses AppConfig.appSupportDir or the
  user's Application Support fallback.
- 694–700: the default legacy list includes those same locations.

A concrete public-API reproduction can start from an authentic recorded
transaction at the existing publication interruption point, then invoke a fresh
process with customLegacyRoots:[sharedRoot], or a mixed list containing
sharedRoot and a different legacy root. The original candidate/record can be
fully recoverable and the original source unavailable, but no pending record
is inspected.

Default macOS argument derivation also produces root equality. This alone does
not establish that normal default macOS startup creates such a transaction:
the same inherited shortcut prevents ordinary self-migration there. It does
show why pending recovery cannot depend on the current legacy source list once
a legitimate transaction exists.

Recovery needs to remain reachable independently of a decision to suppress
self-copy. The repair must preserve normal no-record self-migration behavior
and avoid introducing a full corpus validation solely because a legacy root
equals the destination.

## Other reviewed paths

No additional concrete blocker was identified in the following source paths,
within the bounded cooperative process-interruption model:

| Area | Source review result |
| --- | --- |
| Record authority | Version, component kind, profile and expected destination names are checked. Relative member names reject separators, dot traversal and NUL. Staging and backup names are derived/validated against the expected component, PID/UUID staging suffix and transaction UUID. |
| Retained metadata | The staged sidecar's recorded local identity is required before its bytes are read. A nil incoming identity requires actual staged absence; missing recorded metadata cannot silently become legacy absence. |
| Publication ordering | Previous payload is hidden before previous metadata. Incoming metadata is written before incoming payload is exposed. Each ordinary rename boundary can represent no canonical payload or a matching pair. |
| Rollback ordering | Availability of the complete previous pair is checked before mutation. Incoming canonical payload is moved back to staging. Original metadata is restored before previous payload. An incomplete prior pair is not exposed. |
| Unknown or changed members | Unexpected staged/canonical/backup objects and conflicting canonical metadata are rejected before recovery mutation. The record remains and per-component cleanup is skipped. Local object identity is not a content hash; the original validators are still authoritative for the existing validation contract. |
| Missing/invalid candidate | If state permits, the complete previous pair can be restored. The invalid/unavailable incoming transaction remains pending rather than being silently discarded. This intentionally conservative path may require trustworthy repair; it does not imply automatic recovery from arbitrary external corruption. |
| Record retirement | The record is removed before its retained staged sidecar. Thus a normal process kill after record retirement leaves a canonical verified pair and an owned sidecar orphan. The recursive-directory retirement gap above is separate. |
| Cross-component staging | The new cleanup prefixes are component-specific. Production database staging cannot match the Tantivy payload prefix even though those components share a parent directory. Pending recovery runs before cleanup for the component. |
| Retry/memoization | A component's incomplete result prevents profile memoization. All components are evaluated rather than short-circuiting after the first failure. The equality shortcut identified above is before this mechanism. |

These are code-review conclusions, not new runtime PASS records. Existing
cross-process lock failure/name mismatch, power-loss/fsync durability, native
index-engine behavior, real installed-library acceptance and physical UI gates
remain outside this review. The lock enum/validator prefix is unchanged in the
reviewed source; that fact does not certify the complete successor.

## Coordination and artifact integrity

Exact lines and phase predicates were sent to root and directly to
library_database. Library owns the two reproductions and any bounded product
fix; root owns any Darwin execution. This reviewer made no second implementation
or test dispatcher.

The frozen original Darwin lock packet from a40f636dd4da6577d95ca1f54712e43d8b4e7d26,
its probe, runner, archive and existing evidence files were not modified by this
supplemental review. This report is a new document only and is outside that
packet's original manifest.
