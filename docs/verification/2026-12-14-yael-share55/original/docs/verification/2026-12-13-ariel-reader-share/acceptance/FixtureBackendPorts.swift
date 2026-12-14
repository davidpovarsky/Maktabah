import Foundation
import CoreGraphics
import Observation
import Combine

enum FixtureError: Error { case invalidSetup, boundaryFailure, gateTimedOut }

// BooksData is original in full. These unrelated title/Arabic normalization
// dependencies are boundary ports and never qualify a locator or source.
final class StringInterner: @unchecked Sendable {
    static let shared = StringInterner()
    func intern(_ value: String) -> String { value }
}
extension String {
    func normalizeArabic(_ value: Bool) -> String { self }
    func convertToArabicDigits() -> String { self }
}

@MainActor @Observable final class TextViewState {
    static let shared = TextViewState()
    var showHarakat = true
    var readerTextMode = LibraryReaderTextMode.source
}
@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    var currentReadingUnitMode = OtzariaUnitMode.paragraph
}

// Finite deterministic handshakes for actual suspensions. A gate is consumed
// once; no sleeps, background polling or continuing work after a test returns.
final class CaptureFixtureProbe: @unchecked Sendable {
    static let shared = CaptureFixtureProbe()
    private let condition = NSCondition()
    private var gate: String?
    private var entered = false
    private var released = false
    private var sourceEpoch: UInt64 = 0
    private var calls: [String] = []
    private var failAt: String?

    func reset() {
        condition.lock(); defer { condition.unlock() }
        gate = nil; entered = false; released = false; calls = []; failAt = nil
        sourceEpoch += 1
    }
    func arm(_ step: String) {
        condition.lock(); defer { condition.unlock() }
        precondition(gate == nil)
        gate = step; entered = false; released = false
    }
    func fail(_ step: String) {
        condition.lock(); defer { condition.unlock() }; failAt = step
    }
    func visit(_ step: String) throws {
        condition.lock(); defer { condition.unlock() }
        calls.append(step)
        if failAt == step { throw FixtureError.boundaryFailure }
        if gate == step {
            gate = nil; entered = true
            let deadline = Date(timeIntervalSinceNow: 1)
            while !released {
                if !condition.wait(until: deadline) { throw FixtureError.gateTimedOut }
            }
        }
    }
    func release() {
        condition.lock(); released = true; condition.broadcast(); condition.unlock()
    }
    func hasEntered() -> Bool {
        condition.lock(); defer { condition.unlock() }; return entered
    }
    func epoch() -> UInt64 {
        condition.lock(); defer { condition.unlock() }; return sourceEpoch
    }
    func replaceSource() {
        condition.lock(); sourceEpoch += 1; condition.unlock()
    }
    func events() -> [String] {
        condition.lock(); defer { condition.unlock() }; return calls
    }
    @MainActor func awaitEntry() async throws {
        let deadline = DispatchTime.now().uptimeNanoseconds + 1_000_000_000
        while !hasEntered() {
            guard DispatchTime.now().uptimeNanoseconds < deadline else { throw FixtureError.gateTimedOut }
            await Task.yield()
        }
    }
    static func asyncBoundary(_ step: String) async throws {
        try await Task.detached { try shared.visit(step) }.value
    }
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    let objectWillChange = PassthroughSubject<Void, Never>()
    var activeBackendID = BackendID.otzaria
    var pendingBackendID: BackendID?
    var generation: UInt64 = 0
    var activeTransitionToken: UInt64 = 0
    var isTransitioning = false
    var sectionResult: LibraryTextSection?
    var requestedLocators: [TextLocator] = []
    func reset(section: LibraryTextSection) {
        activeBackendID = .otzaria; pendingBackendID = nil; generation += 1
        activeTransitionToken += 1; isTransitioning = false
        sectionResult = section; requestedLocators = []
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        requestedLocators.append(locator)
        try await CaptureFixtureProbe.asyncBoundary("section")
        guard let sectionResult else { throw FixtureError.invalidSetup }
        return sectionResult
    }
    func section(at locator: TextLocator, version: LibraryTextVersionSelection) async throws -> LibraryTextSection {
        try await section(at: locator)
    }
}

@MainActor enum MaktabahBackendAdapter {
    static func preparedRenderModel(from section: LibraryTextSection) async throws -> LibraryReaderRenderModel {
        try await CaptureFixtureProbe.asyncBoundary("render")
        // Original implementation and full original renderer, not a text echo.
        return try await OriginalRenderPreparation.preparedRenderModel(from: section)
    }
}

// Explicit managed-corpus boundary port. This tests the capture's treatment of
// an original observation capability; it does not test actual disk/manifest/DB
// admission. The production body binds the real SourceAnchorService instead.
enum OtzariaReaderSourceAnchorService {
    struct Observation: Equatable, Sendable { let epoch: UInt64 }
    static func observe() throws -> Observation {
        let observation = Observation(epoch: CaptureFixtureProbe.shared.epoch())
        try CaptureFixtureProbe.shared.visit("observe")
        return observation
    }
    static func requireCurrent(_ observation: Observation) throws {
        try CaptureFixtureProbe.shared.visit("require")
        guard observation.epoch == CaptureFixtureProbe.shared.epoch() else { throw CancellationError() }
    }
    static func capture(observation: Observation, bookID: Int, locator: TextLocator,
                        renderedLocator: TextLocator, text: String, version: LibraryTextVersionSelection?,
                        mode: OtzariaUnitMode) throws -> OtzariaReaderSourceAnchor {
        try CaptureFixtureProbe.shared.visit("capture")
        guard observation.epoch == CaptureFixtureProbe.shared.epoch(),
              case .legacyLine(let requested) = locator.position,
              case .legacyLine(let rendered) = renderedLocator.position else { throw CancellationError() }
        let actual = requested == 0 ? rendered : requested
        return .init(schemaVersion: 1,
            corpus: .init(repository: "fixture/original-corpus-port", profileID: "fixture", profileVersion: 1,
                releaseID: 12, releaseTag: "fixture-v1", archiveSHA256: String(repeating: "a", count: 64)),
            bookID: bookID, canonicalTitle: "fixture", sourceName: "fixture", lineID: 1_000 + actual,
            locator: locator, unitMode: mode.rawValue, textVersion: version,
            lineTextSHA256: OtzariaReaderSourceAnchor.fingerprint("fixture-line-\(actual)"),
            displayedTextSHA256: OtzariaReaderSourceAnchor.fingerprint(text))
    }
    // Exact original offMain implementation.
    static func offMain<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        let worker = Task.detached(priority: .userInitiated, operation: body)
        return try await withTaskCancellationHandler(operation: { try await worker.value },
                                                      onCancel: { worker.cancel() })
    }
}
