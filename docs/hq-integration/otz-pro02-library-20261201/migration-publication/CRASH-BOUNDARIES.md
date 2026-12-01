# Interrupted-process boundaries: source trace, not executed crash acceptance

This trace examines the exact 27fa private publication helper. It assumes completed synchronous filesystem moves within the same component directory, no concurrent installer/writer, and a process termination rather than filesystem power-loss reordering. No kill/restart experiment or persistent transaction journal was added.

## Forward publication

| Completed boundary | Final payload | Final metadata | Retained prior paths | Next-launch implication |
| --- | --- | --- | --- | --- |
| Before publication | Previous payload | Previous metadata | None yet | Existing validation already required recovery before entering this helper. |
| Previous payload moved to unique backup | Absent | Previous metadata | Previous payload | A new validator cannot accept a mixed pair because its payload is absent. |
| Previous metadata moved to matching backup | Absent | Absent | Previous payload and metadata | Validation fails; preserved configured legacy source can be copied again. |
| Incoming metadata moved into place | Absent | Incoming metadata | Previous pair | Validation still fails because payload is absent; equal byte counts cannot hide a mismatched payload. |
| Incoming payload moved into place | Incoming payload | Incoming metadata | Previous pair until cleanup | A matching incoming pair is present; the next launch may validate it normally. |
| Old backup cleanup interrupted | Incoming payload | Incoming metadata | Some prior backup paths can remain | The committed pair remains coherent; backup cleanup is not a reason to remove it. |

For an incoming legacy distribution that genuinely has no sidecar, the intended incoming metadata state is absence. Its previous metadata is still removed from the final path before incoming payload publication. The source's original absence is distinguished from disappearance of an identity that was actually copied.

Otzaria's index identity is inside the index directory and moves with that directory. It uses the same previous-payload retention and retry result propagation without a separate sidecar move.

## Exception rollback

On a publication exception, any newly published payload is removed before its metadata. Saved prior metadata is restored before saved prior payload. During completed rollback steps before the last payload move, final payload is absent. Once old payload is restored, it again has its old metadata. The new filesystem tests execute actual staged-file move failure and verify this final old-pair preservation followed by same-process recovery.

If rollback itself throws, the helper logs the failure, preserves remaining unique backups and reports the component as failed. This branch is not accepted by the seven executed scenarios; those exercises allow rollback filesystem operations to succeed. Existing staging cleanup cannot delete the backup paths because their names contain .migration-backup, not .migrating.

## Precise remaining recovery case

A process can terminate after previous payload has been hidden and before incoming payload has been published. On a new launch the final payload is absent, so validation cannot accidentally accept a new/old equal-size pair. The original legacy source was copied, not moved, and can ordinarily supply another validated migration.

If that configured legacy source is unavailable on the new launch, however, the current migrator does not discover and automatically restore the retained rollback pairs. It scans configured legacy roots only. No eligible source is still classified as no work, and the profile can then be memoized for that process. If the legacy source returns later in that same process, that no-source memoization can suppress a retry. Data remains in unique backup paths, but automatic availability recovery is not established.

A bounded follow-up proposal is to detect an unresolved migration backup alongside an invalid/missing final payload and avoid treating that state as completed. Automatic restoration must first define an unambiguous payload/identity binding, distinguish pre-commit backups from post-commit cleanup leftovers, validate any restored pair, and preserve all other candidates when identity is uncertain. A persistent intent/journal or metadata schema change requires explicit root coordination; none was introduced here.

## Other excluded guarantees

Power-loss persistence and fsync ordering are not established by FileManager move success alone. There is no new journal. The inherited migration and installer lock names differ, and the blocking Darwin lock path can execute without established file ownership. Thus completed-path reasoning here does not certify concurrent mutation, an in-flight reader holding an old descriptor, App Group entitlement behavior or cross-process exclusion. Those remain distinct ownership/native acceptance work.
