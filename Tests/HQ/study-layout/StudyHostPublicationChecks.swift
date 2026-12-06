import Foundation
import SwiftUI

// Explicit reader, provider delivery and navigation boundaries. The whole
// production controller/repository/models/preferences compile unchanged;
// no native UI or real-provider acceptance is claimed.
struct ContentToken: Sendable { let id = UUID() }
struct ContentLoadCoordinator {
    var token: ContentToken?
    func currentRequestToken() -> ContentToken? { token }
}
enum ReaderState { case ready, error(String) }
struct ReaderBook { var id: Int; var backendLocator: TextLocator? }
struct RenderedSegment { let locator: TextLocator; let range: NSRange }
struct RenderModel { let text: String; let renderedSegments: [RenderedSegment] }
struct OtzariaLineAnchor: Sendable { let lineIndex: Int; let range: NSRange }
struct OtzariaReadingUnit: Sendable { let plainText: String; let lineAnchors: [OtzariaLineAnchor] }
final class OtzariaMaktabahBridge: Sendable {
    static let shared = OtzariaMaktabahBridge()
    let currentReadingUnitMode = 0
    func getFirstReadingUnit(bookId: Int, mode: Int) -> OtzariaReadingUnit? {
        fatalError("Native Otzaria bridge is outside this host-state fixture")
    }
    func getReadingUnit(bookId: Int, containingLineIndex: Int, mode: Int) -> OtzariaReadingUnit? {
        fatalError("Native Otzaria bridge is outside this host-state fixture")
    }
}
@MainActor final class ReaderViewModel {
    var currentLocator: TextLocator?
    var currentBook: ReaderBook?
    var selectedTextVersion: LibraryTextVersionSelection?
    var contentLoadCoordinator = ContentLoadCoordinator()
    var loadedBackendContentToken: ContentToken?
    var state: ReaderState = .ready
    var currentContentId = 7
    var currentReaderTextMode: LibraryReaderTextMode = .source
    var contentText = "ש\u{05C1}\u{05B0} מקור נוכחי"
    var hasCurrentBackendContent = true
    var backendRenderModel: RenderModel?
    var backendSection: LibraryTextSection?
    var searchHighlightFocusLocator: TextLocator?
    var selectedSegmentLocator: TextLocator?
    var otzariaSelectedLineAnchor: OtzariaLineAnchor?
    var needsScrollRestore = false
    var studyLayoutPreferences = LibraryStudyLayoutPreferences(mode: .page) {
        didSet { preferenceWrites += 1 }
    }
    var preferenceWrites = 0
    init(backend: BackendID) {
        currentLocator = Self.locator(backend, work: "original-work", unit: 7)
        currentBook = ReaderBook(id: 19, backendLocator: currentLocator)
        let token = ContentToken()
        contentLoadCoordinator.token = token
        loadedBackendContentToken = token
    }
    static func locator(_ backend: BackendID, work: String, unit: Int) -> TextLocator {
        .init(backend: backend, workKey: work,
              position: backend == .otzaria ? .legacyLine(unit) : .canonicalRef("\(work) \(unit)"))
    }
__ORIGINAL_READER_ACCESSORS__
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 1
    var activeBackendID: BackendID = .otzaria
    var isTransitioning = false
    var activeCapabilities: BackendCapabilities = [.reading, .links]
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        try await ProviderDelivery.shared.section(at: locator)
    }
    func section(at locator: TextLocator, version: LibraryTextVersionSelection) async throws -> LibraryTextSection {
        try await section(at: locator)
    }
}
@MainActor final class ProviderDelivery {
    static let shared = ProviderDelivery()
    var sectionValue: LibraryTextSection!
    var sectionError: String?
    var graphError: String?
    var holdSection = false
    var pending: CheckedContinuation<LibraryTextSection, any Error>?
    var sectionCalls = 0
    var graphCalls = 0
    var emptyGraph = false
    func reset() {
        precondition(pending == nil)
        sectionError = nil; graphError = nil; holdSection = false
        sectionCalls = 0; graphCalls = 0; emptyGraph = false
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        sectionCalls += 1
        if let sectionError { throw NSError(domain: "HostSourceFixture", code: 1,
            userInfo: [NSLocalizedDescriptionKey: sectionError]) }
        if holdSection {
            return try await withCheckedThrowingContinuation { pending = $0 }
        }
        return sectionValue
    }
    func graph(for section: LibraryTextSection) throws -> LibraryStudyGraph {
        graphCalls += 1
        if let graphError { throw NSError(domain: "HostGraphFixture", code: 2,
            userInfo: [NSLocalizedDescriptionKey: graphError]) }
        guard !emptyGraph, let anchor = section.segments.first?.locator else {
            return .init(sectionLocator: section.locator, links: [], unanchoredSources: [])
        }
        let links = (0..<3).map { index -> LibraryStudyLink in
            let locator = ReaderViewModel.locator(section.locator.backend,
                work: "commentary-\(index)", unit: 9)
            let source = LibraryRelatedSource(locator: locator, displayRef: "Commentary \(index)",
                heRef: "פירוש \(index)", category: "Commentary", type: "commentary",
                collectiveTitle: "Commentary \(index)", heCollectiveTitle: "פירוש \(index)",
                primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
            return .init(id: source.id, sourceLocators: [anchor], targetLocators: [locator], source: source)
        }
        return .init(sectionLocator: section.locator, links: links, unanchoredSources: [])
    }
    func completeSection() {
        let continuation = pending
        pending = nil; holdSection = false
        continuation?.resume(returning: sectionValue)
    }
}
extension LibraryStudyRepository {
    convenience init() {
        self.init(generation: { BackendCoordinator.shared.generation },
            graphLoader: { try ProviderDelivery.shared.graph(for: $0) },
            textLoader: { _, _ in
                throw NSError(domain: "UnexpectedLinkedTextLoad", code: 3)
            })
    }
}
@MainActor final class NavigationBoundary {
    var opened: [TextLocator] = []
    func openTorahInspectorLocationInNewTab(_ locator: TextLocator) { opened.append(locator) }
}
struct HostProjection: Equatable {
    let kind: String
    let contextBar: Bool
    let sourceIDs: [String]
    let error: String?
}
enum HostAction: String, CaseIterable {
    case sourceOpen, commentaryOpen, retryError, retryLinks, returnBook
    case divider, toggle, earlier, later, defaults, clear
    var newlyFenced: Bool {
        [.sourceOpen, .commentaryOpen, .retryError, .retryLinks, .returnBook, .divider].contains(self)
    }
}
struct Check: Codable {
    let name: String
    let passed: Bool
    let expectedBaselineFailure: Bool
}
@MainActor final class Reporter {
    var checks: [Check] = []
    func check(_ condition: Bool, _ name: String, regression: Bool = false) {
        checks.append(.init(name: name, passed: condition, expectedBaselineFailure: regression))
        print("\(condition ? "PASS" : "FAIL") \(name)")
    }
}
@MainActor final class Setup {
    let reader: ReaderViewModel
    let model: LibraryStudyLayoutController
    let navigation = NavigationBoundary()
    let host: HostBoundary
    init(_ backend: BackendID) {
        ProviderDelivery.shared.reset()
        BackendCoordinator.shared.activeBackendID = backend
        BackendCoordinator.shared.activeCapabilities = [.reading, .links]
        BackendCoordinator.shared.isTransitioning = false
        BackendCoordinator.shared.generation &+= 1
        reader = ReaderViewModel(backend: backend)
        model = LibraryStudyLayoutController()
        host = HostBoundary(viewModel: reader, model: model, navigation: navigation)
        configureSection()
    }
    func configureSection(empty: Bool = false) {
        let locator = reader.currentLocator!
        let segment = LibraryTextSegment(locator: locator, heRef: "מקור",
            primaryText: reader.contentText, translation: "Current source translation")
        let section = LibraryTextSection(locator: locator, displayRef: "Source", heRef: "מקור",
            segments: empty ? [] : [segment], previous: nil, next: nil,
            versions: [], links: [], origin: .remote)
        reader.backendSection = section
        reader.backendRenderModel = RenderModel(text: reader.contentText,
            renderedSegments: empty ? [] : [.init(locator: locator,
                range: NSRange(location: 0, length: reader.contentText.utf16.count))])
        ProviderDelivery.shared.sectionValue = section
    }
    func ready() async {
        await model.load(reader)
        var preferences = reader.studyLayoutPreferences
        preferences.selectedGroupIDs = model.groups.map(\.id)
        reader.studyLayoutPreferences = preferences
        reader.preferenceWrites = 0
    }
    func prepareAction(_ action: HostAction) async {
        switch action {
        case .retryError, .returnBook:
            reader.backendSection = nil
            ProviderDelivery.shared.sectionError = "current source failure"
            await model.load(reader)
        case .retryLinks:
            ProviderDelivery.shared.graphError = "current graph failure"
            await model.load(reader)
        default: await ready()
        }
        reader.preferenceWrites = 0
    }
    func mutate(_ kind: String) {
        switch kind {
        case "edition": reader.selectedTextVersion = .init(title: "another edition", language: "he")
        case "mode": reader.currentReaderTextMode = .translation
        case "bytes": reader.contentText = "ש\u{05B0}\u{05C1} מקור נוכחי"
        case "work":
            reader.currentLocator = ReaderViewModel.locator(reader.currentLocator!.backend, work: "new-work", unit: 7)
            reader.currentBook?.backendLocator = reader.currentLocator
        case "unit":
            reader.currentContentId += 1
            reader.currentLocator = ReaderViewModel.locator(reader.currentLocator!.backend, work: "original-work", unit: 8)
        case "request-token": reader.contentLoadCoordinator.token = .init()
        case "publication-token": reader.loadedBackendContentToken = .init()
        case "generation": BackendCoordinator.shared.generation &+= 1
        case "readiness": reader.hasCurrentBackendContent = false
        case "error": reader.state = .error("new reader error")
        default: preconditionFailure(kind)
        }
    }
    var effects: Effects {
        .init(preferences: reader.studyLayoutPreferences, writes: reader.preferenceWrites,
              opened: navigation.opened, retry: host.retryCount, controllerKey: model.requestKey)
    }
}
struct Effects: Equatable {
    let preferences: LibraryStudyLayoutPreferences
    let writes: Int
    let opened: [TextLocator]
    let retry: Int
    let controllerKey: String
}
@main struct HostPublicationChecks {
    @MainActor static func main() async throws {
        let reporter = Reporter()
        for backend in BackendID.allCases {
            await positiveActions(backend, reporter)
            await stalePresentation(backend, reporter)
            await retainedActions(backend, reporter)
            await retryOwnership(backend, reporter)
            await currentStates(backend, reporter)
            await inactiveHost(backend, reporter)
        }
        struct Report: Codable {
            let scope: String
            let providers: [String]
            let checks: [Check]
            let total: Int
            let passed: Int
            let failed: Int
            let pendingProviderCallbacks: Int
            let nativeUIExecuted: Bool
            let originalProviderExecuted: Bool
        }
        let checks = reporter.checks
        let report = Report(scope: "WHOLE_ORIGINAL_CONTROLLER_AND_EXACT_HOST_PREDICATE_ACTION_COMPONENT",
            providers: BackendID.allCases.map(\.rawValue), checks: checks, total: checks.count,
            passed: checks.filter(\.passed).count, failed: checks.filter { !$0.passed }.count,
            pendingProviderCallbacks: ProviderDelivery.shared.pending == nil ? 0 : 1,
            nativeUIExecuted: false, originalProviderExecuted: false)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }

