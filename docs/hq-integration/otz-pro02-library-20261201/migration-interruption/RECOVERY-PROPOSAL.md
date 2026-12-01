# Approved bounded successor: migration pending record

Status: design approved by root after observed RED fc99dd96; no successor product edit is included in this baseline checkpoint commit.

## Failure and existing convention

Source 27fa retains rollback files during exceptions and orders payload/identity moves safely, but those file names are not discoverable transaction state. At fresh startup, cleanup can destroy the validated candidate before recovery; an unavailable source then causes session memoization. See OBSERVED-RED.md and its raw receipt.

The existing database installer already separates pending identity from previous payload and explicitly recovers before completion. At integration 3d915d1668b93de2819d666463370b20d5f5171a, OtzariaDatabaseInstaller.swift uses seforim.db.previous, seforim-installation.json.installing and seforim-installation.json.previous; its recovery, rollback and completion operate under database-mutation-profile. The exact file is 23174 bytes, SHA256 57b459d6f43bd143236a2616dd9f8298ed48387e727e3903077caa178c5315f3.

Reuse that pending-identity/retained-original convention, without using its release-specific model or file names. Those are unsuitable for legacy manifest absence, the other three migration components, and their separate installer ownership.

## Allowed implementation boundary

Only ITorahSharedContainer.swift, the dated library tests and dated evidence docs. Keep public APIs, installed metadata formats, original validators and locking implementation byte-identical. Do not add a user-data schema, change installer locks, edit editor stores or touch the real v40 corpus.

Add one private atomic migration-pending record per known destination. Write it after original staged validation succeeds and before any destructive canonical rename. It carries:

- Record version, known asset kind and exact profile.
- Transaction ID and exact safe sibling basenames for candidate, canonical members and unique rollback members.
- Incoming and previous payload filesystem identities: device/inode/type/size.
- Exact original incoming sidecar bytes, with nil representing genuine legacy absence.
- Previous sidecar presence and original filesystem identity. Preserve the rejected old sidecar as the original renamed object; do not reinterpret invalid JSON or copy a dangling symlink target.

The last point avoids an unbounded read of an oversized rejected prior sidecar. The original object and its bytes are retained through rename; tests compare exact witnesses. Filesystem identity is an admission guard for local renames, not a content hash.

Record admission must validate version/kind/profile and every basename against the known destination, staging suffix and transaction ID. No absolute paths, traversal or arbitrary sibling names may be read or mutated from a record. Incoming metadata is validated by the existing original validator contract; no new installed metadata writer is introduced.

## Recovery order and outcomes

Recover the pending transaction before cleanDanglingStaging and before the destination-valid shortcut. An unresolved transaction returns incomplete and prevents profile session memoization.

| Recognized state | Required action |
| --- | --- |
| Candidate still staged; old canonical pair untouched | Validate candidate against retained original identity; continue ordered publication |
| Old payload hidden; old metadata still canonical | Preserve recorded old metadata, publish incoming identity, then payload |
| Old pair in backups; incoming identity canonical; payload staged | Validate exact retained candidate/identity and publish payload |
| Incoming payload already canonical with matching incoming identity | Recognize by recorded payload filesystem identity, validate, then retire transaction backups/record |
| Incoming identity genuinely absent | Preserve absence explicitly; remove old identity only after hiding old payload |
| Known candidate unavailable or invalid | Restore only the recorded previous pair if safely possible, metadata before payload; retain unresolved state and retry eligibility |
| Unknown version/kind/profile, malformed paths, or conflicting member identity | Preserve all files; no cleanup, no guessed promotion, no session memoization |

Retain the pending record until pair completion or verified recovery. An exception after publication must distinguish cleanup failure from failed publication: cleanup failure should retain the committed pair and the pending receipt for a later cleanup attempt. Rollback hides an incoming canonical payload before restoring previous identity and restores old payload last. Do not destroy the only retained candidate while rolling back.

No algorithm may infer a completed promotion merely because a canonical DB validates and has the expected size: the observed fixture deliberately has equal-size different databases.

## Focused verification after implementation

Use the frozen actual RED control as the first GREEN comparison: same complete source closure, owned libc rename checkpoint, unavailable configured legacy root, and same-process source return. Preserve both NOT_ACCEPTED delegate attempts.

Resolve concrete state ambiguities with bounded additional cases: already-promoted payload, exact metadata absence, and malformed/conflicting records. Expand kill boundaries only where needed to prove the state transitions above. The seven exception scenarios (21 checks) and the one selected original migration success control are affected by the shared helper and should be rerun once on the candidate. Do not rerun the other original 83 controls or the real v40 validators while their code remains byte-identical.

## Explicit limits

This successor targets recovery from interruption of one cooperative migration process across completed local filesystem operations. Device/inode identities rely on the same local filesystem objects surviving rename; they are not cryptographic evidence and do not establish recovery after a cross-volume restore. Power loss, directory fsync/durability and concurrent writers using other lock names remain separate. A malformed or externally conflicting transaction fails closed and retains evidence rather than fabricating a successful installation.

Root owns Apple validation and integration. Whole-27fa Apple SDK typing passed separately and becomes historical when the successor changes the source.
