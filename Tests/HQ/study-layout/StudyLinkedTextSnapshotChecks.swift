import Foundation

// These are the explicit reader-publication and provider-completion boundaries.
// Production Request, state decisions, fragments, hydrate, controller identity,
// repository, models, paragraph ranges and annotation contexts are compiled.
struct ContentToken: Sendable { let id = UUID() }
struct ContentLoadCoordinator {
    var token: ContentToken?
    func currentRequestToken() -> ContentToken? { token }
}
enum ReaderState { case ready, error(String) }
struct ReaderBook { var id: Int; var backendLocator: TextLocator? }
@MainActor final class ReaderViewModel {
    var currentLocator: TextLocator?
    var currentBook: ReaderBook?
    var selectedTextVersion: LibraryTextVersionSelection?
    var contentLoadCoordinator = ContentLoadCoordinator()
    var loadedBackendContentToken: ContentToken?
    var state: ReaderState = .ready
    var currentContentId = 7
    var currentReaderTextMode: LibraryReaderTextMode = .source
    var contentText = "ש\u{05C1}\u{05B0} מקור ראשי unchanged"
    var hasCurrentBackendContent = true
    init(backend: BackendID) {
        let locator = Self.locator(backend, work: "original-work", unit: 7)
        currentLocator = locator
        currentBook = ReaderBook(id: 19, backendLocator: locator)
        let token = ContentToken()
        contentLoadCoordinator.token = token
        loadedBackendContentToken = token
    }
    static func locator(_ backend: BackendID, work: String, unit: Int) -> TextLocator {
        TextLocator(backend: backend, workKey: work,
                    position: backend == .otzaria ? .legacyLine(unit) : .canonicalRef("\(work) \(unit)"))
    }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 1
}
struct NativeObservation: Codable {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let expectedBaselineFailure: Bool
        let detail: String
    }
    let schemaVersion: Int
    let scope: String
    let providers: [String]
    let checks: [Check]
    let total: Int
    let passed: Int
    let failed: Int
    let loaderCalls: Int
    let pendingProviderCallbacks: Int
    let nativeUIExecuted: Bool
    let originalProviderExecuted: Bool
}
@MainActor final class Reporter {
    var checks: [NativeObservation.Check] = []
    var loaderCalls = 0
    var pending = 0
    func check(_ value: Bool, _ name: String, regression: Bool = false, _ detail: String = "") {
        checks.append(.init(name: name, passed: value, expectedBaselineFailure: regression, detail: detail))
        print("\(value ? "PASS" : "FAIL") \(name)")
    }
    func finish(_ loader: ControlledProvider) {
        loaderCalls += loader.calls
        pending += loader.pending.count
    }
}
@MainActor final class ControlledProvider {
    struct Pending {
        let link: LibraryStudyLink
        let continuation: CheckedContinuation<[LibraryTextSegment], any Error>
    }
    var calls = 0
    var pending: [Int: Pending] = [:]
    var automatic = true
    var fail = false
    var label = "original"
    private var waits: [(Int, CheckedContinuation<Void, Never>)] = []
    func load(_ link: LibraryStudyLink) async throws -> [LibraryTextSegment] {
        calls += 1
        let ordinal = calls
        if automatic {
            awaken()
            if fail { throw LibraryBackendError.invalidResponse("controlled \(label) failure") }
            return Self.segments(link, label: label)
        }
        return try await withCheckedThrowingContinuation { continuation in
            pending[ordinal] = Pending(link: link, continuation: continuation)
            awaken()
        }
    }
    func waitForCalls(_ count: Int) async {
        if calls >= count { return }
        await withCheckedContinuation { waits.append((count, $0)) }
    }
    private func awaken() {
        let ready = waits.filter { calls >= $0.0 }
        waits.removeAll { calls >= $0.0 }
        for (_, continuation) in ready { continuation.resume() }
    }
    func complete(_ ordinal: Int, label: String, failure: Bool = false) {
        guard let request = pending.removeValue(forKey: ordinal) else {
            fatalError("No pending original provider boundary call \(ordinal)")
        }
        if failure { request.continuation.resume(throwing: LibraryBackendError.invalidResponse("controlled \(label) failure")) }
        else { request.continuation.resume(returning: Self.segments(request.link, label: label)) }
    }
    static func segments(_ link: LibraryStudyLink, label: String) -> [LibraryTextSegment] {
        [LibraryTextSegment(locator: link.targetLocators[0], heRef: "פירוש \(label)",
            primaryText: label + " " + String(repeating: "ש\u{05C1}\u{05B0} אוצריא 👨‍👩‍👧‍👦 paragraph\n", count: 52)
                + "סיום " + label,
            translation: "English " + label + "\n" + String(repeating: "translation e\u{0301}🙂\n", count: 72))]
    }
}
@MainActor final class Setup {
    let reader: ReaderViewModel
    let loader: ControlledProvider
    let repository: LibraryStudyRepository
    let model: LibraryStudyLayoutController
    let view: LinkedTextsBoundary
    init(backend: BackendID, label: String = "original", automatic: Bool = true) {
        BackendCoordinator.shared.generation = 1
        let reader = ReaderViewModel(backend: backend)
        let loader = ControlledProvider()
        loader.label = label
        loader.automatic = automatic
        let repository = Self.repository(loader)
        let model = LibraryStudyLayoutController(repository: repository)
        model.publishBoundary(reader)
        self.reader = reader; self.loader = loader; self.repository = repository; self.model = model
        view = LinkedTextsBoundary(links: [Self.link(backend)], model: model, reader: reader)
    }
    static func repository(_ loader: ControlledProvider) -> LibraryStudyRepository {
        LibraryStudyRepository(generation: { BackendCoordinator.shared.generation },
            graphLoader: { section in
                LibraryStudyGraph(sectionLocator: section.locator, links: [], unanchoredSources: [])
            }, textLoader: { link, _ in try await loader.load(link) })
    }
    static func link(_ backend: BackendID, unit: Int = 9, id: String = "same-opaque-relationship") -> LibraryStudyLink {
        let target = ReaderViewModel.locator(backend, work: "commentary-work", unit: unit)
        let source = LibraryRelatedSource(locator: target, displayRef: "Original Commentary",
            heRef: "פירוש מקורי", category: "Commentary", type: "commentary",
            collectiveTitle: "Original", heCollectiveTitle: "מקורי", primaryText: nil, translation: nil,
            versionTitle: nil, heVersionTitle: nil, license: nil)
        return LibraryStudyLink(id: id,
            sourceLocators: [ReaderViewModel.locator(backend, work: "original-work", unit: 7)],
            targetLocators: [target], source: source)
    }
}
@MainActor struct RenderedBoundary {
    let kind: String
    let failure: String?
    let contexts: [LibraryStudyTextContext]
    let sourceIsCurrent: @MainActor () -> Bool
}