    @MainActor static func positiveActions(_ backend: BackendID, _ r: Reporter) async {
        for action in HostAction.allCases {
            let s = Setup(backend); await s.prepareAction(action)
            let before = s.effects
            let callback = s.host.capture(action)
            callback()
            r.check(s.effects != before, "\(backend.rawValue)/current/\(action.rawValue) retains original effect")
        }
        let s = Setup(backend); await s.ready()
        let callback = s.host.capture(.sourceOpen)
        var preferences = s.reader.studyLayoutPreferences
        preferences.mode = .parallel; preferences.commentaryFontSize = 29
        s.reader.studyLayoutPreferences = preferences
        callback()
        r.check(s.navigation.opened.count == 1, "\(backend.rawValue)/current/layout typography changes keep source authority")
    }

    @MainActor static func stalePresentation(_ backend: BackendID, _ r: Reporter) async {
        for transition in ["edition", "mode", "bytes", "work", "unit", "request-token",
                           "publication-token", "generation", "readiness", "error"] {
            for priorError in [false, true] {
                let s = Setup(backend)
                if priorError { await s.prepareAction(.retryError) } else { await s.ready() }
                let prefix = "\(backend.rawValue)/before-task/\(transition)/\(priorError ? "error" : "text")"
                let oldBlocks = s.model.blocks.map(\.id), oldError = s.model.error
                let originalTaskIdentity = s.host.taskIdentity
                s.mutate(transition)
                r.check(s.host.taskIdentity != originalTaskIdentity,
                        prefix + "/existing task identity observes exact source transition")
                r.check(!s.model.isCurrent(s.reader) && s.reader.studyLayoutAvailable,
                        prefix + "/original identity retired while study remains available")
                r.check(s.model.blocks.map(\.id) == oldBlocks && s.model.error == oldError,
                        prefix + "/no task or clearing was executed")
                let projection = s.host.project()
                r.check(projection.kind == "loading" && !projection.contextBar &&
                        projection.sourceIDs.isEmpty && projection.error == nil,
                        prefix + "/stale text metadata error hidden synchronously", regression: true)
            }
        }
    }

