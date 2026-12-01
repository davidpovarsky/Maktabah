# Completion, rollback and cleanup semantics

## Normal publication

The original staged component validator runs before publishMigratedAsset. The publisher records the exact incoming/prior filesystem objects and retains the staged metadata object. A regular pending JSON file is written atomically before any canonical rename. It has a private64KiB format bound; no new size bound is imposed on installed metadata.

The prior payload is hidden first, then prior metadata is retained in its unique backup. Incoming metadata is written atomically from its exact retained original bytes; genuine absence stays absent. Incoming payload is renamed last. Before cleanup, the canonical payload must be the recorded incoming object and its metadata must equal the retained original bytes/absence.

## Thrown publication failure

The complete known previous pair must still be available before rollback performs any mutation. A known incoming canonical payload is moved back to its staged path, never destroyed. Incoming metadata is removed only when it matches the retained incoming identity. The previous metadata is restored before previous payload.

After a verified exception rollback the record may be retired, allowing the existing caller to discard its now-uncommitted staged copy and retry from the preserved legacy original. If rollback or record retirement fails, the pending record and remaining members are retained, the caller skips its staged-file cleanup and reports incomplete.

## Fresh recovery

Every component resolves its pending record before normal staging cleanup or destination admission. All names are derived/checked against its known component and profile. Malformed records and conflicting filesystem objects cause no recovery mutation and prevent session memoization.

A retained staged candidate or already-canonical recorded incoming object is validated using the original component validator and the original staged sidecar. Successful recovery returns directly; no second normal-path full validation is added. If the candidate fails validation, only a complete recorded previous pair may be restored; unresolved state remains retained and retryable.

The partial-cleanup test is important here: once a completed publication has removed previous metadata, the remaining old payload is not a usable rollback pair. The implementation refuses to expose it without that original metadata.

## Completed-publication cleanup

Previous backup metadata and payload are retired only after verifying the canonical incoming pair. If either removal or pending-record removal fails, the new canonical pair stays in place; it is not rolled back. The record and retained sidecar permit a later completion attempt. Recovery of an already-published pair therefore allows previous backups to be partly absent due to interrupted cleanup.

The record is retired before discarding its retained staged sidecar. Once the record is gone, the verified canonical pair is authoritative. A failure to remove that final staged sidecar is logged and leaves an owned orphan for the next component-specific staging cleanup. Unknown backup names are not recursively erased.

## Component-specific cleanup

The cleanup function accepts the known payload and optional sidecar URL, and removes only their exact legacy “.migrating” name or “.migrating.” prefix. It no longer matches arbitrary files containing that substring. Database cleanup and valid startup were observed before pending index recovery; the index candidate and record remained exact. An unrelated file named unrelated.migrating.keep was retained throughout the new boundary cases.

## Limits of the record

The record protects one cooperative migration across local process interruption. It does not merge authorities from different installers, recover a cross-volume backup whose inode identities changed, or authenticate a hand-created record. Genuine metadata absence remains part of the original compatibility contract. Existing installer naming/locking and persistent-document infrastructure are unchanged.
