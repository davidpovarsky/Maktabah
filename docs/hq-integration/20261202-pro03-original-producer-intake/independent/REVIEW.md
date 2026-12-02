# Independent original producer review — local e245 / announced public74bf

## Conclusion and current blocker

The bounded original producer delta is source-compatible with both frozen product3a and futurece13: all13 touched path preimages are exactly equal (eight product files, two existing fixture files, and three paths absent on every compared target). No merge conflict or additional publication-authority defect was found in the reviewed delta.

Native acceptance is NOT closed. The sole permitted fresh P2-01 API read reports a newer06:36:57.567 checkpoint: Native3 R1 preflight executed0; R2 Apple compilation FAILED at Darwin.flock with0 controls executed and7 inputs unchanged; repair remains allocated to the existing owner. This is OWNER-REPORTED evidence from task1221075583891406 (modified06:36:59.034), not an independently read compiler log/result. Root confirmed the earlier06:16 handoff contains no raw Native3 result locator and will request exact failure/repair custody. No diagnostic text, test PASS or repair receipt has been inferred.

Current2dc App is unchanged and root-owned. This review neither adopts the delta nor starts a build/test/native lane.

## Exact source identity

Announced publication: branch pro02/otz-producer-adoption-20261202, commit74bf3a11499bcc64037c62278aac3e4e065cef94, treef4c4e3cbbd703ede511b42c43e3b680f2b0c6223.

Actual local objects read with GIT_NO_LAZY_FETCH=1:
- baseline850af2de6ad1eac7a4f0471ec8b5e0aca3040b7b, parent3a579ebb67b0d1a93495549a498ba11d12b1ac05.
- checked writer/callersd5206255b8561718cfce6e155cd6c3cc47eb83a9, parent850, treed9dd773adb313823dc2928dc42c849581246fcf2.
- Zayit journale24582998b48c1a0e31ba2a23f86dd9ea12ee15d, parentd520, treef4c4e3cbbd703ede511b42c43e3b680f2b0c6223, exactly the announced public tree.
- futurece13c4d46a6dea295be9505ab0da3d02a285a285, treeeaae7d18e475901e65742e9c376b72ef911dd852.

The public74bf commit object is absent in the inspected shared object store. Its publication and ancestry were not independently reverified or fetched. The exact local matching tree is sufficient for this bounded source/diff review; public identity remains distinguished.

The five original references documented by the adopter—e1734f471de49c127176e2b934392fe303292de9,8f62726710b4aca4edeb05c985c7115992940f67,e89426355c2dec704af64d8b8005a0c58b5827d9,65d0a2625b2aec09d8478b97ba9fc77d751742af,b4837c45a0748e0b88ecf785e12e0dea2e89cb7c—are also absent in that inspected store. Their custody/test attribution remains the original owner's documented handoff, not a newly proven ancestry join. No fetch was performed. Actuald520 storage and Zayit hashes do independently match the documented pre-repair postimagesa56c6b804e48d936b7365cae216a802525fc95b295f7948af64f64d8d0984cba anddf06ccbbdf2c4c1ebe4b45ece1478dabb0b4ebc99057b24abafe795704535d4f.

## Minimal source delta and compatibility

| Product path | Scope |
|---|---|
|Source/Otzaria/Core/OtzariaDatabaseAccessController.swift|Acquire DB mutation ownership before managed deletion's durable bookmark tombstone; preserve Bool failure/source retention.|
|Source/Otzaria/Search/Distribution/OtzariaSearchArtifactInstaller.swift|Checked acquisition/error propagation, preserve prepared staging on lock failure, DB-before-search recovery.|
|Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift|Propagate original recovery/install errors; captured profile and cancellation before/after await.|
|Source/Otzaria/Search/OtzariaMagicDictionaryManager.swift|Reread current lexical pair under ownership after release discovery; captured profile/path checks.|
|Source/Otzaria/Search/OtzariaSearchIndexManager.swift|Checked ownership, DB-before-search identity recovery, lock failure propagation.|
|Source/Otzaria/Search/OtzariaTextSearchViewModel.swift|Publish actual readiness failure only for still-current source/generation; do not disguise lock failure as package unavailability or successful repair.|
|Source/Otzaria/Storage/ITorahSharedContainer.swift|Original checked file-lock implementation/callers; add installer-kind adapter to existing payload/sidecar journal.|
|Source/ZayitSearch/ZayitSearchDistribution.swift|Captured profile, original package validator reused, explicit journal recovery and installation promotion.|

Additional scope is exactly Tests/HQ/cold-search-ownership/OwnershipBoundary.swift and OwnershipCases.swift, the new Tests/HQ/otz-pro02-producer-20261202/ZayitPublicationControls.swift, and two docs/pro02 handoff documents. Complete old/new Git blob IDs and SHA256/lengths are in COMPATIBILITY.json; all13 path preimages against850/3a/fullce13 are in METHOD-EQUALITY.json.

The minimal future intake is the ordered scoped850→d520→e245 delta plus the existing owner's separately reviewed Darwin repair and evidence. Do not cherry-pick a public aggregate merely because it has the matching tree or import unrelated branches. No source conflict resolution is currently necessary. No SDK, Vendor, project/PBX, entitlement, engine or database-installer path is changed by these13 paths.

