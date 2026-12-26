#if os(iOS) && !MAKTABAH_EXTENSION
import Foundation
import Observation

/// A completed original Reader publication matched to a fresh managed-source
/// observation. This is neither a scene/visibility witness nor a sharing grant.
/// A consumer must retain its own original scene/action lifetime and revalidate
/// at its commit boundary. A returned DTO remains only historical value data.
@MainActor
final class OtzariaReaderStudyCapture {
    enum CaptureError: Error {
        case unavailablePublication
        case stalePublication
        case validationInProgress
    }

    private enum Phase: Equatable { case capturing, ready, checking, invalid }
    private let reader: ReaderViewModel
    private let frame: Frame
    private let lifetime: OtzariaStudyPublicationLifetime
    private var phase = Phase.capturing
    private var sourceObservation: OtzariaReaderSourceAnchorService.Observation?
    private var snapshot: OtzariaReaderStudySnapshot?

    /// No caller text, range, observation, scene ID or claimed currentness enters
    /// this API. It does not start, claim, cancel or publish a Reader request.
    static func capturePublishedContent(from reader: ReaderViewModel) async throws -> OtzariaReaderStudyCapture {
        let capture = try OtzariaReaderStudyCapture(reader: reader)
        do {
            try await capture.prepare()
            return capture
        } catch {
            capture.retire()
            throw error
        }
    }

    private init(reader: ReaderViewModel) throws {
        self.reader = reader
        frame = try Frame(reader: reader)
        lifetime = OtzariaStudyPublicationLifetime(reader: reader)
        try requireCurrent(during: .capturing)
    }

    /// Rechecks the SAME retained observation and publication. It never renews
    /// an old handle by observing a replacement source. Concurrent validation
    /// cannot steal the phase of the operation already in flight.
    func revalidatedSnapshot() async throws -> OtzariaReaderStudySnapshot {
        guard phase == .ready else {
            if phase == .checking { throw CaptureError.validationInProgress }
            throw CaptureError.stalePublication
        }
        phase = .checking
        do {
            try requireCurrent(during: .checking)
            guard let sourceObservation, let snapshot else { throw CaptureError.stalePublication }
            try await OtzariaReaderSourceAnchorService.offMain {
                try OtzariaReaderSourceAnchorService.requireCurrent(sourceObservation)
            }
            try requireCurrent(during: .checking)
            phase = .ready
            return snapshot
        } catch {
            retire()
            throw error
        }
    }

    private func prepare() async throws {
        try requireCurrent(during: .capturing)
        let observation = try await OtzariaReaderSourceAnchorService.offMain {
            try OtzariaReaderSourceAnchorService.observe()
        }
        try requireCurrent(during: .capturing)

        // A render-mode publication can retain a root-0 destination while its
        // loaded token names the resolved section. Reading the original
        // destination lets the original provider prove first-unit resolution;
        // the original hasCurrentBackendContent still binds token to publication.
        let requested = frame.destination?.sectionLocator ?? frame.token.sectionLocator
        let section: LibraryTextSection
        if let version = frame.version {
            section = try await BackendCoordinator.shared.section(at: requested, version: version)
        } else {
            section = try await BackendCoordinator.shared.section(at: requested)
        }
        try requireCurrent(during: .capturing)
        guard Identity.sameSection(section, frame.section) else { throw CaptureError.stalePublication }

        let model = try await MaayanotBackendAdapter.preparedRenderModel(from: section)
        try requireCurrent(during: .capturing)
        guard model == frame.model, Identity.sameBytes(model.text, frame.text),
              Identity.sameBytes(model.text, frame.model.text) else { throw CaptureError.stalePublication }

        let locator = frame.destination?.focusLocator ?? section.locator
        guard Identity.sameWork(locator, section.locator),
              case .legacyLine(let focusedIndex) = locator.position, focusedIndex >= 0 else {
            throw CaptureError.stalePublication
        }
        if focusedIndex == 0 {
            // Only the fresh original root read establishes first-unit identity.
            guard case .legacyLine(0) = requested.position else { throw CaptureError.stalePublication }
        } else {
            guard Identity.sameLocator(locator, section.locator)
                || section.segments.contains(where: { Identity.sameLocator($0.locator, locator) }) else {
                throw CaptureError.stalePublication
            }
        }

        let bookID = frame.book.id
        let version = frame.version
        let unitMode = frame.unitMode
        // content(from:) would allocate a legacy registry ID. Its original nash
        // and backendLocator are exactly these model.text and section.locator.
        let anchor = try await OtzariaReaderSourceAnchorService.offMain {
            try OtzariaReaderSourceAnchorService.capture(observation: observation,
                bookID: bookID, locator: locator, renderedLocator: section.locator,
                text: model.text, version: version, mode: unitMode)
        }
        try requireCurrent(during: .capturing)
        try await OtzariaReaderSourceAnchorService.offMain {
            try OtzariaReaderSourceAnchorService.requireCurrent(observation)
        }
        try requireCurrent(during: .capturing)
        let value = try OtzariaReaderStudySnapshot.validatingDTO(anchor: anchor,
            bookID: bookID, locator: locator, contentText: frame.text,
            renderModelText: model.text, version: version, renderMode: model.mode,
            selectedRange: nil)
        try requireCurrent(during: .capturing)
        // No use of the stored readerState anchor: changing render mode can
        // legitimately leave its old displayedTextSHA256 behind.
        sourceObservation = observation
        snapshot = value
        phase = .ready
    }

