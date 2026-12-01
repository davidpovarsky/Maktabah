import Foundation
import Dispatch
import OtzariaActionCore
import MaktabahBackgroundCore
#if os(Linux)
import Glibc
#else
import Darwin
#endif

/// Executes the real Hybrid provider, original JSON snapshot persistence and
/// original complete-catalog service. Network/package/index entry points remain
/// explicit fixtures; this is not native/network/Core Spotlight acceptance.
@main @MainActor enum SefariaCatalogCompletenessAcceptance {
    static var results: [[String: String]] = []
    static let fullKeys: Set<String> = ["Genesis", "Exodus"]

    static func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw CatalogFixtureError.assertion(message) }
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
        throw CatalogFixtureError.assertion("partial snapshot was accepted as deletion authority")
    }
    static func unavailable(_ error: any Error) -> Bool {
        if case MaktabahBackgroundLibraryError.sourceUnavailable = error { return true }
        return false
    }
    static func work(_ title: String) -> LibraryCatalogNode {
        let locator = TextLocator(backend: .sefaria, workKey: title, position: .canonicalRef(title))
        let work = LibraryWork(locator: locator, title: title, heTitle: nil,
                               categories: ["Tanakh", "Torah"], description: nil)
        return .init(id: locator.persistenceKey, kind: .work, title: title,
                     heTitle: nil, work: work, children: [])
    }
    static func fullCatalog() -> [LibraryCatalogNode] { [work("Genesis"), work("Exodus")] }
    static func keys(_ nodes: [LibraryCatalogNode]) throws -> Set<String> {
        let invocation = ActionPortInvocation(requestId: UUID(),
            snapshot: .init(backend: .sefaria, generation: CatalogProviderFixture.generation),
            deadlineUptimeNanoseconds: DispatchTime.now().uptimeNanoseconds + 10_000_000_000)
        return Set(try ActionLibraryProjection.works(nodes, invocation: invocation).map { $0.locator.workKey })
    }
    static func offline() throws {
        let data = Data(#"{"title":"Genesis","heTitle":"בראשית","categories":["Tanakh","Torah"],"heCategories":["תנך","תורה"]}"#.utf8)
        CatalogProviderFixture.installedWorks = ["Genesis"]
        CatalogProviderFixture.offlineIndexes = [
            "Genesis": try JSONDecoder().decode(SefariaOfflineIndexDTO.self, from: data)
        ]
        CatalogProviderFixture.operation = { _ in throw CatalogFixtureError.providerFailed }
    }

    static func main() async throws {
        let service = MaktabahBackgroundLibraryService.shared
        await check("full source catalog remains reconciliation authority") {
            CatalogProviderFixture.nodes = fullCatalog()
            let nodes = try await service.catalog(for: .sefaria)
            try require(try keys(nodes) == fullKeys, "full source identities changed")
            try require(CatalogProviderFixture.remoteCalls == 1, "source provider not queried exactly once")
            guard let stored = await SefariaBackend.shared.snapshot.load() else {
                throw CatalogFixtureError.assertion("original full snapshot not retained")
            }
            try require(try keys(stored.nodes) == fullKeys, "retained snapshot is partial")
        }
        await check("retained full catalog remains available offline") {
            try await SefariaBackend.shared.snapshot.save(fullCatalog())
            try offline()
            let nodes = try await service.catalog(for: .sefaria)
            try require(try keys(nodes) == fullKeys, "full cache was narrowed to installed books")
            try require(CatalogProviderFixture.remoteCalls == 0, "fresh snapshot unexpectedly required network")
        }
        await check("forced refresh failure preserves original full cache bytes") {
            try await SefariaBackend.shared.snapshot.save(fullCatalog())
            let path = CatalogProviderFixture.directory.appendingPathComponent("catalog-v1.json")
            let before = try Data(contentsOf: path)
            try offline()
            let nodes = try await SefariaBackend.shared.catalog.catalog(forceRefresh: true)
            try require(try keys(nodes) == fullKeys, "failed refresh narrowed the full snapshot")
            try require(CatalogProviderFixture.remoteCalls == 1, "forced source attempt missing")
            try require(try Data(contentsOf: path) == before, "failed refresh overwrote original snapshot")
        }
        await check("installed subset remains available to ordinary catalog and books") {
            try offline()
            let nodes = try await SefariaBackend.shared.catalog.catalog(forceRefresh: false)
            try require(try keys(nodes) == ["Genesis"], "original offline discovery changed")
            let books = try await service.books(in: .sefaria)
            try require(Set(books.map { $0.locator.workKey }) == ["Genesis"], "background book discovery lost installed books")
            let stored = await SefariaBackend.shared.snapshot.load()
            try require(stored == nil, "partial fallback was persisted as a full snapshot")
        }
        await check("installed subset cannot authorize Spotlight deletion") {
            try offline()
            try await expectError({ _ = try await service.catalog(for: .sefaria) }, matching: unavailable)
        }
        await check("missing installed index cannot authorize Spotlight deletion") {
            try offline()
            CatalogProviderFixture.installedWorks = ["Genesis", "Exodus"]
            try await expectError({ _ = try await service.catalog(for: .sefaria) }, matching: unavailable)
            let books = try await service.books(in: .sefaria)
            try require(Set(books.map { $0.locator.workKey }) == ["Genesis"], "available installed work was lost")
        }
        await check("corrupt retained snapshot permits discovery but not deletion") {
            try offline()
            try FileManager.default.createDirectory(at: CatalogProviderFixture.directory, withIntermediateDirectories: true)
            let path = CatalogProviderFixture.directory.appendingPathComponent("catalog-v1.json")
            let originalBytes = Data("invalid catalog json".utf8)
            try originalBytes.write(to: path)
            try await expectError({ _ = try await service.catalog(for: .sefaria) }, matching: unavailable)
            let books = try await service.books(in: .sefaria)
            try require(Set(books.map { $0.locator.workKey }) == ["Genesis"], "available fallback changed")
            try require(try Data(contentsOf: path) == originalBytes, "fallback changed original cache behavior")
        }
        await check("unavailable source without cache or installed works still throws") {
            CatalogProviderFixture.operation = { _ in throw CatalogFixtureError.providerFailed }
            try await expectError({ _ = try await service.catalog(for: .sefaria) }) {
                if case CatalogFixtureError.providerFailed = $0 { return true }; return false
            }
        }
        await check("original retained snapshot format is unchanged") {
            CatalogProviderFixture.nodes = fullCatalog()
            _ = try await service.catalog(for: .sefaria)
            let data = try Data(contentsOf: CatalogProviderFixture.directory.appendingPathComponent("catalog-v1.json"))
            let value = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            try require(Set(value.keys) == ["schemaVersion", "savedAt", "nodes"], "snapshot storage format changed")
            try require(value["schemaVersion"] as? Int == 1, "original schema version changed")
        }
        await check("stale Sefaria generation cannot authorize reconciliation") {
            CatalogProviderFixture.operation = { _ in
                CatalogProviderFixture.generation += 1
                return fullCatalog()
            }
            try await expectError({ _ = try await service.catalog(for: .sefaria) }) {
                if case ActionPortError.staleState = $0 { return true }; return false
            }
        }
        await check("cancelled Sefaria load cannot authorize reconciliation") {
            let gate = SefariaCatalogSuspension()
            CatalogProviderFixture.operation = { _ in await gate.run() }
            let task = Task { try await service.catalog(for: .sefaria) }
            await gate.waitUntilStarted()
            task.cancel()
            gate.resume(fullCatalog())
            try await expectError({ _ = try await task.value }) { $0 is CancellationError }
        }
        let failures = results.filter { $0["status"] == "FAIL" }.count
        let report: [String: Any] = [
            "scope": "original Hybrid provider and JSON snapshot store plus original background service; external provider/platform fixtures",
            "native_runtime_executed": false,
            "original_hybrid_provider_executed": true,
            "original_json_snapshot_store_executed": true,
            "checks": results, "passed": results.count - failures, "failed": failures
        ]
        CatalogProviderFixture.cleanup()
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        exit(failures == 0 ? 0 : 1)
    }
}

@MainActor private final class SefariaCatalogSuspension {
    private var started: CheckedContinuation<Void, Never>?
    private var response: CheckedContinuation<[LibraryCatalogNode], Never>?
    func run() async -> [LibraryCatalogNode] {
        await withCheckedContinuation { continuation in
            response = continuation
            started?.resume(); started = nil
        }
    }
    func waitUntilStarted() async {
        if response != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func resume(_ nodes: [LibraryCatalogNode]) {
        response?.resume(returning: nodes); response = nil
    }
}