@main struct StudyLinkedTextSnapshotChecks {
    @MainActor static func main() async throws {
        let reporter = Reporter()
        for backend in BackendID.allCases {
            await retainedRequest(backend, reporter)
            for transition in ["provider", "work", "unit", "edition", "translation", "both",
                               "exact-source-bytes", "current-token", "published-token",
                               "readiness", "error", "generation"] {
                await transitionCheck(backend, transition, reporter)
            }
            await staleErrorAndRetry(backend, reporter)
            await sameRequestReplacement(backend, reporter)
            await cancelledAndRetired(backend, reporter)
            await cancelledLateCompletion(backend, reporter)
            await rowIsolation(backend, reporter)
        }
        reporter.check(reporter.pending == 0, "all controlled original-loader callbacks released",
                       "pending=\(reporter.pending)")
        let checks = reporter.checks
        let result = NativeObservation(schemaVersion: 1,
            scope: "portable exact-source LinkedTexts state/context component; explicit reader and provider scheduling boundaries",
            providers: BackendID.allCases.map(\.rawValue), checks: checks, total: checks.count,
            passed: checks.filter(\.passed).count, failed: checks.filter { !$0.passed }.count,
            loaderCalls: reporter.loaderCalls, pendingProviderCallbacks: reporter.pending,
            nativeUIExecuted: false, originalProviderExecuted: false)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
    }

