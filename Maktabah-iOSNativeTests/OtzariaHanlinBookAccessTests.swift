import SwiftUI
import XCTest
import OtzariaActionCore
@testable import Maayanot

/// The assistant reads the open book by default, the user can turn that off,
/// and the default never brings another permission with it.
final class OtzariaHanlinBookAccessTests: XCTestCase {
    func testGrantCannotCrossBundleOrNamespace() {
        for bundle in ["com.davidpovarsky.chavrusatext", "com.itorah.maayanot"] {
            XCTAssertTrue(OtzariaHanlinDeviceGrant.accepts(bundleID: bundle, namespace: "otzaria"))
            XCTAssertFalse(OtzariaHanlinDeviceGrant.accepts(bundleID: bundle, namespace: "anytype"))
        }
        XCTAssertFalse(OtzariaHanlinDeviceGrant.accepts(bundleID: "com.itorah.other", namespace: "otzaria"))
    }

    func testSiriUsesOnlyCanonicalMetadataActions() {
        let ids = Set(MaayanotLibraryMetadataAction.allCases.map(\.rawValue))
        XCTAssertEqual(ids, OtzariaHanlinHostAdapter.metadataReadActions)
        XCTAssertEqual(OtzariaHanlinHostAdapter.metadataAction(for: "catalog.list-authors"), "catalog.listAuthors")
        XCTAssertNil(OtzariaHanlinHostAdapter.metadataAction(for: "search.query"))
        XCTAssertNil(OtzariaHanlinHostAdapter.metadataAction(for: "reader.get-section"))
        XCTAssertNil(OtzariaHanlinHostAdapter.metadataAction(for: "unknown"))
    }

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

    /// The owner does not distinguish between libraries.
    func testAccessCoversOneBookAndNoChangesInEveryLibrary() throws {
        for (library, key) in [(ActionBackendID.otzaria, "book:7"), (.sefaria, "Genesis"), (.sefariaEmbedded, "Genesis")] {
            let metadata = ActionExecutionContext(subjectID: "test", origin: .internalAI, allowedBackends: [library],
                scopes: [.discovery, .navigation, .userDataWrite], foregroundSceneID: "scene",
                maxActions: 100, maxResultBytes: 262_144)
            let book = try OtzariaHanlinCurrentWorkReadScope(
                workRef: .init(backend: library, workKey: key), title: "Book")
            let granted = try book.readContext(from: metadata)
            XCTAssertEqual(granted.scopes, [.discovery, .contentRead])
            XCTAssertEqual(granted.allowedBackends, [library])
            XCTAssertEqual(granted.allowedWorkKeys, [library: [key]])
            XCTAssertEqual(granted.maxActions, 20)
            XCTAssertEqual(granted.maxResultBytes, 32_768)
            XCTAssertTrue(try book.modelInstructions().contains("backend \"" + library.rawValue + "\""))
        }
        XCTAssertEqual(OtzariaHanlinHostAdapter.currentWorkReadActions, [
            "reader.getSection", "reader.getTOC", "reader.getNavigationStructures", "reader.navigationItems",
            "reader.listVersions", "reader.relatedSources", "search.query"
        ])
    }

    func testAPermissionOfOneLibraryIsNotValidInAnother() throws {
        let book = try OtzariaHanlinCurrentWorkReadScope(
            workRef: .init(backend: .sefaria, workKey: "Genesis"), title: "Book")
        let otzaria = ActionExecutionContext(subjectID: "test", origin: .internalAI, allowedBackends: [.otzaria],
            scopes: [.discovery], foregroundSceneID: "scene")
        XCTAssertThrowsError(try book.readContext(from: otzaria))
        XCTAssertThrowsError(try OtzariaHanlinCurrentWorkReadScope(
            workRef: .init(backend: .otzaria, workKey: "Genesis"), title: "Book"))
        XCTAssertThrowsError(try OtzariaHanlinCurrentWorkReadScope(
            workRef: .init(backend: .sefaria, workKey: "book:7"), title: "Book"))
    }

    func testAddressAndKeyReadLeftToRightOnceFilled() {
        XCTAssertEqual(OtzariaHanlinLatinField.direction(of: "", interface: .rightToLeft), .rightToLeft)
        XCTAssertEqual(OtzariaHanlinLatinField.direction(of: "https://a.test", interface: .rightToLeft), .leftToRight)
        XCTAssertEqual(OtzariaHanlinLatinField.direction(of: "", interface: .leftToRight), .leftToRight)
    }

    /// Otherwise the chat would say that it reads the book and could not.
    func testReadingCountsOnlyWhenAReadingToolIsOffered() {
        XCTAssertTrue(OtzariaHanlinHostAdapter.readsOpenBook(toolIDs: ["search.query", "reader.get-section"]))
        XCTAssertTrue(OtzariaHanlinHostAdapter.readsOpenBook(toolIDs: ["torah_get_section"]))
        XCTAssertFalse(OtzariaHanlinHostAdapter.readsOpenBook(toolIDs: ["search.query", "catalog.resolve-work"]))
    }

    /// What a chat, or the external connection, has without the book permission.
    func testWithoutAccessOnlyCatalogueDetailsAreAvailable() {
        XCTAssertEqual(OtzariaHanlinHostAdapter.metadataReadActions, [
            "system.listBackends", "catalog.listAuthors", "catalog.resolveWork", "catalog.resolveReference"
        ])
    }
}
