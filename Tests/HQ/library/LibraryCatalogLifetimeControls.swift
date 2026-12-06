import Foundation

@main @MainActor enum LibraryCatalogLifetimeControls {
    enum Scenario: Equatable {
        case currentNative, currentLegacy, currentEmbedded, cachedNative
        case resetFetch, nativeToLegacyFetch, nativeToEmbeddedFetch, sameSourceReloadFetch
        case cancelledWaiterFetch, resetMetadata, nativeToGenericMetadata
        case sameSourceReloadMetadata, backendChangedBeforeFetchReturn
        case generationChangedBeforeMetadataReturn, fetchFailure, metadataFailure
    }
    static var rows: [[String: Any]] = []
    static func metadata(_ marker: String) -> [Int: FixtureDownloadEntry] {
        [101: FixtureDownloadEntry(filename: marker + ".zst", sizeZst: 1024)]
    }
    static func witness(_ generation: UInt64) -> BackendCoordinator.ResourceWitness {
        .init(databaseGeneration: generation, searchRevision: 1, profileID: "owned-fixture",
              databasePath: "/owned-fixture/no-database", searchFingerprint: nil)
    }
    static func run(_ name: String, _ scenario: Scenario) async {
        typealias CP = ControlledAwait<FixtureCatalog>.Plan
        typealias MP = ControlledAwait<[Int: FixtureDownloadEntry]>.Plan
        let nativeA = FixtureCatalog.make("native-A")
        let nativeB = FixtureCatalog.make("native-B")
        let generic = FixtureCatalog.make("generic-current")
        var nativePlans: [CP] = [CP(nativeA)]
        var genericPlans: [CP] = []
        var metadataPlans: [MP] = [MP(metadata("native-A"))]
        var initialBackend: BackendID = .otzaria
        var expectedBooks = ["101": "native-A"]
        var expectedFilenames = ["101": "native-A.zst"]
        var expectedLoaded = true
        var expectedBackend: BackendID? = .otzaria
        var expectedNativeCalls = 1
        var expectedGenericCalls = 0
        var expectedRootIDs = [1101]
        var expectedArchivesBuilt = false
        switch scenario {
        case .currentNative, .cachedNative: break
        case .currentLegacy, .currentEmbedded:
            initialBackend = scenario == .currentLegacy ? .sefaria : .sefariaEmbedded
            nativePlans = []; genericPlans = [CP(generic)]; metadataPlans = []
            expectedBooks = ["101": "generic-current"]; expectedFilenames = ["101": ""]
            expectedBackend = initialBackend; expectedNativeCalls = 0; expectedGenericCalls = 1
            expectedArchivesBuilt = true
        case .resetFetch:
            nativePlans = [CP(nativeA, hold: true)]
            expectedBooks = [:]; expectedFilenames = [:]; expectedLoaded = false
            expectedBackend = nil; expectedRootIDs = []
        case .nativeToLegacyFetch, .nativeToEmbeddedFetch:
            nativePlans = [CP(nativeA, hold: true)]; genericPlans = [CP(generic)]
            expectedBooks = ["101": "generic-current"]; expectedFilenames = ["101": ""]
            expectedBackend = scenario == .nativeToLegacyFetch ? .sefaria : .sefariaEmbedded
            expectedGenericCalls = 1; expectedArchivesBuilt = true
        case .sameSourceReloadFetch:
            nativePlans = [CP(nativeA, hold: true), CP(nativeB)]
            metadataPlans = [MP(metadata("native-B")), MP(metadata("native-A"))]
            expectedBooks = ["101": "native-B"]; expectedFilenames = ["101": "native-B.zst"]
            expectedNativeCalls = 2
        case .cancelledWaiterFetch:
            nativePlans = [CP(nativeA, hold: true)]
        case .resetMetadata:
            metadataPlans = [MP(metadata("native-A"), hold: true)]
            expectedBooks = [:]; expectedFilenames = [:]; expectedLoaded = false
            expectedBackend = nil; expectedRootIDs = []
        case .nativeToGenericMetadata:
            metadataPlans = [MP(metadata("native-A"), hold: true)]
            genericPlans = [CP(generic)]
            expectedBooks = ["101": "generic-current"]; expectedFilenames = ["101": ""]
            expectedBackend = .sefaria; expectedGenericCalls = 1; expectedArchivesBuilt = true
        case .sameSourceReloadMetadata:
            nativePlans = [CP(nativeA), CP(nativeB)]
            metadataPlans = [MP(metadata("native-A"), hold: true), MP(metadata("native-B"))]
            expectedBooks = ["101": "native-B"]; expectedFilenames = ["101": "native-B.zst"]
            expectedNativeCalls = 2
        case .backendChangedBeforeFetchReturn:
            nativePlans = [CP(nativeA, hold: true)]
            expectedBooks = [:]; expectedFilenames = [:]; expectedLoaded = false
            expectedBackend = nil; expectedRootIDs = []
        case .generationChangedBeforeMetadataReturn:
            metadataPlans = [MP(metadata("native-A"), hold: true)]
            expectedFilenames = ["101": ""]
            expectedLoaded = false; expectedBackend = nil
        case .fetchFailure:
            nativePlans = [CP(error: .fetch)]; metadataPlans = []
            expectedBooks = [:]; expectedFilenames = [:]; expectedRootIDs = []
            expectedLoaded = false
        case .metadataFailure:
            metadataPlans = [MP(error: .metadata)]
            expectedFilenames = ["101": ""]
        }
        await CatalogBoundaries.native.reset(nativePlans)
        await CatalogBoundaries.generic.reset(genericPlans)
        await CatalogBoundaries.metadata.reset(metadataPlans)
        let coordinator = BackendCoordinator.shared
        coordinator.publishFixtureBackend(initialBackend)
        coordinator.observeResourceWitness(witness(1), for: .otzaria)
        let manager = LibraryDataManager.ownedFixture()
        let caller = Task { await manager.loadData() }
        var retirementGeneration: UInt64?
        var currentSnapshotBeforeOldReturn: LibraryDataManager.FixtureSnapshot?
        switch scenario {
        case .resetFetch, .nativeToLegacyFetch, .nativeToEmbeddedFetch, .sameSourceReloadFetch,
             .cancelledWaiterFetch, .backendChangedBeforeFetchReturn:
            await CatalogBoundaries.native.awaitHeld()
            switch scenario {
            case .resetFetch:
                manager.resetState()
            case .nativeToLegacyFetch, .nativeToEmbeddedFetch:
                coordinator.publishFixtureBackend(expectedBackend!)
                // Original LibraryViewModel refresh invokes these owner methods.
                manager.resetState()
                await manager.reloadAllData()
                currentSnapshotBeforeOldReturn = manager.fixtureSnapshot()
            case .sameSourceReloadFetch:
                await manager.reloadAllData()
                currentSnapshotBeforeOldReturn = manager.fixtureSnapshot()
            case .cancelledWaiterFetch:
                // A waiting UI Task is not the shared loadingTask owner.
                // Its cancellation must not destroy a still-valid shared load.
                caller.cancel()
            case .backendChangedBeforeFetchReturn:
                // The actual coordinator publishes synchronously before observers run.
                coordinator.publishFixtureBackend(.sefaria)
            default: preconditionFailure("Unexpected fetch case")
            }
            retirementGeneration = manager.fixtureSnapshot().loadGeneration
            await CatalogBoundaries.native.release()
        case .resetMetadata, .nativeToGenericMetadata, .sameSourceReloadMetadata,
             .generationChangedBeforeMetadataReturn:
            await CatalogBoundaries.metadata.awaitHeld()
            switch scenario {
            case .resetMetadata:
                manager.resetState()
            case .nativeToGenericMetadata:
                coordinator.publishFixtureBackend(.sefaria)
                manager.resetState()
                await manager.reloadAllData()
                currentSnapshotBeforeOldReturn = manager.fixtureSnapshot()
            case .sameSourceReloadMetadata:
                await manager.reloadAllData()
                currentSnapshotBeforeOldReturn = manager.fixtureSnapshot()
            case .generationChangedBeforeMetadataReturn:
                coordinator.observeResourceWitness(witness(2), for: .otzaria)
            default: preconditionFailure("Unexpected metadata case")
            }
            retirementGeneration = manager.fixtureSnapshot().loadGeneration
            await CatalogBoundaries.metadata.release()
        default: break
        }
        await caller.value
        if scenario == .cachedNative { await manager.loadData() }
        let state = manager.fixtureSnapshot()
        let nativeFacts = await CatalogBoundaries.native.facts()
        let genericFacts = await CatalogBoundaries.generic.facts()
        let metadataFacts = await CatalogBoundaries.metadata.facts()
        var failures: [String] = []
        func check(_ value: Bool, _ text: String) { if !value { failures.append(text) } }
        check(state.books == expectedBooks, "old native catalog replaced current books")
        check(state.filenames == expectedFilenames, "retired metadata changed current books")
        check(state.rootIDs == expectedRootIDs && state.categoryIDs == expectedRootIDs,
              "old native catalog replaced current hierarchy")
        check(state.loaded == expectedLoaded, "retired load changed isDataLoaded")
        check(state.backend == expectedBackend?.rawValue, "loaded backend identity differs from valid owner")
        if state.loaded { check(state.backendGeneration == coordinator.generation, "loaded source generation is stale") }
        check(!state.loading, "completed loadingTask owner was not released")
        check(state.archivesBuilt == expectedArchivesBuilt, "current generic archive state changed")
        check(nativeFacts.calls == expectedNativeCalls && genericFacts.calls == expectedGenericCalls,
              "unexpected load or reload dispatch")
        check(nativeFacts.held + genericFacts.held + metadataFacts.held == 0, "owned fixture await still held")
        if let retired = retirementGeneration { check(state.loadGeneration == retired, "retired completion changed load epoch") }
        if let current = currentSnapshotBeforeOldReturn {
            check(state.books == current.books && state.filenames == current.filenames,
                  "newly accepted catalog/metadata did not survive old completion")
        }
        let stateJSON = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(state))
        rows.append([
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL", "failures": failures,
            "state": stateJSON, "expectedBooks": expectedBooks, "expectedFilenames": expectedFilenames,
            "expectedLoaded": expectedLoaded, "expectedBackend": expectedBackend?.rawValue ?? "nil",
            "nativeFetchCalls": nativeFacts.calls, "genericCalls": genericFacts.calls,
            "metadataCalls": metadataFacts.calls, "heldAwaits": nativeFacts.held + genericFacts.held + metadataFacts.held,
            "coordinatorBackend": coordinator.activeBackendID.rawValue, "coordinatorGeneration": coordinator.generation
        ])
    }
    static func main() async {
        await run("current_native_catalog_and_metadata", .currentNative)
        await run("current_legacy_catalog", .currentLegacy)
        await run("current_embedded_catalog", .currentEmbedded)
        await run("current_native_loaded_catalog_reused", .cachedNative)
        await run("reset_before_native_fetch_returns", .resetFetch)
        await run("new_legacy_survives_old_native_fetch", .nativeToLegacyFetch)
        await run("new_embedded_survives_old_native_fetch", .nativeToEmbeddedFetch)
        await run("same_source_reload_survives_old_fetch", .sameSourceReloadFetch)
        await run("cancelled_waiter_preserves_shared_native_owner", .cancelledWaiterFetch)
        await run("reset_before_native_metadata_returns", .resetMetadata)
        await run("new_generic_survives_old_native_metadata", .nativeToGenericMetadata)
        await run("same_source_reload_survives_old_metadata", .sameSourceReloadMetadata)
        await run("backend_publication_before_old_fetch_and_before_observer", .backendChangedBeforeFetchReturn)
        await run("same_backend_resource_generation_before_old_metadata", .generationChangedBeforeMetadataReturn)
        await run("current_native_fetch_failure_stays_unloaded", .fetchFailure)
        await run("current_metadata_failure_remains_best_effort", .metadataFailure)
        precondition(rows.count == 16)
        let failed = rows.filter { ($0["status"] as? String) == "FAIL" }.count
        let report: [String: Any] = [
            "PASS": rows.count - failed, "FAIL": failed, "SKIP": 0, "NOT_RUN": 0, "cases": rows,
            "scope": "Original LibraryDataManager lifecycle/state with explicit async native/generic/metadata boundaries",
            "SQLProviderOrAppAcceptance": false
        ]
        let data = try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        FileHandle.standardOutput.write(data + Data([10]))
    }
}
