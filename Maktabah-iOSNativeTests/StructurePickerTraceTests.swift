import XCTest
@testable import Maayanot

/// Where Exodus's second structure (Parasha) goes missing on the online Sefaria library. The structures are
/// counted at each layer the reader's contents use: remote store with the parser, the hybrid store that
/// prefers an installed offline copy, and the coordinator the contents view asks.
@MainActor
final class StructurePickerTraceTests: XCTestCase {
    private let exodus = LibraryWork(
        locator: TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus")),
        title: "Exodus", heTitle: "שמות", categories: [], description: nil)

    /// Needs the network. The coordinator answers only for the active library, so the online library is made
    /// active for the request and the previous one is restored even if the test fails.
    func testExodusStructuresAtEachLayer() async throws {
        let backend = SefariaBackend.shared
        let remote: [LibraryNavigationStructure]
        do { remote = try await backend.remote.navigationStructures(for: exodus) }
        catch { throw XCTSkip("The online Sefaria index could not be read here: \(error)") }
        let installedOffline = await backend.offline.contains(workKey: "Exodus")
        let hybrid = try await backend.navigation.navigationStructures(for: exodus)

        let coordinator = BackendCoordinator.shared
        let previous = coordinator.activeBackendID
        addTeardownBlock { @MainActor in
            if coordinator.activeBackendID != previous { try? await coordinator.commitCheckedAsync(previous) }
        }
        if previous != .sefaria { try await coordinator.commitCheckedAsync(.sefaria) }
        let routed = try await coordinator.navigationStructures(for: exodus)

        let trace = "remote+parser \(remote.map(\.id)) | offline copy installed \(installedOffline) | "
            + "hybrid \(hybrid.map(\.id)) | coordinator with sefaria active \(routed.map(\.id)) (was \(previous.rawValue))"
        print("STRUCTURE-TRACE \(trace)")
        add(XCTAttachment(string: trace))

        XCTAssertGreaterThan(remote.count, 1, "the online index has a Parasha structure: \(trace)")
        XCTAssertEqual(hybrid.map(\.id), remote.map(\.id), "the store must not drop online structures: \(trace)")
        XCTAssertEqual(routed.map(\.id), remote.map(\.id), "the coordinator must pass every structure on: \(trace)")
    }

    /// Without a network: the coordinator passes on every structure of a work from the active library, and
    /// refuses a work from another library (only the active library serves reads).
    func testCoordinatorPassesStructuresOnlyForTheActiveLibrary() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "StructurePickerTraceTests-\(UUID().uuidString)"))
        let coordinator = BackendCoordinator(defaults: defaults, initialBackend: .sefaria)
        coordinator.register(LibraryBackendRegistration(id: .sefaria, sourceDescription: "fake", capabilities: [],
                                                         navigation: FakeNavigation(), usesNativeMaayanotDataPath: false,
                                                         invalidateTransientState: {}))
        let structures = try await coordinator.navigationStructures(for: exodus)
        XCTAssertEqual(structures.map(\.id), ["primary", "Parasha"])

        let embedded = LibraryWork(
            locator: TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus")),
            title: "Exodus", heTitle: "שמות", categories: [], description: nil)
        do {
            _ = try await coordinator.navigationStructures(for: embedded)
            XCTFail("a work from a library that is not active must not be served")
        } catch {}
    }

    private struct FakeNavigation: LibraryNavigationProviding {
        func normalizedLocator(for input: String) async throws -> TextLocator {
            TextLocator(backend: .sefaria, workKey: input, position: .canonicalRef(input))
        }
        func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] { [] }
        func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
            [LibraryNavigationStructure(id: "primary", title: "Chapters", nodes: []),
             LibraryNavigationStructure(id: "Parasha", title: "Parasha", nodes: [])]
        }
    }
}
