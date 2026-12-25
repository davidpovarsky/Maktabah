import OtzariaActionCore
import XCTest
@testable import Maayanot

/// The place resolver's catalogue projection is kept for the active library and shared by lookups: one projection
/// for many lookups, one for two at the same time, a new one after a catalogue load or a library switch.
final class ActionCatalogProjectionCacheTests: XCTestCase {
    private func snapshot() -> ActionAppCatalogSnapshot { .init(works: [], workKeys: ["Exodus"]) }

    func testLookupsReuseOneProjectionUntilTheCatalogueLoadsAgain() async throws {
        let center = NotificationCenter()
        let cache = ActionCatalogProjectionCache(center: center)
        let made = snapshot()
        func key() -> ActionCatalogProjectionCache.Key {
            .init(backend: .sefaria, generation: 7, catalogRevision: cache.catalogRevision)
        }
        _ = try await cache.snapshot(for: key()) { made }
        _ = try await cache.snapshot(for: key()) { made }
        XCTAssertEqual(cache.projectionCount, 1, "a second lookup reuses the projection")

        center.post(name: .libraryCatalogDidLoad, object: nil)
        _ = try await cache.snapshot(for: key()) { made }
        XCTAssertEqual(cache.projectionCount, 2, "a catalogue load makes a new projection")

        _ = try await cache.snapshot(for: .init(backend: .sefariaEmbedded, generation: 8, catalogRevision: cache.catalogRevision)) { made }
        _ = try await cache.snapshot(for: key()) { made }
        XCTAssertEqual(cache.projectionCount, 4, "only the active library's projection is kept")
    }

    func testTwoLookupsAtTheSameTimeShareOneProjection() async throws {
        let cache = ActionCatalogProjectionCache(center: NotificationCenter())
        let key = ActionCatalogProjectionCache.Key(backend: .sefaria, generation: 1, catalogRevision: 0)
        let made = snapshot()
        async let first = cache.snapshot(for: key) { try await Task.sleep(for: .milliseconds(300)); return made }
        async let second = cache.snapshot(for: key) { try await Task.sleep(for: .milliseconds(300)); return made }
        _ = try await (first, second)
        XCTAssertEqual(cache.projectionCount, 1)
    }
}
