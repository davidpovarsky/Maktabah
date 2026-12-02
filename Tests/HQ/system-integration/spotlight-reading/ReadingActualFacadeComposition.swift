// Actual facade and original LiveIdentity bodies are compiled unchanged.
// Only resource admission/readiness and process construction are boundaries.
// All identities come from the real original SQLite bridge methods.
import Foundation
import OtzariaActionCore

// ORIGINAL_LIVE_IDENTITY

@MainActor enum ActionLiveBackendBridge {
    static let shared = make(coordinator: BackendCoordinator.shared)
    static func make(coordinator: BackendCoordinator) -> ActionBackendCoordinatorFacade {
        ActionBackendCoordinatorFacade(coordinator: coordinator,
            currentEpoch: { coordinator.activeBackendID == .sefariaEmbedded ? 1 : nil },
            resourceWitness: {
                let bridge = OtzariaMaktabahBridge.shared
                let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
                return .init(databaseGeneration: bridge.generationSnapshot(), searchRevision: 0,
                    profileID: OtzariaDataProfileRegistry.activeProfileID,
                    databasePath: bridge.databasePath, searchFingerprint: nil,
                    databaseSelectionRevision: selection.revision)
            },
            readiness: { snapshot in
                .init(snapshot: snapshot, catalog: .ready, references: .ready, search: .ready,
                    network: .ready, host: .ready, embeddedCatalog: .ready, embeddedSearch: .ready,
                    embeddedPackages: .ready, embeddedResponseFidelity: .ready)
            },
            embeddedReferenceProof: { _, _ in throw ActionPortError.notSupported },
            embeddedCatalog: { _ in try await coordinator.catalog(for: coordinator.activeBackendID) },
            otzariaWorkLookup: ActionLiveOtzariaWorkIdentity.resolve,
            otzariaCatalogLookup: ActionLiveOtzariaWorkIdentity.catalog)
    }
    // ORIGINAL_FOREGROUND_FORWARDER
}
