# Migration publication rollback and same-process retry

## Result

The original complete c3d storage source reproduced the two peer findings under ordinary Ubuntu UID 1000: **7 PASS / 14 FAIL / 0 SKIP** across seven filesystem scenarios. The changed complete 27fa source passed the identical frozen controls: **21 PASS / 0 FAIL / 0 SKIP**.

The one genuinely affected original success control, `legacy_migration_recovers_valid_incoming_identity`, also passed **1/1** on 27fa. The historical 84-case whole-source result remains evidence for c3d; it is not relabeled as a whole-source result for 27fa.

| Evidence | Source | Actual result | Receipt SHA256 |
| --- | --- | --- | --- |
| New failure/retry baseline | c3d | 7 pass / 14 fail / 0 skip | `fdc1c2e2f7e70f6353944379f882797e41f7ef7f94d799ffaf458efd9d7c513b` |
| Identical new controls | 27fa | 21 pass / 0 fail / 0 skip | `64ea2401687180fe3718d28b9ba0ecc17de0aa4c2f3127037df7a882688c7f8e` |
| One selected original migration control | 27fa | 1 pass / 0 fail / 0 skip | `5d522ca7b7387e0d7fc121673cec7f0c52eae5114225af20249c0dd137b361bf` |

Raw results and stdout/stderr are retained in the three corresponding directories. The complete compiled source snapshots, binaries, actual fixtures and original-pair witnesses remain under `build/migration-publication/` on the Google worktree. Both new runs used the same 14,803-byte control source, SHA256 `6fd3ad61ee784e0d1182c495890740b860aab0fc7ab59bb6a6da14475ccb62ad`.

## Defects established by execution

For database, canonical Zayit and lexical migration, each ordinary-user fixture created a non-empty metadata directory with an owned child directory at mode 0555. An actual `FileManager.removeItem` probe failed with NSCocoaErrorDomain 513 while an independent parent-directory rename probe succeeded. The c3d migrator then replaced the previous shared payload before metadata removal failed. The old metadata remained, the payload changed, and a second call in the same process failed to recover the matching incoming identity.

Four additional scenarios removed only the staged database, Zayit, lexical or Otzaria-index payload through the existing validator callback after the complete built-in validator had examined the real SQLite or structural index data. This caused a real filesystem move failure. On c3d the previous destination had already been removed; all four same-process retries also failed. No production validator was extracted, replaced or reimplemented.

Every scenario checks the previous payload and identity together, legacy payload and metadata preservation, unrelated notes/bookmarks/settings bytes, and coherent recovery on the second call. The fixture witnesses retain exact original pair bytes. Each scenario is a separate process so its two calls genuinely share the original session cache without introducing a test reset API.

## Repair

The private publication helper retains the previous payload and metadata at unique sibling `.migration-backup.<id>` paths until publication succeeds. It hides the previous payload first, saves its metadata, publishes incoming metadata, and publishes incoming payload last. On a thrown move it removes newly published members, restores the previous metadata, and restores the previous payload last.

A directory at a metadata destination is rejected before changing the payload. Original metadata presence is captured when its staging copy is made; a later missing staged identity therefore causes a throwing move instead of silently downgrading the incoming distribution to manifest absence.

The backup names do not match existing `.migrating` cleanup. Failure to restore or remove a backup is logged and retains that copy. Cleanup runs only after the incoming pair has been published. This is exception rollback and ordered publication; it is not a filesystem journal or a new cross-process exclusion mechanism.

All four component migrators now distinguish an attempted migration failure from completion/no eligible source. Every component is still evaluated. The profile is added to the session cache only after the complete pass succeeds, allowing an actual failed attempt to be retried in the same process. Public API signatures remain unchanged.

## Affected original-control selection

The original `ManifestControls.swift` file remains byte-identical.

Exact original file SHA256: `70f679e92cf8fd8c4db63da1fae42857b2ef00a8426708bfaaef6cd86633ef14`.

The selector creates an isolated test-harness copy, redirects only its main driver to a new selector, and calls the original private `migrationRecovery` method. The original method body is unchanged: 5308 bytes, SHA256 `e8d3e3ce01d3204004a000c07daf52c14dab04fd4550ebe067639326abf7def6`. It exercises successful database and canonical Zayit recovery with their original identity and source-preservation assertions. The other 83 original controls are not executed. The original harness on disk is not modified.

## Exact source and reuse boundaries

- Previous complete source: 43,364 bytes, SHA256 `c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313`.
- Changed complete source: 48,076 bytes, SHA256 `27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390`.
- Entire unchanged pre-migration source: 26,217 bytes, SHA256 `3770483813d20c754b007dd09c074b3865ece902b0c3e502306acb244e8f0f6d`.
- Unchanged comprehensive validators and existing helpers: 15,052 bytes, SHA256 `baf32e5ce75691b52b7f1844c71e6991970d62db32d6256fffe7cd0f59f5667c`.
- Unchanged validator-hook region: 2,041 bytes, SHA256 `4ced5211ef51c8a892ff32c9caf20dae0aa989017ae8dc9537cf9cfeca9f994a`.
- Unchanged lock enum: 2,693 bytes, SHA256 `1b67ecc46ad9097813cad0ec08b35d20b099cc829eb7efb7b9cbb04eafab02eb`.

[SOURCE-FINGERPRINTS.json](SOURCE-FINGERPRINTS.json) binds exact c3d/27fa files, region boundaries, all unchanged support inputs, the original method body, both new executions and the selected original execution.

The previous real-v40 2/2 result remains reusable for the two unchanged public validators and their unchanged helpers/dependencies. Its actual execution was against c3d, receipt SHA256 `dd5bcf2846e3f799db68e746614170d6281b8c2068346f110aad363430608365`. No whole 27fa production-corpus run, full database read/hash, original 84-suite rerun or unchanged startup-validator repetition was performed.

## Remaining acceptance

The executable evidence uses Swift 6.4.3 in Swift 6 mode, Linux Foundation, real SQLite 3.45.1, and one compile job. Index fixtures check structural migration/identity contracts, not live search-engine opening. The repository's existing AppConfigShim supplies standalone application-support lookup.

No new Apple job, installed-library UI acceptance, process kill/restart test, power-loss/fsync guarantee, or concurrent-installer exclusion is claimed. [CRASH-BOUNDARIES.md](CRASH-BOUNDARIES.md) records the ordered startup trace and the remaining unavailable-legacy-source recovery case. The no-source session-cache behavior and automatic rollback discovery remain a precise follow-up, not an inferred completed capability.

The inherited lock implementation and installer lock names are byte-identical. A separate read-only ownership/deadlock analysis is required before any lock repair. Editors, notes stores, user corpus, R2 coordination changes and shared publisher logic are untouched.
