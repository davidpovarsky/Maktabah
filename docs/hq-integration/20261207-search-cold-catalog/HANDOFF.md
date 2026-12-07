# Cold-book search acceptance — 2026-12-07

## Intake

Product draft `a9b7253cbc25f9a6882ca11c74453cda424397ef` is a direct successor of integrated product `7e9909992589ce51a06dc3937a110fb9235f3a84`. The product source was not modified during this acceptance wave. The earlier source-only receipt remains `SOURCE_DRAFT_COMMITTED_NOT_TESTED`; this later record supplies the missing focused verification.

Successor branch: `otz/search-cold-acceptance-9227dcfc`.

Mac1 source: `/Users/m1/builds/otz-search-cold-book-scope-e4c21e0a/source`.

Parent conversation `conv-9227dcfc3ed74da0baa2c7a3511287d1`; Core/Search owner `/root/core_search`, reporter `agent-b29c2b753ef0482c98d6d982a51a0b32`, run `chat-5a0d81d1cb9b451da1f37a328f99dfcb`.

Intake both product a9b7253 and this acceptance commit. Root owns integration into `otz/final-continuous-9227dcfc`. No edits to the shared TOC model/BackendCoordinator/PBX/build lane were made here.

## Product behavior accepted at component boundaries

- Cold generic search-in-book awaits the existing catalog loader and resumes only while the same action, model, source, generation and search inputs still own the request.
- Cancel, clear, A→B→A edits, backend transitions and model replacement cannot publish a late catalog continuation. Completion of an older pending action does not retire a newer action.
- Selected identifiers must all resolve through the real identity registry and current catalog. Initial refusal stops earlier work; paged refusal clears busy state while preserving the cursor. Neither expands the request to a global query.
- The complete work-key set is passed by the original Embedded adapter. The JS bridge resolves it from original `search_toc` and obtains the filter field from the original `SearchState` contract, overriding obsolete browse paths.
- A missing or ambiguous original book path refuses the whole request before the original engine executes. Empty scope retains the pre-existing global-search behavior.

## Actual results and scope

Native `native03`: **32 PASS / 0 FAIL / 0 SKIP**, real Mac1 arm64 Swift 6.4, Swift 6 strict concurrency with warnings as errors; compiler exit 0, binary exit 0. The harness binds original source byte hashes, declarations and whole controller state and executes the original generic search lifecycle, request mapping, registry and Embedded adapter. Catalog readiness, provider responses and RPC/runtime are explicit ports. It does not execute the real catalog loader or SwiftUI/Combine observation wiring.

JS: **21 unique accepted cases**, consisting of the 20 successful cases in `js01` and the one corrected book-oracle case in `js02`. The unchanged 20 cases were not rerun. The resolver and the whole `search.query` switch branch are extracted verbatim. The pinned original `@sefaria/search` **0.10.0** Search, SearchState and FilterNode modules execute directly; fetch is an explicit captured response port.

The original engine's `_build`/FilterNode output independently supplies expected paths. All **6,602 authentic book titles** match those paths in a single resolution call. No browse catalog or replacement catalog is synthesized. A positive-count boundary makes all original nodes visible to the original tree builder. Prior 3,282/6,602 browse/search path divergence remains inherited evidence; this wave does not relabel it as a new measurement.

Read-only Mac2 original donor:
`/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer/Vendor/SefariaMobile/Upstream`.

`search_toc.json` SHA-256: `6d90cc6d333333f8f6bd6aeda723a3b3fb8a2733d6b3b518baa808a86c058c05`.

No prepared SDK/Pods/upstream inputs were changed. Original warm-book evidence remains **24/24** (baseline 10 PASS / 14 FAIL); SQLite Linux/Darwin 5,500 receipts and values 17/17 were reused without replay.

## Preserved failed preparations

`native01` failed compiling two new test calls lacking mandatory offset/limit arguments. `native02` failed compiling the test catalog boundary's actor annotation against the original synchronous resolver. Both report runtime **NOT_RUN**. Only fixture code changed to repair them.

`js01` records 20 PASS and one failed oracle case: original FilterNode leaves include the empty category `Second Version of Ibn Ezra` alongside the 6,602 book records. The test was corrected to select authentic title records; original path generation remained untouched. `js02` executes only that case and passes. The original failed test preimage is committed beside its receipt.

Raw evidence is retained on Mac1 `/Users/m1/builds/otz-search-cold-book-scope-e4c21e0a/acceptance-9227dcfc` and Mac2 `/Users/m1/builds/otz-search-contract-9227dcfc`. Hashes and exact case details are in ACCEPTANCE.json and the original receipts.

## Remaining integration gates

The existing Sefaria JS preparation must bind/regenerate the final bundle to the accepted facade source. Verify final app/extension source membership and real cold search through RN/native transport and original data. Full app, iPhone/iPad UI, 19+3 Study, SDK Release, signed archive/IPA, Apple processing and TestFlight remain separate build/release gates. This component result does not close those Asana tasks.

Current exact search-related source binding is a9b7253. If a later integration changes shared-model bytes only by relocating the independent ReaderTOCStructureSelection, record that source delta explicitly; do not state that this harness compiled a different source revision.

## Reproduction

From a source checkout containing these test files:
```sh
python3 Tests/HQ/search/GlobalSearchColdCatalogTests.py --repo "$PWD" --output /new/owned/evidence --expected-head ACTUAL_SOURCE_HEAD
node Tests/HQ/search/OriginalSearchTOCScopeControls.cjs Vendor/SefariaMobile/Integration/JS/chavrusaRPCFacade.js /verified/original/upstream /new/owned/js-evidence
```

The native driver reads product files from the requested git HEAD and refuses materialized dirty product inputs. Tests must run with the original managed workspace plan, current capacity admission and a unique output directory. This is a reproduction recipe, not an instruction to replay accepted unchanged controls.
