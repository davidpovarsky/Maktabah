import Foundation

@MainActor
enum BackendComposition {
    private static var didRegister = false

    static func registerAll() {
        guard !didRegister else { return }
        didRegister = true
        registerAll(with: .shared)
    }

    /// Reuses the original providers for a process-local background authority.
    /// Registering does not select a backend or create an application scene.
    static func registerAll(with coordinator: BackendCoordinator) {
        let otzaria = OtzariaGenericBackendAdapter()
        #if os(iOS)
        let otzariaRelationships = OtzariaInspectorRelationshipsProvider()
        #else
        let otzariaRelationships: (any LibraryRelationshipsProviding)? = nil
        #endif
        coordinator.register(.init(
            id: .otzaria,
            sourceDescription: "Use the existing local Otzaria library.",
            capabilities: [.catalog, .reading, .navigation, .search, .authors, .links, .workMetadata],
            catalog: otzaria,
            text: otzaria,
            navigation: otzaria,
            search: otzaria,
            authors: otzaria,
            metadata: nil,
            workMetadata: otzaria,
            relationships: otzariaRelationships,
            offline: nil,
            offlineWorks: nil,
            usesNativeMaayanotDataPath: true,
            invalidateTransientState: {}
        ))
        SefariaBackend.shared.register(with: coordinator)
        SefariaMobileEmbeddedBackend.shared.register(with: coordinator)
    }
}
