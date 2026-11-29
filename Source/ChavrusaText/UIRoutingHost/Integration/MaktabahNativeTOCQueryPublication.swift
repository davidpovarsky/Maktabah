#if os(iOS)
import Foundation
import OtzariaUIRouting

/// Fresh implementation from current originals. This metadata never changes an
/// original value, grants a route, replaces a field, resets a latch or renews time.
@MainActor
final class MaktabahNativeTOCQueryPublication {
    enum Value: Equatable {
        case page(Int)
        case query(String)

        static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case let (.page(a), .page(b)): return a == b
            case let (.query(a), .query(b)): return a.utf8.elementsEqual(b.utf8)
            default: return false
            }
        }
    }

    @MainActor
    final class Witness {
        fileprivate weak var publication: MaktabahNativeTOCQueryPublication?
        fileprivate var expectedRevision: UInt64
        fileprivate var valid = true

        fileprivate init(publication: MaktabahNativeTOCQueryPublication, revision: UInt64) {
            self.publication = publication
            expectedRevision = revision
        }

        func validate() throws {
            guard valid, let publication, publication.revision == expectedRevision,
                  publication.writingDepth == 0 else {
                valid = false
                throw UIRouteError(.staleState, "native_toc_query_publication_changed")
            }
        }

        func retire() { valid = false }
    }

    /// An allowance for exactly one ORIGINAL willSet/didSet pair. It is
    /// presentation metadata. Only the canonical caller may arm it around the
    /// already-authorized original operation; it cannot execute that operation.
    @MainActor
    final class Permit {
        fileprivate enum Phase: Equatable { case reserved, armed, publishing, published, completed, retired }
        fileprivate weak var publication: MaktabahNativeTOCQueryPublication?
        fileprivate weak var witness: Witness?
        fileprivate let before: UInt64
        fileprivate let after: UInt64
        fileprivate let expected: Value
        fileprivate var phase = Phase.reserved

        fileprivate init(publication: MaktabahNativeTOCQueryPublication, witness: Witness,
                         before: UInt64, expected: Value) {
            self.publication = publication; self.witness = witness
            self.before = before; after = before + 1; self.expected = expected
        }
    }

    private struct WeakWitness { weak var value: Witness? }
    private(set) var revision: UInt64? = 0
    private var witnesses: [WeakWitness] = []
    private var writingDepth = 0
    private var permit: Permit?

    func capture() throws -> Witness {
        guard let revision, writingDepth == 0 else {
            throw UIRouteError(.unavailable, "native_toc_query_publication_in_progress")
        }
        witnesses.removeAll { $0.value == nil }
        guard witnesses.count < 64 else {
            throw UIRouteError(.unavailable, "native_toc_query_observation_busy")
        }
        let witness = Witness(publication: self, revision: revision)
        witnesses.append(.init(value: witness))
        return witness
    }

    func reserve(_ witness: Witness, expected: Value) throws -> Permit {
        if permit != nil {
            invalidate()
            throw UIRouteError(.staleState, "native_toc_query_publication_reentered")
        }
        try witness.validate()
        guard witness.publication === self, let revision, revision < UInt64.max else {
            witness.retire()
            throw UIRouteError(.staleState, "native_toc_query_publication_exhausted")
        }
        let next = Permit(publication: self, witness: witness, before: revision, expected: expected)
        permit = next
        return next
    }

    func arm(_ value: Permit) throws {
        guard permit === value, value.publication === self, value.phase == .reserved,
              revision == value.before, writingDepth == 0,
              let witness = value.witness, witness.valid,
              witness.publication === self, witness.expectedRevision == value.before else {
            value.witness?.retire()
            close(value)
            throw UIRouteError(.staleState, "native_toc_query_publication_permit_changed")
        }
        // No getter, callback or validation may be inserted between this arm
        // and the fixed ORIGINAL operation supplied by the canonical caller.
        value.phase = .armed
    }

    func complete(_ value: Permit, actual: Value) throws {
        guard permit === value, value.phase == .published,
              value.publication === self, value.expected == actual,
              revision == value.after, writingDepth == 0,
              let witness = value.witness, witness.valid,
              witness.publication === self, witness.expectedRevision == value.after else {
            value.witness?.retire()
            close(value)
            throw UIRouteError(.staleState, "native_toc_query_original_write_not_observed")
        }
        value.phase = .completed
        permit = nil
    }

    func close(_ value: Permit) {
        guard value.phase != .completed else { return }
        value.phase = .retired
        value.witness?.retire()
        if permit === value { permit = nil }
    }

    /// Called BEFORE every original setter, including equal assignments.
    /// Ordinary UI always continues regardless of this metadata's outcome.
    func willPublish(_ value: Value) {
        let before = revision
        let owned = permit
        let allowed = writingDepth == 0 && owned?.phase == .armed
            && owned?.publication === self && owned?.expected == value
            && owned?.before == before && owned?.witness?.valid == true
            && owned?.witness?.publication === self
            && owned?.witness?.expectedRevision == before
        if allowed { owned?.phase = .publishing } // consume BEFORE any latch retirement
        else if let owned { close(owned) }

        if let before { revision = before == .max ? nil : before + 1 }
        if writingDepth < 64 { writingDepth += 1 }
        else { revision = nil }
        let original = witnesses
        witnesses.removeAll { $0.value == nil }
        for entry in original {
            guard let witness = entry.value else { continue }
            if !allowed || revision == nil || witness !== owned?.witness { witness.retire() }
        }
        if revision == nil, let owned { close(owned) }
    }

    /// Called immediately AFTER the same original setter returns. A nested
    /// write or validation cannot be undone by the outer setter's didSet.
    func didPublish(_ value: Value) {
        guard writingDepth > 0 else { invalidate(); return }
        defer { writingDepth -= 1 }
        guard let owned = permit else { return }
        guard writingDepth == 1, owned.phase == .publishing,
              owned.expected == value, revision == owned.after,
              let witness = owned.witness, witness.valid,
              witness.publication === self, witness.expectedRevision == owned.before else {
            close(owned)
            return
        }
        witness.expectedRevision = owned.after
        owned.phase = .published
    }

    /// ORIGINAL lifetime removal/replacement or an invalid callback closes all
    /// retained proofs. Geometry/body evaluation does not call this method.
    func invalidate() {
        if let revision { self.revision = revision == .max ? nil : revision + 1 }
        if let permit { close(permit) }
        let original = witnesses
        witnesses.removeAll(keepingCapacity: true)
        for entry in original { entry.value?.retire() }
    }
}

