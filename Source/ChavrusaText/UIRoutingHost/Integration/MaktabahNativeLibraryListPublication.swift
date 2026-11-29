#if os(iOS)
import Foundation
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// Passive metadata of an ORIGINAL Library model or collection publication.
/// It owns no catalog data, query, task, navigation grant or replacement UI.
@MainActor final class MaktabahNativeLibraryListPublication {
    let query = NativeLibraryQueryPublication()
    private struct QueryBase {
        let categories: [CategoryData]
        let baseRevision: UInt64
        let rootRevision: UInt64
    }
    private var queryBase: QueryBase?

    func originalUnscopedQueryBase() -> [CategoryData]? {
        guard let original = queryBase else { return nil }
        guard query.baseRevision == original.baseRevision, query.rootRevision == original.rootRevision else {
            queryBase = nil; return nil
        }
        return original.categories
    }
    func rememberOriginalQueryBase(_ categories: [CategoryData]) throws {
        guard let base = query.baseRevision, let roots = query.rootRevision else {
            throw UIRouteError(.staleState, "native_library_query_base_revision_unavailable")
        }
        queryBase = QueryBase(categories: categories, baseRevision: base, rootRevision: roots)
    }
    func originalBaseWillPublish(_ categories: [CategoryData]) {
        queryBase = nil
        query.baseWillSet(categories.map(ObjectIdentifier.init))
    }
    func originalBaseDidPublish(_ categories: [CategoryData]) {
        query.baseDidSet(categories.map(ObjectIdentifier.init))
    }
    func originalRootsWillPublish() {
        queryBase = nil
        query.rootsWillSet()
    }

    @MainActor final class Witness {
        nonisolated let invalidation: NativeComponentSourceObservation
        private weak var owner: MaktabahNativeLibraryListPublication?
        private let revision: UInt64
        fileprivate init(owner: MaktabahNativeLibraryListPublication, revision: UInt64) {
            invalidation = NativeComponentSourceObservation(read: {})
            self.owner = owner; self.revision = revision
        }
        func validate() throws {
            try invalidation.validate()
            guard let owner, owner.revision == revision, !owner.searchPending else {
                throw UIRouteError(.staleState, "native_library_publication_changed")
            }
        }
    }

    /// A separate, one-way source witness for the original Book Info handoff.
    /// The original reveal Witness is never reused or rearmed after coverage.
    @MainActor final class BookWitness {
        nonisolated let invalidation: NativeComponentSourceObservation
        private weak var owner: MaktabahNativeLibraryListPublication?
        fileprivate init(owner: MaktabahNativeLibraryListPublication) {
            invalidation = NativeComponentSourceObservation(read: {})
            self.owner = owner
        }
        func validate() throws {
            try invalidation.validate()
            guard let owner, owner.revision != nil, !owner.searchPending else {
                throw UIRouteError(.staleState, "native_library_book_source_changed")
            }
        }
        func retire() { invalidation.invalidate() }
    }

    /// This stamp describes the exact ORIGINAL array supplied to applyCategories.
    /// It is not a fresh source capture or permission to navigate that array.
    @MainActor final class CategoriesStamp {
        private weak var owner: MaktabahNativeLibraryListPublication?
        private let revision: UInt64
        private let roots: [ObjectIdentifier]
        fileprivate init(owner: MaktabahNativeLibraryListPublication, revision: UInt64,
                         categories: [CategoryData]) {
            self.owner = owner; self.revision = revision
            roots = categories.map(ObjectIdentifier.init)
        }
        func isCurrent(in publication: MaktabahNativeLibraryListPublication,
                       categories: [CategoryData]) -> Bool {
            owner === publication && publication.categoriesRevision == revision
                && categories.map(ObjectIdentifier.init) == roots
        }
        fileprivate var isCurrent: Bool { owner?.categoriesRevision == revision }
    }

    @MainActor final class SnapshotApplication {
        fileprivate let id = UUID()
        fileprivate let stamp: CategoriesStamp?
        fileprivate init(stamp: CategoriesStamp?) { self.stamp = stamp }
    }
    private final class WeakWitness {
        weak var value: Witness?
        init(_ value: Witness) { self.value = value }
    }
    private final class WeakBookWitness {
        weak var value: BookWitness?
        init(_ value: BookWitness) { self.value = value }
    }

    private(set) var revision: UInt64? = 0
    private(set) var categoriesRevision: UInt64? = 0
    private var witnesses: [WeakWitness] = []
    private var bookWitnesses: [WeakBookWitness] = []
    private var search: UUID?
    private var applyingSnapshot: SnapshotApplication?
    private var appliedStamp: CategoriesStamp?
    var searchPending: Bool { search != nil }

    /// Invokes only fixed one-way latches BEFORE the original setter continues.
    /// Equal publication, ABA and overflow can never revive an old witness.
    func willPublish() {
        retireBookSources()
        publishOriginalRevealWitnesses()
    }

    /// This body is the unchanged original reveal publication. Every existing
    /// publication and every real disappearance executes it exactly once.
    private func publishOriginalRevealWitnesses() {
        let original = witnesses
        witnesses.removeAll(keepingCapacity: true)
        for entry in original { entry.value?.invalidation.invalidate() }
        Self.advance(&revision)
    }

