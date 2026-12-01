# Reader edition and Study action lifetime integration

## Frozen source and ownership

Root integrated edition commit `7418804067d5b8824e4d7d4b9fdcd54c51a76804` and Study commits `e6f69ea881d13cc9e5bfc22565ecaf1b74705905` / `cf71c754ff610086265fa8db5d6a45101db5ac75` as merge `18978dc640b71a58b8f9c6cec235d5dfc512dd0e`. The preceding published tip is `f2f648bcfc21cecadc9ca56d90c0bdb1562c1500`. All original commit histories remain reachable. This delta changes 18 product files, 337 insertions and 85 deletions.

The current user's OTZ-PRO-02 instruction authorizes implementation, isolated workers, tests, commits and push. This is task-wide authorization, not an attestation that the user reviewed an unseen exact diff. Root reviewed the product changes and their original call sites. The Reader worker independently reviewed the final Study/edition interaction and reported bounded no-findings. No independent native lifecycle result is inferred.

See `EDITION-LIFETIME-INTEGRATION.json`, `EDITION-LIFETIME-PRODUCT.diff` and `EDITION-LIFETIME-SOURCE-VERIFICATION.json` for exact source scope and byte verification. The edition and Study worktrees had exclusive source ownership. New native test authoring is separate and not part of this product merge.

## User-visible behavior and original implementation

A search result's existing exact title/language tuple now travels through the original open options, iOS navigation, Reader and existing tab/session models. Three explicit intents distinguish preserving the current choice, using the provider default, and choosing an exact edition. Legacy records with no optional tuple retain the default behavior. The typed canonical destination and full paragraph focus remain intact.

The original Reader request coordinator owns asynchronous publication. A changed edition cancels the previous operation and retires its token, including A-to-B-to-A changes. Published raw content must match the active request, section, selected edition and Reader state. Exact-edition raw content stays with its owning Reader and is not inserted into the shared provider-default page cache. Source, Translation and Both continue through the existing producer and rendering path.

Study waits for the Reader's qualified publication. Its load identity includes edition and publication ownership, using an ordered JSON array for a deterministic title/language key. Source-edition cache partitioning is distinct from a commentary target's edition. The original graph, native Study rendering, providers and presentation index are retained.

Study text actions now capture a one-shot lifetime associated with the original Reader publication. A retired action cannot become valid again after equal text or an A-to-B-to-A transition. Original UIKit coordinator callbacks and editor callbacks retain their original owner. Native TextBlock identity changes only when a new source is already qualified. Repeated blocked refreshes retain the retired identity; legacy books without a backend locator retain their original source checks.

These changes do not create an alternate engine, renderer, annotation schema, note store or sync mechanism. TextLocator and LibraryReaderDestination are unchanged. Optional source-edition propagation into the existing shared annotation envelope remains a separate coordination item with Unified Documents; no new envelope fields are asserted here.

## Review corrections

Root rejected the candidate's expanded asynchronous macOS restore branch after examining IbarotTextVC's original ordering: view-model restore is immediately followed by selection, highlight and scroll restoration. Final Reader+macOS restores byte-for-byte as before; its sole new line captures selectedTextVersion into existing state. Exact macOS edition opening/restoration remains open and is not represented as complete.

The final proof is `../otz-pro02-editions-20261201/candidate4-mac-scope-proof.json`, SHA256 `1a95d8a4fb17092a27d7631e865772ad1935e9c2147f1579c202446bb147158a`. The other 16 product paths remained identical to the reviewed candidate3.

Root also found that the initial Study lifetime refresh replaced its owner on every unqualified refresh. Follow-up cf71 retains the retired owner while blocked, clears stale editing, and assigns a new owner only after source readiness and activation/matching checks. Actual-body controls reproduced 32 replacements during each of four blocked states in the predecessor, versus zero in the fixed source. Qualified recovery replaces it exactly once. No live infinite SwiftUI loop was observed or claimed.

## Executed evidence and limits

| Evidence | Baseline | Final | Scope |
| --- | --- | --- | --- |
| Edition controls | 14 PASS / 39 FAIL on 53 original controls | 54 PASS / 0 FAIL | Google Swift6.4.3 strict concurrency; original extracted methods/models/coordinator and explicit provider/UI facades; one additional deterministic-key control |
| Initial Study lifetime controls | 19 PASS / 24 FAIL | 43 PASS / 0 FAIL on e6 | Original lifetime/guard/action code and request coordinator; native callbacks are controlled boundaries |
| Refresh follow-up | 28 PASS / 6 FAIL | 34 PASS / 0 FAIL on cf71 | Exact predecessor/final refresh bodies, owner identity after every refresh, source qualification, recovery and retired callbacks |

