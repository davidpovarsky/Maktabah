#if os(iOS)
import Foundation
import OSLog

/// Observes original catalog publications without creating a reader or selecting
/// a library. Debounced, cancellable refreshes retain offline sources' last index.
@MainActor
final class MaktabahSpotlightLifecycle {
    static let shared = MaktabahSpotlightLifecycle()
    private var observations: [NSObjectProtocol] = []
    private var bookLifecycle: LifecycleSubscription?
    private var tasks: [BackendID: Task<Void, Never>] = [:]
    private var generations: [BackendID: UUID] = [:]
    private var active = false
    private let logger = Logger(subsystem: "com.davidpovarsky.chavrusatext", category: "LibrarySpotlight")

    func start() {
        guard observations.isEmpty else { return }
        let names: [Notification.Name] = [
            .libraryBackendDataDidReload, .activeLibraryBackendDidChange
        ]
        observations = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let backend = note.object as? BackendID
                Task { @MainActor in
                    if let backend { self?.request(backend) }
                    else { self?.requestAll() }
                }
            }
        }
        // Import, integration, update, deletion, ID change and folder change.
        bookLifecycle = BookLifecycleBus.shared.subscribe(phase: .presentation) { [weak self] _ in
            self?.requestAll()
        }
        activate()
    }

    func activate() {
        guard !observations.isEmpty else { return }
        active = true
        requestAll()
    }

    func suspend() {
        active = false
        MaktabahSpotlightCoordinator.shared.cancelPendingRefreshes()
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        generations.removeAll()
    }

    private func requestAll() {
        for backend in BackendID.allCases { request(backend) }
    }

    private func request(_ backend: BackendID) {
        guard active else { return }
        tasks[backend]?.cancel()
        let generation = UUID()
        generations[backend] = generation
        tasks[backend] = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            defer {
                if generations[backend] == generation {
                    tasks[backend] = nil
                    generations[backend] = nil
                }
            }
            do {
                try await Task.sleep(for: .seconds(1))
                try Task.checkCancellation()
                guard active, generations[backend] == generation else { return }
                _ = try await MaktabahSpotlightCoordinator.shared.refresh(backend: backend)
                try Task.checkCancellation()
            } catch is CancellationError {
                // The next foreground activation or original publication retries.
            } catch {
                logger.error("Catalog refresh remains pending for \(backend.rawValue, privacy: .public)")
            }
        }
    }
}
#endif
