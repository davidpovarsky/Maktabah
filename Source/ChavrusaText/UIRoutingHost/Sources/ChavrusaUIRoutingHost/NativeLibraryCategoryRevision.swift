import Foundation
import Synchronization

/// Passive publication state of ORIGINAL category children. The original
/// background setter is bracketed; no actor, callback or replacement data is
/// introduced. A reader cannot accept an in-progress, equal or ABA write.
public final class NativeLibraryCategoryRevision: Sendable {
    private struct State: Sendable {
        var revision: UInt64? = 0
        var writing: UInt64 = 0
    }
    private let state = Mutex(State())
    public init() {}
    public var revision: UInt64? {
        state.withLock { $0.writing == 0 ? $0.revision : nil }
    }
    public func willPublish() {
        state.withLock { value in
            guard let current = value.revision, current < .max, value.writing < .max else {
                value.revision = nil; return
            }
            value.revision = current + 1
            value.writing += 1
        }
    }
    public func didPublish() {
        state.withLock { value in
            guard value.revision != nil, value.writing > 0 else {
                value.revision = nil; return
            }
            value.writing -= 1
        }
    }
}
