import Foundation

/// Private identity for an original text RPC. It is not an action capability,
/// catalog lookup or reader state, and cannot admit a new provider operation.
struct SefariaOriginalTextReadIdentity: Codable, Sendable, Equatable {
    static let expectedContract = "maktabah.original-text-read.v1"
    static let expectedBackend = "sefariaEmbedded"

    let contract: String
    let backendID: String
    let requestID: String
    let sessionGeneration: UInt64

    init(requestID: String, generation: UInt64) {
        contract = Self.expectedContract
        backendID = Self.expectedBackend
        self.requestID = requestID
        sessionGeneration = generation
    }

    static func decode(_ jsonString: String) -> Self? {
        guard jsonString.utf8.count <= 1_024,
              let data = jsonString.data(using: .utf8),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              value.contract == expectedContract, value.backendID == expectedBackend,
              !value.requestID.isEmpty, value.requestID.utf8.count <= 128,
              value.sessionGeneration > 0,
              value.sessionGeneration <= 9_007_199_254_740_991 else { return nil }
        return value
    }
}

struct SefariaOriginalTextReadCancellation: Encodable, Sendable {
    let control = "maktabah.cancel-original-text-read.v1"
    let identity: SefariaOriginalTextReadIdentity
}

/// Revoked synchronously by the caller's cancellation handler, even while the
/// RPC actor has not yet processed its queued cleanup. One lease belongs to one
/// original invocation and cannot be rearmed or rebound to another generation.
final class SefariaOriginalTextReadLease: @unchecked Sendable {
    let identity: SefariaOriginalTextReadIdentity
    private let lock = NSLock()
    private var revoked = false

    init(identity: SefariaOriginalTextReadIdentity) { self.identity = identity }

    var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !revoked
    }

    func revoke() {
        lock.lock()
        defer { lock.unlock() }
        revoked = true
    }
}

/// The original RPC actor owns insertion/removal. Its native module can perform
/// this short, synchronous check on the JavaScript thread without an actor hop.
/// Entries live only as long as their original native in-flight request.
/// No retained tombstones or replacement engine state are needed.
final class SefariaOriginalTextReadAuthority: @unchecked Sendable {
    private let lock = NSLock()
    private var active: [String: SefariaOriginalTextReadLease] = [:]

    func register(_ lease: SefariaOriginalTextReadLease) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard lease.isActive, active[lease.identity.requestID] == nil else { return false }
        active[lease.identity.requestID] = lease
        return true
    }

    func revoke(_ lease: SefariaOriginalTextReadLease) {
        lock.lock()
        if active[lease.identity.requestID] === lease {
            active.removeValue(forKey: lease.identity.requestID)
        }
        lock.unlock()
        lease.revoke()
    }

    func contains(_ identity: SefariaOriginalTextReadIdentity) -> Bool {
        lock.lock()
        let lease = active[identity.requestID]
        lock.unlock()
        return lease?.identity == identity && lease?.isActive == true
    }
}