    @MainActor static func contextChecks(_ rendered: RenderedBoundary, link: LibraryStudyLink,
                                        label: String, mode: LibraryReaderTextMode,
                                        name: String, reporter: Reporter) {
        let segment = ControlledProvider.segments(link, label: label)[0]
        let expected = LibraryPresentationPolicy.text(source: segment.sourceText, translation: segment.translation, mode: mode)
        reporter.check(rendered.kind == "text" && !rendered.contexts.isEmpty, name + "/original text path")
        reporter.check(rendered.sourceIsCurrent(), name + "/current annotation permitted")
        reporter.check(rendered.contexts.count > 1, name + "/original long paragraph fragmentation")
        reporter.check(rendered.contexts.allSatisfy {
            $0.isValid && $0.locator == segment.locator && $0.readerRange == nil
                && SourceTextIdentity.sameBytes($0.documentText, expected)
        }, name + "/exact original provider locator and whole document")
        reporter.check(SourceTextIdentity.sameBytes(rendered.contexts.map(\.text).joined(), expected),
                       name + "/all original UTF16 paragraphs reconstruct document")
        var cursor = 0
        var rangesValid = true
        for context in rendered.contexts {
            rangesValid = rangesValid && context.fragmentRange.location == cursor
            cursor += context.fragmentRange.length
            let fragment = NSRange(location: 0, length: context.text.utf16.count)
            rangesValid = rangesValid && context.documentRange(forFragmentRange: fragment) == context.fragmentRange
            let draft = LibraryStudySelectionDraft(context: context, fragmentRange: fragment)
            rangesValid = rangesValid && draft?.locator == segment.locator
                && draft.map { SourceTextIdentity.sameBytes($0.selectedText, context.text) } == true
        }
        reporter.check(rangesValid && cursor == expected.utf16.count,
                       name + "/original annotation selection and document offsets")
    }

    @MainActor static func retainedRequest(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let n = backend.rawValue + "/retained"
        r.check(s.view.render().kind == "loading", n + "/initial empty")
        await s.view.run()
        let original = s.view.render()
        contextChecks(original, link: s.view.links[0], label: "original", mode: .source, name: n, reporter: r)
        let same = s.view.replacing()
        r.check(s.view.sameRequest(as: same) && same.render().contexts == original.contexts
                && original.sourceIsCurrent(), n + "/same request recomputation retains text and authorization")
        r.check(s.loader.calls == 1, n + "/recomputation does not reload provider")
        r.finish(s.loader)
    }

    @MainActor static func transitionCheck(_ backend: BackendID, _ transition: String, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let n = backend.rawValue + "/transition-" + transition
        await s.view.run()
        let old = s.view.render()
        let oldKey = s.model.requestKey
        var nextBackend = backend
        switch transition {
        case "provider":
            let all = BackendID.allCases
            nextBackend = all[(all.firstIndex(of: backend)! + 1) % all.count]
            s.reader.currentLocator = ReaderViewModel.locator(nextBackend, work: "original-work", unit: 7)
            s.reader.currentBook?.backendLocator = s.reader.currentLocator
        case "work":
            s.reader.currentLocator = ReaderViewModel.locator(backend, work: "other-work", unit: 7)
            s.reader.currentBook?.backendLocator = s.reader.currentLocator
        case "unit":
            s.reader.currentLocator = ReaderViewModel.locator(backend, work: "original-work", unit: 8)
            s.reader.currentContentId = 8
        case "edition": s.reader.selectedTextVersion = .init(title: "Same bytes, exact different edition", language: "he")
        case "translation": s.reader.currentReaderTextMode = .translation
        case "both": s.reader.currentReaderTextMode = .both
        case "exact-source-bytes":
            s.reader.contentText = "ש\u{05B0}\u{05C1} מקור ראשי unchanged"
            r.check(s.reader.contentText == s.model.sourceText
                && !SourceTextIdentity.sameBytes(s.reader.contentText, s.model.sourceText),
                n + "/canonically equal primary source has distinct bytes")
        case "current-token": s.reader.contentLoadCoordinator.token = ContentToken()
        case "published-token": s.reader.loadedBackendContentToken = ContentToken()
        case "readiness": s.reader.hasCurrentBackendContent = false
        case "error": s.reader.state = .error("actual publication error boundary")
        case "generation": BackendCoordinator.shared.generation += 1
        default: fatalError("Unrecognized transition")
        }
        let replacement = s.view.replacing(links: [Setup.link(nextBackend)])
        r.check(oldKey != LibraryStudyLayoutController.key(for: s.reader), n + "/original controller key changes")
        r.check(replacement.render().kind == "loading" && replacement.render().contexts.isEmpty,
                n + "/hide obsolete text before controller publication", regression: true)
        r.check(!old.sourceIsCurrent(), n + "/old annotation rejected before controller publication")
        s.model.publishBoundary(s.reader)
        r.check(s.model.isCurrent(s.reader), n + "/new original controller identity accepted")
        r.check(replacement.render().kind == "loading" && replacement.render().contexts.isEmpty,
                n + "/hide obsolete text after controller publication before hydrate", regression: true)
        r.check(!old.sourceIsCurrent(), n + "/old annotation remains rejected after publication", regression: true)
        if transition != "readiness" && transition != "error" {
            s.loader.label = "replacement"
            await replacement.run()
            contextChecks(replacement.render(), link: replacement.links[0], label: "replacement",
                mode: s.reader.currentReaderTextMode, name: n + "/fresh", reporter: r)
            r.check(!old.sourceIsCurrent(), n + "/old annotation remains rejected after fresh result", regression: true)
        }
        r.finish(s.loader)
    }