## Publication safety review

New zayitInstallation records require the original installer validator; the old migration entry cannot resume them as zayitSearch. Legacy zayitSearch records retain their original structural/custom-hook validator and optional-sidecar semantics. The adapter does not upgrade historical structural checks into a native index proof.

The existing installing directory and exact encoded incoming manifest enter the existing journal, using local rename identities and unique sibling paths. Recovery precedes orphan cleanup and new release/network discovery. Profile-specific Zayit ownership is synchronous; it does not cross await. The existing profile is captured before discovery and rechecked after it.

On incoming validation rejection, recovery restores the complete authoritative previous payload and original sidecar before rethrowing the validation error. If prior members are incomplete or identity-conflicting, the inherited guards refuse unsafe rollback and retain the transaction. It does not reconstruct a missing legacy manifest or treat a partially retired backup as rollback authority.

Seven original journal functions are byte-identical from850 toe245: migrationPaths, retainedMigrationMetadata, migrationPublicationState, restorePreviousMigrationPair, continueMigrationPublication, retireCompletedMigration and publishMigratedAsset. Their exact sizes/hashes are retained. This explicitly preserves the original same-root transaction identity, metadata-before-payload restoration, unknown-member retention and partially retired-directory fence.

The moved full package-validator BODY is exactly unchanged:4,384 B/SHA2566cb9a1942d54402d5c1779782e2b2e8f88fb748912cfb1a6976bbfc8234f587c. Its checks cover layout, bounds/file sizes, metadata/schema/database identity/counts. It still does not replace the actual Tantivy engine open.

The original promotion bug is addressed at source: a failure deleting a previous backup after committing the incoming pair remains a retained journal/cleanup failure; it no longer invokes the old catch path that could restore an old index beside a new manifest. Pre-journal previous directories are retained if the actually available manifest cannot validate the surviving pair.

R2 selection's durable forget happens only after the newly required DB lock succeeds, and publication of nil selection follows the durable tombstone. The checked lock closes descriptors on all paths and differentiates contention from acquisition failure. All27 direct production withLock call sites observed in the reviewed tree use try. The actual Darwin compilation problem reported by the owner still prevents native qualification of this checked implementation.

## Controls and evidence that may be reused

The adopter explicitly preserves original prior control receipts under their original sources; this review does not promote them to a run ofd520/e245. Existing Kit40 remains component evidence:22 corpus/registry +8 interprocess leases +10 optional-AI lifecycle methods under the source/receipt in the P2 task. It is not product A01–A03 or proof of this new journal adapter.

The new original control file has exactly three constructed-filesystem scenarios:
1. installer_bridge_publishes_exact_pair — incoming payload and exact supplied encoded-sidecar bytes, then transaction retirement.
2. installer_record_requires_original_installer_authority — old migration entry retains the installer record; explicit original installer recovery completes it.
3. interrupted_installer_restores_exact_previous_pair — constructed post-metadata state rejects incoming, restores both old members, retains rejected candidate/journal and preserves the validator error.

These use the whole production ITorahSharedContainer plus original MigrationPublicationControls fixtures, with only the old helper @main removed from the compiler input and no old entry-point execution. The tiny fixture validator is honestly identified as a test callback. It is not the production full Zayit package validator, native search engine, actual process crash, power-loss, real corpus, concurrent real readers or signed-device evidence. The entire ZayitSearchDistribution file is outside this small journal compile closure and still needs actual matching App compilation.

The committed author handoff says these three were NOT_RUN. The later API owner update adds an actual reported preflight/compile failure with zero executed controls. No raw native result/log was supplied in this bounded read. This is a concrete outstanding owner evidence/repair requirement, not a reason to rerun older suites here.

## Remaining acceptance and impact

- Source future intake must regenerate the original source/profile/admission bindings for the actual new Source tree; pins can remain only if their original validated dependencies remain unchanged. A current3a App result cannot be relabeled as the new source.
- Affected product gates are Library selection/deletion/tombstones, migration/recovery/lock acquisition, Otzaria search install/readiness/cold ownership, Zayit install/recovery/real engine opening, and lexical publication/readiness. R2 background readers and native library/search consumers depend on the same original lock and source identities.
- Unchanged Hanlin/MiniApps/routing product files and unchanged historical component proofs retain their own byte-bound scope. This review introduces no unrelated full UI/install prerequisite before the already prepared MiniApps3+separate recovery1 sequence.
- A01 remains one actual paired production corpus shared by three signed apps on the same iPad, with no duplicate download.
- A02 still needs actual product rejection of mismatched database/index manifest/checksum/profile pairs; source validators and constructed callbacks do not close it.
- A03 remains atomic database-plus-index generation publication with original read-admission, update during two real readers and observed interruption/last-good recovery. This change commits only one Zayit component and its manifest; the database installer is unchanged.
- No real paired corpus, missing historical manifest, new index, device/profile grant, engine result or successful native control was invented. The current separate paired-publication/Kit admission work stays with its original P2 owner.

## Review activity

Only existing Git objects, exact source bytes and one permitted P2 task were read. No fetch, merge, code repair, compilation, test, Mac observation/execution, corpus copy, SDK change or queue action was performed. Original source and control owners remain unchanged.
