# OTZ-PRO-02: integration review and PRO-03 handoff

Reviewed source snapshot: `2b12e74c0886ec939f812652ec38699ed3a73004`, based on `e4982e89c08ac558dea43d34b2ff733715e50916`.

## Authorization and ownership

The 2026-12-01 owner instruction assigns OTZ-PRO-02 the library, native Reader, search, Study layouts/commentaries and their performance work, and explicitly authorizes isolated subagents, implementation, checks, commits and push. This is task-wide authorization under the current upstream integrity policy; it does not claim that the owner reviewed an unseen exact diff. OTZ-PRO-03 retains final assembly, original-app acceptance and release. OTZ-PRO-01 retains system surfaces. Unified Documents retains its original editor, storage and synchronization mechanisms.

Root reviewed all nine product-file diffs. Three initial workers owned disjoint paths; the navigation worker then used a separate worktree rooted at the integrated snapshot. The later edition-propagation work is still in progress and is excluded from this review and its results.

## Provenance and exact delivery

The Study product `f1a12ccb9ab286f881a527a39fee234db3c7c025` and its documentation successor `e4982e89c08ac558dea43d34b2ff733715e50916` have the same Source tree, `fb2029be363196850e524c50c686245ce74eac01`. The parallel release head `d1da43ebe5dde0ab4f375cf67bb455c41a97026b` must not replace this Study source. The system integration base `cfda7f576b19c4507597c1bd48f36747b3627e81` has equivalent Study sources despite different ancestry; its observed Source differences are system menus and app composition, recorded in BASE-RELATIONSHIP.json.

The maintained upstream `bismillah-100/Maktabah` was inspected at `4203de5fd77beb119e5826e039be1a61325f7be0`; it was not merged. Its resolver blob `16b2706f4f4a2e38303eb0635f041c67adbd88ed` is byte-identical to our resolver baseline and still has the item-ID-only cache and unowned detached work. Its iOS list blob is `1ae742e7c369a5797db7c08ed22c36d63bfbe4d5`; its macOS search controller blob is `240c7a3437c6ed58fbb4e32520536721fb56ca2a`. Those two original files already have task-specific downstream changes at our base; our exact delta is against the Study base, not an assertion of whole-file upstream identity.

`PRODUCT-SOURCE-MANIFEST.json` binds every changed file to baseline/candidate Git blobs, SHA256 digests and byte counts. `PRODUCT.diff` is the exact nine-file delta: 386 insertions and 117 deletions. No project membership, SDK producer, Vendor, signing, original acceptance gate or release workflow is changed.

| Commit | Purpose | Product files |
| --- | --- | --- |
| `9c0ca95609a7b0f77baa5d3188eca91bf97f4232` | Library installed-manifest validation and migration | ITorahSharedContainer.swift |
| `e671155e2dfc43d0b2b14bd816bc030910833e68` | Query/edition-aware snippet ownership and cancellation | SearchHitResolver.swift, SearchResultsListView.swift, OptionSearchVC.swift |
| `56213b1928c447652dd55c4fc04dc06c71ae66d0` | Immutable Study presentation index | LibraryStudyModels.swift, LibraryStudyLayoutController.swift, LibraryStudyCommentaryPane.swift |
| `2b12e74c0886ec939f812652ec38699ed3a73004` | Preserve exact search-hit focus in initial Reader loading | UnifiedSearchSessionController.swift, Reader+Content.swift |

The first three original commits were merged, without rewriting them, as `339b0c88b4d5e6977f352cfd1c0ae682a632c6c2` and pushed to `codex/otz-pro02-integration-20261201`. Remote ref readback succeeded at 2026-12-01T18:59:42.992622Z. `PUBLICATION-MILESTONE1.json` preserves the receipt. The navigation commit is a direct descendant, integrated locally by fast-forward; its publication is a separate milestone.

## Findings and changes

### Library validation

An existing malformed or unreadable installed manifest could be treated like absent legacy metadata. Migration could silently ignore a metadata-copy failure or validate a copied payload against unrelated destination metadata. The original validator now distinguishes absent legacy metadata from invalid present metadata, validates against the staged manifest explicitly, stops when metadata cannot be copied, and handles the canonical Zayit index directory plus its parent installation sidecar.

