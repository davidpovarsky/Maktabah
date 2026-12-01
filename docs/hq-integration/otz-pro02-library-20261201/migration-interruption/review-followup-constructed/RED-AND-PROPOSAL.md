# Constructed-state journal review — a7c8 RED and bounded proposal

## Frozen baseline

The complete production source from commit `13944a1d004d1cf19d2402660dabf3ec84a2617f` was compiled unchanged and exercised through `ITorahSharedContainer.migrateLegacyDataIfNeeded` on Google as ordinary ubuntu (UID 1000). Source: 71,390 bytes, SHA-256 `a7c8f41542589c8179b2ae85dda9ec167c82b521bca0b7c937ec0bef0e4207bb`.

Job `job_e5f39096aa44` ran at 2026-12-01 22:51:04–22:51:16 UTC. Compilation succeeded; the three recovery expectations failed: **0 PASS / 3 FAIL / 0 skipped**. Exact receipt `RED-a7c8f415.json`: 44,953 bytes, SHA-256 `d0d332101b68584e70ed2771ba1415e8a44d554b826238692122cb1cb7b12aed`.

These are **constructed-state component tests**. The harness explicitly writes the existing private version-1 pending-record format using actual device/inode/type/size from its own objects. Normal filesystem operations establish the documented intermediate phase before an ordinary new process invokes the complete public recovery entrypoint. No process interruption, signals, preload, interposition, mounts, permission changes, production-corpus access or Apple execution occurred. Earlier genuine interruption receipts and the a7c8 46 controls remain unchanged and historical.

## Observed failures

| Case | Actual phase | Public recovery outcome |
| --- | --- | --- |
| Directory retirement | Incoming canonical index is byte-exact, has its recorded incoming identity and passes the original validator. The old backup remains device 26 / inode 57 / directory type. Normal removal of its three children changes its actual tmpfs size from 100 to 40. | Conflicting-member rejection occurs before the original recovery validator. Pending record and empty backup remain. |
| Same root only | Valid staged database, exact retained sidecar, already-published incoming metadata and complete previous pair. Original legacy bytes are retained at a path not supplied to product. Custom legacy roots contain the shared root only. | Outer root-equality guard returns. Recovery validator count is zero; canonical database remains absent. |
| Mixed roots | Same explicit staged-database phase; roots contain both shared root and unavailable original source. | Root equality again bypasses recovery. Validator count is zero; canonical database remains absent. |

The measured directory-size transition is a Linux tmpfs observation, not an APFS or Darwin claim. The small index fixture exercises storage identity and the original structural validator, not the native search engine.

Exact prior payload bytes were copied into private custody before normal deletion. Original legacy data, unrelated settings, unrelated staging-named files and outside sentinels remained exact. Durable byte copies have different inodes from original tmpfs objects and are not restorable pending-transaction images.

## Proposed bounded repair

No product edit had been made when this RED was frozen. Root subsequently approved the following boundaries:

1. Keep `MigrationFileIdentity` equality and default/rollback checks strict. Permit read-only admission of a partially retired previous **directory** only when device, inode and directory type match the recorded prior object; the incoming canonical object is already exact, retained metadata bytes or genuine absence match, and the staged payload is absent.
2. Read-only admission grants no cleanup authority. The original canonical candidate validator must succeed before retirement mutates anything. Unknown backup objects and invalid incoming candidates must not authorize cleanup or incomplete-prior restoration. Only already-canonical recovery may use the narrow directory-retirement option; normal publication and continuation remain strict.
3. Preserve the same-root no-journal fast return. Check only known component pending-record paths before returning. If a record exists or cannot safely be classified as absent, use the existing locked recovery pipeline after filtering destination-equal roots from source candidates. Unknown or failed records remain incomplete and retryable.

No original validator, installed schema, public API, lock, installer-lock name, shared user-data folder or editor mechanism changes are in scope.

Approved verification: the same three constructed cases, plus meaningful negative states for a different backup inode, invalid canonical incoming payload and same-root no-journal fast path. No historical 46/84/79 or production-v40 rerun is implied.

## Custody

Build output: `/mnt/development/projects/otz-pro02-20261201/library/build/migration-interruption/followup-constructed-red-a7c8f415`.

Original test-owned objects: `/dev/shm/otz-pro02-library-constructed-red-a7c8f415`. Durable exact byte copies and object identity witnesses are retained under each build run. The raw compiler/recovery logs and complete input hashes accompany this report.
