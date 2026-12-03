import Foundation

/// One caller result, independent of the retained original worker's lifetime.
/// Cancellation can resolve the caller promptly without pretending the worker
/// joined. A late result is discarded and never replaces the first outcome.
final class MaktabahHanlinRequestResult<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Value, Error>?
    private var continuation: CheckedContinuation<Value, Error>?
    private var finished = false
    private var waiting = false

    func value() async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            precondition(!waiting, "One caller per Hanlin invocation")
            waiting = true
            if let result {
                self.result = nil
                lock.unlock()
                continuation.resume(with: result)
            } else {
                self.continuation = continuation
                lock.unlock()
            }
        }
    }

    func finish(_ result: Result<Value, Error>) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        if let continuation {
            self.continuation = nil
            lock.unlock()
            continuation.resume(with: result)
        } else {
            self.result = result
            lock.unlock()
        }
    }
}
