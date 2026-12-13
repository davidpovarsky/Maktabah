# Ariel Core Reader & Study V2 — isolated integrated source

This candidate brings the source-anchor product fix (3b6, with 775a evidence), FTS transaction/publication fix be88, original Actions test/evidence4d0 and owner Reader edge-to-edge cc02 onto d6de9d1925533d11f1415f16d62af4cf42889778. It is prepared for Eitan/Codex intake while their actual Run40 remains on its original source.

The 47 incoming paths are disjoint from all 41 paths changed between 61ef and d6de. Exact donor blobs and original executable modes are retained. All 45 Anchor and 13 FTS recorded input blobs remain equal. No test was replayed solely to manufacture a new count.

## Product behavior

- Retain original corpus, book, version, text and stable line identity across managed library updates; reject unresolved anchors without jumping to unrelated content.
- Preserve the old FTS index on migration failure and publish a staged derived index while preserving original metadata.
- Hide the system tab bar throughout Reader use and expose application destinations through the existing More menu. Original book tabs, Reader/Study controls and global tabs outside Reader are retained.

## Ownership and validation

Source-only integration by Ariel, conversation conv-1e6cdadff974452ebeaf152dab0f0728. Original donated paths keep their established ownership; upstream/shared seams are the Reader files, iOS navigation/session managers, FTS manager, localization and PBX. Otzaria and ChavrusaText behavior remains in its original downstream layers. This is a merge of reviewed branches, with no new source behavior beyond those exact handoffs and no upstream sync.

SOURCE correspondence PASS. BUILD, NATIVE, PHYSICAL and TestFlight are NOT_RUN for this candidate. Previous component results are preserved with their exact source and scope. Original source approval/manifest rebinding and actual combined Apple/Reader/Study/device acceptance remain with Eitan/Codex; nothing here replaces their genuine signatures or changes their thresholds. Zayit schema3 is a separate packet pending its original package and Apple gates.

Rollback is the unchanged parent d6de. The existing release branch and active worktree remain unchanged.