    private func requireCurrent(during expected: Phase) throws {
        try Task.checkCancellation()
        guard phase == expected, lifetime.isCurrent else { throw CaptureError.stalePublication }
        try frame.requireCurrent(reader: reader)
        guard lifetime.isCurrent, phase == expected else { throw CaptureError.stalePublication }
        try Task.checkCancellation()
    }

    private func retire() {
        phase = .invalid
        lifetime.invalidate() // Retire only this capture, never the original load.
        sourceObservation = nil
        snapshot = nil
    }

    @MainActor
    private struct Frame {
        let book: BooksData
        let bookLocator: TextLocator
        let token: ReaderContentRequestToken
        let initialContent: ReaderInitialContentSourceObservation
        let section: LibraryTextSection
        let model: LibraryReaderRenderModel
        let destination: LibraryReaderDestination?
        let version: LibraryTextVersionSelection?
        let text: String
        let contentID: Int
        let unitMode: OtzariaUnitMode
        let preferredRenderMode: LibraryReaderTextMode
        let backendGeneration: UInt64
        let backendTransition: UInt64

        init(reader: ReaderViewModel) throws {
            guard reader.hasCurrentBackendContent, let book = reader.currentBook, book.id > 0,
                  let bookLocator = book.backendLocator, bookLocator.backend == .otzaria,
                  let token = reader.loadedBackendContentToken,
                  let initialContent = reader.contentLoadCoordinator.initialContentSourceObservation(),
                  initialContent.pendingRequestID == nil, initialContent.isCurrent,
                  let section = reader.backendSection, let model = reader.backendRenderModel else {
                throw CaptureError.unavailablePublication
            }
            self.book = book; self.bookLocator = bookLocator; self.token = token
            self.initialContent = initialContent; self.section = section; self.model = model
            destination = reader.currentDestination; version = reader.loadedBackendTextVersion
            text = reader.contentText; contentID = reader.currentContentId
            unitMode = OtzariaMaayanotBridge.shared.currentReadingUnitMode
            preferredRenderMode = TextViewState.shared.readerTextMode
            backendGeneration = BackendCoordinator.shared.generation
            backendTransition = BackendCoordinator.shared.activeTransitionToken
            try requireCurrent(reader: reader)
        }

