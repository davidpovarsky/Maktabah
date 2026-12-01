# Original Hanlin note draft producer: focused source controls

Owner: OTZ-PRO-01 / root/intents_extensions. Root owns the production SceneSession file; this commit contains only the focused driver, fixture and this report.

## Result and scope

V4 passed 39/39 controls on the existing Google Swift 6.4.3 Linux toolchain, with zero compiler warnings. A separate single frontend parse of the full unchanged V4 SceneSession also passed. No Apple SDK, UIKit layout, native presentation, Core permission, app integration, storage/provider, signing, extension host or release acceptance is claimed.

The driver compiles exact declarations from the specified source tree and an explicitly identified historical Session snapshot when requested. It retains all original input bytes and hashes. A missing tracked file is admitted from HEAD only when Git identifies it as a sparse omission. Source inputs were unchanged during every recorded run.

The synthetic UI inputs are explicit: UIKit, Binding/transaction, observable scene/reader/navigation manager, StudyWorkspaceNavigationAdapter/mapping, Combine publisher, inactive optional TOC parent, annotation factory and visibility. Root publication setters, window source/observation, workspace owner/projection, search/annotation publication methods, the complete preparation helper chain, one-way source observation, initial-content coordinator, note binding/editor owner and original workspace setter body execute original source. The original workspace setter receives fixture-only access widening; its body is unchanged. Synthetic mapping coverage is not native mapping authority.

## Immutable run lineage

Dates are UTC on 2026-12-01; completion times below are the actual retained RESULT.json timestamps. All four compilation exits were 0 with zero warnings. Prior failures remain retained and are not reclassified.

| Version | Actual result | Report completed | Sentinel job | RESULT.json SHA-256 |
| --- | --- | --- | --- | --- |
| V1 | 23/24 | 2026-12-01T20:51:34.584732+00:00 | job_0dcb33bdde3c | 7555455469fdd69fb05ae41c00f0a9b483307935b04011da2258bc5f16a74b8b |
| V2 | 24/24 | 2026-12-01T20:52:58.283444+00:00 | job_29cff89b0d21 | 5e26811b52afdde0fbfad7eb29197a2adf0c453e6fa2cf89c1663a68002d83cc |
| V3 | 33/39 | 2026-12-01T21:20:17.936845+00:00 | job_927577a87ff6 | e054f3452fc92fd059f612e9628cf44669d5ef45e4531b2874211866ff84c805 |
| V4 | 39/39 | 2026-12-01T21:22:23.110535+00:00 | job_03e7d954d38a | 9fe74760d104e1fdc1f70fd16bb579486b6c6495aebca9f3ade9326615005a6d |

V1 failed only the genuine chat A capture → finish A → begin B → finish B → handoff A inverse. V2 closed that gap and passed the same 24 cases.

V3 added the actual original preparation/history chain. The same original 24 passed, while six new controls failed: workspace owner A→B→A before handoff; final annotation getter changing original root settings during capture; and the final annotation getter changing root settings, original window history, original workspace owner or search publication during handoff. The mutation occurred at the actual last getter (capture read 7, handoff read 5). Changing the annotation getter's own publication was correctly rejected even in V3.

V4 passed those same 39 assertions. Its only fixture change from V3 declares the new sidebar/overview input required by the production observation; that input remains nil in these cases. No assertion was weakened. The positive finish → handoff → retainNoteDraft → original owner.present → original workspace setter → validateSelection path still accepts the intended unsaved-note revision advance.

Other covered refusal paths include wrong/nil chat identity, selection/text ABA, pending/replaced initial content, equal-ID replacement editor owner, manager replacement, premature/duplicate handoff, pre-handoff note publication ABA, original root/window/workspace/search/annotation histories, callback reentry and cancellation. A rejected handoff or selection phase cannot be retried successfully.

## Source and control byte bindings

All run worktrees were anchored at cf1557d2e4a6a5509a0b5ad17c324709058ea6b2. That Git HEAD predates the new producer; it is an anchor for unchanged dependencies, not a claim that HEAD contains V4. The producer remained an explicitly hashed root-owned uncommitted input during these runs.

| Version | Full SceneSession SHA-256 | Driver SHA-256 | Fixture SHA-256 |
| --- | --- | --- | --- |
| V1 | 4a79ffb8ef72cb1419ab5a9ded3cb950d7606e773001554d27cd1a4ba9701e45 | c026500302c094af5886e51be52d57d00f2e1dda10118b5b9a7dc61adc27ba5c | 1df581624a2a67295e7053e6b4c90945ec0f0c9b84a2d80926c0decf90687066 |
| V2 | 492b6e3a50bb14654f493d590f15bfb05f540e4547a03e543b050b62ca4b2c48 | c026500302c094af5886e51be52d57d00f2e1dda10118b5b9a7dc61adc27ba5c | 1df581624a2a67295e7053e6b4c90945ec0f0c9b84a2d80926c0decf90687066 |
| V3 | 746f63c903d5543d3ee02688a9526a5d6b962eb7fdba6aa5257c8e40d262d8d9 | 623e7084cbb11f0de94b07d91f8a8d0a384b5381d3f5b6663650d1c6fba74a7a | f7f49beb338e4705eaa7d4d5cdcf7ccaeeac2c134326ff53fa9c60d19f2213d6 |
| V4 | fa51b143521b95c9dd8ce31b5ef9c794fe65700d0d0d071e3497ab3618a954ac | 623e7084cbb11f0de94b07d91f8a8d0a384b5381d3f5b6663650d1c6fba74a7a | 75cac095506b2a2e0902846b26ba840d69d724b3ca424345314f4e573fc5d8e7 |