    @MainActor static func staleErrorAndRetry(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let n = backend.rawValue + "/retry"
        await s.view.run()
        let old = s.view.render()
        s.view.retryRequest()
        r.check(s.view.render().kind == "loading", n + "/retry synchronously hides obsolete loaded text", regression: true)
        r.check(!old.sourceIsCurrent(), n + "/retry immediately retires old annotation", regression: true)
        s.repository.invalidate(); s.loader.fail = true; s.loader.label = "failed-retry"
        await s.view.run()
        r.check(s.view.render().kind == "error" && s.view.render().contexts.isEmpty, n + "/current failure stays visible without stale text")
        r.check(!old.sourceIsCurrent(), n + "/failed retry cannot authorize old text", regression: true)
        s.reader.selectedTextVersion = .init(title: "new edition after failure", language: "he")
        r.check(s.view.render().kind == "loading", n + "/old failure hidden before publication", regression: true)
        s.model.publishBoundary(s.reader)
        r.check(s.view.render().kind == "loading", n + "/old failure hidden after publication", regression: true)
        s.view.retryRequest(); s.loader.fail = false; s.loader.label = "successful-retry"
        await s.view.run()
        contextChecks(s.view.render(), link: s.view.links[0], label: "successful-retry", mode: .source,
                      name: n + "/recovered", reporter: r)
        r.check(!old.sourceIsCurrent(), n + "/successful retry cannot resurrect old annotation", regression: true)
        r.finish(s.loader)
    }

    @MainActor static func sameRequestReplacement(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let n = backend.rawValue + "/same-request-new-publication"
        await s.view.run()
        let old = s.view.render()
        // A second actual model/repository has the identical canonical Request.
        // Shared State storage is retained, as it is across SwiftUI View values.
        let nextLoader = ControlledProvider(); nextLoader.automatic = false
        let nextModel = LibraryStudyLayoutController(repository: Setup.repository(nextLoader))
        nextModel.publishBoundary(s.reader)
        let next = s.view.replacing(model: nextModel)
        r.check(s.view.sameRequest(as: next), n + "/exact Request equality is retained")
        let fresh = Task { @MainActor in await next.run() }
        await nextLoader.waitForCalls(1)
        r.check(next.render().kind == "loading", n + "/fresh local publication starts empty")
        r.check(!old.sourceIsCurrent(), n + "/old annotation rejected by new UUID despite identical Request", regression: true)
        nextLoader.complete(1, label: "same-request-fresh")
        await fresh.value
        contextChecks(next.render(), link: next.links[0], label: "same-request-fresh", mode: .source,
                      name: n + "/fresh", reporter: r)
        r.check(!old.sourceIsCurrent(), n + "/old UUID stays unauthorized after fresh completion", regression: true)

        // Two different original repositories intentionally complete out of order.
        let lateLoader = ControlledProvider(); lateLoader.automatic = false
        let lateModel = LibraryStudyLayoutController(repository: Setup.repository(lateLoader))
        lateModel.publishBoundary(s.reader)
        let lateView = next.replacing(model: lateModel)
        let late = Task { @MainActor in await lateView.run() }
        await lateLoader.waitForCalls(1)
        let newestLoader = ControlledProvider(); newestLoader.label = "newest"
        let newestModel = LibraryStudyLayoutController(repository: Setup.repository(newestLoader))
        newestModel.publishBoundary(s.reader)
        let newest = lateView.replacing(model: newestModel)
        r.check(lateView.sameRequest(as: newest), n + "/overlapping tasks have identical Request")
        await newest.run()
        let latest = newest.render()
        lateLoader.complete(1, label: "obsolete-late")
        await late.value
        r.check(newest.render().contexts == latest.contexts
                && newest.render().contexts.first?.documentText.contains("newest") == true,
                n + "/late same-request old task cannot overwrite new UUID", regression: true)
        r.check(latest.sourceIsCurrent(), n + "/latest annotation remains authorized")
        r.finish(s.loader); r.finish(nextLoader); r.finish(lateLoader); r.finish(newestLoader)
    }

