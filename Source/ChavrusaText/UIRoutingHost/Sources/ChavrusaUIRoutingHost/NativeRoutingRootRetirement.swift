import Foundation
import Observation

/// Retirement belongs to the original window, beyond any one SwiftUI root or
/// chat instance. This joins host-owned work; it issues no session or authority.
@MainActor @Observable
public final class NativeRoutingRootRetirement<Owner: AnyObject> {
    public struct Request: Hashable, Sendable {
        fileprivate let id = UUID()
    }
    public enum Failure: Error { case superseded, reentrantReplacement, alreadyMounted }

    public private(set) var owner: Owner?
    private var requested: Request?
    private var installed: Request?
    @ObservationIgnored private var closeOwner: (@MainActor () -> Task<Void, any Error>)?
    @ObservationIgnored private var predecessor: Task<Void, any Error>?
    @ObservationIgnored private var changing = false

    public init() {}

    /// Revoke synchronously, before scheduling any successor factory. An
    /// already failed predecessor remains in the chain for every new request.
    public func replace(after priorRoot: Task<Void, any Error>? = nil) throws -> Request {
        guard !changing else { throw Failure.reentrantReplacement }
        changing = true
        defer { changing = false }
        requested = nil; installed = nil; owner = nil
        let close = closeOwner
        closeOwner = nil
        if let priorRoot { retain(priorRoot) }
        if let close { retain(close()) }
        let request = Request()
        requested = request
        return request
    }

    public func validate(_ request: Request) throws {
        guard requested == request, !changing else { throw Failure.superseded }
    }

    public func isCurrent(_ request: Request) -> Bool {
        requested == request && installed == request && owner != nil && !changing
    }

    /// The real root supplies its original synchronous constructor. Keeping
    /// construction here prevents a caller from creating authority before the
    /// predecessor succeeds. A reentrant source change retires a late result.
    public func mount(_ request: Request,
        makeOwner: @MainActor () throws -> Owner,
        retireOwner: @escaping @MainActor (Owner) -> Task<Void, any Error>) async throws -> Owner {
        let prior = predecessor
        try await prior?.value
        try Task.checkCancellation()
        try validate(request)
        guard installed == nil, closeOwner == nil else { throw Failure.alreadyMounted }
        let candidate = try makeOwner()
        do {
            try Task.checkCancellation()
            try validate(request)
            guard installed == nil, closeOwner == nil else { throw Failure.alreadyMounted }
        } catch {
            retain(retireOwner(candidate))
            throw error
        }
        closeOwner = { retireOwner(candidate) }
        installed = request
        owner = candidate
        return candidate
    }

    /// A detached older root cannot close a newer root in the same window.
    /// Returning nil means this request owns no current or retiring authority.
    @discardableResult
    public func retire(_ request: Request) -> Task<Void, any Error>? {
        guard requested == request, !changing else { return nil }
        changing = true
        defer { changing = false }
        requested = nil; installed = nil; owner = nil
        let close = closeOwner
        closeOwner = nil
        if let close { retain(close()) }
        return predecessor
    }

    private func retain(_ closing: Task<Void, any Error>) {
        let prior = predecessor
        // Join all already-issued work even if an earlier drain failed. Keep
        // the first actual failure; cancellation of a waiter cannot erase it.
        predecessor = Task { @MainActor in
            var failure: (any Error)?
            do { try await prior?.value } catch { failure = error }
            do { try await closing.value } catch { failure = failure ?? error }
            if let failure { throw failure }
        }
    }
}

/// Exact original window objects are weak keys. A replacement root reuses that
/// window's barrier; unrelated windows never share a predecessor or factory.
@MainActor
public final class NativeRoutingRootRetirements<Owner: AnyObject> {
    @MainActor private final class Entry {
        weak var originalWindow: AnyObject?
        let retirement = NativeRoutingRootRetirement<Owner>()
        init(_ originalWindow: AnyObject) { self.originalWindow = originalWindow }
    }
    private var entries: [ObjectIdentifier: Entry] = [:]

    public init() {}

    public func owner(for originalWindow: AnyObject) -> NativeRoutingRootRetirement<Owner> {
        entries = entries.filter { $0.value.originalWindow != nil }
        let key = ObjectIdentifier(originalWindow)
        if let entry = entries[key], entry.originalWindow === originalWindow { return entry.retirement }
        let entry = Entry(originalWindow)
        entries[key] = entry
        return entry.retirement
    }
}
