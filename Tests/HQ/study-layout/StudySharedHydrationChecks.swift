import Foundation

enum HydrationProbeError: Error { case deliberate }
struct HydrationOutcome: Equatable {
    let kind: String
    let bodies: [String]
    static let cancelled = Self(kind: "cancelled", bodies: [])
    static let stale = Self(kind: "stale", bodies: [])
}
@MainActor final class HydrationBoundary {
    struct Pending {
        let link: LibraryStudyLink
        let version: LibraryTextVersionSelection?
        let continuation: CheckedContinuation<[LibraryTextSegment], Error>
    }
    var generation: UInt64 = 1
    var graphCalls = 0
    var calls = 0
    var active = 0
    var maximumActive = 0
    var pending: [Int: Pending] = [:]
    var cancellationSignals: Set<Int> = []
    var outcomes: [String: HydrationOutcome] = [:]
    var tasks: [String: Task<HydrationOutcome, Never>] = [:]
    func load(_ link: LibraryStudyLink, _ version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment] {
        calls += 1
        let id = calls
        active += 1
        maximumActive = max(maximumActive, active)
        defer { active -= 1 }
        // Intentionally cancellation resistant: a native callback may still own
        // its I/O slot until it actually returns after receiving cancellation.
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending[id] = .init(link: link, version: version, continuation: continuation)
            }
        } onCancel: {
            Task { @MainActor in self.cancellationSignals.insert(id) }
        }
    }
    func release(_ id: Int, failure: Bool = false) {
        guard let item = pending.removeValue(forKey: id) else { return }
        if failure { item.continuation.resume(throwing: HydrationProbeError.deliberate) }
        else {
            let body = "load:\(id)|\(item.link.source.locator.backend.rawValue)|\(item.version?.title ?? "default")"
            item.continuation.resume(returning: [
                .init(locator: item.link.source.locator, heRef: nil, primaryText: body, translation: nil)
            ])
        }
    }
    func releaseAll(failure: Bool = false) {
        for id in pending.keys.sorted() { release(id, failure: failure) }
    }
    func start(_ name: String, repository: LibraryStudyRepository, link: LibraryStudyLink,
               version: LibraryTextVersionSelection? = nil) {
        precondition(tasks[name] == nil)
        tasks[name] = Task { @MainActor in
            let result: HydrationOutcome
            do {
                result = .init(kind: "returned", bodies: try await repository.text(for: link, version: version).map(\.primaryText))
            } catch is CancellationError { result = .cancelled }
            catch LibraryBackendError.staleRequest { result = .stale }
            catch { result = .init(kind: "error", bodies: [String(describing: error)]) }
            outcomes[name] = result
            return result
        }
    }
    func drain() async {
        for _ in 0..<160 { await Task.yield() }
    }
    func finishAll(failure: Bool = false) async {
        for _ in 0..<20 {
            await drain()
            releaseAll(failure: failure)
            await drain()
            if outcomes.count == tasks.count && pending.isEmpty { break }
        }
    }
}

