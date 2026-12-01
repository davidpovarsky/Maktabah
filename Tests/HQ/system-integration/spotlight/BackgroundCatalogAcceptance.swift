import Foundation
import OtzariaActionCore
import MaktabahBackgroundCore
#if os(Linux)
import Glibc
#else
import Darwin
#endif

/// Behavioral controls for the COMPLETE catalog service contract. Only external
/// provider/platform entry points are fixtures (see the companion boundary).
/// The original production service, admission checks and projection execute.
@main @MainActor enum BackgroundCatalogAcceptance {
    static var results: [[String: String]] = []

    static func require(_ value: Bool, _ message: String) throws {
        guard value else { throw CatalogFixtureError.assertion(message) }
    }
    static func check(_ name: String, _ body: @MainActor () async throws -> Void) async {
        CatalogProviderFixture.reset()
        do {
            try await body()
            results.append(["name": name, "status": "PASS"])
        } catch {
            results.append(["name": name, "status": "FAIL", "error": String(describing: error)])
        }
    }
    static func expectError(_ body: @MainActor () async throws -> Void,
                            matching: (any Error) -> Bool) async throws {
        do { try await body() }
        catch {
            try require(matching(error), "unexpected error: \(error)")
            return
        }
        throw CatalogFixtureError.assertion("expected the original service to reject this snapshot")
    }
    static func unavailable(_ error: any Error) -> Bool {
        if case MaktabahBackgroundLibraryError.sourceUnavailable = error { return true }
        return false
    }
    static func category() -> LibraryCatalogNode {
        .init(id: "otzaria:category:1", kind: .category, title: "תורה", heTitle: nil,
              work: nil, children: [
                .init(id: "otzaria:category:2", kind: .category, title: "בראשית", heTitle: nil,
                      work: nil, children: [])
              ])
    }
    static func work(_ backend: BackendID) -> LibraryCatalogNode {
        let locator = TextLocator(backend: backend, workKey: "book:1", position: .legacyLine(0))
        let value = LibraryWork(locator: locator, title: "ספר", heTitle: nil, categories: [], description: nil)
        return .init(id: locator.persistenceKey, kind: .work, title: value.title,
                     heTitle: nil, work: value, children: [])
    }

    static func main() async throws {
        let service = MaktabahBackgroundLibraryService.shared
        await check("authoritative Otzaria empty catalog is complete") {
            let nodes = try await service.catalog(for: .otzaria)
            try require(nodes.isEmpty, "empty source gained entries")
        }
        await check("Otzaria categories without works remain visible") {
            CatalogProviderFixture.nodes = [category()]
            let nodes = try await service.catalog(for: .otzaria)
            try require(nodes == [category()], "category hierarchy changed")
            let works = try await service.books(in: .otzaria)
            try require(works.isEmpty, "category became a book")
        }
        await check("removing the last Otzaria book yields deletion authority") {
            CatalogProviderFixture.nodes = [work(.otzaria)]
            let initial = try await service.catalog(for: .otzaria)
            try require(initial.count == 1, "initial source missing")
            CatalogProviderFixture.nodes = []
            let current = try await service.catalog(for: .otzaria)
            try require(current.isEmpty, "last work remained in current complete snapshot")
            try require(CatalogProviderFixture.calls == 2, "the original provider was not re-read")
        }
        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            await check("\(backend.rawValue) empty snapshot remains unavailable") {
                try await expectError({ _ = try await service.catalog(for: backend) }, matching: unavailable)
            }
            await check("\(backend.rawValue) categories-only snapshot remains unavailable") {
                CatalogProviderFixture.nodes = [category()]
                try await expectError({ _ = try await service.catalog(for: backend) }, matching: unavailable)
            }
        }
        for backend in BackendID.allCases {
            await check("\(backend.rawValue) nonempty provider identities are preserved") {
                let original = work(backend)
                CatalogProviderFixture.nodes = [original]
                let nodes = try await service.catalog(for: backend)
                try require(nodes == [original], "provider identity changed")
            }
        }
        await check("provider failure cannot become deletion authority") {
            CatalogProviderFixture.operation = { _ in throw CatalogFixtureError.providerFailed }
            try await expectError({ _ = try await service.catalog(for: .otzaria) }) {
                if case CatalogFixtureError.providerFailed = $0 { return true }; return false
            }
        }
        await check("missing database cannot become an empty catalog") {
            CatalogAdmissionFixture.shared.configure(databaseRestored: false)
            try await expectError({ _ = try await service.catalog(for: .otzaria) }, matching: unavailable)
            try require(CatalogProviderFixture.calls == 0, "unrestored provider was queried")
        }
        await check("missing App Group cannot become an empty catalog") {
            CatalogAdmissionFixture.shared.configure(groupAvailable: false)
            try await expectError({ _ = try await service.catalog(for: .otzaria) }) {
                if case CatalogFixtureError.appGroupUnavailable = $0 { return true }; return false
            }
            try require(CatalogProviderFixture.calls == 0, "private fallback provider was queried")
        }
        await check("stale generation cannot authorize catalog deletion") {
            CatalogProviderFixture.operation = { _ in
                CatalogProviderFixture.generation += 1
                return []
            }
            try await expectError({ _ = try await service.catalog(for: .otzaria) }) {
                if case ActionPortError.staleState = $0 { return true }; return false
            }
        }
        await check("cancelled catalog cannot authorize deletion") {
            let gate = CatalogSuspension()
            CatalogProviderFixture.operation = { _ in await gate.run() }
            let task = Task { try await service.catalog(for: .otzaria) }
            await gate.waitUntilStarted()
            task.cancel()
            gate.resume()
            try await expectError({ _ = try await task.value }) { $0 is CancellationError }
        }
        await check("malformed work is not accepted as a complete empty snapshot") {
            CatalogProviderFixture.nodes = [
                .init(id: "missing-work", kind: .work, title: "ספר", heTitle: nil, work: nil, children: [])
            ]
            try await expectError({ _ = try await service.catalog(for: .otzaria) }) {
                if case ActionPortError.invalidResponse = $0 { return true }; return false
            }
        }
        await check("foreign provider work is rejected before completeness") {
            CatalogProviderFixture.nodes = [work(.sefaria)]
            try await expectError({ _ = try await service.catalog(for: .otzaria) }) {
                if case ActionPortError.invalidResponse = $0 { return true }; return false
            }
        }
        let failures = results.filter { $0["status"] == "FAIL" }.count
        let report: [String: Any] = [
            "scope": "portable original-service contract; explicit provider/platform fixtures",
            "native_runtime_executed": false,
            "checks": results,
            "passed": results.count - failures,
            "failed": failures
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]),
                     as: UTF8.self))
        exit(failures == 0 ? 0 : 1)
    }
}

@MainActor private final class CatalogSuspension {
    private var started: CheckedContinuation<Void, Never>?
    private var response: CheckedContinuation<[LibraryCatalogNode], Never>?

    func run() async -> [LibraryCatalogNode] {
        await withCheckedContinuation { continuation in
            response = continuation
            started?.resume()
            started = nil
        }
    }
    func waitUntilStarted() async {
        if response != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func resume() {
        response?.resume(returning: [])
        response = nil
    }
}
