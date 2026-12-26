import Foundation

extension LibraryStudyRepository {
    convenience init(coordinator: BackendCoordinator = .shared) {
        let clock = LibraryStudyResourceClock(coordinator: coordinator)
        self.init(generation: { await clock.current() },
                  graphLoader: { try await coordinator.studyGraph(for: $0) },
                  textLoader: { try await coordinator.studyText(for: $0, version: $1) },
                  batchLoader: { try await coordinator.studyTexts(for: $0) })
    }
}

/// The coordinator covers backend switches; engine witnesses also invalidate a
/// cached graph when a database or Hermes runtime changes within that backend.
@MainActor
private final class LibraryStudyResourceClock {
    private let coordinator: BackendCoordinator
    private var last: String?
    private var revision: UInt64 = 0

    init(coordinator: BackendCoordinator) { self.coordinator = coordinator }

    func current() async -> UInt64 {
        let backend = coordinator.activeBackendID
        var witness = "\(backend.rawValue)|\(coordinator.generation)"
        #if os(iOS)
        if backend == .otzaria {
            let bridge = OtzariaMaayanotBridge.shared
            witness += "|\(bridge.generationSnapshot())|\(bridge.currentReadingUnitMode.storageValue)"
        } else if backend == .sefariaEmbedded {
            let bridge = SefariaJSRPCBridge.shared
            witness += "|\(await bridge.sessionEpoch)|\(await bridge.resourcesAreStable)"
        }
        #endif
        if witness != last { revision &+= 1; last = witness }
        return revision
    }
}