/// One exact *invocation* of the original Phone Pending.validate callback.
/// It can contain sequential read-only readiness reads. Nested reads, nested
/// invocations, preparation reentry, or any failed callback permanently poison
/// the lease even when the caller catches that error.
@MainActor
final class MaktabahNativeTOCQueryParentReadLease {
    private enum Phase: Equatable { case fresh, preparing, prepared, invoking, consumed, retired }
    private var phase = Phase.fresh
    private var reading = false
    private var proof: (@MainActor () throws -> Void)?
    private let sameSource: @MainActor () -> Bool

    init(sameSource: @escaping @MainActor () -> Bool) { self.sameSource = sameSource }

    var isPrepared: Bool { phase == .prepared }
    var isConsumed: Bool { phase == .consumed }
    var isRetired: Bool { phase == .retired }
    var invocationIsActive: Bool { phase == .invoking }

    func prepare(capture: @MainActor () throws -> (@MainActor () throws -> Void)) throws {
        guard phase == .fresh, !reading else { try reject() }
        phase = .preparing
        do {
            guard sameSource(), phase == .preparing else { try reject() }
            let captured = try capture()
            guard phase == .preparing, sameSource(), phase == .preparing else { try reject() }
            proof = captured
            phase = .prepared
        } catch { retire(); throw error }
    }

    func withFirstInvocation<T>(_ operation: @MainActor () throws -> T) throws -> T {
        guard phase == .prepared, !reading else { try reject() }
        phase = .invoking // consumed before the original admission callback
        do {
            guard sameSource(), phase == .invoking else { try reject() }
            let result = try operation()
            guard phase == .invoking, !reading, sameSource(), phase == .invoking else { try reject() }
            phase = .consumed
            proof = nil
            return result
        } catch { retire(); throw error }
    }

    func read() throws {
        guard phase == .invoking, !reading, let proof else { try reject() }
        reading = true
        defer { reading = false }
        do {
            guard sameSource(), phase == .invoking else { try reject() }
            try proof()
            guard phase == .invoking, sameSource(), phase == .invoking else { try reject() }
        } catch { retire(); throw error }
    }

    func retire() { phase = .retired; proof = nil }

    private func reject() throws -> Never {
        retire()
        throw UIRouteError(.staleState, "native_toc_query_parent_read_lease_changed")
    }
}
#endif