This is a repair to the existing validator and migration owner. Replacing it with another installer or validator would leave the original private path inconsistent. Existing optional legacy fields and absent-manifest compatibility remain. Normal startup does not gain a whole-file hash of the approximately 4 GB database. Installer, original databases, package formats, locks and user settings are not replaced.

### Search snippet ownership

An item ID alone cannot distinguish queries, modes, source metadata or editions. A recycled SwiftUI row or AppKit cell could also publish a completed old request. The original resolver now uses a structured byte-exact identity containing the existing source/query fields and a cache generation. Cache clearing retires pending work; parent cancellation reaches detached work; the original views require matching request identity before publication.

The existing NSCache limit, original database fetch, snippet transformation, highlighting, engines and pagination remain. A presentation-only wrapper cannot invalidate the original private cache or own its detached work, so the fix belongs in those original methods. Metadata participates in identity; this commit does not itself open the selected edition in Reader.

### Study presentation cost

The controller and commentary pane repeatedly scanned the same published graph. An immutable presentation index is now constructed once when that graph is published. Lookups reuse it for source positions, link display indices and covering rows. The original links, order, duplicates, sparse/range coverage and source/provider identities remain intact. This does not replace commentary retrieval or claim an end-to-end native rendering improvement.

### Exact Reader destination

Global search discarded a hit's segment when registering only its section, and initial Reader loading discarded the resolved focus again at the typed content handoff. The fix registers the complete original locator and carries its resolved focus into the existing LibraryReaderDestination. The original destination resolver, legacy identity registry, provider service, request cancellation and backend-generation guards remain.

## Actual verification and limits

| Scope | Actual result | Boundary |
| --- | --- | --- |
| Library original full Swift validator, real SQLite/filesystem | Baseline 38 PASS / 46 FAIL; candidate 84 PASS / 0 FAIL / 0 SKIP using the same controls | Linux component; owned controlled databases and files. Two additional checks on the real full v40 corpus passed; see the follow-up below. No native installed-manifest claim. |
| Search resolver | Original Apple component 2 PASS / 12 FAIL; candidate Linux component 15 PASS / 0 FAIL, Swift 6 strict concurrency and warnings as errors | Explicit original-content/transform boundaries. Candidate Apple runtime attempts were blocked by EAGAIN before controls. The exact SwiftUI/AppKit source-typing packet later passed both Apple SDK targets; see below. |
| Study original old lookup oracle against indexed lookup | 10,505 assertions across 106 graphs; five alternating paired timing samples per workload; equal checksums | Linux component on original metadata, including 100/500/2006-link real v40 graph shapes. No original UI, frame, opening-time or memory claim. |
| Search-to-Reader original methods | Baseline 10 PASS / 7 FAIL; candidate 17 PASS / 0 FAIL, both compiled on Swift 6.4.3 | Explicit catalog/UI/provider/render boundaries. Includes nested focus, section-only, duplicate/superseded/cancelled requests, backend changes and line zero. Apple/UI not run. |

For 2006 links, the observed Study lookup median changed from 2972.790 ms to 8.760 ms with 9.551 ms to construct the index; this is a lookup benchmark, not native scrolling performance. The full sample distributions and environments are in the Study result receipt.

`EVIDENCE-MANIFEST.json` binds the reports, original input manifests and actual results. The worker reports in the four adjacent otz-pro02 directories describe reproducible commands and all boundaries. Failed infrastructure/preflight attempts are retained. Whitespace in archived exact original-source excerpts is preserved rather than silently modifying their bytes.

The historical source79/79 on f1a, planner1447, preferences29, original data-service and search-package results are retained as evidence for their exact historical inputs. They were not rerun and are not relabeled as new-candidate acceptance. Shared Mac saturation blocked further Apple execution; no foreign builds or simulators were stopped.

## Remaining acceptance and integration

PRO-03 should preserve these original commits or their exact product/evidence deltas when assembling the system and Unified Documents lanes. The manifest distinguishes source identity from ancestry. Reconcile overlapping later edition changes in the original Reader/Study owners; do not replace the original providers or change public TextLocator/LibraryReaderDestination identity to encode editions.