    @MainActor static func retainedActions(_ backend: BackendID, _ r: Reporter) async {
        for action in HostAction.allCases {
            for afterPublication in [false, true] {
                let s = Setup(backend); await s.prepareAction(action)
                let callback = s.host.capture(action)
                s.mutate("edition")
                if afterPublication {
                    ProviderDelivery.shared.sectionError = nil
                    ProviderDelivery.shared.graphError = nil
                    s.configureSection()
                    await s.model.load(s.reader)
                }
                let before = s.effects
                callback()
                r.check(s.effects == before,
                    "\(backend.rawValue)/retained/\(action.rawValue)/\(afterPublication ? "after" : "before") source publication",
                    regression: action.newlyFenced)
            }
        }
    }

    @MainActor static func retryOwnership(_ backend: BackendID, _ r: Reporter) async {
        for action in HostAction.allCases {
            let s = Setup(backend); await s.prepareAction(action)
            let callback = s.host.capture(action)
            let originalControllerKey = s.model.requestKey
            s.host.originalReload()
            ProviderDelivery.shared.sectionError = nil; ProviderDelivery.shared.graphError = nil
            s.configureSection(); await s.model.load(s.reader)
            r.check(s.model.isCurrent(s.reader) && s.model.requestKey == originalControllerKey,
                "\(backend.rawValue)/retry/\(action.rawValue)/same original source identity restored")
            let before = s.effects
            callback()
            r.check(s.effects == before,
                "\(backend.rawValue)/retry/\(action.rawValue)/old callback cannot regain new request authority",
                regression: true)
        }
    }

