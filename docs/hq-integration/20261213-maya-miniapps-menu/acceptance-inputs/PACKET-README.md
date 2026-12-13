# Original MiniApps44 acceptance input graph

This packet contains every source file selected by the published original
Tests/HQ/reader-annotation-menu/run_native.py at
2e73b673dddf78f9c400c0e364ed2a7876da6d63, plus the original baseline Git
object path needed by its unchanged BASE setting.

## Exact cohort

- Published source: 2e73b673dddf78f9c400c0e364ed2a7876da6d63.
- Current regression baseline: d7c032f6000baca5e8e10e43968d4dca222bd231.
- Baseline wrapper Git blob: 57770e2735417b85a3f59ad078d736706bc2dd4f.
- Candidate wrapper Git blob: 517ff7b0463edf01bf407c8d1de4c095c6286ebd.
- 35 explicit SOURCES plus 10 EXTRA plus every tracked file in both original
  local packages: 109 package files. Total: 154 unique files, 2,013,133 bytes.
- The separate baseline wrapper is 74,054 bytes.
- 25 files reused already-verified exact bytes; 129 missing paths were filled
  from 128 unique immutable Git blobs. Every size and Git blob matches 2e73.
- No symlinks, package submodules, Git LFS placeholders or external package
  downloads are present in this graph. All package resources and contract
  fixtures are retained, including package tests that the runner inventories.

Original Actions Package.swift declares tools 6.0, Swift language mode 6,
resources under Sources/OtzariaActionCore/Resources, and no external package
dependency. Original UIRouting Package.swift declares tools 6.0, Swift language
mode 6, its Resources and test Contracts/Fixtures, and only ../Actions as its
package dependency. Neither manifest, resource, package source, port, runner,
extraction body, gate, command or timeout has been changed in this packet.

## Baseline Git objects

baseline-git-objects contains seven original loose Git objects: the exact d7c
commit, the five trees from its root through Source/UI/iOS/Wrappers, and its
wrapper blob. Every raw object hashes to its original Git SHA before storage.
BASELINE-GIT-OBJECTS.json records compressed and uncompressed checksums.

The GitHub API normalizes commit time zones. A bounded, parent-approved search
of 54 formatting combinations recovered exactly one original commit object:
author and committer both +0200, same actual UTC epoch, no encoding header and
no added final message LF. The 913-byte original commit hashes exactly to d7c.
RAW-COMMIT-RECOVERY.json records that verification. No new upstream commit,
substitute baseline or Git ref was invented.

These objects provide the exact path closure for git show d7c:<wrapper path>;
they are not a complete copy of upstream history.

## Materialization by the execution owner

The inputs directory is a complete source cohort, not an initialized Git
checkout. Maya owns all Git snapshot creation/publication, host staging and
execution. Two valid owner-controlled routes remain:

1. Materialize these exact files into an authorized real checkout of the
   published source, preserving its actual clean Git state; or
2. Create a genuine isolated Git input-snapshot repository from all contents of
   inputs, commit it honestly as a derived acceptance snapshot, and report its
   actual new HEAD separately from upstream provenance 2e73. Never label a
   derived snapshot as the full application commit.

For an input snapshot, import the seven verified baseline objects into its real
Git object directory without changing BASE. The unchanged runner must still be
able to read the real d7c wrapper by Git SHA, enumerate every original Actions
and UIRouting package path from its actual HEAD, compare every materialized
input to that HEAD, and observe a clean Git status. A derived HEAD does not
replace the original d7c baseline.

No Git repository, new commit, ref, index, clean-status receipt, compiler process,
Swift package resolution, Apple host or acceptance execution was created by
Tahel. SHA verification and source preparation alone do not claim that those
operational prerequisites have run.

## Original acceptance and claim boundary

The frozen current-baseline oracle expects 42 positives and exactly two owner
failures; the candidate requires all 44 controls. Those are source-backed
expectations only, not runtime outcomes. The original forty controls and four
new bodies remain unchanged.

The original runner remains Apple-only, uses its original output namespace,
actual Foundation/Store/SQLite and original local packages, and keeps compile
600 seconds, binary-path 30 seconds, cases 150 seconds and Git 90 seconds.
Maya must apply the original resource/peer admission before using it.

The UI/model/presentation ports remain explicitly declared by the original
seam. It does not execute full UIKit, the MiniApps catalog/Hanlin SDK, scene
activation, a physical device or TestFlight. The menu owner fix does not
establish a same-Reader content or scene sharing grant.

This package is source-complete and ready for the execution owner's genuine
Git materialization and acceptance. BUILD, NATIVE, PHYSICAL and TestFlight
remain NOT_RUN by Tahel.