The following are still open: remaining affected Study/Reader/edition Apple typing and unresolved component execution; a qualified complete original SDK/app; original iPad/iPhone Study22 execution; current original-app search/Reader/edition interaction; production install/update/offline scenarios using the actual packages; real opening/memory/scroll/commentary measurements; and physical-device acceptance. Existing historical native successes are source-bound and do not close these gates.

The verified retained v40 compressed archive is SHA256 `39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587`, 2,129,902,636 bytes. Its expected original database is SHA256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`, 4,355,063,808 bytes. Restoration and two whole-file original storage-validator checks have now completed successfully; see the exact follow-up evidence below. A source archive or absent legacy manifest is not evidence of a successful native installation.

## Rollback and future upstream review

Revert only the affected product deltas in reverse dependency order after coordinating with PRO-03 and any later edition changes. The four isolated original commits provide the rollback boundaries; do not revert the entire parallel Study/system assembly or delete databases, settings, packages or evidence. Re-review these original-method changes on the next upstream synchronization. This record does not alter historical signed approvals, release attestations or acceptance gates.

## Same-source follow-up: actual v40 and Apple SDK typing

The product source manifest above is unchanged. Production evidence commit `bf4792dccba4ee35d91f4713d7d29f69eba0e7c0` was integrated with its original history. Root reviewed its two controls: they invoke the actual complete original `ITorahSharedContainer` APIs against the immutable restored database and fail the executable if either result is false.

| Completed scope | Actual outcome | Exact receipt |
| --- | --- | --- |
| Original v40 startup + full database validation on Google | 2 PASS / 0 FAIL / 0 SKIP; SQLite3.45.1; whole unchanged c3d source | `../otz-pro02-library-20261201/production/validator-run/RESULT.json`, SHA256 `dd5bcf2846e3f799db68e746614170d6281b8c2068346f110aad363430608365` |
| Original changed Search SwiftUI row and AppKit cell methods | Both iOS27 simulator and macOS27 SDK typechecks exit0; Swift6 strict concurrency, warnings as errors | `apple-search-ui-attempt1/results/RESULT.json`, SHA256 `824727bf88f6604185e348b146aa1e5834c65981e951a75a299bcc7fafb79d1b` |
| Whole changed storage source plus four unchanged original support files | Both iOS27 simulator and macOS27 SDK typechecks exit0; Swift6 strict concurrency, warnings as errors | `apple-library-typecheck-attempt1/RESULT.json`, SHA256 `ddf953285a831806111ad6a9008992bdaec025b62f5eaa1adbbd77ee1077d740` |

The Search Apple packet input manifest is `84dfcb9dbbf8fe11211e1627abc547a58b89dfcd8e6548040b9c70f08a88f8fc`. The storage Apple manifest is `c42a1629da9c32df025e9ae18ea2cc778aaa45aa422d4ae5375ae92214a2e984`; the five input files were also checked byte-for-byte against this integration. These are explicit component closures: Search has declared app/text shells, and storage uses the repository's existing AppConfigShim. Neither executes the original application, App Group entitlements, Darwin locks or a UI journey. The storage SDK checks did not rerun the 84 controls.

The real database source retains its exact original 4,355,063,808-byte identity, mode 0444, and SHA256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`. No genuine installation sidecar was present or fabricated. Its production checks therefore cover the original legacy absent-manifest path, not an installed-manifest writer round trip. The startup call took 0.002164s and the full call 32.524506s in this one shared-Google execution; peak RSS was not recorded and these are not native opening measurements. Corpus custody and the exact verified recovery are documented in `../otz-pro02-library-20261201/production/CUSTODY.md`.

A candidate-only Search runtime retry (`job_4bb97824df38`) failed in the Mac launcher after 0.02s with EAGAIN before its run directory existed. Its original job and directory-observation receipt are retained in `APPLE-SEARCH-CANDIDATE-ATTEMPT2-NOT-STARTED.json`. This is not a product failure or a PASS. The earlier actual Apple baseline and successful Linux candidate results remain unchanged. No original 79/79, 1447, 29, 84, 37 or 10 suite was repeated for this milestone.
