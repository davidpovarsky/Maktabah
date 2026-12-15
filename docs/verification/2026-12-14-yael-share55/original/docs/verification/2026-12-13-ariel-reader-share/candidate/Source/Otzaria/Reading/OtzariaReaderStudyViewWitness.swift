#if os(iOS) && !MAKTABAH_EXTENSION
import Foundation
import Combine

/// The original menu's read lifetime, independent of AnnotationDB. Only the
/// original UIKit producer binds a view to this pre-getter Reader observation.
/// This is not a wire value, content-rights grant or native-routing authority.
@MainActor
final class OtzariaReaderStudyViewWitness {
    enum WitnessError: Error { case stale, busy, invalidSelection }
    private enum Phase: Equatable { case observing, binding, ready, reading, performing, consumed, invalid }

    private let reader: ReaderViewModel
    private let book: BooksData
    private let bookLocatorKey: String?
    private let sourceText: String
    private let token: ReaderContentRequestToken?
    private let initialContent: ReaderInitialContentSourceObservation
    private let publication: MaktabahNativeComponentSourceObservation
    private let lifetime = AnnotationLocalEditorLifetime()
    private var phase = Phase.observing
    private var menuLifetime: AnnotationLocalEditorLifetime?
    private var sourceRange: NSRange?
    private var validatePresentation: (() throws -> Void)?
    private var retirementSubscriptions: [AnyCancellable] = []
    private var originalReadObservations: [MaktabahNativeComponentSourceObservation] = []
    private var studyCapture: OtzariaReaderStudyCapture?

    /// Call before the menu's original mapping/reference/presentation getters.
    /// No text, range, currentness Boolean or decoded observation is accepted.
    static func observePublishedReader(_ reader: ReaderViewModel) throws -> OtzariaReaderStudyViewWitness {
        try OtzariaReaderStudyViewWitness(reader: reader)
    }

    /// Book identity data only. fetchBookInfo may replace the Reader's cache
    /// object without replacing the tab's original book object. Each owner must
    /// still retain and validate its own object/lifetime after this comparison.
    static func sameBookIdentity(_ lhs: BooksData, _ rhs: BooksData) -> Bool {
        guard lhs.id == rhs.id else { return false }
        switch (lhs.backendLocator, rhs.backendLocator) {
        case (nil, nil): return true
        case let (lhs?, rhs?):
            return lhs.backend == rhs.backend && sameBytes(lhs.workKey, rhs.workKey)
        default: return false
        }
    }

    private init(reader: ReaderViewModel) throws {
        let publication = MaktabahNativeComponentSourceObservation {
            _ = reader.currentBook; _ = reader.currentContentId; _ = reader.contentText
            _ = reader.currentPage; _ = reader.currentPart; _ = reader.currentDestination
            _ = reader.currentLocator; _ = reader.selectedTextVersion; _ = reader.loadedBackendTextVersion
            _ = reader.backendSection; _ = reader.backendRenderModel; _ = reader.state
            _ = TextViewState.shared.showHarakat; _ = TextViewState.shared.readerTextMode
        }
        guard let initial = reader.contentLoadCoordinator.initialContentSourceObservation(),
              initial.pendingRequestID == nil, initial.isCurrent,
              let book = reader.currentBook else { throw WitnessError.stale }
        self.reader = reader; self.book = book
        self.publication = publication; initialContent = initial
        bookLocatorKey = book.backendLocator?.persistenceKey
        sourceText = reader.contentText
        token = reader.contentLoadCoordinator.currentRequestToken()
        try requirePublication(during: .observing)
    }

    /// The original UIKit producer installs its scene/window notifications
    /// before any mapping or presentation getter. Binding never refreshes them.
    func observeRetirement(on name: Notification.Name, object: AnyObject) throws {
        guard phase == .observing else { throw WitnessError.stale }
        try requirePublication(during: .observing)
        let ownLifetime = lifetime
        retirementSubscriptions.append(NotificationCenter.default.publisher(for: name, object: object)
            .sink { _ in ownLifetime.retire() })
    }

    /// Bind once from the ORIGINAL UIKit menu after its original range mapper.
    /// The factory must retain its original window/session/renderer, not look up
    /// replacements. Notifications are subscribed before that factory executes.
    func bindOriginalView(
        sourceText mappedSource: String,
        sourceRange: NSRange,
        menuLifetime: AnnotationLocalEditorLifetime,
        retirements: [(Notification.Name, AnyObject)],
        capturePresentation: () throws -> (() throws -> Void)
    ) throws {
        guard phase == .observing else { throw WitnessError.stale }
        phase = .binding
        do {
            try requirePublication(during: .binding)
            guard Self.sameBytes(sourceText, mappedSource),
                  Self.validSelection(sourceRange, in: sourceText) else { throw WitnessError.invalidSelection }
            self.menuLifetime = menuLifetime; self.sourceRange = sourceRange
            let ownLifetime = lifetime
            for (name, object) in retirements {
                retirementSubscriptions.append(NotificationCenter.default.publisher(for: name, object: object)
                    .sink { _ in ownLifetime.retire() })
            }
            try menuLifetime.requireCurrent()
            validatePresentation = try capturePresentation()
            try requireCurrent(during: .binding)
            phase = .ready
        } catch {
            retire()
            throw error
        }
    }

