# Study presentation lookup optimization — OTZ-PRO-02

## Delivered behavior

The commentary pane now uses an immutable lookup built once when the existing reader publishes a study graph. Semantic following and row-presence checks reuse that lookup. The original graph, provider services, link identities, content hydration, native controls and renderer are preserved.

The prior `paneTarget` rebuilt displayed rows for each active source position. Every row lookup scanned the complete relationship graph; range links also searched the visible source blocks. The new index retains original link offsets, selected-work ordering, first visible range anchors, complete range coverage and predecessor rows. The controller resets the index with the existing source reset and builds it after the existing cancellation/request/source guard, immediately before graph publication. Views continue to observe `graph` and `blocks`; the derived lookup is observation-ignored.

Only these downstream product files changed:

- `Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift`
- `Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift`
- `Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift`

No new file registration, dependency, stored preference, database migration, alternate provider or navigation contract is introduced. The original graph ordering implementation is unchanged. Reverting these three edits rolls back the behavior without a data conversion.

## Observed validation

[google-01/RESULT.json](google-01/RESULT.json) records the complete compile/run commands, exact source hashes, raw data hashes, timing samples and observed results. [google-01/FILES.json](google-01/FILES.json) hashes the retained receipt and unmodified stdout/stderr logs.

- Google Linux x86_64, Swift 6.4.3, `-j1 -swift-version 6 -parse-as-library -O -Xfrontend -strict-concurrency=complete`.
- Seven Swift inputs: four actual production Foundation/model files and three focused test files. No substituted production model or reduced link type.
- Compilation succeeded with no diagnostics in 57.614 seconds; the focused executable succeeded in 40.813 seconds.
- **10,505 assertions, 106 graph cases, three complete original production metadata workloads passed.**
- The comparison oracle preserves the exact baseline controller method bodies from `e4982e89c08ac558dea43d34b2ff733715e50916`. Their SHA-256 is `1405ca703a057cc07e7906140e94ac1172dfe117f8f9266fbd5d6bb87a205f7b`.
- An inverse-diff check restores each of the three product files to its exact baseline SHA-256 after removing only the intended index/seam changes. This verifies scope; it is not a runtime claim.

Literal controls independently assert opaque relationship order, duplicate relationship IDs, duplicate selected works, first actual visible anchor, full range following, sparse fallback before/between/after commentary rows, repeated visible source locators, missing sources/groups and backend identity isolation. Ninety-six deterministic varied graphs cover all three original backend identities. Production comparisons check complete returned link objects, selected row order and every source-position target across empty, complete, reversed, limited and duplicate selections.

The Sentinel transport call timed out while the original bounded runner was still running. That same runner completed successfully and wrote its receipt at 2026-12-01T18:29:53.191804+00:00. It was not restarted. The receipt retains the actual compiler and executable exit codes; transport completion is not used as test evidence.

## Production-data provenance and component timings

The existing committed full-v40 review capsule was reused without another download or SQLite/service run:

`Tests/HQ/study-layout/full-v40-preparation/full-v40-pinned-review.tar.gz`

Capsule SHA-256: `01deb2d513fb67fb20eee21d66997559737c01c881ac4f8a4ec8ecc19366aad6`.

The runner validates the original member bytes and compares complete relationship memberships in `complete-pinned-workloads.json` with the separately captured `installed-sql-memberships.json`. Original database SHA-256: `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`.

| Original unit | Relationships | Anchored occurrences | Visible source positions | Selected works |
| --- | ---: | ---: | ---: | ---: |
| Yoma 3a, book 107 | 100 | 104 | 7 | 46 |
| Joshua 6, book 6 | 500 | 564 | 28 | 171 |
| Genesis 38, book 1 | 2,006 | 2,185 | 31 | 307 |

The natural 2,006-link workload remains complete; the requested 2,000 threshold is not used to truncate it. These counts describe captured graph metadata and the component probe. They are not hydrated or rendered link counts in an installed app.

Each timing sample sweeps every source position using all works from that workload. The old and new versions run in the same process, with one warm-up and five alternating paired samples. Every checksum agrees. Values below are medians of the five complete sweeps; index construction is a separate one-time observation.

| Relationships | Original sweep | Indexed sweep | Observed ratio | Index construction |
| ---: | ---: | ---: | ---: | ---: |
| 100 | 13.906 ms | 0.337 ms | 41.3× | 0.329 ms |
| 500 | 570.190 ms | 4.985 ms | 114.4× | 2.378 ms |
| 2,006 | 2,972.790 ms | 8.760 ms | 339.3× | 9.551 ms |

These are **in-process metadata lookup measurements on the shared Google host**. The comparison reuses actual captured original memberships and compiles the production index, but it does not rerun the SQLite provider, classify or hydrate text, render native panes, or measure app opening, frame rate or memory. Host load and allocator behavior may affect absolute timings. The index adds storage proportional to retained link offsets and source/group coverage; its app-level memory cost remains unmeasured.

## Integration and acceptance handoff

The existing 79/79 owner-source gate, 1,447 planner checks, preferences controls and original-service full-v40 receipts were not rerun or relabeled as evidence for the changed app. Their historical scope remains intact.

Parent OTZ-PRO-02 owns integration and coordinates the next Apple check. The focused Google run compiles the actual new model index; it does **not** compile the SwiftUI commentary pane or its reader controller. The requested Apple follow-up is typechecking the three changed product files with the existing original reader dependencies, followed by the already-owned native acceptance process. No full app build or Apple job was launched by this worker.

OTZ-PRO-03 still owns installed original-UI acceptance, complete production text/provider behavior, observed semantic scrolling, app memory/opening/scrolling metrics, keyboard traversal, genuine two-scene behavior, offline/network-denial scenarios and final release. This optimization closes the reproduced repeated-lookup implementation issue; it does not close those wider gates.

## Reproduction

The runner requires a fresh output directory to retain previous receipts. From the repository root:

```sh
python3 Tests/HQ/otz-pro02-study-20261201/run.py \
  --swiftc /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc \
  --out build/otz-pro02-study-20261201/<fresh-run-name>
```

Use `--prepare-only` for source/capsule/membership verification without compiling or executing. Its result is explicitly `PREPARED_NOT_COMPILED`. The accepted run is already retained; repeat it only for a changed source or a concrete remaining diagnostic need.
