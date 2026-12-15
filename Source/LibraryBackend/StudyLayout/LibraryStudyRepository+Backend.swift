import Foundation

extension LibraryStudyRepository {
    convenience init(coordinator: BackendCoordinator = .shared) {
        let clock = LibraryStudyResourceClock(coordinator: coordinator)
        self.init(generation: { try await clock.current() },
                  graphLoader: { try await coordinator.studyGraph(for: $0) },
                  textLoader: { try await coordinator.studyText(for: $0, version: $1) })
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

    func current() async throws -> UInt64 {
        while true {
            try Task.checkCancellation()
            let backend = coordinator.activeBackendID
            let generation = coordinator.generation
            var witness = "\(backend.rawValue)|\(generation)"
            #if os(iOS)
            if backend == .otzaria {
                let bridge = OtzariaMaktabahBridge.shared
                // Cold open and recovery own this lock. Let commentary tasks
                // wait without blocking MainActor or a Swift worker thread.
                guard let databaseGeneration = bridge.tryGenerationSnapshot() else {
                    try await Task.sleep(for: .milliseconds(10))
                    continue
                }
                witness += "|\(databaseGeneration)|\(bridge.currentReadingUnitMode.storageValue)"
            } else if backend == .sefariaEmbedded {
                let bridge = SefariaJSRPCBridge.shared
                witness += "|\(await bridge.sessionEpoch)|\(await bridge.resourcesAreStable)"
            }
            #endif
            try Task.checkCancellation()
            guard backend == coordinator.activeBackendID, generation == coordinator.generation else { continue }
            if witness != last { revision &+= 1; last = witness }
            return revision
        }
    }
}
