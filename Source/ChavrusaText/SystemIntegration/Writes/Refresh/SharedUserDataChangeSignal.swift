import notify
import Dispatch
import Foundation

/// A content-free invalidation hint. The original stores remain authoritative;
/// this notification never carries a note, locator, path, profile or revision.
struct SharedUserDataChangeSignal: Sendable {
    static let userData = Self(name: "group.com.davidpovarsky.chavrusatext.user-data-changed.v1")

    let name: String

    /// Failure to notify must never turn an already committed write into an
    /// error. Activation still reloads the original stores after missed hints.
    @discardableResult
    func publish() -> Bool {
        notify_post(name) == NOTIFY_STATUS_OK
    }

    @MainActor
    func observe(onChange: @escaping @MainActor @Sendable () -> Void) -> Observation? {
        Observation(name: name, onChange: onChange)
    }

    /// One main-actor owner, one registration and at most one pending refresh.
    /// A burst starts a fixed short window; later hints do not postpone it.
    @MainActor
    final class Observation {
        private final class Registration: Sendable {
            let token: Int32
            init(token: Int32) { self.token = token }
            deinit { _ = notify_cancel(token) }
        }

        private var registration: Registration?
        private var refreshTask: Task<Void, Never>?
        private let onChange: @MainActor @Sendable () -> Void

        fileprivate init?(name: String, onChange: @escaping @MainActor @Sendable () -> Void) {
            self.onChange = onChange
            var token = Int32(NOTIFY_TOKEN_INVALID)
            let status = notify_register_dispatch(name, &token, .main) { [weak self] token in
                // The public registration above guarantees this queue. No
                // unretained C context or additional actor-hop task is used.
                MainActor.assumeIsolated { self?.receive(token: token) }
            }
            guard status == NOTIFY_STATUS_OK else { return nil }
            registration = Registration(token: token)
        }

        deinit { refreshTask?.cancel() }

        func cancel() {
            // A callback already queued by notify cannot revive this owner.
            registration = nil
            refreshTask?.cancel()
            refreshTask = nil
        }

        private func receive(token: Int32) {
            guard registration?.token == token, refreshTask == nil else { return }
            refreshTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(100)) }
                catch { return }
                guard !Task.isCancelled, let self, self.registration != nil else { return }
                self.refreshTask = nil
                self.onChange()
            }
        }
    }
}
