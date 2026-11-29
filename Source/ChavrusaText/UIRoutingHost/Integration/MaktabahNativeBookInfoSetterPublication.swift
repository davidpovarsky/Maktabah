#if os(iOS)
import Foundation
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// Passive ownership of the ORIGINAL selectedBookForInfo property. The root
/// owner retains Library, backend, window, scene and admission independently.
/// This class cannot discover a book, create a sheet or issue an effect grant.
@MainActor final class MaktabahNativeBookInfoSetterPublication {
    let publication = NativeComponentSourcePublication()
    private(set) var revision: UInt64? = 0
    private weak var retained: Retained?
    private var capturing = false

    @MainActor final class Retained {
        fileprivate enum Phase {
            case captured, authorizing, armed, publishing, setterCompleted, applied, retired
        }
        let requestID: UUID
        private weak var owner: MaktabahNativeBookInfoSetterPublication?
        private weak var manager: iOSNavigationManager?
        fileprivate let book: BooksData
        fileprivate let initialRevision: UInt64
        fileprivate var phase = Phase.captured
        private var checking = false

        fileprivate init(owner: MaktabahNativeBookInfoSetterPublication,
                         manager: iOSNavigationManager, book: BooksData,
                         requestID: UUID, revision: UInt64) {
            self.owner = owner; self.manager = manager; self.book = book
            self.requestID = requestID; initialRevision = revision
        }

        /// A readonly source facet. No callback here authorizes or repeats the
        /// setter. In-flight will/did callbacks are not a completed operation.
        var isApplied: Bool {
            guard phase == .applied else { return false }
            return (try? validate()) != nil
        }

        func validate() throws {
            guard !checking else { throw Self.stale() }
            checking = true; defer { checking = false }
            switch phase {
            case .captured, .authorizing:
                try requireSnapshot(phase: phase, presented: false)
            case .applied:
                try requireSnapshot(phase: .applied, presented: true)
            case .armed, .publishing, .setterCompleted, .retired:
                throw Self.stale()
            }
        }

        /// Called only inside the existing synchronous canonical apply. Claim
        /// BEFORE any live callback, but arm the setter allowance only AFTER
        /// every pre-write callback and original getter has been revalidated.
        func apply(validate: @MainActor () throws -> Void) throws {
            guard phase == .captured, !checking else { throw Self.stale() }
            phase = .authorizing
            do {
                try self.validate()
                try validate()
                try self.validate()
                guard let manager, let owner,
                      manager.nativeBookInfoSetterPublication === owner,
                      owner.retained === self, phase == .authorizing else { throw Self.stale() }
                // No supplied writer, await, second setter, or alternate UI.
                // An ordinary write from validate() above is always unowned.
                phase = .armed
                manager.selectedBookForInfo = book
                try requireSnapshot(phase: .setterCompleted, presented: true)
                // A nested setter cannot lend its didSet to this operation:
                // applied becomes visible only after OUR fixed call returned.
                phase = .applied
                try validate()
                try self.validate()
            } catch {
                retire()
                throw error
            }
        }

        func retire() {
            phase = .retired
            if owner?.retained === self { owner?.retained = nil }
        }

        fileprivate func willSet(_ value: BooksData?) {
            guard phase == .armed, value === book,
                  let owner, owner.retained === self,
                  owner.revision == initialRevision else {
                retire(); return
            }
            // Consumed before the fixed foreign-source publication. All
            // nested/equal/second setters now retire this exact source.
            phase = .publishing
        }

        fileprivate func didSet(_ value: BooksData?) {
            guard phase == .publishing, value === book else { retire(); return }
            do {
                try requireSnapshot(phase: .publishing, presented: true)
                phase = .setterCompleted
            } catch { retire() }
        }

        private func requireSnapshot(phase expectedPhase: Phase, presented: Bool) throws {
            guard let owner, let manager, owner.retained === self,
                  phase == expectedPhase, initialRevision < .max,
                  manager.nativeBookInfoSetterPublication === owner else { throw Self.stale() }
            let expectedRevision = presented ? initialRevision + 1 : initialRevision
            guard owner.revision == expectedRevision else { throw Self.stale() }
            let actual = manager.selectedBookForInfo
            // Original getters can reenter. Never accept their returned value
            // without rechecking the exact registration/phase/revision afterward.
            guard owner.retained === self, self.owner === owner, self.manager === manager,
                  manager.nativeBookInfoSetterPublication === owner,
                  phase == expectedPhase, owner.revision == expectedRevision,
                  presented ? actual === book : actual == nil else { throw Self.stale() }
        }

        fileprivate static func stale() -> UIRouteError {
            UIRouteError(.staleState, "native_book_info_original_setter_changed")
        }
    }

    /// Retained before the first foreground/Core await. Registration precedes
    /// the first original property read, so a getter cannot hide an ABA write.
    func retainEmpty(manager: iOSNavigationManager, book: BooksData,
                     requestID: UUID) throws -> Retained {
        guard !capturing, retained == nil, let revision, revision < .max,
              manager.nativeBookInfoSetterPublication === self else { throw Retained.stale() }
        capturing = true; defer { capturing = false }
        let source = Retained(owner: self, manager: manager, book: book,
                              requestID: requestID, revision: revision)
        retained = source
        do {
            try source.validate()
            guard retained === source, self.revision == revision else { throw Retained.stale() }
            return source
        } catch { source.retire(); throw error }
    }

    /// Metadata cannot suppress an ordinary original setter. The closed
    /// publisher invokes no user callback and never rearms a source latch.
    func originalWillSet(_ value: BooksData?) {
        retained?.willSet(value)
        publication.invalidateRetainedSources()
        guard let revision, revision < .max else {
            self.revision = nil
            retained?.retire()
            return
        }
        self.revision = revision + 1
    }

    func originalDidSet(_ value: BooksData?) {
        retained?.didSet(value)
    }
}
#endif
