import Foundation
#if NATIVE_APPINTENTS_TYPECHECK
import AppIntents
import OtzariaActionCore
import MaktabahBackgroundCore
#endif

// Explicit service, catalog, preferences and presentation declarations.
// No real library, App Group, Keychain, provider, UI or resolver is opened.
enum BackendID: String, Sendable { case otzaria, sefaria, sefariaEmbedded }
struct LibraryLocator: Sendable { let backend: BackendID; let workKey: String }
struct LibraryWork: Sendable {
    let locator: LibraryLocator
    let title: String
    let heTitle: String?
    let categories: [String]
}
enum ActionAppIdentityBridge {
    static func actionBackend(_ value: BackendID) -> ActionBackendID {
        ActionBackendID(rawValue: value.rawValue)!
    }
}
enum LibraryPresentationPolicy { static func prefersHebrew() -> Bool { false } }
enum ITorahSharedContainer { static let chavrusaTextAppGroupIdentifier = "fixture.not.opened" }
enum BackendCoordinator { static let selectionDefaultsKey = "fixture.not.read" }
extension String { var readerPlainText: String { self } }
enum QueryFixtureProviderError: Error { case unavailable }

#if !NATIVE_APPINTENTS_TYPECHECK
protocol EntityStringQuery {}
struct IntentExecutionTargets: Sendable { static let appIntentsExtension = Self() }
@MainActor enum MaayanotBackgroundPickerSource { static var selected: BackendID = .sefaria }
struct MaktabahBackgroundBookEntity: Sendable {
    let id: String
    let name: String
    init(work: LibraryWork) throws {
        id = try BackgroundEntityIdentity.work(.init(
            backend: ActionAppIdentityBridge.actionBackend(work.locator.backend),
            workKey: work.locator.workKey))
        name = work.title
    }
}
struct MaktabahBackgroundLocationEntity: Sendable {
    let id: String
    let name: String
    let excerpt: String
    init(reference: ActionTextRef, title: String, excerpt: String = "") throws {
        id = try BackgroundEntityIdentity.location(reference)
        name = title
        self.excerpt = String(excerpt.prefix(1_000))
    }
}
#endif

@MainActor final class QueryFixtureGate {
    private var entered = false
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private var release: CheckedContinuation<Void, Never>?
    func pause() async {
        entered = true
        let waiting = entryWaiters
        entryWaiters.removeAll()
        for waiter in waiting { waiter.resume() }
        await withCheckedContinuation { release = $0 }
    }
    func waitForEntry() async {
        if entered { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }
    func resume() {
        precondition(release != nil, "A real suspended service reply is required")
        let continuation = release
        release = nil
        continuation?.resume()
    }
}

@MainActor final class MaktabahBackgroundLibraryService {
    static let shared = MaktabahBackgroundLibraryService()
    enum Mode { case live, suspended, providerError, providerCancellation }
    var mode = Mode.live
    var gate = QueryFixtureGate()
    var calls: [String] = []
    var replies = 0
    var selectedBackends: [BackendID] = []
    var limits: [Int] = []
    var maximumSegments: [Int] = []

    func reset(_ mode: Mode = .live) {
        self.mode = mode
        gate = QueryFixtureGate()
        calls = []; replies = 0; selectedBackends = []; limits = []; maximumSegments = []
    }
    private func reply(_ name: String) async throws {
        calls.append(name)
        switch mode {
        case .live: break
        case .suspended: await gate.pause()
        case .providerError: throw QueryFixtureProviderError.unavailable
        case .providerCancellation: throw CancellationError()
        }
        // Deliberately non-cooperative reply: tests must prove that the query
        // itself refuses publication after cancellation, not that this port does.
        replies += 1
    }
    private func work(_ backend: BackendID, _ key: String = "fixture-book") -> LibraryWork {
        .init(locator: .init(backend: backend, workKey: key), title: "בראשית",
              heTitle: "בְּרֵאשִׁית", categories: ["תורה"])
    }
    func work(for reference: ActionWorkRef) async throws -> LibraryWork {
        try await reply("work")
        return work(BackendID(rawValue: reference.backend.rawValue)!, reference.workKey)
    }
    func books(matching string: String, backend: BackendID) async throws -> [LibraryWork] {
        selectedBackends.append(backend)
        try await reply("matching")
        return [work(backend)]
    }
    func books(in backend: BackendID, limit: Int) async throws -> [LibraryWork] {
        selectedBackends.append(backend); limits.append(limit)
        try await reply("suggested")
        return [work(backend), work(backend, "fixture-second")]
    }
    func sourceText(at reference: ActionTextRef, maximumSegments: Int) async throws -> ActionSourceTextSection {
        self.maximumSegments.append(maximumSegments)
        try await reply("sourceText")
        let other = ActionTextRef(backend: reference.backend, workKey: reference.workKey,
                                  position: .legacyLine(99))
        return .init(sectionLocator: reference, displayRef: "בראשית א",
                     segments: [.init(locator: other, sourceText: "other"),
                                .init(locator: reference, sourceText: "בְּרֵאשִׁית")],
                     truncated: false)
    }
    func resolveReference(_ text: String, backend: BackendID) async throws -> [BackgroundResolvedLocation] {
        selectedBackends.append(backend)
        try await reply("resolveReference")
        let reference = ActionTextRef(backend: .sefaria, workKey: "Genesis",
                                      position: .canonicalRef("Genesis 1:1"))
        return [.init(reference: reference, title: nil)]
    }
}