The following non-Session original input bytes are identical across every run in which they were included. The window observation, root publication and workspace-owner files were added to the V3/V4 extraction scope. Each raw input and every extracted declaration hash is retained in the individual RESULT.json and original-inputs directory.

| Original input | SHA-256 |
| --- | --- |
| Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift | bdfd4e1f6786da17afeae806e90810c185048648025c9adb8bf02e1aa040902d |
| Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift | 1ce79e9b4fe86a35c1a3d786cffb4b3878097965a6c9e473287bcd3e79700108 |
| Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift | b1a8fb7778da58078bd051c0f04bc75fccacffbc0b675c8c7db6efb9ac628a1a |
| Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeComponentBinding.swift | 67b734f8c1a5e2a28b95a5ee7a23625f565a23eee06449b41cd7834f47c47eaf |
| Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeReaderToolSource.swift | 8b339394522c75062b2b8e057110b5015437d82e45b420be12e012d71ed30d7d |
| Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift | 5b17d8c194a8bed5b1d2caada2430a6ff0b4f970f2ba28144b45fbef98bd9211 |
| Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSearchEntry.swift | 1130a56e8784b734cb39a85c167795f093fa69c18a3868c25cbc78cc4c8107f2 |
| Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWindowObservation.swift | b9500b0abb21230a85f73f9814ef4e7ce2b75b12ab382d950ba336ace32c9570 |
| Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWorkspaceOwner.swift | 1606d28d5ada936eb071bc8ed01c0452db7e2b45e0ee9ee30b25da862de5ebf8 |
| Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentSourceObservation.swift | 24ff00ddfc80351456bda7270ecb7a5bb48e2029fa9991721e3aa1d8d3a35e3f |
| Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift | 756e0a17a60d4c653e9a5b68068e393b901297a21454176af07655c527b8fd36 |
| Source/LibraryBackend/LibraryBackendModels.swift | b05a2e40eca5577441992d6fa1648ec7ae9ef617a23d52ef8a7f1e46e2c9d14d |
| Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift | 7f2982b8f228d5a2e959ca38176969843b930c13803dca2a25658e5f165eef08 |
| Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionJSON.swift | 86f271de67b8e7de87c98f335cb714c31583d0f881e872170e1324c979cf7c93 |
| Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionNoteDraft.swift | d63d8ad2bf2c284ec9ffb42a836d82b930c5d8eaa93c9b03cb0b424c4e3ec8f1 |
| Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionReferences.swift | 5cf9d717005b4b9466e2519a50cc56befdfa00fe87fe368bd89156ce5d9d5f6e |
| Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionRequest.swift | 666e87a1e3e7c9d6f7b7c6ca2a8a624b5368837f2666e9bc5b541f600e3a0014 |
| Source/Otzaria/Actions/Sources/OtzariaActionCore/Ports/ActionPorts.swift | 4c7a3843c97e454bae79579eab2bdd3a4c364d312d669435c69f81e8d79b2e15 |

## Full-file syntax check

Command: ["/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc", "-frontend", "-parse", "-swift-version", "6", "/mnt/development/projects/otzaria-portable-source-stage-20261201/worktrees/OTZ-PRO01-HanlinNoteProducer/Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift"].

Completed 2026-12-01T21:24:15.979337+00:00; exit 0, zero warnings, source unchanged. Receipt SHA-256: 41cd0527d02a0d46400a25775ad9c3064b9aa6e352433421aa8ae5051399bf92. This is a Linux frontend parse only; it does not type-check Apple imports or the app target.

## Retained evidence and integration

Google evidence root: /mnt/development/projects/otzaria-portable-source-stage-20261201/OTZ-PRO01-HanlinNoteSelectionControls-evidence.

Each v1/v2/v3/v4-attempt-01 directory contains its exact RESULT.json, compile.log, tests.log, generated source, executable and original-inputs. The original V1/V2 driver/fixture are retained in controls-before-v3; V3 and V4 control bytes are retained in their run directories. Full V3/V4 Session snapshots are retained at the evidence root; V1/V2 full snapshots remain in the root handoff directory. The single whole-file parse is retained under v4-whole-file-parse-01. No whole snapshots, binaries, SDK logs or credentials are staged in this commit.

Root can cherry-pick this test commit onto its exact V4 product commit in the shared private Git repository. Consumer wiring and native acceptance remain with the coordinated owners. Existing saved-note editing/CAS is a separate Unified Documents dependency; these controls cover an original unsaved note draft and do not change or qualify that storage/editor contract.
