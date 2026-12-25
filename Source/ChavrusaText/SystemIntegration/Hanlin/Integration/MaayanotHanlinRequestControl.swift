#if os(iOS)
import Foundation

/// Immediate cancellation admission, including cancellation before a task is
/// installed. The original task/SDK still own and settle their work.
final class MaayanotHanlinRequestControl: @unchecked Sendable {
    private let lock = NSLock()
    private var failure: MaayanotHanlinFailure?
    private var cancelOperation: (@Sendable () -> Void)?
    let deadline = ContinuousClock.now.advanced(by: .seconds(MaayanotHanlinRequestPolicy.deadlineSeconds))

    func install(_ cancel: @escaping @Sendable () -> Void) {
        lock.lock()
        let cancelled = failure != nil
        if !cancelled { cancelOperation = cancel }
        lock.unlock()
        if cancelled { cancel() }
    }

    func cancel(_ reason: MaayanotHanlinFailure = .cancelled) {
        lock.lock()
        if failure == nil { failure = reason }
        let operation = cancelOperation
        cancelOperation = nil
        lock.unlock()
        operation?()
    }

    func check() throws {
        lock.lock()
        let reason = failure
        lock.unlock()
        if let reason { throw reason }
        if ContinuousClock.now >= deadline { cancel(.deadline); throw MaayanotHanlinFailure.deadline }
        try Task.checkCancellation()
    }

    func finish() {
        lock.lock()
        cancelOperation = nil
        lock.unlock()
    }

    func failureAfterCancellation() -> MaayanotHanlinFailure? {
        lock.lock(); defer { lock.unlock() }
        return failure
    }
}
#endif
