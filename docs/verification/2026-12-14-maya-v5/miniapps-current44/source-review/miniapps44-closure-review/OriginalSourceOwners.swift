import Foundation
import Combine
import OtzariaUIRouting

@MainActor
final class ReaderAnnotationMenuSource {
    private let reader: ReaderViewModel
    private let store: AnnotationStore
    private let connection: AnnotationLocalEditorConnection
    private let sourceText: String
    private let original: Annotation?
    private let observation: MaktabahNativeComponentSourceObservation
    private let lifetime: AnnotationLocalEditorLifetime
    private let storeChanges: AnyCancellable
    private let validatePresentation: () throws -> Void
    private var retirementSubscriptions: [AnyCancellable] = []
    private var consumed = false

    init(reader: ReaderViewModel, sourceText: String, existing: Annotation?,
         validatePresentation: @escaping () throws -> Void) throws {
        let store = reader.annotationStore
        let lifetime = AnnotationLocalEditorLifetime()
        // Subscribe before reading the original row. A -> B -> A publications
        // cannot restore a retained menu, even when the final values compare equal.
        let storeChanges = store.events.sink { _ in lifetime.retire() }
        let observation = MaktabahNativeComponentSourceObservation {
            _ = reader.currentBook; _ = reader.currentContentId; _ = reader.contentText
            _ = reader.currentPage; _ = reader.currentPart; _ = reader.currentDestination
            _ = reader.currentLocator; _ = reader.selectedTextVersion; _ = reader.backendSection
            _ = reader.backendRenderModel; _ = reader.currentAnnotations; _ = reader.state
            _ = TextViewState.shared.showHarakat; _ = TextViewState.shared.readerTextMode
        }
        let connection = try store.repository.captureLocalEditorConnection()
        let original: Annotation? = try connection.database.withSerializedAccess {
            try connection.lifetime.requireCurrent()
            guard let existing else { return nil }
            guard let id = existing.id,
                  let stored = try store.repository.loadAnnotationById(id) else { throw Self.stale() }
            // The original Reader may display a coordinate-only projection of a
            // Study annotation. Its durable record and all other bytes stay intact.
            var visible = existing
            visible.range = stored.range
            visible.rangeDiacritics = stored.rangeDiacritics
            guard Self.sameRecord(visible, stored) else { throw Self.stale() }
            return stored
        }
        self.reader = reader; self.store = store; self.connection = connection
        self.sourceText = sourceText; self.original = original
        self.observation = observation; self.lifetime = lifetime
        self.storeChanges = storeChanges; self.validatePresentation = validatePresentation
        try requireCurrent()
    }

    func retire() {
        lifetime.retire()
        observation.invalidate()
    }

    func retire(on name: Notification.Name, object: AnyObject) {
        let lifetime = lifetime
        retirementSubscriptions.append(
            NotificationCenter.default.publisher(for: name, object: object).sink { _ in lifetime.retire() }
        )
    }

    func perform(_ originalAction: () throws -> Void) throws {
        guard !consumed else { retire(); throw Self.stale() }
        consumed = true
        do {
            try requireCurrent()
            try connection.database.withSerializedAccess {
                // Profile disconnect uses this SAME original SQLite lock. Do
                // not hold lifetime.withCurrent across Store/observer callbacks.
                try requireCurrent()
                try originalAction()
            }
            // The original write may publish its own retirement after COMMIT.
            // Do not turn that completed original effect into a synthetic failure.
        } catch {
            retire()
            throw error
        }
    }

    private func requireCurrent() throws {
        try lifetime.requireCurrent()
        try observation.validate()
        try connection.lifetime.requireCurrent()
        guard reader.annotationStore === store,
              SourceTextIdentity.sameBytes(reader.contentText, sourceText) else { throw Self.stale() }
        try validatePresentation()
        let actual = try store.repository.captureLocalEditorConnection()
        guard actual.database === connection.database, actual.lifetime === connection.lifetime,
              actual.databaseURL == connection.databaseURL else { throw Self.stale() }
        if let original {
            guard let id = original.id, let current = try store.repository.loadAnnotationById(id),
                  Self.sameRecord(current, original) else { throw Self.stale() }
        }
        // Getters may reenter the original owners. Recheck the one-way witnesses
        // after all reads; neither a callback nor an equal final value rearms them.
        try connection.lifetime.requireCurrent()
        try observation.validate()
        try lifetime.requireCurrent()
    }

    private static func sameRecord(_ lhs: Annotation, _ rhs: Annotation) -> Bool {
        func same(_ left: String?, _ right: String?) -> Bool {
            switch (left, right) {
            case (nil, nil): return true
            case let (.some(left), .some(right)): return SourceTextIdentity.sameBytes(left, right)
            default: return false
            }
        }
        return lhs == rhs
            && same(lhs.context, rhs.context) && same(lhs.note, rhs.note)
            && same(lhs.ckRecordId, rhs.ckRecordId) && same(lhs.colorHex, rhs.colorHex)
            && same(lhs.pageArb, rhs.pageArb) && same(lhs.partArb, rhs.partArb)
            && same(lhs.backendLocator?.persistenceKey, rhs.backendLocator?.persistenceKey)
            && lhs.tags.count == rhs.tags.count
            && zip(lhs.tags, rhs.tags).allSatisfy { SourceTextIdentity.sameBytes($0.0, $0.1) }
    }

    static func stale() -> AnnotationCreationError {
        .invalidRange(location: 0, length: 0, sourceLength: 0)
    }
}

@MainActor final class MaktabahNativeComponentSourceObservation {
    nonisolated private let observation: NativeComponentSourceObservation
    private let coordinator: BackendCoordinator
    private let backend: BackendID
    private let generation: UInt64
    private let backendChanges: AnyCancellable

    init(publications: [NativeComponentSourcePublication] = [], read: @MainActor () -> Void) {
        let coordinator = BackendCoordinator.shared
        let observation = NativeComponentSourceObservation(publications: publications, read: read)
        self.coordinator = coordinator
        self.observation = observation
        backend = coordinator.activeBackendID
        generation = coordinator.generation
        backendChanges = coordinator.objectWillChange.sink { _ in
            observation.invalidate()
        }
    }

    func validate() throws {
        try observation.validate()
        guard BackendCoordinator.shared === coordinator, !coordinator.isTransitioning,
              coordinator.activeBackendID == backend, coordinator.generation == generation else {
            throw UIRouteError(.staleState, "native_component_backend_changed")
        }
    }

    /// The exact pre-await latch, including its ORIGINAL backend publisher.
    /// Returning it neither captures a new source nor grants an operation.
    nonisolated var retainedClaimObservation: NativeComponentSourceObservation { observation }
    nonisolated func invalidate() { observation.invalidate() }
}

enum AnnotationCreationError: LocalizedError, Equatable {
    case missingBook
    case invalidRange(location: Int, length: Int, sourceLength: Int)

    var errorDescription: String? {
        switch self {
        case .missingBook:
            String(localized: "No book is open for annotation.")
        case .invalidRange:
            String(localized: "The selected text is no longer available. Select it again and retry.")
        }
    }
}

extension ReaderViewModel {
    func deleteAnnotation(id: Int64) throws {
        try annotationStore.deleteAnnotation(id: id)
        loadAnnotations()
        ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
    }
}