    @MainActor static func currentStates(_ backend: BackendID, _ r: Reporter) async {
        let failed = Setup(backend); await failed.prepareAction(.retryError)
        r.check(failed.model.isCurrent(failed.reader) && failed.model.error == "current source failure",
                "\(backend.rawValue)/states/source failure is current")
        r.check(failed.host.project().kind == "error" &&
                failed.host.project().error == failed.model.error && failed.host.project().contextBar,
                "\(backend.rawValue)/states/current failure and retry remain visible")
        failed.host.capture(.retryError)()
        r.check(failed.host.project().kind == "loading" && !failed.host.project().contextBar &&
                failed.model.error == "current source failure",
                "\(backend.rawValue)/states/retry hides retained prior error before task", regression: true)
        ProviderDelivery.shared.sectionError = nil; ProviderDelivery.shared.holdSection = true
        let load = Task { @MainActor in await failed.model.load(failed.reader) }
        var attempts = 0
        while ProviderDelivery.shared.pending == nil && attempts < 1000 { attempts += 1; await Task.yield() }
        r.check(ProviderDelivery.shared.pending != nil && failed.model.isCurrent(failed.reader) &&
                failed.model.isLoading && failed.model.error == nil &&
                failed.host.project().kind == "loading" && failed.host.project().contextBar,
                "\(backend.rawValue)/states/current retry-in-progress remains visible")
        ProviderDelivery.shared.completeSection(); await load.value
        r.check(failed.model.isCurrent(failed.reader) && failed.host.project().kind == "layout",
                "\(backend.rawValue)/states/retry completion restores current source")
        let readiness = Setup(backend)
        readiness.reader.hasCurrentBackendContent = false
        readiness.reader.state = .error("current readiness failure")
        await readiness.model.load(readiness.reader)
        r.check(readiness.model.isCurrent(readiness.reader) && readiness.host.project().kind == "error" &&
                readiness.host.project().error == "current readiness failure",
                "\(backend.rawValue)/states/current backend readiness error remains visible")
        let empty = Setup(backend); empty.configureSection(empty: true); await empty.ready()
        r.check(empty.model.isCurrent(empty.reader) && empty.model.blocks.isEmpty &&
                !empty.model.isLoading && empty.host.project().kind == "layout",
                "\(backend.rawValue)/states/current empty section remains layout")
        let links = Setup(backend); await links.prepareAction(.retryLinks)
        r.check(links.model.isCurrent(links.reader) && links.model.linksError == "current graph failure" &&
                links.model.error == nil && links.host.project().kind == "layout" && links.host.project().contextBar,
                "\(backend.rawValue)/states/current relationship failure retains text and retry")
        r.check(ProviderDelivery.shared.pending == nil, "\(backend.rawValue)/states/no controlled provider callback leaked")
    }

    @MainActor static func inactiveHost(_ backend: BackendID, _ r: Reporter) async {
        for inactive in ["book", "capabilities", "backend-transition"] {
            for action in HostAction.allCases {
                let s = Setup(backend); await s.prepareAction(action)
                let callback = s.host.capture(action)
                if inactive == "book" {
                    var p = s.reader.studyLayoutPreferences; p.mode = .book
                    s.reader.studyLayoutPreferences = p
                } else if inactive == "capabilities" {
                    BackendCoordinator.shared.activeCapabilities = [.reading]
                } else { BackendCoordinator.shared.isTransitioning = true }
                let before = s.effects
                r.check(s.host.project().kind == "original",
                        "\(backend.rawValue)/inactive/\(inactive)/\(action.rawValue)/original reader retained")
                callback()
                let expectedFailure = !(inactive == "book" && action == .returnBook)
                r.check(s.effects == before,
                        "\(backend.rawValue)/inactive/\(inactive)/\(action.rawValue)/retained action cannot mutate inactive Study",
                        regression: expectedFailure)
            }
        }
        BackendCoordinator.shared.activeCapabilities = [.reading, .links]
        BackendCoordinator.shared.isTransitioning = false
    }
}
