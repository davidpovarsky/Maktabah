# Notebook original SharedTorah package intake — 2026-12-03

The optional NotebookTorahIntegration consumer now requests the unchanged
PinkhaSharedTorah module/product from its original standalone package, instead
of requesting it from PinkhaKit. It also requires both original package
manifests under NOTEBOOK_UNIFIED_DOCUMENTS_ROOT. PinkhaKit remains a dependency
for its existing product; the immutable TorahInspectorKit fc4 pin is preserved.

Only Packages/NotebookTorahIntegration/Package.swift changes (5 additions,
3 deletions). Core NotebookKit does not depend on SharedTorah, PinkhaKit or
TorahInspectorKit.

## Source and actual integration

Combined consumer source:
`7f6ccbf478b7fef145953cdb0d1226956f2366aa`,
parent `7162a75e0c8d5783959aac69b7e049fea2c61165`.
This is the correct combined source retaining the original Notes source-ID fix.

Paired original provider:
`4cfeb1941dbe84778e04e46b2b13fe1a901f9688`.
Its separate Modules/PinkhaSharedTorah package preserves the original physical
provider source and API. Provider graph verification remains owned by that
producer; the consumer did not repeat it.

The actual original owner branch was verified at a2412ea before integration.
PR https://github.com/davidpovarsky/notebook-hebrew/pull/2 was normally merged
with expected head f44167d into codex/notebook-p2-kit-fc4-20261203, producing
`022276248f25c4041483f8219d73e379e2ec737a`. Readback confirms one changed
manifest and the tested blob. No force update or protection bypass was used.

That manifest-only owner merge deliberately leaves the existing Notes draft
PR #1 under its owner's control. Therefore source 022 is not interchangeable
with the combined 7162+manifest checkpoint 7f6. Maktabah intake must preserve its
already-chosen original Notes source-ID correction.

The consumer core NotebookKit and NotesSyncKit trees in combined 7f6 are
identical to 7162. Exact tree/blob/source relationships are recorded in
PUBLICATION.json. NotebookKit and NotesSyncKit native evidence keeps its
original scope.

## Verification

Actual Google Swift 6.4.3 manifest evaluation (`swift package dump-package`)
exited 0 in 1.536 seconds using the exact real original provider checkout.
It declares the expected package and product mapping. Source bytes stayed
unchanged. The stdout and result are preserved here.

The first prerequisite probe stopped at a read-only Git ownership check,
before SwiftPM ran. Its failure is retained in PREREQUISITE-01.json. The next
attempt used a command-local trust entry for the exact owner-supplied original
checkout; no global Git configuration was changed.

This evaluates the actual manifest only. It does not resolve the entire graph,
compile Notebook source, qualify Apple ABI, exercise corpus access or accept
three installed apps. The native Notebook consumer check remains open because
no exact current 7162 iOS module was proved and live Mac load was severe. The
historical 402 artifact was inspected and explicitly excluded as a substitute.

Raw evidence:
`/mnt/development/projects/evidence/otz-final04-notebook-sharedtorah-20261203/`.

Owner coordination is in existing Asana task 1221057628639131, comment
1221149968788047. No new project task or release owner was created.
