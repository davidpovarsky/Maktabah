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
    let completedCases: [String]
}
@MainActor final class Reporter {
    var checks: [NativeObservation.Check] = []
    var completedCases: [String] = []
    func completeCase(_ name: String) { completedCases.append(name) }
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
    var requested: [String] = []
    var active = 0
    var peak = 0
    var cancelled: Set<Int> = []
    private var cancellationWaits: [(Int, CheckedContinuation<Void, Never>)] = []
    var pending: [Int: Pending] = [:]
    var automatic = true
    var fail = false
    var label = "original"
    private var waits: [(Int, CheckedContinuation<Void, Never>)] = []
    func load(_ link: LibraryStudyLink) async throws -> [LibraryTextSegment] {
        calls += 1
        requested.append(link.id)
        active += 1; peak = max(peak, active)
        defer { active -= 1 }
        let ordinal = calls
        if automatic {
            awaken()
            if fail { throw LibraryBackendError.invalidResponse("controlled \(label) failure") }
            return Self.segments(link, label: label)
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending[ordinal] = Pending(link: link, continuation: continuation)
                awaken()
            }
        } onCancel: {
            // Deliberately keep the native callback pending after cancellation.
            Task { @MainActor [weak self] in self?.observedCancellation(ordinal) }
        }
    }
    private func observedCancellation(_ ordinal: Int) {
        cancelled.insert(ordinal)
        let ready = cancellationWaits.filter { cancelled.count >= $0.0 }
        cancellationWaits.removeAll { cancelled.count >= $0.0 }
        for (_, continuation) in ready { continuation.resume() }
    }
    func waitForCancellations(_ count: Int) async {
        if cancelled.count >= count { return }
        await withCheckedContinuation { cancellationWaits.append((count, $0)) }
    }
    func finishPending(label: String) {
        automatic = true
        for ordinal in pending.keys.sorted() { complete(ordinal, label: label) }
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


@MainActor struct VisibilityPublication {
    let id: UUID
    let setVisible: @MainActor (LibraryStudyLink, Bool) -> Void
    let load: @MainActor (LibraryStudyLink) async -> Void
    let retire: @MainActor () -> Void
    let isCurrent: @MainActor () -> Bool
}

@main struct StudyLinkedTextVisibilityChecks {
    @MainActor static func main() async throws {
        let r = Reporter()
        let candidate = CommandLine.arguments[2] == "candidate"
        for backend in BackendID.allCases {
            await noVisible(backend, r)
            await visibleSubset(backend, r)
            if candidate {
                await loadedAndFailedRetention(backend, r)
                await hiddenCancellation(backend, r)
                await sharedTarget(backend, r)
                await cancelledPhysicalSlots(backend, r)
                await equalRequestReplacement(backend, r)
                await wholeRowRetirement(backend, r)
                for transition in ["provider", "unit", "edition", "mode", "exact-source-bytes", "generation"] {
                    await staleVisibility(backend, transition, r)
                }
            }
        }
        r.check(r.pending == 0, "shared/final-provider-callbacks-drained", "pending=\(r.pending)")
        let checks = r.checks
        let result = NativeObservation(schemaVersion: 1,
            scope: "exact production visibility/state methods and complete original repository; native scroll visibility is an injected observation, not rendered UI acceptance",
            providers: BackendID.allCases.map(\.rawValue), checks: checks, total: checks.count,
            passed: checks.filter(\.passed).count, failed: checks.filter { !$0.passed }.count,
            loaderCalls: r.loaderCalls, pendingProviderCallbacks: r.pending,
            nativeUIExecuted: false, originalProviderExecuted: false, completedCases: r.completedCases)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
    }

    @MainActor static func links(_ backend: BackendID, count: Int = 8) -> [LibraryStudyLink] {
        (0..<count).map { Setup.link(backend, unit: 20 + $0, id: "opaque-\($0)") }
    }
    @MainActor static func surface(_ setup: Setup, _ links: [LibraryStudyLink]) -> LinkedTextsBoundary {
        setup.view.replacing(links: links)
    }
    @MainActor static func current(_ view: LinkedTextsBoundary) -> VisibilityPublication {
        guard let value = view.capture() else { fatalError("The original publication did not become current") }
        return value
    }
    @MainActor static func checkText(_ view: LinkedTextsBoundary, _ link: LibraryStudyLink,
                                    _ label: String, _ name: String, _ r: Reporter) {
        let rendered = view.render(link)
        let segment = ControlledProvider.segments(link, label: label)[0]
        let expected = LibraryPresentationPolicy.text(source: segment.sourceText,
            translation: segment.translation, mode: view.reader.currentReaderTextMode)
        r.check(rendered.kind == "text" && !rendered.contexts.isEmpty, name + "/text")
        r.check(rendered.sourceIsCurrent(), name + "/annotation-source")
        r.check(rendered.contexts.allSatisfy {
            $0.locator == segment.locator && $0.isValid
                && SourceTextIdentity.sameBytes($0.documentText, expected)
        }, name + "/exact-target-document")
        r.check(SourceTextIdentity.sameBytes(rendered.contexts.map(\.text).joined(), expected),
            name + "/complete-original-fragments")
    }

    // Test-only observation of the complete original repository. It waits for
    // actual coalesced consumers instead of assuming Task scheduling order.
    @MainActor static func consumerCount(_ repository: LibraryStudyRepository) -> Int? {
        guard let coordinator = Mirror(reflecting: repository).children.first(where: { $0.label == "textRequests" })?.value,
              let requests = Mirror(reflecting: coordinator).children.first(where: { $0.label == "requests" })?.value else { return nil }
        var count = 0
        for entry in Mirror(reflecting: requests).children {
            guard let request = Mirror(reflecting: entry.value).children.first(where: { $0.label == "value" })?.value,
                  let consumers = Mirror(reflecting: request).children.first(where: { $0.label == "consumers" })?.value as? Set<UUID>
            else { return nil }
            count += consumers.count
        }
        return count
    }
    @MainActor static func waitForConsumers(_ count: Int, _ repository: LibraryStudyRepository) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while clock.now < deadline {
            guard let actual = consumerCount(repository) else { return false }
            if actual == count { return true }
            await Task.yield()
        }
        return consumerCount(repository) == count
    }

    @MainActor static func noVisible(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let items = links(backend)
        let view = surface(s, items)
        let n = "paired/\(backend.rawValue)/no-visible"
        await view.begin()
        r.check(s.loader.calls == 0, n + "/zero-body-requests", regression: true, "actual=\(s.loader.calls)")
        r.check(view.loadedIDs.isEmpty, n + "/no-hidden-body-publication", regression: true)
        r.check(items.allSatisfy { view.render($0).kind == "loading" }, n + "/original-placeholders", regression: true)
        r.check(view.capture()?.isCurrent() == true, n + "/current-request-publication")
        r.check(s.loader.pending.isEmpty && s.loader.active == 0, n + "/provider-drained")
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func visibleSubset(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let items = links(backend)
        let view = surface(s, items)
        let n = "paired/\(backend.rawValue)/visible-subset"
        await view.begin()
        let publication = current(view)
        for index in [2, 5] {
            publication.setVisible(items[index], true)
            await publication.load(items[index])
        }
        let wanted = Set([items[2].id, items[5].id])
        r.check(s.loader.calls == 2, n + "/only-visible-requests", regression: true, "actual=\(s.loader.calls)")
        r.check(Set(s.loader.requested) == wanted, n + "/exact-visible-targets", regression: true)
        r.check(Set(view.loadedIDs) == wanted, n + "/only-visible-bodies", regression: true)
        checkText(view, items[2], "original", n + "/first", r)
        checkText(view, items[5], "original", n + "/second", r)
        let count = s.loader.calls
        let contexts = view.render(items[2]).contexts
        publication.setVisible(items[2], false)
        r.check(view.render(items[2]).contexts == contexts, n + "/per-link-hide-retains-body")
        publication.setVisible(items[2], true)
        await publication.load(items[2])
        await publication.load(items[2])
        r.check(s.loader.calls == count && view.render(items[2]).contexts == contexts,
            n + "/reentry-and-repeated-visibility-reuse")
        r.check(current(view).id == publication.id && publication.isCurrent(),
            n + "/visibility-does-not-replace-publication")
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func loadedAndFailedRetention(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let items = links(backend)
        let view = surface(s, items)
        let n = "candidate/\(backend.rawValue)/loaded-error-retention"
        await view.begin()
        let publication = current(view)
        s.loader.fail = true
        publication.setVisible(items[1], true)
        await publication.load(items[1])
        r.check(view.render(items[1]).kind == "error" && s.loader.calls == 1, n + "/real-error")
        publication.setVisible(items[1], false)
        publication.setVisible(items[1], true)
        await publication.load(items[1])
        r.check(view.render(items[1]).kind == "error" && s.loader.calls == 1, n + "/visibility-preserves-error")
        s.loader.fail = false
        publication.setVisible(items[3], true)
        await publication.load(items[3])
        checkText(view, items[3], "original", n + "/other-visible-body", r)
        r.check(view.render(items[1]).kind == "error" && current(view).id == publication.id,
            n + "/success-does-not-clear-other-error")
        view.retryRequest()
        r.check(!publication.isCurrent() && view.capture() == nil, n + "/retry-revokes-old-publication-before-task")
        await view.begin()
        let next = current(view)
        r.check(next.id != publication.id && view.loadedIDs.isEmpty && view.failedIDs.isEmpty,
            n + "/retry-creates-new-empty-publication")
        publication.setVisible(items[1], true)
        await publication.load(items[1])
        r.check(s.loader.calls == 2, n + "/obsolete-retry-callback-does-not-fetch")
        next.setVisible(items[1], true)
        await next.load(items[1])
        checkText(view, items[1], "original", n + "/explicit-retry", r)
        r.check(s.loader.calls == 3, n + "/failed-request-can-retry")
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func hiddenCancellation(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend, automatic: false)
        let items = links(backend)
        let view = surface(s, items)
        let n = "candidate/\(backend.rawValue)/hidden-cancellation"
        await view.begin()
        let publication = current(view)
        publication.setVisible(items[0], true)
        let task = Task { @MainActor in await publication.load(items[0]) }
        await s.loader.waitForCalls(1)
        publication.setVisible(items[0], false)
        task.cancel()
        await s.loader.waitForCancellations(1)
        r.check(s.loader.pending.count == 1, n + "/noncooperative-physical-load-retained")
        s.loader.complete(1, label: "obsolete")
        await task.value
        r.check(view.loadedIDs.isEmpty && view.failedIDs.isEmpty, n + "/late-hidden-completion-not-published")
        r.check(current(view).id == publication.id, n + "/hide-keeps-request-publication")
        s.loader.automatic = true
        publication.setVisible(items[0], true)
        await publication.load(items[0])
        r.check(s.loader.calls == 2, n + "/cancelled-value-not-cached")
        checkText(view, items[0], "original", n + "/fresh-reentry", r)
        r.check(s.loader.active == 0 && s.loader.pending.isEmpty, n + "/no-physical-load-leak")
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func sharedTarget(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend, automatic: false)
        let first = Setup.link(backend, unit: 80, id: "first-relation")
        let second = Setup.link(backend, unit: 80, id: "second-relation")
        let a = surface(s, [first])
        let b = LinkedTextsBoundary(links: [second], model: s.model, reader: s.reader)
        let n = "candidate/\(backend.rawValue)/shared-target"
        await a.begin(); await b.begin()
        let pa = current(a); let pb = current(b)
        pa.setVisible(first, true); pb.setVisible(second, true)
        let ta = Task { @MainActor in await pa.load(first) }
        let tb = Task { @MainActor in await pb.load(second) }
        await s.loader.waitForCalls(1)
        r.check(await waitForConsumers(2, s.repository), n + "/two-actual-coalesced-consumers")
        pa.setVisible(first, false); ta.cancel()
        s.loader.complete(1, label: "shared")
        await ta.value; await tb.value
        r.check(s.loader.calls == 1 && s.loader.cancelled.isEmpty, n + "/one-physical-load-survives-one-hidden-consumer")
        r.check(a.loadedIDs.isEmpty && a.failedIDs.isEmpty, n + "/hidden-consumer-has-no-publication")
        checkText(b, second, "shared", n + "/visible-consumer", r)
        pa.setVisible(first, true)
        await pa.load(first)
        r.check(s.loader.calls == 1, n + "/reentry-uses-shared-validated-cache")
        checkText(a, first, "shared", n + "/reentered-consumer", r)
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func cancelledPhysicalSlots(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend, automatic: false)
        let items = links(backend, count: 6)
        let view = surface(s, items)
        let n = "candidate/\(backend.rawValue)/cancelled-slot-budget"
        await view.begin()
        let publication = current(view)
        var tasks: [Task<Void, Never>] = []
        for link in items {
            publication.setVisible(link, true)
            tasks.append(Task { @MainActor in await publication.load(link) })
        }
        await s.loader.waitForCalls(3)
        r.check(await waitForConsumers(6, s.repository), n + "/all-visible-consumers-admitted")
        r.check(s.loader.calls == 3 && s.loader.peak == 3, n + "/original-global-three-slot-limit")
        for (index, link) in items.enumerated() {
            publication.setVisible(link, false); tasks[index].cancel()
        }
        await s.loader.waitForCancellations(3)
        for task in tasks { await task.value }
        publication.setVisible(items[5], true)
        let fresh = Task { @MainActor in await publication.load(items[5]) }
        r.check(await waitForConsumers(1, s.repository), n + "/fresh-consumer-queued")
        r.check(s.loader.calls == 3 && s.loader.pending.count == 3, n + "/cancelled-native-callbacks-still-own-slots")
        s.loader.finishPending(label: "cancelled")
        await fresh.value
        r.check(s.loader.calls == 4 && s.loader.peak == 3, n + "/fresh-work-starts-after-physical-release")
        r.check(Set(view.loadedIDs) == Set([items[5].id]) && view.failedIDs.isEmpty,
            n + "/only-reentered-visible-body-published")
        checkText(view, items[5], "original", n + "/fresh-queued-body", r)
        r.check(s.loader.active == 0 && s.loader.pending.isEmpty, n + "/all-cancelled-work-drained")
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func equalRequestReplacement(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend, automatic: false)
        let link = links(backend)[0]
        let view = surface(s, [link])
        let n = "candidate/\(backend.rawValue)/equal-request-replacement"
        await view.begin()
        let old = current(view)
        old.setVisible(link, true)
        let oldTask = Task { @MainActor in await old.load(link) }
        await s.loader.waitForCalls(1)
        await view.begin()
        let next = current(view)
        r.check(old.id != next.id && !old.isCurrent() && next.isCurrent(), n + "/fresh-UUID-retires-identical-request")
        old.setVisible(link, true)
        await next.load(link)
        r.check(view.loadedIDs.isEmpty && s.loader.calls == 1, n + "/old-visibility-cannot-authorize-new-publication")
        next.setVisible(link, true)
        let newTask = Task { @MainActor in await next.load(link) }
        r.check(await waitForConsumers(2, s.repository), n + "/new-publication-joins-actual-shared-load")
        s.loader.complete(1, label: "current-shared")
        await oldTask.value; await newTask.value
        old.retire()
        r.check(current(view).id == next.id, n + "/old-disappearance-cannot-retire-new-publication")
        r.check(s.loader.calls == 1, n + "/replacement-shares-original-load")
        checkText(view, link, "current-shared", n + "/current-only", r)
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func wholeRowRetirement(_ backend: BackendID, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let items = links(backend)
        let view = surface(s, items)
        let n = "candidate/\(backend.rawValue)/whole-row-retirement"
        await view.begin()
        let old = current(view)
        old.setVisible(items[2], true); await old.load(items[2])
        let retainedContext = view.render(items[2])
        old.retire()
        r.check(view.capture() == nil && view.loadedIDs.isEmpty && view.failedIDs.isEmpty,
            n + "/parent-disappearance-retires-local-state")
        r.check(!old.isCurrent() && !retainedContext.sourceIsCurrent(), n + "/retired-source-authority-revoked")
        old.setVisible(items[2], true); await old.load(items[2])
        r.check(s.loader.calls == 1, n + "/late-disappeared-row-callback-does-not-fetch")
        await view.begin()
        let next = current(view)
        r.check(next.id != old.id && view.loadedIDs.isEmpty, n + "/fresh-mounted-row-publication")
        await next.load(items[2])
        r.check(view.loadedIDs.isEmpty, n + "/remount-needs-fresh-visibility")
        next.setVisible(items[2], true); await next.load(items[2])
        r.check(s.loader.calls == 1, n + "/original-bounded-cache-survives-row-retirement")
        checkText(view, items[2], "original", n + "/fresh-row-body", r)
        r.finish(s.loader); r.completeCase(n)
    }

    @MainActor static func staleVisibility(_ backend: BackendID, _ transition: String, _ r: Reporter) async {
        let s = Setup(backend: backend)
        let items = links(backend)
        let view = surface(s, items)
        let n = "candidate/\(backend.rawValue)/stale-visibility-\(transition)"
        await view.begin()
        let old = current(view)
        switch transition {
        case "provider":
            let all = BackendID.allCases
            let other = all[(all.firstIndex(of: backend)! + 1) % all.count]
            s.reader.currentLocator = ReaderViewModel.locator(other, work: "original-work", unit: 7)
            s.reader.currentBook?.backendLocator = s.reader.currentLocator
        case "unit":
            s.reader.currentLocator = ReaderViewModel.locator(backend, work: "original-work", unit: 8)
            s.reader.currentContentId = 8
        case "edition": s.reader.selectedTextVersion = .init(title: "Another exact edition", language: "he")
        case "mode": s.reader.currentReaderTextMode = .both
        case "exact-source-bytes": s.reader.contentText = "ש\u{05B0}\u{05C1} מקור ראשי unchanged"
        case "generation": BackendCoordinator.shared.generation += 1
        default: fatalError("Unknown source transition")
        }
        r.check(!old.isCurrent(), n + "/old-publication-invalid-before-task")
        old.setVisible(items[0], true)
        await old.load(items[0])
        r.check(s.loader.calls == 0, n + "/stale-visible-callback-cannot-fetch")
        r.check(view.loadedIDs.isEmpty && view.failedIDs.isEmpty, n + "/stale-visible-callback-cannot-publish")
        r.check(view.render(items[0]).kind == "loading", n + "/old-render-authority-not-reused")
        r.finish(s.loader); r.completeCase(n)
    }
}
