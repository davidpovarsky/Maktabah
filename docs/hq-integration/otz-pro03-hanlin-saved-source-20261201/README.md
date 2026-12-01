# Saved Hanlin catalog source navigation — 2026-12-01

## Problem and behavior

Source tranche `f74f5b1675c61819588a147a09c8af443c04402b` required a live SDK interaction for every source button. That regressed the existing actual-provider acceptance journey: revoke current-work AI read consent, preserve saved conversation and composer draft, then open the previously returned catalog reference through fresh native navigation.

This repair distinguishes two original provenance paths:

- A live source uses the original `HanlinHostResultEvent`, original SDK interaction admission, and current native owner.
- A saved **catalog.resolveReference** source is eligible only for an explicit native source button. The app checks its original Core result against the original persisted SDK call/receipt identities, then asks the current native owner to create a **new** public-locator navigation request. It does not restore an SDK event, interaction origin, execution lease, read grant, write grant, or model connection.

Saved `reader.getSection` sources remain unavailable after reopening/revocation. Missing action/type provenance is never inferred from the saved URL. Original OpenUI and prose-link activation remain restricted to live, exact-message receipts.

## Original ownership retained

The existing scoped conversation store remains the only persistence owner. Restoration adds a transient catalog-source map inside the existing chat session. No schema change, second store, SDK source copy, alternate locator engine, or synthesized historical event is introduced.

The strict extractor requires all of:

1. Existing source ID/message binding supplied by the saved app history and matching catalog activity.
2. Exact `otzaria_catalog_resolve_reference` alias, bounded provider call ID and result JSON.
3. Decoded original `ActionResult`: API 1, same request ID, catalog.resolveReference, completed, no error/effect, explicit backend generation, and matching backend/locator.
4. One original `hostResultIdentity` in the same namespace/conversation, naming the actual provider, catalog logical tool, run, step and invocation.
5. One preceding original metadata toolCall and one later original metadata toolResult with matching context/invocation/tool and confirmedNoEffect. The SDK metadata receipt must retain its original empty completed payload.
6. A later recorded finish and no cancellation/failure for that run. This is historical provenance only; it is not treated as live producer/consumer admission.

At activation, the current session/registration and backend are checked again. The historical source generation is not reused as present authority. The existing `ActionAppIdentityBridge → ReaderDestinationResolver → NativePublicNavigationURLV2` projection remains unchanged. The original chat owner queues `host.open`; after the actual sheet dismissal, the existing Core/orchestrator validates and commits native navigation with its current observed backend snapshot and fresh request ID. Queued is not reported as presented.

## Scope

Five existing files changed:

- `OtzariaHanlinHostAdapter.swift`: typed live/restoredCatalog requests and original receipt provenance checks.
- `OtzariaHanlinChatSession.swift`: transient restoration, existing native button availability, fresh navigation branch, live-only prose behavior.
- `OtzariaHanlinChatOwner.swift`: only the sourceDestination closure argument/forwarding. Existing study selection and menu behavior retained.
- `MaktabahNativeRoutingComposition.swift`: only the reserved hanlinSourceDestination method/comment.
- `OtzariaHanlinHostAdapterTests.swift`: seven focused original Core/SDK/adapter controls.

The existing ChatView native Button already consumes canOpenSource; no view rewrite was needed. The original `HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderUsesCanonicalCoreAndRevokesReadConsent` test remains unchanged.

## Verification and retained evidence

Pinned original Hanlin source: `9bcdecfc829d446a773a78b249e894e204b1bcaa`. Google toolchain: Swift 6.4.3, x86_64-unknown-linux-gnu, strict concurrency, one build job.

| Check | Result | Meaning |
|---|---|---|
| Exact f74 production source availability/prose method extraction | RED: expected one assertion failure, process exit 1 | Reproduces the saved catalog button regression with an original Core receipt fixture |
| Current focused controls | GREEN: 11/11, process exit 0, warnings 0 | Seven actual original Core/HostDispatcher/adapter provenance controls plus four extracted production availability/prose boundary controls |
| Session, owner, reserved composition syntax parse targeting iOS | Exit 0, no diagnostics | Syntax only; no Apple SDK typecheck or native runtime claim |

RED log SHA256: `7e8effaf589909559fc55ef68f80d72de461c5f4fb8d322a734e021f2692a0f7`.

GREEN log SHA256: `5fb6846ee9416b32cf6c56eacac838e607f0cbfff3d815dc8083fe11cfe57b31`.

The same historical catalog fixture is used for RED and GREEN. Both raw outputs are retained. Results were collected directly from each completed execution; no collector-repair rerun occurred. Previously passing unchanged reader75/source10 suites were not rerun. Their earlier evidence and source10 duplicate-run history remain in their original source tranches.

### Test boundary

The harness compiles the actual pinned SDK contracts, full original HostDispatcher, original ActionCore, and downstream adapter. Backend/resolver data and metadata records are explicit test fixtures; the records use the SDK's actual metadataReceipt projection after actual Core/dispatcher execution. The native button/prose methods and source-link type are extracted byte-for-byte from production into explicit state holders; the callback recorder is a test fixture. This is **not** full ChatSession/AgentSession lifecycle, SwiftUI, native navigation, actual-provider, production-library or physical-device acceptance.

The retained manifests identify every original input by hash. `source-hashes.json` binds this change's full production files to the tested inputs. `original-sdk-provenance.json` records original Git blob identities. `run-saved-source-controls.py` reproduces the bounded RED/GREEN without editing a peer repository or SDK.

## Native intake still required

Root must compile and admit the actual merged candidate with the genuine Apple dependency graph, then run the unchanged actual-provider selector above. It must prove preserved messages/draft, read consent revoked, send disabled, saved resolver button enabled, exact chat dismissal, one fresh original native.reader/currentTab receipt, unchanged original window/workspace, and the exact resolved fixture source. It must also keep saved reader.getSection controls unavailable.

The existing Live runner's source/image admission must be updated through its real reviewed-candidate workflow; this source-only evidence cannot bypass it. Original OpenUI/live source controls, new provider getSection behavior, physical-device checks and release qualification remain separate root-owned gates. No Apple/native/Live pass is claimed by this commit.
