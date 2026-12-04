# Original Spotlight catalog identity acceptance

## Defect and fix

The original catalog projection uses SpotlightLibraryIdentity as the key of its work/category dictionaries and child-identity sets. Swift's synthesized String equality treats canonically equivalent Unicode spellings as equal. The existing version1 system identifier encodes the original UTF-8 bytes, so those same two values have distinct persistent Spotlight identifiers.

On the original source this mismatch drops work rows, drops category rows and preview children, or rejects a complete catalog when two distinct category IDs have different metadata. The fix adds explicit equality and hashing for all existing identity fields. Opaque work keys and individual category-path components compare/hash their UTF-8 Data values. Optional absent/present keys, kind, backend, component boundaries and path order remain distinct.

Only Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryIdentity.swift changes in production (+17 lines). The version1 encoded ID, Codable representation, validity checks, projection, provider models, display policy, renderer, indexer, store and native routes are unchanged. There is no schema migration, duplicate engine, new package or new persistence layer.

## Actual execution

Base: 1f5f2b4d12105c51911850ce0da1fdac5553878e.

The same Cases.swift compiled with the four complete original production files on Mac2 using Apple Swift6.4, macOS27 SDK, arm64-apple-macos15.0, Swift6 and warnings-as-errors. Foundation and CryptoKit are the actual Apple frameworks. No production method was extracted, replaced or reimplemented, and no provider/model/renderer/hash double was used.

| Input | Compile | Runtime | Time UTC on 2026-12-04 |
| --- | --- | --- | --- |
| Original identity | 0; 3.807s | 8 PASS / 8 FAIL | 04:15:51–04:15:55 |
| Fixed identity | 0; 2.104s | 16 PASS / 0 FAIL | 04:16:28–04:16:30 |

Seven red controls demonstrate actual original projection loss/rejection: three providers' distinct work IDs, same-metadata distinct category IDs, different-metadata distinct category IDs, work preview children, and nested category children. The eighth red control exercises all Codable fields across 120 byte-distinct combinations. The original implementation collapses these to72 values.

Positive controls retain exact duplicate work/category deduplication, combined discovery paths, original plain-text summary, conflicting exact-category rejection, provider/kind isolation, position-independent work identity, path boundaries/order, nil/present work-key distinction, Codable equality/hash consistency, exact version1 wire encoding and malformed identity rejection.

The test runner verifies that only the identity source differs between baseline and fixed compiler inputs. It also compares actual encoded original projection payloads and real CryptoKit fingerprints for unchanged fixture identities; they are byte-identical.

- Fixed identity SHA256: 69ab05ed0afc2001c6832796a782cf702169154e584278dacc5dbe9a8db4e30e
- Cases SHA256: 9e23cf1deacbd3c0f7601e5c155cf271155eb62cd20946e1e96f21edaa542986
- Original projection SHA256: 59d54b58b5b25793a15bc8a17252227d0226af679fe8be0afcf8b489b816e909
- Fixed RESULT SHA256: 035318f361bddb076eb87c96f091bdfb8c2dc61e910fcfbe4c6f9b47b2d7dd20

Raw input manifests, commands, toolchain, compile logs, cases and results remain under evidence/baseline and evidence/fixed. Actual full input copies/executables remain in /Users/m1/validation/otz-completion-spotlight-29cba681. Baseline failure is retained; it was not rerun.

## Ownership and acceptance boundary

Asana SYS-R4 is1220996313512450; allocation story1221155588744454. Its actual creation time is04:12:05UTC (the initial comment's04:15 label was a transcription error).

Before editing, the worker read the current SYS master/R4, Development Heartbeat, FINAL03 Spotlight HANDOFF/INTAKE, original readiness receipt and all nine actual FINAL03 worktrees using their filesystem owners. The original Spotlight worker's four preview files and explicit returned graph/native ownership are preserved. The target-perf verifier's retained empty index marks all21,929 paths absent; it was left untouched. No matching FINAL03 process was observed. This isolated branch owns only the identity file and new focused tests.

Mac capacity was rechecked before both short compiles. Peer Hanlin jobs, original FINAL03 App/extension/OS selectors, SPM resolution, project graph, simulator, signing and release jobs were not changed or dispatched. This is actual native macOS component execution, not actual OS Spotlight indexing/Quick Look, an app build, a signed extension, a cold-scene test, or complete SYS-R4 acceptance. Those original gates remain with their existing owners.

To reproduce on an available Mac in a separately coordinated namespace:

~~~sh
python3 Tests/SpotlightCatalogIdentity/run.py \
  --source-root . \
  --evidence-dir /absolute/new/owned/evidence-directory \
  --base 1f5f2b4d12105c51911850ce0da1fdac5553878e
~~~

The evidence directory must not exist. No package resolution or app build is required.