    @MainActor static func cancelledAndRetired(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let n = backend.rawValue + "/cancel-retire"
        await s.view.run()
        let original = s.view.render()
        let cancelled = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            await s.view.run()
        }
        await cancelled.value
        r.check(s.view.render().contexts == original.contexts && original.sourceIsCurrent(),
                n + "/already cancelled task does not clear accepted state", regression: true)
        r.check(s.loader.calls == 1, n + "/already cancelled task never invokes provider")
        s.model.retry()
        r.check(!s.model.isCurrent(s.reader) && !original.sourceIsCurrent(), n + "/original controller retry retires annotation")
        r.check(s.view.render().kind == "loading", n + "/retired model hides text")
        await s.view.run()
        r.check(s.view.render().kind == "loading" && s.loader.calls == 1,
                n + "/retired model cannot republish or start a provider", regression: true)
        s.model.publishBoundary(s.reader)
        s.view.retryRequest(); s.loader.fail = true
        await s.view.run()
        r.check(s.view.render().kind == "error" && !original.sourceIsCurrent(),
                n + "/failed replacement after retirement leaves old annotation retired", regression: true)
        r.finish(s.loader)
    }

    @MainActor static func cancelledLateCompletion(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend, automatic: false)
        let n = backend.rawValue + "/cancelled-late"
        let first = Task { @MainActor in await s.view.run() }
        await s.loader.waitForCalls(1)
        first.cancel()
        s.reader.selectedTextVersion = .init(title: "replacement after cancellation", language: "he")
        s.model.publishBoundary(s.reader)
        let replacement = s.view.replacing()
        s.loader.label = "replacement"; s.loader.automatic = true
        await replacement.run()
        let expected = replacement.render()
        s.loader.complete(1, label: "cancelled-old")
        await first.value
        r.check(replacement.render().contexts == expected.contexts && expected.sourceIsCurrent(),
                n + "/cancelled native callback cannot overwrite accepted replacement")
        r.check(s.loader.calls == 2, n + "/actual repository replaces canceled physical request")
        r.finish(s.loader)
    }

    @MainActor static func rowIsolation(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let n = backend.rawValue + "/row-isolation"
        let second = LinkedTextsBoundary(links: [Setup.link(backend, unit: 10, id: "second-row")],
                                         model: s.model, reader: s.reader)
        await s.view.run(); await second.run()
        let first = s.view.render(), other = second.render()
        s.view.retryRequest()
        r.check(s.view.render().kind == "loading" && !first.sourceIsCurrent(),
                n + "/retry retires only owned row", regression: true)
        r.check(second.render().contexts == other.contexts && other.sourceIsCurrent(),
                n + "/other row remains visible and annotatable")
        await s.view.run()
        r.check(s.loader.calls == 2 && second.render().contexts == other.contexts,
                n + "/owned retry reuses original repository cache without global invalidation")
        r.finish(s.loader)
    }
}
