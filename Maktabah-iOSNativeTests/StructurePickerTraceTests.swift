import XCTest
@testable import Maktabah

/// Where Exodus's second structure (Parasha) goes missing on the online Sefaria library: the structures are
/// counted at each layer the reader's contents use (remote store with the parser, the hybrid store that
/// prefers an installed offline copy, and the coordinator the contents view asks). Needs the network.
@MainActor
final class StructurePickerTraceTests: XCTestCase {
    func testExodusStructuresAtEachLayer() async throws {
        let locator = TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus"))
        let work = LibraryWork(locator: locator, title: "Exodus", heTitle: "שמות", categories: [], description: nil)
        let backend = SefariaBackend.shared

        let remote: [LibraryNavigationStructure]
        do { remote = try await backend.remote.navigationStructures(for: work) }
        catch { throw XCTSkip("The online Sefaria index could not be read here: \(error)") }
        let installedOffline = await backend.offline.contains(workKey: "Exodus")
        let hybrid = try await backend.navigation.navigationStructures(for: work)
        let coordinator = try? await BackendCoordinator.shared.navigationStructures(for: work)

        let trace = "remote+parser \(remote.map(\.id)) | offline copy installed \(installedOffline) | "
            + "hybrid \(hybrid.map(\.id)) | coordinator (active \(BackendCoordinator.shared.activeBackendID.rawValue)) "
            + "\(coordinator.map { $0.map(\.id) } ?? [])"
        print("STRUCTURE-TRACE \(trace)")
        add(XCTAttachment(string: trace))

        XCTAssertGreaterThan(remote.count, 1, "the online index has a Parasha structure: \(trace)")
        XCTAssertEqual(hybrid.map(\.id), remote.map(\.id), "the store must not drop online structures: \(trace)")
    }
}
