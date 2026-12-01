# Pending migration recovery — reviewed 8d80 successor

## Delivered behavior

This successor resolves the two findings independently identified against `13944a1d` / source `a7c8f415`: recovery blocked by partial retirement of an old directory backup, and the outer same-root guard bypassing pending recovery. The RED and proposal were frozen first in commit `b7079eece5ff9facf88eaa760af90c2b762d6ca9`.

Current complete production source: **74,553 bytes**, SHA-256 `8d80b0f16eeb6569d57aeeef259793475b59955f8b272abedf425af21cd7d474`. The full incremental patch against b707/a7c8 is **8,984 bytes**, SHA-256 `41939dee762d0813e1082ce84f149b1fe55721faddc3adfb4641d5d3b486ea21`.

Root and an independent Reader/Search reviewer read every hunk. The independent review reverse-applied the seven hunks in memory and reconstructed the exact a7c8 SHA. Neither review found a concrete blocker within this bounded scope.

### Directory retirement

Private filesystem identity equality remains strict. Recovery can initially admit a changed size for a previous directory only when its device, inode and directory type still match the recorded object, the new canonical payload has the exact recorded incoming identity, the retained metadata bytes or recorded absence match, and the staged payload is absent. This initial inspection is read-only.

The original canonical validator must then succeed before retirement can mutate anything. Retirement rechecks the canonical pair, record and allowed backup state. It can finish removing the known old directory even after earlier deletion changed its size. Unknown objects retain the existing rejection behavior. Invalid incoming data cannot restore a partially retired old pair: strict rollback preflight remains unchanged and preserves the observed state on failure.

Normal publication and continuation remain strict. The narrow permission exists only for successfully validated, already-canonical recovery. Local rename identity is not a content hash or a guarantee against concurrent external mutation.

### Same-root recovery

The same-root no-journal fast return is preserved. It checks only the known private pending-record paths for the database, Otzaria index, Zayit index, and production lexical database. Presence or inability to safely classify a record as absent enters the existing locked recovery pipeline. Destination-equal roots are filtered out of legacy source candidates. Unknown/incomplete transactions remain retryable and are not marked migrated.

No installed schema, public API, original validator, lock, installer-lock name, user-data folder or editor service changed.

## Actual focused evidence

These new tests use explicit **constructed filesystem states and test-authored version-1 pending records** with real current object identities. They invoke the complete public recovery entrypoint. No process signals, preload/interposition, process-interruption experiments, mounts, permission changes, native jobs, production corpus reads or old full-suite reruns occurred in this follow-up.

| Receipt | Source | Actual result | Job |
| --- | --- | --- | --- |
| RED-a7c8f415.json | a7c8, unchanged baseline | 0 PASS / 3 FAIL | job_e5f39096aa44 |
| GREEN-8d80b0f1.json | 8d80, unchanged regression harness | 3 PASS / 0 FAIL | job_17e7e7e891bc |
| NEGATIVES-8d80b0f1.json | 8d80 | 3 PASS / 0 FAIL | job_6ddcc81cd8e4 |

The observed RED directory stayed device 26 / inode 57 / directory type while ordinary removal of its three real children changed its Linux tmpfs size **100 → 40**. The canonical incoming index still passed the original validator. Before the fix, recovery rejected the backup before invoking that validator and left the journal pending. Both same-root variants also skipped recovery, leaving the canonical database absent.

On 8d80, all three recovery cases finish with byte-exact incoming payload and metadata, one successful original recovery-validator invocation per case, retired pending record and retired owned backup. Original legacy bytes, previous payload custody copies, settings, unrelated staging-named files and outside sentinels remain exact.

The three negative cases establish the intended restrictions:

- **Unknown backup:** a replacement directory has the same device/type/recorded size but a different inode. The original backup object is retained elsewhere in the fixture. Recovery preserves the replacement, journal, canonical data and every shared object identity/byte tree.
- **Invalid canonical candidate:** internal index metadata is corrupted without changing the canonical directory identity; original metadata bytes are retained. The original validator rejects it. Strict rollback does not restore the partially retired prior directory, and every shared object identity/byte tree remains unchanged.
- **Same root without a journal:** a private marker with the actual owned staging-name prefix remains untouched. No successful validator hook runs; the entire shared object identity/byte tree remains unchanged, demonstrating the no-journal fast path.

The drivers compare actual before/after device, inode, type and size maps in all negative cases. Their durable custody copies preserve bytes but have copied inodes; they are not restorable journal images. The measured directory-size change is a Linux tmpfs result, not an APFS result. Index fixtures validate storage and the existing structural checks; they do not constitute native search-engine acceptance.

### Exact receipt identities

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| RED-a7c8f415.json | 44,953 | d0d332101b68584e70ed2771ba1415e8a44d554b826238692122cb1cb7b12aed |
| GREEN-8d80b0f1.json | 42,121 | 3bff6ef0413755c83f9a9049f3d28be48f8288fbd7c49b357c0174aaefb8146e |
| NEGATIVES-8d80b0f1.json | 55,296 | 0c131e18d722b9c39f5c3d25adeb001bd694413d39baccd4b5963a513b644066 |

## Evidence reuse and boundaries

The original validation region remains exactly 15,052 bytes / SHA-256 `baf32e5ce75691b52b7f1844c71e6991970d62db32d6256fffe7cd0f59f5667c`. Prefix before migration remains 26,217 bytes / `3770483813d20c754b007dd09c074b3865ece902b0c3e502306acb244e8f0f6d`. The lock enum remains 2,693 bytes / `1b67ecc46ad9097813cad0ec08b35d20b099cc829eb7efb7b9cbb04eafab02eb`.

Strict continuation, strict rollback, private identity/record definitions, original recovery-validator dispatch, normal publisher and per-component migration functions were separately compared byte for byte against the baseline. The final manifest records those fingerprints.

The prior original 79/79 source controls, original 84-case result, exception 21 plus selected original one, real production-v40 legacy compatibility 2/2, and a7c8 interruption 46 remain historical evidence for their exact source/inputs. They are not relabeled as new 8d80 full-source results. The unchanged validation fingerprints support reuse of real-v40 validator evidence without another 4.35 GB database read. No genuine original installed sidecar was recovered, and native installed-library acceptance remains open.

New source-specific acceptance is the focused **constructed 6/6**. Prior a7c8 Apple SDK typing is historical after this source delta. A minimal five-source 8d80 input packet is provided for root-owned SDK typing. This worker dispatched no Apple build or test.

Power-loss/fsync durability, interprocess migration/installer coordination and the independently demonstrated inherited lock failures remain separate open work. The journal repair does not claim to close them.

## Custody and handoff

All paths are under `/mnt/development/projects/otz-pro02-20261201/library` unless stated otherwise.

- Frozen source/patch: `build/migration-interruption/review-8d80b0f1/`.
- RED build: `build/migration-interruption/followup-constructed-red-a7c8f415/`.
- GREEN build: `build/migration-interruption/followup-constructed-green-8d80b0f1/`.
- Negative build: `build/migration-interruption/followup-constructed-negatives-8d80b0f1/`.
- SDK input packet: `build/migration-interruption/sdk-inputs-8d80b0f1.tar.gz`.
- Closed follow-up evidence: `build/migration-interruption/migration-recovery-8d80b0f1-constructed-evidence.tar.gz`.

`FINAL-MANIFEST.json` binds the current source, unchanged regions, input files, all receipts, raw-log archive, SDK packet and closed evidence archive. The archives were independently read back and checked. No cold upload or source push is claimed by this worker; root owns final integration, publishing, Asana and Apple dispatch.
