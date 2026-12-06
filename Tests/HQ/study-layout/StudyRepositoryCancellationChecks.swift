import Foundation

enum ProbeOutcome: String { case returned, cancelled, stale, other }
enum ProbeKind: String { case graph, text }
enum ProbeAction: String { case cancel, resume, generation, invalidate, entryCancel }
struct ProbeCase {
    let name: String
    let kind: ProbeKind
    let warm: Bool
    let action: ProbeAction
}

@MainActor final class GenerationBoundary {
    var generation: UInt64 = 1
    var calls = 0
    var pauseAt: Int?
    private var reached = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var resumeWaiter: CheckedContinuation<Void, Never>?

    func current() async -> UInt64 {
        calls += 1
        if calls == pauseAt {
            reached = true
            startWaiter?.resume()
            startWaiter = nil
            await withCheckedContinuation { resumeWaiter = $0 }
        }
        return generation
    }

    func waitUntilPaused() async {
        if reached { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func resume() throws {
        guard let waiter = resumeWaiter else {
            throw ProbeFailure.fixture("resource-generation boundary was not reached")
        }
        resumeWaiter = nil
        waiter.resume()
    }

    var waiting: Bool { startWaiter != nil || resumeWaiter != nil }
}

enum ProbeFailure: Error { case fixture(String) }

@main struct StudyRepositoryCancellationChecks {
    @MainActor final class Loads {
        var graph = 0
        var text = 0
        func count(_ kind: ProbeKind) -> Int { kind == .graph ? graph : text }
    }

    static let cases: [ProbeCase] = [
        .init(name: "graph_cold_cancel_validation", kind: .graph, warm: false, action: .cancel),
        .init(name: "graph_cached_cancel_validation", kind: .graph, warm: true, action: .cancel),
        .init(name: "text_cold_cancel_validation", kind: .text, warm: false, action: .cancel),
        .init(name: "text_cached_cancel_validation", kind: .text, warm: true, action: .cancel),
        .init(name: "graph_cold_valid_validation", kind: .graph, warm: false, action: .resume),
        .init(name: "graph_cached_valid_validation", kind: .graph, warm: true, action: .resume),
        .init(name: "text_cold_valid_validation", kind: .text, warm: false, action: .resume),
        .init(name: "text_cached_valid_validation", kind: .text, warm: true, action: .resume),
        .init(name: "graph_cold_resource_replaced", kind: .graph, warm: false, action: .generation),
        .init(name: "text_cold_resource_replaced", kind: .text, warm: false, action: .generation),
        .init(name: "graph_cached_invalidated", kind: .graph, warm: true, action: .invalidate),
        .init(name: "text_cached_invalidated", kind: .text, warm: true, action: .invalidate),
        .init(name: "graph_cancelled_before_entry", kind: .graph, warm: false, action: .entryCancel),
        .init(name: "text_cancelled_before_entry", kind: .text, warm: false, action: .entryCancel),
    ]

    static func locator(_ ref: String, work: String = "Genesis") -> TextLocator {
        .init(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef(ref))
    }

    @MainActor static func run(_ spec: ProbeCase) async throws -> [String: Any] {
        let clock = GenerationBoundary()
        let loads = Loads()
        let anchor = locator("Genesis 1:1")
        let target = locator("Rashi on Genesis 1:1:1", work: "Rashi on Genesis")
        let segment = LibraryTextSegment(locator: target, heRef: nil, primaryText: "פירוש מקורי לבדיקה", translation: nil)
        let section = LibraryTextSection(locator: locator("Genesis 1"), displayRef: "Genesis 1", heRef: nil,
            segments: [.init(locator: anchor, heRef: nil, primaryText: "מקור", translation: nil)],
            previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let source = LibraryRelatedSource(locator: target, displayRef: "Rashi", heRef: nil,
            category: "Commentary", type: "commentary", collectiveTitle: "Rashi", heCollectiveTitle: nil,
            primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
        let link = LibraryStudyLink(id: "fixture-original-api-link", sourceLocators: [anchor],
            targetLocators: [target], source: source)
        let graph = LibraryStudyGraph(sectionLocator: section.locator, links: [link], unanchoredSources: [])
        let repository = LibraryStudyRepository(generation: { await clock.current() },
            graphLoader: { _ in loads.graph += 1; return graph },
            textLoader: { _, _ in loads.text += 1; return [segment] })
        func read() async -> ProbeOutcome {
            do {
                if spec.kind == .graph {
                    let value = try await repository.graph(for: section)
                    guard value == graph else { return .other }
                } else {
                    let value = try await repository.text(for: link)
                    guard value == [segment] else { return .other }
                }
                return .returned
            } catch is CancellationError { return .cancelled }
            catch LibraryBackendError.staleRequest { return .stale }
            catch { return .other }
        }

        var checks: [[String: Any]] = []
        func check(_ name: String, _ pass: Bool, expected: String, observed: String) {
            checks.append(["name": name, "pass": pass, "expected": expected, "observed": observed])
        }
        if spec.warm {
            let initial = await read()
            check("original warmup returns exact graph/text", initial == .returned,
                expected: ProbeOutcome.returned.rawValue, observed: initial.rawValue)
            check("original warmup invokes one loader", loads.count(spec.kind) == 1,
                expected: "1", observed: String(loads.count(spec.kind)))
        }
        if spec.action != .entryCancel { clock.pauseAt = clock.calls + 2 }
        let task = Task { @MainActor in await read() }
        if spec.action == .entryCancel {
            task.cancel()
        } else {
            await clock.waitUntilPaused()
            switch spec.action {
            case .cancel: task.cancel()
            case .generation: clock.generation += 1
            case .invalidate: repository.invalidate()
            case .resume, .entryCancel: break
            }
            try clock.resume()
        }
        let outcome = await task.value
        let expected: ProbeOutcome = spec.action == .cancel || spec.action == .entryCancel
            ? .cancelled : spec.action == .generation || spec.action == .invalidate ? .stale : .returned
        check("result respects caller lifetime and original resource/epoch guards", outcome == expected,
            expected: expected.rawValue, observed: outcome.rawValue)
        let initialLoads = spec.action == .entryCancel ? 0 : 1
        check("only original expected loader ran before completion", loads.count(spec.kind) == initialLoads,
            expected: String(initialLoads), observed: String(loads.count(spec.kind)))
        if spec.action == .entryCancel {
            check("cancelled entry never probes resources", clock.calls == 0,
                expected: "0", observed: String(clock.calls))
        }
        clock.pauseAt = nil
        let restored = await read()
        check("subsequent live request returns original value", restored == .returned,
            expected: ProbeOutcome.returned.rawValue, observed: restored.rawValue)
        let expectedLoads: Int
        if spec.action == .entryCancel { expectedLoads = 1 }
        else if spec.action == .generation || spec.action == .invalidate
            || (spec.action == .cancel && !spec.warm) { expectedLoads = 2 }
        else { expectedLoads = 1 }
        check("cancelled miss cannot seed cache; valid cached value is preserved", loads.count(spec.kind) == expectedLoads,
            expected: String(expectedLoads), observed: String(loads.count(spec.kind)))
        let again = await read()
        check("restored value is reusable without duplicate loading",
            again == .returned && loads.count(spec.kind) == expectedLoads,
            expected: "returned/\(expectedLoads)", observed: "\(again.rawValue)/\(loads.count(spec.kind))")
        check("all deterministic continuations are closed", !clock.waiting, expected: "false", observed: String(clock.waiting))
        return ["case": spec.name, "status": checks.allSatisfy { $0["pass"] as? Bool == true } ? "PASS" : "FAIL",
            "checks": checks, "assertions": checks.count, "resource_probe_calls": clock.calls,
            "graph_loader_calls": loads.graph, "text_loader_calls": loads.text,
            "boundaries": ["original initializer generation callback", "explicit graph/text loader values"],
            "app_runtime_executed": false, "provider_runtime_executed": false, "performance_acceptance": false]
    }

    @MainActor static func main() async {
        do {
            guard CommandLine.arguments.count == 2,
                  let spec = cases.first(where: { $0.name == CommandLine.arguments[1] }) else {
                throw ProbeFailure.fixture("exact known case name required")
            }
            let result = try await run(spec)
            let bytes = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
            print(String(decoding: bytes, as: UTF8.self))
            exit(result["status"] as? String == "PASS" ? 0 : 1)
        } catch {
            let result: [String: Any] = ["status": "FIXTURE_ERROR", "error": String(describing: error)]
            let bytes = try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
            print(String(decoding: bytes, as: UTF8.self))
            exit(2)
        }
    }
}
