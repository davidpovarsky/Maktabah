# Study graph anchor memoization — complete original response

## Product outcome

LibraryStudyGraphMapper.graph previously reparsed and matched a relationship's source references against every section segment for every relationship. The retained authentic Sefaria Genesis 1 response contains 11,022 relationships, 14,736 expanded-anchor occurrences and 1,701 distinct expanded references. Repeated coverage comparisons made the existing metadata-first Study path unnecessarily expensive before any commentary hydration.

The change resolves each exact original anchor reference once within one graph call, using the existing LibraryStudyReferenceCoverage.contains implementation. A section-local offset cache includes empty matches; offset union and ascending source offsets preserve original source order, duplicate visible locators, overlapping ranges and complete relationship coverage. Existing provider filtering, relationship deduplication and first-record metadata, provider relationship order, unanchored context, target identity and every other model method remain unchanged.

Product scope: only LibraryStudyGraphMapper.graph inside Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift, +23/-6 lines. Inverting that region restores the complete baseline file SHA-256 235520d7d9d2e9926055f1bb550e87f21a68237c2fdaf28c19cd5cc2f9487d1a. Candidate file SHA-256 b72f7bcf444c84c8db9ea83df141ea6ea59bc0b71d65974834d9596c521b6dc0. The accepted hierarchical-range coverage, presentation index and all other model definitions are byte-exact. There is no additional API, target membership, renderer, SDK, lock or dependency change.

## Actual matched native observation

Mac2 ran both versions directly, with Apple Swift 6.4, optimization enabled, Swift 6 language mode and complete strict-concurrency checking. Five complete original production files were compiled byte-for-byte. The identical fixture used the original SefariaRelatedResponseDTO and SefariaRelationshipMapper for every retained response row in original response order, and original SefariaSection.asLibrarySection for all actual text segments. There was no fixture truncation, source rewrite, synthesized provider payload or changed acceptance predicate between runs.

| Observation | Baseline | Candidate |
| --- | ---: | ---: |
| Graph sample 1, seconds | 2.527104333 | 0.328023125 |
| Graph sample 2, seconds | 2.328823250 | 0.322053917 |
| Graph sample 3, seconds | 2.596724959 | 0.317237833 |
| Median graph time, seconds | 2.527104333 | 0.322053917 |
| Semantic/count controls | 15 PASS | 15 PASS |
| Actual native compile exit | 0 | 0 |
| Native process maximum RSS, bytes | 663,846,912 | 219,529,216 |

The median mapper time improved by 7.8468 times in this matched observation. Timing samples cover the graph function only. Process RSS comes from the actual /usr/bin/time -l log and includes DTO decoding, all three samples, the semantic controls and complete graph serialization; it is not application memory or a graph-only allocation measurement. This is an optimization with unchanged passing semantics, not a false RED-to-GREEN correctness claim.

## Full graph equality

Both versions produced 10,990 anchored links, 32 unanchored sources, 757 selectable works and the same 31 source segments, matching the independently retained original count audit. The complete canonical graph serialization includes every graph field, every link ID, ordered source and target locator arrays, and all original related-source metadata/text. Its entire 9,451,639 bytes compare equal, not just a count or selected witness.

Canonical graph SHA-256: f84a685f736d8248332476c4195bfe9db55188efcbdf06ed85ed191295761669. COMPLETE-GRAPH.json.gz preserves the common complete bytes; each run's RESULT independently records its observed graph hash. The unchanged original compressed related response SHA-256 is f6b6ee19f4383ebc8cf63fd1634437fe468875e29177be6cb93a8ce8dcef4acd, and actual original text JSON SHA-256 is fd7024d35add6989c1527b567ab47f469efedbdd15887a4a2de4dfd73d34a492. Both remain in Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs.

The eleven focused semantic controls also check reordered and overlapping anchors, repeated visible locators, first duplicate metadata, foreign providers, missing anchors, accepted hierarchical ranges, reversed ranges, exact original section identity and provider order. Four full-response controls check the complete decode, real segment count, graph counts and selectable works. No relationship is dropped to achieve the speedup.

## Ownership, admission and retention

Root reserved this one mapper path after the hydration delivery. The isolated branch is based on ca9d177751bc1f40b4b3cdd1c83a7cce92939df0 in /Users/m1/builds/otz-reader-study-graph-e4c21e0a/source. Mac2's original source was clean for this leaf; both physical model copies matched the baseline hash, and no native compiler/data workload was active at the ownership check. Mac1 had transient process-spawn exhaustion, so it was not disturbed.

The build owner approved a bounded native component phase. Each run used the existing mac-storage component supervisor's original plan, workspace lock, fresh actual peer leases and 4 GiB free-space margin. The incremental disk estimate was 256 MiB; observed total own workspace/source/run data before this packet was 118,873,602 bytes. Baseline job_d2381cbfa9d9 closed lease a595650e2234a1222c076929 at 2026-12-06 15:39:23 UTC; candidate job_94f9c20523f4 closed lease c996a5b1d5cadbe653385925 at 15:40:52 UTC. Both estimates returned to zero and locks were released. No native job remains.

Raw input copies, executable/module caches and full graph outputs remain in the two original Mac2 run directories. This Git packet retains all structured results, complete common graph, native timing/memory logs, compiler logs, supervisor and admission evidence. The two raw supervisor stderr files retain the Swift driver's original trailing space; product, fixture, documentation and JSON whitespace validation passes. No prior run output was overwritten.

## Acceptance boundary and next integration

This is native execution of the actual graph mapper on a complete retained authentic response. It does not invoke live networking, the remote store's selection/sorting/cache path, actual commentary hydration, the Otzaria full-v40 benchmark, Embedded Hermes, SwiftUI, physical devices or TestFlight. The original Study and release gates remain required and the Asana parent/STUDY-11 stay open. The urgent app candidate is owned by build_release; this change is a root-coordinated next wave.

The earlier 19 hydration/cancellation checks were not rerun: the repository, relevant model/type definitions and their test fixtures are unchanged; this edit is confined to graph mapping. Their original exact-file-bound receipt remains attached to ca9d17775 and is not silently relabeled as a new execution against this changed full model-file hash. The new native graph compile and complete graph equivalence are the evidence for this delta. Final full-app/native acceptance remains with the original build owner.