@main struct StudySharedHydrationChecks {
    static let cases = [
        "exact_work_identity", "same_target_coalesces", "different_links_share_target", "version_backend_isolation",
        "cancel_one_waiter", "cancel_all_retry", "resource_change_rejects",
        "explicit_invalidation_rejects", "shared_failure_retry", "bounded_distinct_targets",
        "queued_cancel_never_loads", "noncooperative_cancel_keeps_slots", "cancelled_before_entry",
    ]
    static func locator(_ n: Int, backend: BackendID = .sefariaEmbedded) -> TextLocator {
        .init(backend: backend, workKey: "Rashi on Genesis", position: .canonicalRef("Rashi on Genesis 1:1:\(n)"))
    }
    static func link(_ n: Int = 1, id: String? = nil, backend: BackendID = .sefariaEmbedded) -> LibraryStudyLink {
        let target = locator(n, backend: backend)
        let source = LibraryRelatedSource(locator: target, displayRef: "Rashi", heRef: nil,
            category: "Commentary", type: "commentary", collectiveTitle: "Rashi", heCollectiveTitle: nil,
            primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
        let anchor = TextLocator(backend: backend, workKey: "Genesis", position: .canonicalRef("Genesis 1:\(id == nil ? 1 : 2)"))
        return .init(id: id ?? "relationship:\(n)", sourceLocators: [anchor], targetLocators: [target], source: source)
    }
    @MainActor static func run(_ name: String) async -> [String: Any] {
        let b = HydrationBoundary()
        let repo = LibraryStudyRepository(generation: { b.generation },
            graphLoader: { section in .init(sectionLocator: section.locator, links: [], unanchoredSources: []) },
            textLoader: { link, version in try await b.load(link, version) })
        var checks: [[String: Any]] = []
        func check(_ label: String, _ value: Bool, _ observed: String = "") {
            checks.append(["name": label, "pass": value, "observed": observed])
        }
        switch name {
        case "exact_work_identity":
            for (label, accepted) in await exactWorkChecks(b, textRepository: repo) { check(label, accepted) }
        case "same_target_coalesces", "different_links_share_target":
            b.start("a", repository: repo, link: link())
            b.start("b", repository: repo, link: name == "different_links_share_target" ? link(id: "second-anchor-link") : link())
            await b.drain()
            check("one original loader for simultaneous equal target/version", b.calls == 1, "\(b.calls)")
            await b.finishAll()
            check("both consumers receive identical original segments", b.outcomes["a"] == b.outcomes["b"] && b.outcomes["a"]?.kind == "returned")
            let before = b.calls
            b.start("warm", repository: repo, link: link())
            await b.finishAll()
            check("accepted value enters original bounded cache", b.calls == before && b.outcomes["warm"] == b.outcomes["a"])
        case "version_backend_isolation":
            b.start("a", repository: repo, link: link(), version: .init(title: "edition-a", language: "he"))
            b.start("b", repository: repo, link: link(), version: .init(title: "edition-b", language: "he"))
            b.start("c", repository: repo, link: link(backend: .sefaria), version: .init(title: "edition-a", language: "he"))
            await b.drain()
            check("distinct versions and backends retain separate original loads", b.calls == 3, "\(b.calls)")
            await b.finishAll()
            check("all three exact values remain separate", Set(b.outcomes.values.map(\.bodies)).count == 3 && b.outcomes.values.allSatisfy { $0.kind == "returned" })
            let before = b.calls
            b.start("warm-a", repository: repo, link: link(), version: .init(title: "edition-a", language: "he"))
            b.start("warm-b", repository: repo, link: link(), version: .init(title: "edition-b", language: "he"))
            await b.finishAll()
            check("version-specific cached values are retained", b.calls == before && b.outcomes["warm-a"] == b.outcomes["a"] && b.outcomes["warm-b"] == b.outcomes["b"])
        case "cancel_one_waiter":
            b.start("a", repository: repo, link: link())
            b.start("b", repository: repo, link: link())
            await b.drain()
            b.tasks["a"]?.cancel()
            await b.drain()
            check("cancelled consumer returns before native callback", b.outcomes["a"] == .cancelled)
            check("remaining consumer keeps native request alive", b.cancellationSignals.isEmpty, "\(b.cancellationSignals)")
            await b.finishAll()
            check("remaining consumer succeeds", b.outcomes["b"]?.kind == "returned")
            check("one shared native loader", b.calls == 1, "\(b.calls)")
        case "cancel_all_retry":
            b.start("a", repository: repo, link: link())
            b.start("b", repository: repo, link: link())
            await b.drain()
            b.tasks["a"]?.cancel(); b.tasks["b"]?.cancel()
            await b.drain()
            check("both cancelled consumers return promptly", b.outcomes["a"] == .cancelled && b.outcomes["b"] == .cancelled)
            check("last consumer cancels the single original loader", b.cancellationSignals.count == 1 && b.calls == 1, "\(b.cancellationSignals)/\(b.calls)")
            await b.finishAll()
            let before = b.calls
            b.start("retry", repository: repo, link: link())
            await b.drain()
            check("abandoned value never seeds cache", b.calls == before + 1)
            await b.finishAll()
            check("live retry succeeds", b.outcomes["retry"]?.kind == "returned")
        case "resource_change_rejects", "explicit_invalidation_rejects":
            b.start("a", repository: repo, link: link())
            b.start("b", repository: repo, link: link())
            await b.drain()
            if name == "resource_change_rejects" { b.generation += 1 }
            else { repo.invalidate() }
            await b.finishAll()
            check("both consumers retain original stale-request semantics", b.outcomes["a"] == .stale && b.outcomes["b"] == .stale)
            let before = b.calls
            b.start("fresh", repository: repo, link: link())
            await b.drain()
            check("invalidated value cannot populate cache", b.calls == before + 1)
            await b.finishAll()
            check("fresh resource can reload successfully", b.outcomes["fresh"]?.kind == "returned")
        case "shared_failure_retry":
            b.start("a", repository: repo, link: link())
            b.start("b", repository: repo, link: link())
            await b.drain()
            check("failed load is shared, not duplicated", b.calls == 1, "\(b.calls)")
            await b.finishAll(failure: true)
            check("both consumers receive the original failure", b.outcomes["a"]?.kind == "error" && b.outcomes["b"] == b.outcomes["a"])
            let before = b.calls
            b.start("retry", repository: repo, link: link())
            await b.drain()
            check("failure is not cached", b.calls == before + 1)
            await b.finishAll()
            check("retry succeeds", b.outcomes["retry"]?.kind == "returned")
        case "bounded_distinct_targets":
            for n in 1...12 { b.start("r\(n)", repository: repo, link: link(n)) }
            await b.drain()
            check("only three original loads enter before any finish", b.calls == 3, "\(b.calls)")
            await b.finishAll()
            check("all twelve requested targets are delivered once", b.calls == 12 && b.outcomes.count == 12 && b.outcomes.values.allSatisfy { $0.kind == "returned" })
            check("repository-wide physical concurrency stays at three", b.maximumActive == 3, "\(b.maximumActive)")
        case "queued_cancel_never_loads":
            for n in 1...3 { b.start("r\(n)", repository: repo, link: link(n)) }
            await b.drain()
            b.start("queued", repository: repo, link: link(4))
            await b.drain()
            b.tasks["queued"]?.cancel()
            await b.drain()
            check("queued consumer cancellation returns promptly", b.outcomes["queued"] == .cancelled)
            check("cancelled queued request never calls native loader", b.calls == 3, "\(b.calls)")
            await b.finishAll()
            check("active consumers remain valid", (1...3).allSatisfy { b.outcomes["r\($0)"]?.kind == "returned" })
        case "noncooperative_cancel_keeps_slots":
            for n in 1...3 { b.start("old\(n)", repository: repo, link: link(n)) }
            await b.drain()
            for n in 1...3 { b.tasks["old\(n)"]?.cancel() }
            await b.drain()
            let old = b.pending.keys.sorted()
            for n in 4...6 { b.start("new\(n)", repository: repo, link: link(n)) }
            await b.drain()
            check("cancellation does not free a native slot before actual return", b.calls == 3 && b.active == 3, "\(b.calls)/\(b.active)")
            for id in old { b.release(id) }
            await b.finishAll()
            check("new requests start after native owners finish", (4...6).allSatisfy { b.outcomes["new\($0)"]?.kind == "returned" })
            check("no oversubscription from late cancelled callbacks", b.maximumActive == 3, "\(b.maximumActive)")
            check("old consumers stay cancelled", (1...3).allSatisfy { b.outcomes["old\($0)"] == .cancelled })
        case "cancelled_before_entry":
            b.start("cancelled", repository: repo, link: link())
            b.tasks["cancelled"]?.cancel()
            await b.drain()
            check("pre-cancelled caller is rejected without loading", b.calls == 0 && b.outcomes["cancelled"] == .cancelled)
        default: check("known exact case", false, name)
        }
        await b.finishAll()
        check("every caller reaches a terminal outcome", b.outcomes.count == b.tasks.count, "\(b.outcomes.count)/\(b.tasks.count)")
        check("every native continuation is closed", b.pending.isEmpty && b.active == 0, "\(b.pending.count)/\(b.active)")
        return ["case": name, "status": checks.allSatisfy { $0["pass"] as? Bool == true } ? "PASS" : "FAIL",
            "checks": checks, "assertions": checks.count, "loader_calls": b.calls, "maximum_native_active": b.maximumActive,
            "app_runtime_executed": false, "provider_runtime_executed": false]
    }
    @MainActor static func exactWorkChecks(
        _ boundary: HydrationBoundary, textRepository: LibraryStudyRepository
    ) async -> [(String, Bool)] {
        var checks: [(String, Bool)] = []
        func check(_ label: String, _ passed: Bool) { checks.append((label, passed)) }
        func locator(_ work: String, _ ref: String) -> TextLocator {
            .init(backend: .sefaria, workKey: work, position: .canonicalRef(ref))
        }
        func segment(_ locator: TextLocator) -> LibraryTextSegment {
            .init(locator: locator, heRef: nil, primaryText: locator.workKey, translation: nil)
        }
        func section(_ locator: TextLocator, _ segments: [TextLocator]) -> LibraryTextSection {
            .init(locator: locator, displayRef: locator.position.description, heRef: nil,
                  segments: segments.map(segment), previous: nil, next: nil, versions: [], links: [], origin: .offline)
        }
        func source(_ target: TextLocator) -> LibraryRelatedSource {
            .init(locator: target, displayRef: "Witness", heRef: nil, category: "Commentary", type: "commentary",
                  collectiveTitle: nil, heCollectiveTitle: nil, primaryText: nil, translation: nil,
                  versionTitle: nil, heVersionTitle: nil, license: nil, anchorRefs: ["Work 1:1"])
        }
        func invalid(_ operation: () async throws -> Void) async -> Bool {
            do { try await operation(); return false }
            catch LibraryBackendError.invalidResponse { return true }
            catch { return false }
        }

        let baseA = locator("R\u{00E9}sum\u{00E9}", "Work 1")
        let baseB = locator("Re\u{0301}sume\u{0301}", "Work 1")
        let anchorA = locator(baseA.workKey, "Work 1:1")
        let anchorB = locator(baseB.workKey, "Work 1:1")
        let targetA = locator("Expos\u{00E9}", "Witness 1:1")
        let targetB = locator("Expose\u{0301}", "Witness 1:1")
        let fromA = source(targetA), fromB = source(targetB)
        let linkA = LibraryStudyLink(id: "first", sourceLocators: [anchorA], targetLocators: [targetA], source: fromA)
        let linkB = LibraryStudyLink(id: "second", sourceLocators: [anchorA], targetLocators: [targetB], source: fromB)
        let laterA = LibraryStudyLink(id: "later", sourceLocators: [anchorA], targetLocators: [targetA], source: fromA)
        let groupA = linkA.groupID, groupB = linkB.groupID
        let graph = LibraryStudyGraph(sectionLocator: baseA, links: [linkA, linkB, laterA], unanchoredSources: [])
        check("fixture makes Swift-normalized but byte-distinct works and group IDs",
              anchorA == anchorB && targetA == targetB && groupA == groupB && !groupA.utf8.elementsEqual(groupB.utf8))

        let sourceSection = section(baseA, [anchorB, anchorA])
        let mapped = LibraryStudyGraphMapper.graph(for: sourceSection, sources: [fromA, fromB, fromA])
        check("foreign source segment cannot supply an anchor",
              mapped.links.first?.sourceLocators.map { Data($0.workKey.utf8) } == [Data(baseA.workKey.utf8)])
        check("byte-distinct related works survive deduplication in provider order",
              mapped.links.map { Data($0.source.locator.workKey.utf8) } == [Data(targetA.workKey.utf8), Data(targetB.workKey.utf8)])
        check("own group keeps original relationship order",
              graph.orderedLinks(for: anchorA, groups: [groupA]).map(\.id) == ["first", "later"])
        check("selected order and duplicate suppression are byte-exact",
              graph.orderedLinks(for: anchorA, groups: [groupB, groupA, groupB]).map(\.id) == ["second", "first", "later"])
        check("foreign work cannot query source link ordering", graph.orderedLinks(for: anchorB, groups: [groupA]).isEmpty)

        let index = LibraryStudyPresentationIndex(graph: graph, sourceLocators: [anchorB, anchorA, anchorA])
        check("foreign work cannot drive commentary display or semantic scrolling",
              !index.hasDisplayedLinks(for: anchorB, groups: [groupA])
                && index.displayedLinks(for: anchorB, groups: [groupA]).isEmpty
                && index.paneTarget(for: anchorB, groups: [groupA]) == nil)
        check("byte-exact group selection still follows its first actual source row",
              index.displayedLinks(for: anchorA, groups: [groupB, groupA]).map(\.id) == ["second", "first", "later"]
                && index.paneTarget(for: anchorA, groups: [groupB]).map { Data($0.utf8) } == Data(anchorA.persistenceKey.utf8))

        let targets = section(locator(targetA.workKey, "Witness 1"), [targetB, targetA])
        check("target section emits only same-work segments",
              LibraryStudyGraphMapper.targetSegments(in: targets, for: linkA).map(\.primaryText).map { Data($0.utf8) }
                == [Data(targetA.workKey.utf8)])
        check("foreign target section cannot return an otherwise exact segment",
              LibraryStudyGraphMapper.targetSegments(in: section(targetB, [targetA]), for: linkA).isEmpty)

        let graphRepository = LibraryStudyRepository(generation: { boundary.generation }, graphLoader: { input in
            boundary.graphCalls += 1
            return .init(sectionLocator: input.locator, links: [], unanchoredSources: [])
        }, textLoader: { _, _ in [] })
        _ = try? await graphRepository.graph(for: section(baseA, [anchorA]))
        let otherGraph = try? await graphRepository.graph(for: section(baseB, [anchorB]))
        check("graph cache separates work aliases and returns the second provider's work",
              boundary.graphCalls == 2 && otherGraph.map { Data($0.sectionLocator.workKey.utf8) } == Data(baseB.workKey.utf8))
        _ = try? await graphRepository.graph(for: section(baseB, [anchorB]))
        check("same-work graph still hits its cache", boundary.graphCalls == 2)

        let foreignAnchor = LibraryStudyLink(id: "foreign", sourceLocators: [anchorB],
            targetLocators: [targetA], source: fromA)
        for (label, invalidGraph) in [
            ("foreign section result", LibraryStudyGraph(sectionLocator: baseB, links: [], unanchoredSources: [])),
            ("foreign source anchor result", LibraryStudyGraph(sectionLocator: baseA, links: [foreignAnchor], unanchoredSources: []))
        ] {
            let invalidRepository = LibraryStudyRepository(generation: { boundary.generation },
                graphLoader: { _ in invalidGraph }, textLoader: { _, _ in [] })
            check(label + " is refused by the repository", await invalid {
                _ = try await invalidRepository.graph(for: section(baseA, [anchorA]))
            })
        }

        boundary.start("exact-a", repository: textRepository, link: linkA)
        boundary.start("exact-b", repository: textRepository, link: linkB)
        await boundary.finishAll()
        check("in-flight text requests and bodies stay separate across work aliases",
              boundary.calls == 2 && boundary.outcomes["exact-a"]?.kind == "returned"
                && boundary.outcomes["exact-b"]?.kind == "returned"
                && boundary.outcomes["exact-a"] != boundary.outcomes["exact-b"])
        boundary.start("warm-b", repository: textRepository, link: linkB)
        await boundary.finishAll()
        check("exact warm text reuses the second work only",
              boundary.calls == 2 && boundary.outcomes["warm-b"] == boundary.outcomes["exact-b"])

        let mismatchedTargets = LibraryStudyLink(id: "bad-link", sourceLocators: [anchorA],
            targetLocators: [targetB], source: fromA)
        let immediateText = LibraryStudyRepository(generation: { boundary.generation },
            graphLoader: { _ in graph }, textLoader: { link, _ in [segment(link.source.locator)] })
        _ = try? await immediateText.text(for: linkB)
        check("foreign target cannot borrow preloaded text from an otherwise matching link", await invalid {
            _ = try await immediateText.text(for: mismatchedTargets)
        })

        let invalidText = LibraryStudyRepository(generation: { boundary.generation },
            graphLoader: { _ in graph }, textLoader: { _, _ in [segment(targetB)] })
        check("cold linked text refuses a byte-distinct result work", await invalid {
            _ = try await invalidText.text(for: linkA)
        })

        let fallback = LibraryStudyRepository(generation: { boundary.generation },
            graphLoader: { _ in graph }, textLoader: { link, _ in [segment(link.source.locator)] })
        let emptyA = LibraryStudyLink(id: linkA.id, sourceLocators: [anchorA], targetLocators: [], source: fromA)
        let emptyB = LibraryStudyLink(id: linkB.id, sourceLocators: [anchorA], targetLocators: [], source: fromB)
        let fallbackA = try? await fallback.text(for: emptyA)
        let fallbackB = try? await fallback.text(for: emptyB)
        check("empty-target provider fallback still works and stays scoped to the declared work",
              fallbackA?.first.map { Data($0.locator.workKey.utf8) } == Data(targetA.workKey.utf8)
                && fallbackB?.first.map { Data($0.locator.workKey.utf8) } == Data(targetB.workKey.utf8))
        return checks
    }

    @MainActor static func main() async {
        guard CommandLine.arguments.count == 2, cases.contains(CommandLine.arguments[1]) else {
            print("{\"status\":\"FIXTURE_ERROR\",\"error\":\"known case required\"}"); exit(2)
        }
        let result = await run(CommandLine.arguments[1])
        print(String(decoding: try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
        exit(result["status"] as? String == "PASS" ? 0 : 1)
    }
}
