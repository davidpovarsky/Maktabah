#if canImport(Observation) && canImport(Combine)
import Foundation
import Observation
@preconcurrency import Combine

/// Wait on actual original model/native publication changes, never on a timer
/// that repeatedly guesses readiness. The enclosing original deadline cancels
/// this continuation when the system request expires.
@MainActor
final class SpotlightNativeObservationWaiter {
    private var continuation: CheckedContinuation<Void, any Error>?
    private let ready: @MainActor () throws -> Bool
    private var finished = false
    private var completion: Result<Void, any Error>?
    private var changes: AnyCancellable?

    private init(ready: @escaping @MainActor () throws -> Bool) { self.ready = ready }

    static func wait(changes: AnyPublisher<Void, Never>? = nil,
                     ready: @escaping @MainActor () throws -> Bool) async throws {
        let owner = SpotlightNativeObservationWaiter(ready: ready)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                // BackendCoordinator deliberately remains the original
                // ObservableObject. Observation alone cannot see @Published.
                owner.changes = changes?.sink { [weak owner] in
                    Task { @MainActor [weak owner] in owner?.check() }
                }
                owner.install(continuation)
            }
        } onCancel: {
            Task { @MainActor in owner.finish(.failure(CancellationError())) }
        }
    }

    private func install(_ continuation: CheckedContinuation<Void, any Error>) {
        if let completion {
            changes?.cancel(); changes = nil
            continuation.resume(with: completion); return
        }
        self.continuation = continuation
        if Task.isCancelled { finish(.failure(CancellationError())) }
        else { check() }
    }

    private func check() {
        guard !finished else { return }
        let result = withObservationTracking {
            Result { try ready() }
        } onChange: { [weak self] in
            // Observation fires at willSet. Recheck on the next main-actor
            // turn, after the original owner publishes the complete value.
            Task { @MainActor [weak self] in self?.check() }
        }
        switch result {
        case .success(true): finish(.success(()))
        case .success(false): break
        case .failure(let error): finish(.failure(error))
        }
    }

    private func finish(_ result: Result<Void, any Error>) {
        guard !finished else { return }
        finished = true
        completion = result
        changes?.cancel(); changes = nil
        let value = continuation; continuation = nil
        value?.resume(with: result)
    }
}
#endif