        func requireCurrent(reader: ReaderViewModel) throws {
            let backend = BackendCoordinator.shared
            guard initialContent.pendingRequestID == nil, initialContent.isCurrent,
                  backend.activeBackendID == .otzaria, !backend.isTransitioning,
                  backend.pendingBackendID == nil,
                  backend.generation == backendGeneration, backend.activeTransitionToken == backendTransition,
                  reader.currentBook === book, book.id > 0,
                  let currentBookLocator = book.backendLocator,
                  Identity.sameLocator(currentBookLocator, bookLocator),
                  reader.hasCurrentBackendContent,
                  let currentToken = reader.loadedBackendContentToken, currentToken == token,
                  Identity.sameBytes(currentToken.workKey, token.workKey),
                  Identity.sameLocator(currentToken.sectionLocator, token.sectionLocator),
                  reader.contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: currentBookLocator),
                  token.backend == .otzaria, Identity.sameBytes(token.workKey, bookLocator.workKey),
                  Identity.sameWork(token.sectionLocator, bookLocator),
                  Identity.sameVersion(reader.loadedBackendTextVersion, version),
                  Identity.sameVersion(reader.selectedTextVersion, version),
                  reader.currentContentId == contentID,
                  Identity.sameBytes(reader.contentText, text), Identity.sameBytes(model.text, text),
                  let currentSection = reader.backendSection, Identity.sameSection(currentSection, section),
                  let currentModel = reader.backendRenderModel, currentModel == model,
                  Identity.sameBytes(currentModel.text, model.text),
                  Identity.sameDestination(reader.currentDestination, destination),
                  Identity.sameWork(section.locator, bookLocator),
                  TextViewState.shared.readerTextMode == preferredRenderMode,
                  OtzariaMaayanotBridge.shared.currentReadingUnitMode == unitMode else {
                throw CaptureError.stalePublication
            }
            if let destination {
                guard Identity.sameWork(destination.sectionLocator, bookLocator),
                      case .legacyLine(let index) = destination.sectionLocator.position, index >= 0,
                      destination.focusLocator.map({ Identity.sameWork($0, bookLocator) }) ?? true else {
                    throw CaptureError.stalePublication
                }
            }
            guard initialContent.isCurrent else { throw CaptureError.stalePublication }
        }
    }

    private enum Identity {
        static func sameBytes(_ lhs: String, _ rhs: String) -> Bool { lhs.utf8.elementsEqual(rhs.utf8) }
        static func sameOptionalBytes(_ lhs: String?, _ rhs: String?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (left?, right?): return sameBytes(left, right)
            default: return false
            }
        }
        static func sameWork(_ lhs: TextLocator, _ rhs: TextLocator) -> Bool {
            lhs.backend == rhs.backend && sameBytes(lhs.workKey, rhs.workKey)
        }
        static func sameLocator(_ lhs: TextLocator, _ rhs: TextLocator) -> Bool {
            guard sameWork(lhs, rhs) else { return false }
            switch (lhs.position, rhs.position) {
            case let (.legacyLine(left), .legacyLine(right)): return left == right
            case let (.canonicalRef(left), .canonicalRef(right)): return sameBytes(left, right)
            default: return false
            }
        }
        static func sameOptionalLocator(_ lhs: TextLocator?, _ rhs: TextLocator?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (left?, right?): return sameLocator(left, right)
            default: return false
            }
        }
        static func sameDestination(_ lhs: LibraryReaderDestination?, _ rhs: LibraryReaderDestination?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (left?, right?):
                return sameLocator(left.sectionLocator, right.sectionLocator)
                    && sameOptionalLocator(left.focusLocator, right.focusLocator)
            default: return false
            }
        }
        static func sameVersion(_ lhs: LibraryTextVersionSelection?, _ rhs: LibraryTextVersionSelection?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (left?, right?): return sameBytes(left.title, right.title) && sameBytes(left.language, right.language)
            default: return false
            }
        }
        static func sameSection(_ lhs: LibraryTextSection, _ rhs: LibraryTextSection) -> Bool {
            lhs == rhs && sameLocator(lhs.locator, rhs.locator)
                && zip(lhs.segments, rhs.segments).allSatisfy { left, right in
                    sameLocator(left.locator, right.locator) && sameBytes(left.primaryText, right.primaryText)
                        && sameOptionalBytes(left.translation, right.translation)
                }
        }
    }
}

/// One-way invalidation of observable publication fields, including A→B→A.
/// This passive observer never invokes a Reader callback or changes its request.
/// BooksData.backendLocator is not observable, so Frame also compares its bytes
/// at every suspension boundary; this is no claim about a Native view lifetime.
private final class OtzariaStudyPublicationLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var current = true

    @MainActor init(reader: ReaderViewModel) {
        withObservationTracking {
            _ = reader.currentBook; _ = reader.state
            _ = reader.currentDestination; _ = reader.currentContentId
            _ = reader.contentText; _ = reader.backendSection; _ = reader.backendRenderModel
            _ = reader.selectedTextVersion; _ = reader.loadedBackendTextVersion
            _ = reader.loadedBackendContentToken
            _ = TextViewState.shared.readerTextMode
        } onChange: { [weak self] in self?.invalidate() }
    }

    var isCurrent: Bool {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    func invalidate() {
        lock.lock(); defer { lock.unlock() }
        current = false
    }
}
#endif
