# Manual close of 21 completed Core Swift module caches

On 2026-12-06 at 03:34:33 UTC, the Core worker completed an explicitly authorized, exact-path manual phase close of 21 generated Swift `module-cache` directories from 11 already published and completed component campaigns.

This was not an automatic mac-storage cleanup. The automatic cleaner still excludes these lowercase directory names and observes the existing root pins. Root explicitly authorized the manual closure of the enumerated cache directories while preserving all root `.storage-pin` and `.fleet-preserve` files. No policy, marker, cleaner eligibility list, source, corpus, DerivedData, Products or SourcePackages was changed to make deletion possible.

## Scope and verified preservation

The full allowlist, original compiler `-module-cache-path` command and command hash for every target are in CACHE-INVENTORY-BEFORE.json and RESTORE-COMMANDS.json. Each directory contained only generated `.pcm`, `.swiftmodule` files and an empty `modules.timestamp`. Every original compiler command and its qualification result survived; the two historic compiler failures have no output executable and remain failures. All available baseline and candidate binaries were retained.

Original mac-storage workspace locks were acquired for all 11 workspaces. Original process/open-file/lease inspection, busy, under-build, protected-path and unchanged-tree checks were applied before any deletion. No target had a live owner, open handle, symlink or unexpected file. The current managed-install-owner workspace was explicitly excluded.

All 5,192 retained filesystem identities were compared before and after, including hashes of 563,927,882 bytes of regular files, file modes, inodes and symlink identities. The comparison was exact. These identities include source checkouts, Git metadata, raw inputs, generated test sources, logs, binaries, command files, qualification receipts and both root retention markers. The original mac-storage implementation remained SHA256 `612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9`.

## Capacity observations

| Measurement | Bytes |
| --- | ---: |
| Generated cache allocation reported by both prior du inventory and original tree inspection | 648,073,216 |
| Host free space immediately before deletion | 8,517,828,608 |
| Host free space immediately after deletion | 9,167,630,336 |
| Observed increase in host free space | 649,801,728 |

The free-space counter is host-wide and may include concurrent activity. The observed delta is reported separately from the enumerated cache allocation; it is not an assertion that every byte of the host delta was caused by this action.

The closure used a fresh original 64 MiB metadata lease, live-peer accounting and a shared 4 GiB margin. It did not launch a compiler, simulator, test, app build or engine. The lease and all locks were closed.

## Restoration and evidence

RESTORE-COMMANDS.json retains the exact historical compiler argv, source paths, toolchain environment and output locations that created each cache. This is provenance, not an instruction to rerun accepted tests or overwrite retained executables. A future deliberately owned compilation can regenerate its module cache from the preserved sources and original SDK without recovering unique data.

All closure receipts are archived in RAW.tar.gz and verified member by member by RAW-MANIFEST.json. No generated cache payload was archived; no unique source or evidence was deleted. The physical receipt directory is:

`/Users/m1/builds/otz-integration-core-cache-closure-82e3b3e5/closure01`.

This documentation-only branch is based on managed-install handoff b6d7e15e6e594a9502c04f3cb76c198fc0949249. It adds no product change or new acceptance result.

The first documentation clone attempt failed with exit128 because the local partial-clone upload-pack could not lazily fetch a promised object. No checkout was created and no further cache operation occurred. The failed publication receipts are included in RAW. The successor uses the existing official GitHub branch with a depth-one, blob-filtered clone; it has no local object donor.\n