All compiler/executable exits for the final component receipts are zero. The baseline and intermediate failures remain retained. Initial invalid harness attempts are labelled, not counted as product failures. Root did not repeat these suites. The refresh proof mechanically establishes that replacing only the predecessor refresh method yields the complete final product file; the earlier 43 receipt is retained for its unchanged scope, not silently relabelled as a fresh final run.

- Edition final result: `../otz-pro02-editions-20261201/candidate-linux-attempt4/RESULT.json`, SHA256 `ecbde11ea9720d3989bddab8de254e43a763d2c27f23832956a15bbcc26fc011`.
- Edition source manifest: `../otz-pro02-editions-20261201/FINAL-SOURCE-MANIFEST.json`, SHA256 `977ebd0f1e9daf95ad8dfc128c445793a1eef1cdec72bb8446bd89289f209424`.
- Initial lifetime receipt: `../otz-pro02-study-lifetime-20261201/google-02/RESULT.json`, SHA256 `64ad4c99e43bbeaa7c7152daf9812ecdb0bd6209dfac8967b267f0cddc874b37`.
- Final refresh receipt: `../otz-pro02-study-lifetime-20261201/refresh-02/RESULT.json`, SHA256 `8ce66007fe47df59937fbb54594d5504426844189356e58d5a644e7682d09fe3`.
- Final annotated text source SHA256: `c6c151d5e0d081eaec24d80e365bf2a6700e6cacbe1e5bb2c10108fb2b3f041a`.

The previously published Search/storage Apple SDK typing receipts and real-v40 validation remain available at the f2 tip. They do not typecheck this new 18-file product graph. The historical 79/79 source, 1447 planner, 29 preferences and 37 original UI-test file typing records retain their original source boundaries. No broad suite was rerun or counted as new acceptance.

## Native acceptance preparation

Root compiled and executed the independent original Reader content pipeline on the existing Mac at 2026-12-01T20:22:58 UTC, using the three retained original selected-version Sefaria responses. The 17 closed input files were hash-verified. Apple Swift6.4 / macOS SDK27, arm64 target macOS15, compiler/run exit0, no diagnostics; wrapper wall18.03113075s. The output oracle is 10,697 bytes, SHA256 `5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093`. Native UI execution is explicitly false.

The original renderer/content algorithms and per-segment source/display range mapping are unchanged. This produces independent expected bodies for original UITextView tests; it is not an app, Simulator, provider-live or physical-device acceptance result. Two additive full-body/focus/mode/session tests and correction of the old default-edition Inspector opener are being prepared separately, using a new test-owned group and preserving prior user tabs and historical default oracle assertions.

## Remaining gates and coordination

- Actual original app build, integrated SwiftUI/UIKit lifecycle, Study22, original Search/Reader UI, accessibility/RTL/resize and device performance remain open.
- Exact macOS edition routing/restoration remains open.
- The existing shared annotation source-edition contract requires coordination with its original owner.
- PRO03 review1221072344014287 identified migration payload/manifest partial-publication and same-process retry gaps in the unchanged c3d storage source. The sole Library worker owns a separate actual-filesystem RED/GREEN repair. Prior84 and real-v40 validation2 do not cover those failure paths.
- Original full-v40 corpus remains read-only at the retained Google location; no new corpus copy, index rebuild or destructive migration was performed.
- OTZ-PRO-03 is the intake integrator. Unified Documents PRO-03 is the sole final three-app publisher under acknowledgements1221070039816305/1221070302784871. No competing app producer, release merge, signing, TestFlight upload or build-number allocation is part of this change.

## Upstream boundary and rollback

This extends the earlier original Reader hooks under the current owner's explicit development authorization. The maintained upstream was previously observed at4203de5fd77beb119e5826e039be1a61325f7be0; no upstream synchronization or claim of a newly fetched head is made. Re-review exact hooks on the next upstream change. The original content providers and renderer remain authoritative.

Rollback is the isolated source delta from f2 to18978, coordinated with any dependent new tests. Preserve all historical evidence and user data. No protected policy, hook, permission, SDK or signed manifest was altered to authorize the work.
