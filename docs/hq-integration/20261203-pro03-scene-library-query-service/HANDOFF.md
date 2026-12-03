# Original Library query service for a receiving scene

This source change completes the composition prerequisite for scene-specific Library navigation. It adopts three exact operations from original commit `29d99ad414f53a3c5e7a276f6992066d3d2426fa` (parent `591f6bdf4995890ecaef78c80feda2c19e9f5048`) on current parent `5fcb6aff937327acc2538275b107d6c51ee18274`, tree `f7929243254fd4850680d4eb48d044a0dba2ce5a`.

## Changes and behavior

Only `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift` changes among product files. The original scope catalog accepts an optional receiving-scene ID. The original `originalLibraryQueryService(sceneID:)` factory uses the existing snapshot, scope, window and navigation callbacks, and applies the same scene restriction to scope and window discovery. Existing intent registration calls this factory with its default nil ID, preserving all-scene discovery.

Current preimage:368419 bytes, SHA256 `c5a21167d0193e8e992e3a34575621bb50956ced0aa413d57f7ce80d826f1dae`. Postimage:368933 bytes, SHA256 `e6a22b6fd367c0040dc1d03780fa9bae9d8e586907cff9cc467960f6c682908e`, Git blob `37557f0f6b36755d89f52aaad2d047d98f9b99cf`.

The complete original donor and parent responses were authenticated. Both replaced current fragments match the original parent; all three inserted fragments match the donor byte-for-byte. Forward reconstruction equals the complete postimage and the inverse equals the complete preimage. All367008 bytes outside the three edits remain unchanged.

## Existing contracts preserved

The existing @MainActor composition owns the same service and callbacks. Cancellation, backend snapshots, mounted-session and binding identity, manager/window checks, retained source, generation checks, setters, completed-surface proof and receipt ownership remain in the existing execution path. The existing session and snapshot helpers are retained exactly once. The4640-byte Library query admission/completion block and34448-byte public/semantic receiver region remain identical.

This change preserves SDK pins, shared-editor contracts, target membership, project configuration, extension embedding, engine-sources and signing settings. Native test sources are unchanged.

## Evidence and remaining gates

Root source review and exact SPEC are retained under `/mnt/development/projects/evidence/otz-pro-coordination-20261201/future-editors-integration-20261203/scene-query-service-review68/`. The original source-operation result and Root acceptance belong under the adjacent `scene-query-service-source68/` directory. Those runtime receipts, including the actual new commit, remain separate from this source description.

This is a source prerequisite. The original Spotlight caller and its support/hook/resource closure remain a separate integration. No installed SDK, compiler, App, native UI, physical-device or release acceptance is conferred. The original a3c915 metadata preparer still requires genuine Vendor admission.

Root OTZ-PRO-03 owns this isolated integration. Original System and Library ownership remains OTZ-PRO-01 and OTZ-PRO-02; Unified Documents PRO-03/CODEX-02 retains shared-main and final release ownership. The prior b093-to-5c17 publication offer is unchanged.
