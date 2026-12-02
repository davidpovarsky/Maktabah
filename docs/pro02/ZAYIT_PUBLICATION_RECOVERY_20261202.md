# Zayit installer publication recovery

## Concrete correction

The original Zayit publisher renamed the previous index directory, published a new index, then replaced `zayit-installation.json`. Its catch path could restore the old index without restoring the old manifest. It also treated a failure during deletion of the previous directory as a reason to roll back, even after the new manifest had committed.

The existing installer now uses `ITorahSharedContainer`'s original payload/metadata publication journal. The original `.installing` directory is renamed into the journal's unique sibling; no corpus copy, new engine, second installer, or replacement database store is introduced. The exact encoded incoming manifest remains in a retained sidecar. The journal retains the original previous manifest object alongside the previous payload until the matching incoming pair commits.

The original path/identity checks, `continueMigrationPublication`, `restorePreviousMigrationPair`, `retireCompletedMigration`, and `publishMigratedAsset` implementations are unchanged. Recovery is factored into a throwing entry so the original installer receives the actual error; the old migration API retains its original retryable result.

The original full Zayit package validator is moved unchanged into one private helper in `ZayitSearchDistribution.swift`. Status, discovery, publication and installer recovery all use that same function. It validates the declared file layout, file sizes, Tantivy metadata, database identity and counts; it does not impersonate the native engine open.

## Recovery ownership

The installer records the purpose as `zayitInstallation` in the existing private journal. Older code rejects the unknown kind and retains the transaction. The legacy migration path also refuses to consume an installer record, because its structural validator cannot replace the original installer package validator.

Pre-existing `zayitSearch` migration records deliberately retain their original structural/custom-hook validator and optional-manifest semantics when resumed through the shared journal. They are not upgraded into full package-layout proof by this adapter. A new `zayitInstallation` record never falls back to that legacy kind or its validator. Native engine readiness and database/index generation acceptance remain separate for both kinds.

The explicit installation path recovers under the existing profile-specific `zayit-search-mutation` lock before any release/network request. Read-only status and discovery still do not remove suspended staging. No lock spans an `await`. The profile is captured before the release request and checked again afterwards.

An interrupted valid candidate can complete through the same journal. If the original package validator rejects it, the journal restores the complete previous payload and exact manifest when both are still authoritative, propagates the original validation error, and retains the rejected candidate and journal. Unknown or conflicting transaction members never authorize deletion. A previous backup already partially retired after a committed publication cannot authorize rollback.

Old `.previous` directories from pre-journal versions are handled only with the original package validator and the manifest bytes that actually exist. If that manifest cannot validate either the available final pair or the previous index, recovery fails and retains those files. Missing historical manifest bytes are not reconstructed.

## Focused new source controls

`Tests/HQ/otz-pro02-producer-20261202/ZayitPublicationControls.swift` contains three additional adapter cases:

1. The real installer-to-journal bridge publishes exact incoming payload and manifest bytes, including unknown metadata fields, and retires its transaction.
2. A test-constructed installer record survives the old migration entry point unchanged, then completes only through explicit installer recovery with its supplied validator.
3. A test-constructed interruption after incoming metadata publication restores both previous payload and exact previous manifest on validator rejection, preserves the original error, and retains the rejected candidate and record.

The controls reuse `MigrationPublicationControls`' original filesystem fixtures and witness helpers. No original scenario is rerun. The authority callback in these small constructed fixtures is explicitly a fixture validator, not the production index engine or real corpus acceptance.

Source-only preparation status: **NOT RUN**. Parent PRO-02 owns the next admitted compiler/test gate; no child build, Swift run, simulator operation, corpus transfer or push occurred.

The existing full-source fixture compilation closure can be reused with this one new entry point: original `ITorahSharedContainer.swift`, `OtzariaDataProfile.swift`, `OtzariaDataProfileRegistry.swift`, `OtzariaArtifactStorage.swift`, `Vendor/OtzariaDataProfileTests/AppConfigShim.swift`, the original `MigrationPublicationControls.swift` helper with only its `@main` annotation omitted in the compiler input, and the new control file. Do not rewrite product source or run the old fixture entry point. Use the original SQLite module and an ordinary user. Retain source hashes and the complete result before attributing a run.

The original `migration-publication/run.py` is explicitly Linux/Ubuntu-only and executes seven historical scenarios. It must not be invoked unchanged for this Native gate or relabeled as a Mac run. Parent Native admission must use its existing Apple compiler/SQLite route with the source closure above. The new executable accepts `NEW_OWNED_FIXTURE_ROOT` and runs only the three new cases; optional `--case CASE_NAME` restricts it to exactly one of:

- `installer_bridge_publishes_exact_pair`
- `installer_record_requires_original_installer_authority`
- `interrupted_installer_restores_exact_previous_pair`

There is no old-suite, download, native-index, UI or simulator execution in that entry point. The complete original distribution file still requires the separately admitted native app compilation check; the small journal controls do not compile that file and cannot stand in for that check.

## Remaining A03 scope

This is one component's payload-plus-manifest transaction. The database installer is unchanged. There is no new database/index pair commit API, no assertion that two independent component commits form a shared generation, and no power-loss durability claim. The constructed controls do not establish actual process interruption, native engine readiness, simultaneous real readers, a real installed corpus or signed-device behavior. A01–A03 acceptance remains with the original producer/device owners and the final PRO03 integration.