    /// Read an original reference or prepare a presentation without consuming
    /// the interaction. Callbacks cannot reenter or steal another in-flight read.
    func read<Value>(_ originalGetter: () throws -> Value) throws -> Value {
        try begin(.reading)
        do {
            try requireCurrent(during: .reading)
            // Retain the original getter's observable dependencies too (for
            // example the TOC used by getShareReference). Later equal values
            // must not refresh the already captured citation's publication.
            var result: Result<Value, Error>?
            let originalRead = MaktabahNativeComponentSourceObservation {
                result = Result { try originalGetter() }
            }
            originalReadObservations.append(originalRead)
            guard let result else { throw WitnessError.stale }
            let value = try result.get()
            try requireCurrent(during: .reading)
            phase = .ready
            return value
        } catch {
            retire()
            throw error
        }
    }

    /// The caller prepares all UIKit values first. This final synchronous gate
    /// is immediately followed by the original present call, without an await,
    /// SQLite lock or another owner lookup. Presentation may retire the menu.
    func perform(_ originalAction: () throws -> Void) throws {
        try begin(.performing)
        do {
            try requireCurrent(during: .performing)
            phase = .consumed
            try originalAction()
            // Do not reject an effect which legitimately retired its own menu.
        } catch {
            retire()
            throw error
        }
    }

    /// Optional Otzaria adapter. Ordinary Share remains available to the other
    /// backends and never calls this Otzaria-only managed-source capture.
    /// Every suspension retains the SAME view/menu/session and source witness.
    func revalidatedStudySnapshot() async throws -> OtzariaReaderStudySnapshot {
        try begin(.reading)
        do {
            try requireCurrent(during: .reading)
            if studyCapture == nil {
                let captured = try await OtzariaReaderStudyCapture.capturePublishedContent(from: reader)
                try requireCurrent(during: .reading)
                studyCapture = captured
            }
            guard let studyCapture, let sourceRange else { throw WitnessError.stale }
            let value = try await studyCapture.revalidatedSnapshot()
            try requireCurrent(during: .reading)
            guard Self.sameBytes(value.renderedText, sourceText) else { throw WitnessError.stale }
            let selected = try OtzariaReaderStudySnapshot.validatingDTO(anchor: value.anchor,
                bookID: value.anchor.bookID, locator: value.anchor.locator,
                contentText: sourceText, renderModelText: value.renderedText,
                version: value.anchor.textVersion, renderMode: value.renderMode, selectedRange: sourceRange)
            try requireCurrent(during: .reading)
            phase = .ready
            return selected
        } catch {
            retire()
            throw error
        }
    }

    private func begin(_ next: Phase) throws {
        guard phase == .ready else {
            if phase == .reading || phase == .performing || phase == .binding { throw WitnessError.busy }
            throw WitnessError.stale
        }
        phase = next
    }

    private func requireCurrent(during expected: Phase) throws {
        try requirePublication(during: expected)
        guard let menuLifetime, let validatePresentation else { throw WitnessError.stale }
        try menuLifetime.requireCurrent()
        try validatePresentation()
        // A getter can synchronously retire an owner and restore equal values.
        // Finish with the retained one-way latches, not a replacement capture.
        try menuLifetime.requireCurrent()
        try requirePublication(during: expected)
    }

    private func requirePublication(during expected: Phase) throws {
        try Task.checkCancellation()
        guard phase == expected else { throw WitnessError.stale }
        try lifetime.requireCurrent()
        try publication.validate()
        for observation in originalReadObservations { try observation.validate() }
        guard initialContent.pendingRequestID == nil, initialContent.isCurrent,
              reader.currentBook === book, reader.state == .loaded,
              Self.sameOptionalBytes(book.backendLocator?.persistenceKey, bookLocatorKey),
              Self.sameBytes(reader.contentText, sourceText),
              reader.contentLoadCoordinator.currentRequestToken() == token else { throw WitnessError.stale }
        try publication.validate()
        for observation in originalReadObservations { try observation.validate() }
        try lifetime.requireCurrent()
        guard phase == expected, initialContent.isCurrent else { throw WitnessError.stale }
        try Task.checkCancellation()
    }

    func retire() {
        phase = .invalid
        lifetime.retire()
        publication.invalidate()
            studyCapture = nil
            // The menu lifetime belongs to the original Coordinator/MiniApps owner.
        // Retiring this read witness must not mutate that owner's interaction.
    }

    private static func sameBytes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }

    private static func sameOptionalBytes(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (lhs?, rhs?): return Self.sameBytes(lhs, rhs)
        default: return false
        }
    }

    private static func validSelection(_ range: NSRange, in text: String) -> Bool {
        let units = text.utf16
        guard range.location != NSNotFound, range.location >= 0, range.length > 0,
              range.location <= units.count, range.length <= units.count - range.location else { return false }
        func boundary(_ offset: Int) -> Bool {
            guard offset > 0, offset < units.count else { return true }
            let next = units.index(units.startIndex, offsetBy: offset)
            return !((0xD800...0xDBFF).contains(units[units.index(before: next)])
                && (0xDC00...0xDFFF).contains(units[next]))
        }
        return boundary(range.location) && boundary(range.location + range.length)
    }
}
#endif
