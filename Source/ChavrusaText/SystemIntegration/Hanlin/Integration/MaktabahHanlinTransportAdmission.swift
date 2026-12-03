#if os(iOS)
import Foundation
import HanlinChatCore

/// Passive accounting around the original fetch and its existing request/end
/// events. It neither implements transport nor records requests, bytes/errors.
/// This is not a join of the SDK's private producer Task or a TLS packet proof.
final class MaktabahHanlinTransportAdmission: @unchecked Sendable {
    private let lock = NSLock()
    private var fetches = 0
    private var requests = Set<UUID>()
    private var consumerEnded = false
    private var notified = false
    private var receivedBytes = 0
    private var limitReported = false
    private let becameIdle: @Sendable () -> Void
    private let exceededLimit: @Sendable () -> Void

    init(exceededLimit: @escaping @Sendable () -> Void, becameIdle: @escaping @Sendable () -> Void) {
        self.exceededLimit = exceededLimit
        self.becameIdle = becameIdle
    }

    func beginFetch() throws {
        lock.lock(); defer { lock.unlock() }
        guard !consumerEnded else { throw CancellationError() }
        fetches += 1
    }

    func endFetch() {
        lock.lock()
        fetches -= 1
        let notify = markIdleIfReady()
        lock.unlock()
        if notify { becameIdle() }
    }

    func observe(_ event: HanlinChatTransportEvent) {
        lock.lock()
        var reportLimit = false
        switch event {
        case .request(let id, _): requests.insert(id)
        case .end(let id, _): requests.remove(id)
        case .bytes(_, let data):
            if data.count > MaktabahHanlinRequestPolicy.maximumTransportBytes - receivedBytes {
                reportLimit = !limitReported
                limitReported = true
            } else { receivedBytes += data.count }
        default: break
        }
        let notify = markIdleIfReady()
        lock.unlock()
        if reportLimit { exceededLimit() }
        if notify { becameIdle() }
    }

    func finishConsumer() {
        lock.lock()
        consumerEnded = true
        let notify = markIdleIfReady()
        lock.unlock()
        if notify { becameIdle() }
    }

    /// Call only under the lock. A fetch lease covers the gap between original
    /// admission and its synchronous request event, including thrown admission.
    private func markIdleIfReady() -> Bool {
        guard consumerEnded, fetches == 0, requests.isEmpty, !notified else { return false }
        notified = true
        return true
    }
}
#endif
