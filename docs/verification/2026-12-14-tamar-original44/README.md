# Original MiniApps44 — exact input recovery

Status: **PREPARED_NOT_ENTERED**. This directory preserves a genuine derived source snapshot for the original acceptance. No MiniApps44 compile or runtime was dispatched in this run. Current scene/window lifetime acceptance18 remains separate in PR142/180838.

## What was recovered

The original published recovery packet at `af3a83ef0b1adaa036060bcd1874c1beee997b96`, under `docs/hq-integration/20261213-maya-miniapps-menu/acceptance-inputs`, explicitly permits reconstructing a genuine isolated input snapshot when the old materialized archive is unavailable. The old archive was not found in the former scratch path, the listed project recovery files or its old Mac2 destination. This does not claim it is absent everywhere.

The reconstruction used 160 existing shared Git objects. It did not clone the full application or reconstruct supplier archives. All154 source inputs, 2,013,133 bytes, original file modes, Git blob IDs and SHA256 values match the published `SOURCE-INPUTS.json` exactly. The seven original baseline path objects are present, and `git show d7c032f6000baca5e8e10e43968d4dca222bd231:Source/UI/iOS/Wrappers/iOSIbarotTextView.swift` returns the original57770 blob.

| Identity | Exact value |
|---|---|
| Actual derived HEAD | `8be7753f3f3d5f163853d092c4cf9e0ca919944b` |
| Original unchanged tree | `065a97ae32de1a3f62d8bcc4134f91585446b73a` |
| Candidate upstream provenance | `2e73b673dddf78f9c400c0e364ed2a7876da6d63` |
| Baseline | `d7c032f6000baca5e8e10e43968d4dca222bd231` |
| Baseline wrapper blob | `57770e2735417b85a3f59ad078d736706bc2dd4f` |
| Candidate wrapper blob | `517ff7b0463edf01bf407c8d1de4c095c6286ebd` |
| Source manifest SHA256 | `e9d59cee70a2dae014bbe51941903ae0c724d3e7831b5c90caf347f5c225c14a` |
| New archive | `miniapps44-input-snapshot.tar.gz`, 993,615 bytes |
| Archive SHA256 | `fe215f35cbab0dc97e826176bb521f6d03d28125533e048340268d85544b0b95` |
| Snapshot receipt SHA256 | `cb635e07f3f986465096f66c4b01faaca1b75b87d39a19c300530f950389bd01` |

The new HEAD is not represented as the full upstream application commit2e73. Its tree is byte-for-byte the original frozen input tree. The snapshot contains only the original component input graph and required Git objects.

## Original oracle and controller

The original runner remains SHA256 `077daebb76ce29a6d7b87ded892cb30f8c76ecbe683496d6e1410965d3dd0876`. The original44 case order and failure oracle remain unchanged: baseline42 passes and exactly two failures (`miniapps_replaced_reader_same_bytes_refused`, `miniapps_parent_aba_refused`); candidate44 passes. The existing Foundation/Store/SQLite and original headless ports remain its scope. It does not qualify UIKit presentation, the full catalog/SDK application, physical devices or TestFlight, nor does it validate the later scene/window change in PR142.

`CONTROLLER-IDENTITY.diff` changes exactly five top-level constants from the published original controller: ROOT, OWNER, ARCHIVE_SHA256, SNAPSHOT_RECEIPT_SHA256 and SNAPSHOT_HEAD. Every function-body AST is identical. Baseline, source manifest, tree, oracle, commands, resource observations and cleanup logic are unchanged. Ariel independently read and confirmed the exact diff and complete controller.

The controller SHA256 is `93f39fc4fc417a19272d836837a88d39ead06e4c6b1e4ec9b932c4c4b8204b7a`. It remains scoped to the actual Mac2 hostname and normal UID501. The original600/30/150/90-second command deadlines are retained. A proposed finite envelope of2GiB RAM,1GiB NEW and1200 work seconds was reviewed for source preparation; it is not an allocation or test result.

## Why runtime has not started

`ADMISSION-PREPARATION.json` records the actual01:13:25UTC observation and the missing complete resource join. Mac2 had23,585,431,552 bytes free and8GiB available according to the original `memory_pressure -Q` measurement, pressure1. The ongoing offload script was read in full, but the complete remaining initial queue and a forecast covering this1200-second operation were not recovered. A separate agent's2GiB/2GiB estimate for a600-second operation does not establish this longer join.

Keeping the earlier conservative9GiB archive disk reserve together with own1GiB, OS7GiB, oldOtzaria6GiB and UNKNOWN8MiB yields23.008GiB before provider bootstrap or a new mapper. That already exceeds the observed21.97GiB free. This is a preparation decision; the original controller was not invoked and did not itself produce a runtime refusal or acceptance receipt.

The Actions5 operation was coordinated first and later returned. No compiler44 was entered during its original no-foreign-compiler gate. Tamar has no Mac44 allocation, root, process, executable or test output to return. Existing sources and evidence are preserved.

## Continuation

Use the preserved archive as a genuine isolated Git source snapshot. Verify its SHA, actual HEAD/tree, all154 inputs and original baseline objects before execution. Keep `INPUT-SNAPSHOT.json` and `SOURCE-INPUTS.json` byte-exact. Supply the controller's required frozen forecast JSON only after a fresh complete owner/resource join covering the entire finite operation, original OS/unknown/peer budgets and provider bootstrap. Preserve every earlier attempt; do not overwrite output directories, silently modify the original oracle, reduce guards or reuse the600-second peer estimate as a longer allocation.

The source preparation remains under `/mnt/development/projects/otz-ariel-v4-d6a5d86b/miniapps44-recovery`, with a storage pin. No automatic wait or future execution is scheduled.
