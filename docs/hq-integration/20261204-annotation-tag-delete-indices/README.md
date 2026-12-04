# Annotation tag deletion preserves original outline indices

Deleting one annotation can empty more than one original tag root. The forward traversal removed each root immediately, so later entries recorded shifted positions. For two roots the original diff contained `[0, 0]`; the unchanged outline consumer grouped those entries into `IndexSet([0])`, leaving the consumer projection inconsistent with the updated tree.

The only product change iterates the existing `root.children` in reverse inside `removeAnnotationFromTagTree`. Removing a higher root first preserves each remaining root's original position. All existing helper bodies, event/store contracts, comparator, book identity, untagged updates and date grouping remain byte-identical.

## Qualified component result

The same Mac2, compiler, SDK and frozen fixture ran both phases:

| Phase | Passed | Failed | Runtime / wrapper |
| --- | ---: | ---: | --- |
| Original baseline | 279 | 27 | 1 / 1 |
| Corrected candidate | 306 | 0 | 0 / 0 |

There are 306 identical, uniquely named **component behavior assertions**, with setup qualification reported separately. Both compilers exit 0, both setup error lists are empty, diagnostics are empty, and each own process group is terminal. Nine multi-root cases account for all 27 original failures: pre-delete positions, consumer IndexSets and independent Foundation projection.

The 15 tag/timeline scenarios cover adjacent and nonadjacent roots, mixed root/child removals, child-only and single-root controls, sanitized duplicate tags, nil payload, absent IDs, a true tag named localized Untagged, untagged deletion, original sort settings, timeline behavior and repeated deletion. Six book-mode checks preserve the original event shape, identities and payloads. The sort-setting controls preserve the original tag-title root order; they do not claim the root title order reverses.

## Original code and explicit boundaries

The executable compiles 12 whole original source files, five generated Swift inputs and three fixture files. It executes the full original builder, its serial queue and Combine event/diff path. Nine original members are extracted byte-for-byte into four declaration shells: pure sanitizer, annotation defaults, harakat helper and `applyTagModeRemovals`. The fifth generated file comes from the unchanged original annotation string catalog.

The actual consumer method constructs Foundation IndexSet values and dispatches to a subclass of NSOutlineView. Its overridden `removeItems` records those API arguments without calling super. It has no window and performs no visual outline transaction. Independent pre-delete root identities are removed with real NSMutableArray operations to check the consumer/model agreement.

Only the Store event/read ports and library metadata receiver are memory fixtures. No original repository/store initializer or database method is compiled or executed. The original Store source is retained as a caller reference. Defaults use only a restored process-local NSArgumentDomain. This is not database/import, CloudKit, mounted or rendered UI, application, SDK, device or release acceptance.

## Provenance

- Base: `d4c7315653fb5b187c31e61616fa742146a156f1`.
- Product before SHA-256: `ae87d36954404b6ae84d19dcc8ea1f9114d5ff6c9451087f02e8805d8e00ae9d`.
- Product after SHA-256: `de5174027b0961dd0636bbee8c8c4c338706c61c1ac120cb7ea354bf7ac63bbd`.
- Pair qualification SHA-256: `68067a9d2553ad7e093ccc7d9900a17a5bbe4fbda0115974cf77e0e11381cc21`.
- Raw archive SHA-256: `3c681fffb4976411490cff897800bf5c91726ee2af551d24f77182007124976c`.

The raw archive contains 89 files plus its index. All 46 input snapshots, 18 original member bindings and eight declaration-shell reconstructions were verified. Each phase has 23 immutable inputs; only the allocated product file differs. The full raw archive and lifecycle receipts are retained at `/mnt/development/projects/evidence/otz-completion-annotation-tag-delete-29cba681`; this directory contains the pair, raw index, manifests, results and all behavior rows.

The native jobs are terminal. Reproduction requires an independently admitted Apple component namespace; the runner does not resolve packages or build the App:

```bash
python3 Tests/AnnotationTagDeleteIndices/run.py \
  --source-root /absolute/checkout \
  --output-root /absolute/new/component-output \
  --phase candidate \
  --base-commit d4c7315653fb5b187c31e61616fa742146a156f1
```