    /// Actual controller provenance only. The old reveal publication happens
    /// before any permit callback, even when that callback refuses or throws.
    /// The retained BookWitness is kept alive conditionally; it is never closed
    /// and then revived, and a nested ordinary publication still closes it.
    func originalViewWillDisappear(controller: iOSLibraryViewController, owner: UUID?,
                                   coverage: MaktabahNativeOriginalBookInformationCoverage?) {
        if let owner { controller.nativeRoutingQueryBinding?.originalModalWillChange(owner: owner) }
        publishOriginalRevealWitnesses()
        guard controller.libraryNativePublication === self else {
            retireBookSources(); coverage?.retire(); return
        }
        let candidate = coverage?.bookWitness(controller: controller, owner: owner)
        retireBookSources(except: candidate)
        guard let candidate, let coverage else { coverage?.retire(); return }
        do {
            try candidate.validate()
            try coverage.consume(controller: controller, owner: owner)
            try candidate.validate()
        } catch {
            candidate.retire()
            coverage.retire()
        }
    }

    /// A competing canonical Library reveal changes selection/expansion even
    /// though its existing precise reveal owns those original collection writes.
    /// Do not change the original reveal counter or its own witness allowance.
    func originalBookSourceWillChange() { retireBookSources() }

    private func retireBookSources(except retained: BookWitness? = nil) {
        let original = bookWitnesses
        bookWitnesses = original.filter { $0.value != nil && $0.value === retained }
        for entry in original where entry.value !== retained { entry.value?.retire() }
    }

    func captureBookInformationSource() throws -> BookWitness {
        guard revision != nil, !searchPending else {
            throw UIRouteError(.unavailable, "native_library_book_source_not_settled")
        }
        bookWitnesses.removeAll { $0.value == nil }
        guard bookWitnesses.count < 64 else {
            throw UIRouteError(.unavailable, "native_library_book_observation_busy")
        }
        let witness = BookWitness(owner: self)
        bookWitnesses.append(WeakBookWitness(witness))
        try witness.validate()
        return witness
    }

    func categoriesWillPublish() {
        query.categoriesWillPublish()
        willPublish()
        Self.advance(&categoriesRevision)
    }

    func beginOriginalSearch() -> UUID {
        willPublish()
        let token = UUID(); search = token
        query.searchStarted(token)
        return token
    }

    func finishOriginalSearch(_ token: UUID) {
        guard search == token else { return }
        willPublish(); search = nil
        query.searchFinished(token)
    }

    func categoriesStamp(_ categories: [CategoryData]) -> CategoriesStamp? {
        guard let categoriesRevision else { return nil }
        return CategoriesStamp(owner: self, revision: categoriesRevision, categories: categories)
    }

    func beginSnapshot(_ stamp: CategoriesStamp?) -> SnapshotApplication {
        willPublish()
        let application = SnapshotApplication(stamp: stamp)
        applyingSnapshot = application; appliedStamp = nil
        return application
    }

    /// Only the SAME original apply completion may qualify its own source.
    /// The caller still executes its original sync/notification for stale applies.
    func snapshotDidApply(_ application: SnapshotApplication) {
        guard applyingSnapshot === application, revision != nil,
              let stamp = application.stamp, stamp.isCurrent else { return }
        applyingSnapshot = nil; appliedStamp = stamp
    }

    func hasApplied(_ model: MaktabahNativeLibraryListPublication,
                    categories: [CategoryData]) -> Bool {
        applyingSnapshot == nil && appliedStamp?.isCurrent(in: model, categories: categories) == true
    }

    func retireSnapshot() {
        willPublish(); applyingSnapshot = nil; appliedStamp = nil
    }

    func capture() throws -> Witness {
        guard let revision, !searchPending else {
            throw UIRouteError(.unavailable, "native_library_source_not_settled")
        }
        witnesses.removeAll { $0.value == nil }
        guard witnesses.count < 64 else {
            throw UIRouteError(.unavailable, "native_library_observation_busy")
        }
        let witness = Witness(owner: self, revision: revision)
        witnesses.append(WeakWitness(witness))
        try witness.validate()
        return witness
    }

    private static func advance(_ revision: inout UInt64?) {
        guard let current = revision else { return }
        revision = current == .max ? nil : current + 1
    }
}

/// One exact expansion inside the already-admitted, synchronous original row
/// reveal. The controller creates it only after validating the retained row.
/// Its callback is the SAME retained validator, not executable public input.
@MainActor final class MaktabahNativeLibraryExpansionPermit {
    private let controller: ObjectIdentifier
    private let item: LibraryTreeItemIdentifier
    private let validateSource: @MainActor () throws -> Void
    private var consumed = false
    private var retired = false

    init(controller: iOSHierarchicalCollectionViewController, item: LibraryTreeItemIdentifier,
         validate: @escaping @MainActor () throws -> Void) {
        self.controller = ObjectIdentifier(controller); self.item = item; validateSource = validate
    }

    func consume(controller: iOSHierarchicalCollectionViewController,
                 item: LibraryTreeItemIdentifier) throws {
        guard !consumed, !retired, self.controller == ObjectIdentifier(controller), self.item == item else {
            retired = true
            throw UIRouteError(.staleState, "native_library_expansion_reused")
        }
        consumed = true
        try validate()
    }

    func validate() throws {
        guard consumed, !retired else {
            throw UIRouteError(.staleState, "native_library_expansion_retired")
        }
        do {
            try validateSource()
            guard consumed, !retired else {
                throw UIRouteError(.staleState, "native_library_expansion_retired")
            }
        } catch { retired = true; throw error }
    }

    func retire() { retired = true }
}
#endif
