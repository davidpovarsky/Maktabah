# Library metadata validation and migration recovery

## Result and scope

The original complete production storage source reproduced the defect: **38 PASS / 46 FAIL / 0 SKIP**. The candidate complete source passed the identical **84 PASS / 0 FAIL / 0 SKIP** controls. Both executions used Swift 6.4.3 on the Google Cloud x86_64 host and actual Linux Foundation and SQLite 3.45.1.

This is executable component evidence. It does not accept Apple application paths, Darwin cross-process flock, original application UI, full production installation/update, search engine opening, or production-corpus behavior. The fixtures are disposable real SQLite databases and real filesystem payloads; the index fixtures validate the existing structural contract only.

| Item | Original | Candidate |
| --- | --- | --- |
| Source base | e4982e89c08ac558dea43d34b2ff733715e50916 | Same base, owned storage change |
| Compile exit | 0 | 0 |
| Control exit | 1 | 0 |
| Controls | 38 pass, 46 fail, 0 skip | 84 pass, 0 fail, 0 skip |
| Receipt | [RESULT.json](linux-baseline/RESULT.json) | [RESULT.json](linux-candidate/RESULT.json) |
| Case evidence | [controls.stdout.jsonl](linux-baseline/controls.stdout.jsonl) | [controls.stdout.jsonl](linux-candidate/controls.stdout.jsonl) |

## Problem and repair

Five production validation paths previously checked metadata only when existence, reading, JSON parsing, and object conversion all succeeded. Existing malformed or unreadable metadata could therefore bypass identity and size validation. The affected paths were full database validation, startup database validation, the Otzaria search index, the Zayit index, and the lexical database marker.

The repair distinguishes a genuinely absent legacy manifest from an existing invalid manifest. Existing metadata must be readable JSON with the types of the fields already consulted by the validator. Missing or nullable optional profile and size fields retain the existing compatibility behavior. The repair does not require a new complete release schema or add whole-database hashing at startup.

The manifest fields were checked against the current writers: OtzariaDatabaseInstallationManifest declares profileID as an optional string and databaseFileSize as Int64; the Otzaria and Zayit search manifest profile fields are optional strings; the lexical release marker size is UInt64. No existing writer emits the rejected string, boolean, or fractional size forms.

Strict rejection also exposed a migration interaction: the staged database/index could be checked against a corrupt destination manifest. The private validation overloads now receive the staged payload's own manifest or marker explicitly. Metadata copy errors fail the migration attempt instead of silently discarding metadata. Incoming payloads do not inherit rejected destination identity metadata.

Zayit's migration path now matches its existing writer: the payload is the zayit-search-index child directory, with zayit-installation.json in its parent. Its manifest is staged, validated, and promoted with the payload. Public APIs and the existing migration lock and promotion flow remain unchanged. Legacy source data remains available.

## Controls

The frozen Swift control source executes the actual production enum. It is not a Python mirror or a method extracted from the implementation. It compiles with the original DataProfile, Registry, ArtifactStorage, and existing AppConfigShim files. Those files and the controls were byte-identical in the original and candidate executions.

The controls cover absent manifests, legacy empty objects, valid metadata, malformed JSON, JSON arrays and null, empty files, directories, unreadable files under the ordinary ubuntu account, dangling symlinks, profile matches/mismatches and fallback fields, and invalid size values. A real filesystem migration scenario starts with corrupt destination database and canonical Zayit manifests and valid incoming source data. It checks the recovered data and identity together, source preservation, unrelated user-data preservation, and absence of staging sidecars.

The runner records all compiled input hashes, binary hashes, the compiler identity, the real SQLite header and library, exit codes, timings, individual cases, and explicit acceptance boundaries. It uses Swift 6 mode with one compile job. The Apple runner remains separate and unchanged.

## Exact witnesses

- Original complete production source SHA256: d4fc6b5ae5f52d78806448cf5d499f46421fce15734d651c400ab1f08cd0aa67
- Candidate complete production source SHA256: c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313
- Identical Swift controls SHA256: 70f679e92cf8fd8c4db63da1fae42857b2ef00a8426708bfaaef6cd86633ef14
- Linux runner SHA256: c69fc33cc66ded30b4e512e752f596b261af7e03ef4eb6131d4f24819342c9bb
- Frozen Apple runner SHA256: 752874758fe1f4b5eba64dcf0220ff923e0c241385f48de33bb7949d36d0172c
- Original receipt SHA256: d25a8ab3c5d04c4cf342523a5aa1afb434c5636c139147b16e0da1c012e306f5
- Candidate receipt SHA256: 1eb058a9c8eb206b42553ecea0ddd735f3bd427696556ffd3a14362dd5f1c460
- Original executable SHA256: 136c5a25e7e098ac4faf2eaf4dad21a26a3a4f7b5e3f3441019ff44422ec7d08
- Candidate executable SHA256: b8bb7a0ce8f68e9466795071022d0e2e32b8370fd9343c74d79efd0003c144a3

The JSON receipts contain all supporting input and platform hashes. EVIDENCE_INDEX.json hashes each retained report and raw log.

## Execution and retained preparation failures

The original run completed on 2026-12-01 at 18:29:17 UTC; the candidate completed at 18:31:10 UTC. Only these completed component runs supply the 84-case comparison.

The first Linux attempt resolved the swiftc symlink to swift-driver and stopped before compilation because argv[0] no longer named a compiler driver. Its zero-control preparation failure is retained under linux-preflight-driver-name. The platform runner was corrected to preserve the compiler executable name before the original and candidate runs.

Earlier parent-owned Apple attempts did not execute controls: the first exposed a Swift 6 test-harness FileManager isolation diagnostic, which was corrected with MainActor isolation; a later attempt timed out while querying swiftc. The Mac then reported process creation exhaustion. Those failed preparations are not represented as native acceptance. Root retains the original Apple job evidence and owns any future Apple dispatch.

## Reproduction and native handoff

The executed Linux candidate command, from this worktree, was:

    python3 Tests/HQ/otz-pro02-library-20261201/run-linux.py --swiftc /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc --expected-source-sha256 c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313 --output build/otz-pro02-library-20261201/linux-candidate

Output directories must be new. For the original comparison, provide the complete original file through --source-file and require d4fc6b5ae5f52d78806448cf5d499f46421fce15734d651c400ab1f08cd0aa67. All support and control files must remain identical.

After root transfers and verifies this candidate source and the identical controls to an approved Mac checkout, the focused native command is:

    python3 Tests/HQ/otz-pro02-library-20261201/run.py --expected-source-sha256 c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313 --output /Users/m1/builds/Maktabah-otz-pro02-20261201/library-candidate-evidence

The Linux driver is not an Apple substitute. Darwin cross-process lock validation and native application acceptance remain open.

## Integration boundary

Owned production change: Source/Otzaria/Storage/ITorahSharedContainer.swift. Test and report changes are confined to this component's dated directories. No PBX, Vendor, gate, signing, shared editor storage, index payload, or GitHub workflow changes are included.

The historical 79/79 source controls, multipart 37/37, and prior retained-marker 10/10 results were not rerun or relabeled. Full library installation and Settings update/recovery using the existing production data, offline application use, native UI and device acceptance, and final OTZ-PRO-03 release gates remain separate outstanding work. This component is ready for root integration; it does not close the full library or search tasks.
