import SwiftUI
import XCTest
import OtzariaActionCore
@testable import Maktabah

/// The assistant reads the open book by default, the user can turn that off,
/// and the default never brings another permission with it.
final class OtzariaHanlinBookAccessTests: XCTestCase {
    private let suite = "OtzariaHanlinBookAccessTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    /// The same storage that the switch in the connection form uses.
    private var switchIsOn: Bool {
        AppStorage(wrappedValue: OtzariaHanlinBookAccess.defaultValue,
                   OtzariaHanlinBookAccess.key, store: defaults).wrappedValue
    }

    func testAccessIsOnForSomeoneWhoNeverChose() {
        XCTAssertTrue(switchIsOn)
        XCTAssertNil(defaults.object(forKey: OtzariaHanlinBookAccess.key), "Reading the default must not store a choice")
    }

    func testAStoredOffIsRespectedAndCanBeTurnedOnAgain() {
        OtzariaHanlinBookAccess.turnOff(in: defaults)
        XCTAssertFalse(switchIsOn)
        XCTAssertFalse(OtzariaHanlinBookAccess.shouldRequest(
            isOn: switchIsOn, hasOpenBook: true, supportsTools: true))
        defaults.set(true, forKey: OtzariaHanlinBookAccess.key)
        XCTAssertTrue(switchIsOn)
    }

    /// Otherwise the default would stop these chats from connecting at all.
    func testAChatThatCannotReadABookConnectsWithoutAccess() {
        XCTAssertTrue(OtzariaHanlinBookAccess.shouldRequest(isOn: true, hasOpenBook: true, supportsTools: true))
        XCTAssertFalse(OtzariaHanlinBookAccess.shouldRequest(isOn: true, hasOpenBook: false, supportsTools: true))
        XCTAssertFalse(OtzariaHanlinBookAccess.shouldRequest(isOn: true, hasOpenBook: true, supportsTools: false))
    }

    func testAccessCoversOneBookAndNoChanges() throws {
        let metadata = ActionExecutionContext(subjectID: "test", origin: .internalAI, allowedBackends: [.otzaria],
            scopes: [.discovery, .navigation, .userDataWrite], foregroundSceneID: "scene")
        let book = try OtzariaHanlinCurrentWorkReadScope(
            workRef: .init(backend: .otzaria, workKey: "book:7"), title: "Book")
        let granted = try book.readContext(from: metadata)
        XCTAssertEqual(granted.scopes, [.discovery, .contentRead])
        XCTAssertEqual(granted.allowedWorkKeys, [.otzaria: ["book:7"]])
        XCTAssertEqual(OtzariaHanlinHostAdapter.currentWorkReadActions, [
            "reader.getSection", "reader.getTOC", "reader.getNavigationStructures", "reader.navigationItems",
            "reader.listVersions", "reader.relatedSources", "search.query"
        ])
    }

    /// What a chat, or the external connection, has without the book permission.
    func testWithoutAccessOnlyCatalogueDetailsAreAvailable() {
        XCTAssertEqual(OtzariaHanlinHostAdapter.metadataReadActions, [
            "system.listBackends", "catalog.listAuthors", "catalog.resolveWork", "catalog.resolveReference"
        ])
    }
}
