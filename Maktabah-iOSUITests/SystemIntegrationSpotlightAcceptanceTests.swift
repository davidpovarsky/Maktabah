import CryptoKit
import Foundation
import SQLite3
import XCTest

/// Real SpringBoard search and the system Quick Look presentation. An indexed
/// entity query alone is deliberately not counted as Spotlight preview/open.
class SystemIntegrationSpotlightAcceptanceTests: SystemIntegrationRuntimeBase {
    @MainActor
    func testSpotlightBookLongPressShowsOriginalPreviewThenColdOpenUsesOriginalReader() throws {
        let input = try prepareRuntime(beforeHostTermination: waitForSpotlightAcknowledgements)
        let expectation = try XCTUnwrap(input.spotlight, "Supply original book/category oracle for Spotlight.")
        XCTAssertTrue(expectation.bookLabel.hasSuffix(" · " + expectation.sourceLabel))
        XCTAssertEqual(expectation.sourceLabel, BackendID(rawValue: input.source.backend)?.displayName)
        try searchSpotlight(expectation.bookQuery)
        let result = try spotlightResult(label: expectation.bookLabel)
        result.press(forDuration: 1.2)
        let preview = springboard.descendants(matching: .any)["spotlight-library-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 45),
            "Require the actual OS-hosted Quick Look extension, not a source-only preview view.")
        let text = preview.descendants(matching: .any).matching(NSPredicate(format:
            "value CONTAINS %@ OR label CONTAINS %@", expectation.previewText, expectation.previewText))
        XCTAssertTrue(text.firstMatch.waitForExistence(timeout: 30),
            "Quick Look must load original source text matching the independent source oracle.")
        requireHostTerminated("Spotlight native long-press preview")
        captureSystemState("real-spotlight-original-preview")
        // A normal system dismissal followed by a normal result tap exercises
        // continuing the real CSSearchableItem activity into a cold app scene.
        XCUIDevice.shared.press(.home)
        try searchSpotlight(expectation.bookQuery)
        try spotlightResult(label: expectation.bookLabel).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let locator = app.staticTexts["reader-current-locator"]
        XCTAssertTrue(locator.waitForExistence(timeout: 60))
        XCTAssertEqual(locator.label, expectation.bookOpenedLocator,
            "A work result must use the original first bounded reading unit.")
        XCTAssertTrue(app.otherElements["reader-detail-column"].exists)
        captureSystemState("real-spotlight-cold-book-open")
    }

    @MainActor
    func testSpotlightCategoryColdOpenShowsExactOriginalScopedTreeAndDescendant() throws {
        let input = try prepareRuntime(beforeHostTermination: waitForSpotlightAcknowledgements)
        let expectation = try XCTUnwrap(input.spotlight)
        XCTAssertTrue(expectation.categoryLabel.hasSuffix(" · " + expectation.sourceLabel))
        XCTAssertEqual(expectation.sourceLabel, BackendID(rawValue: input.source.backend)?.displayName)
        XCTAssertFalse(expectation.excludedRootIdentifiers.isEmpty,
            "The independent tree oracle must distinguish scoped success from the library root.")
        try searchSpotlight(expectation.categoryQuery)
        try spotlightResult(label: expectation.categoryLabel).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let list = app.descendants(matching: .any)["library-contents-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 60))
        let category = app.collectionViews.cells[expectation.categoryScopeIdentifier]
        XCTAssertTrue(category.waitForExistence(timeout: 30)); XCTAssertTrue(category.isHittable)
        for excluded in expectation.excludedRootIdentifiers {
            XCTAssertFalse(app.collectionViews.cells[excluded].exists,
                "Opening the unscoped library root must never pass a category result test.")
        }
        category.tap()
        let descendant = app.collectionViews.cells[expectation.categoryDescendantIdentifier]
        XCTAssertTrue(descendant.waitForExistence(timeout: 20),
            "Require the original category's independently identified descendant, not a matching title.")
        captureSystemState("real-spotlight-exact-category-owner")
    }


    @MainActor
    private func waitForSpotlightAcknowledgements(_ input: SystemIntegrationRuntimeInput) throws {
        let expected = try XCTUnwrap(input.spotlight)
        guard !expected.categorySourcePath.isEmpty, expected.categorySourcePath.count <= 128,
              expected.categorySourcePath.allSatisfy({ !$0.isEmpty }), !input.source.workKey.isEmpty else {
            throw SystemIntegrationRuntimeFailure.condition("Missing original Spotlight source identities")
        }
        // The independent original owner supplies these IDs. Do not choose an
        // expected book/category from whatever the derived index happens to hold.
        func identifier(kind: String, workKey: String? = nil, path: [String]) throws -> String {
            var identity: [String: Any] = ["kind": kind, "backend": input.source.backend, "categoryIDs": path]
            if let workKey { identity["workKey"] = workKey }
            let bytes = try JSONSerialization.data(withJSONObject: identity,
                options: [.sortedKeys, .withoutEscapingSlashes])
            return "maktabah.library.v1." + bytes.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let identifiers = [
            try identifier(kind: "work", workKey: input.source.workKey, path: []),
            try identifier(kind: "category", path: expected.categorySourcePath)
        ]
        // prepareRuntime already checked the original App Group metadata and
        // source-bound owned simulator path through SystemIntegrationOriginalStore.
        let group = URL(fileURLWithPath: input.sharedUserDataRoot).resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent()
        let database = group.appendingPathComponent("LibrarySpotlight/projection-v1.sqlite")
        let witness = SystemSpotlightIndexReadiness(databaseURL: database,
            backend: input.source.backend, identifiers: identifiers)
        var acknowledgements: [String: String]?
        var failure: (any Error)?
        try waitUntil("Original Spotlight OS-accepted book/category rows before cold termination", timeout: 120) {
            do {
                acknowledgements = try witness.acknowledgements()
                return acknowledgements != nil
            } catch {
                failure = error
                return true
            }
        }
        if let failure { throw failure }
        let rows = try XCTUnwrap(acknowledgements)
        let receipt = try JSONSerialization.data(withJSONObject: [
            "sourceRevision": input.sourceRevision, "backend": input.source.backend,
            "database": database.path, "acknowledgedRows": rows,
            "scope": "Original OS batch acknowledgements for these two identities only; system UI still required"
        ], options: [.sortedKeys, .prettyPrinted])
        let attachment = XCTAttachment(data: receipt, uniformTypeIdentifier: "public.json")
        attachment.name = "spotlight-original-index-readiness"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func searchSpotlight(_ query: String) throws {
        XCTAssertFalse(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10))
        springboard.swipeDown()
        try waitUntil("Exactly one visible SpringBoard Spotlight search field", timeout: 15) {
            self.springboard.searchFields.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        let field = try XCTUnwrap(springboard.searchFields.allElementsBoundByIndex.first(where: { $0.isHittable }))
        replaceText(field, with: query)
    }

    @MainActor
    private func spotlightResult(label: String) throws -> XCUIElement {
        // OS accessibility may expose a result as a button or cell. Only actual
        // visible controls bearing the exact source-bound label are eligible.
        let buttons = springboard.buttons.matching(NSPredicate(format: "label == %@", label))
        let cells = springboard.cells.containing(.staticText, identifier: label)
        let labels = springboard.staticTexts.matching(NSPredicate(format: "label == %@", label))
        try waitUntil("One actual Spotlight result \(label)", timeout: 60) {
            for query in [buttons, cells, labels] {
                let matches = query.allElementsBoundByIndex.filter { $0.isHittable }
                if matches.count == 1 { return true }
                if matches.count > 1 { return false }
            }
            return false
        }
        for query in [buttons, cells, labels] {
            let matches = query.allElementsBoundByIndex.filter { $0.isHittable }
            if matches.count == 1 { return matches[0] }
            if matches.count > 1 { break }
        }
        throw SystemIntegrationRuntimeFailure.condition("Ambiguous real Spotlight item")
    }
}


/// A test-only read witness for the original projection. The product writes its
/// indexed_fingerprint only AFTER Core Spotlight accepts that exact payload.
/// No database creation, indexing call, provider replacement or product hook.
struct SystemSpotlightIndexReadiness {
    enum Failure: Error { case storage(Int32), schema(Int32), invalidAcknowledgement }

    let databaseURL: URL
    let backend: String
    let identifiers: [String]

    func acknowledgements() throws -> [String: String]? {
        guard identifiers.count == 2, Set(identifiers).count == 2 else {
            throw Failure.invalidAcknowledgement
        }
        guard FileManager.default.fileExists(atPath: databaseURL.path) else { return nil }
        guard databaseURL.resolvingSymlinksInPath().path == databaseURL.path else {
            throw Failure.invalidAcknowledgement
        }
        var connection: OpaquePointer?
        let opened = sqlite3_open_v2(databaseURL.path, &connection,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard opened == SQLITE_OK, let connection else {
            if let connection { sqlite3_close(connection) }
            if opened == SQLITE_BUSY || opened == SQLITE_LOCKED { return nil }
            throw Failure.storage(opened)
        }
        defer { sqlite3_close(connection) }
        sqlite3_busy_timeout(connection, 100)
        let begun = sqlite3_exec(connection, "BEGIN", nil, nil, nil)
        if begun == SQLITE_BUSY || begun == SQLITE_LOCKED { return nil }
        guard begun == SQLITE_OK else { throw Failure.storage(begun) }
        defer { sqlite3_exec(connection, "ROLLBACK", nil, nil, nil) }

        var version: OpaquePointer?
        let preparedVersion = sqlite3_prepare_v2(connection, "PRAGMA user_version", -1, &version, nil)
        guard preparedVersion == SQLITE_OK, let version else {
            if let version { sqlite3_finalize(version) }
            if preparedVersion == SQLITE_BUSY || preparedVersion == SQLITE_LOCKED { return nil }
            throw Failure.storage(preparedVersion)
        }
        let versionCode = sqlite3_step(version)
        let schema = sqlite3_column_int(version, 0)
        sqlite3_finalize(version)
        if versionCode == SQLITE_BUSY || versionCode == SQLITE_LOCKED { return nil }
        guard versionCode == SQLITE_ROW else { throw Failure.storage(versionCode) }
        if schema == 0 { return nil } // Original first creation has not committed its schema.
        guard schema == 1 else { throw Failure.schema(schema) }

        let sql = """
            SELECT id,payload,desired_fingerprint,indexed_fingerprint
            FROM library_projection WHERE backend=? AND (id=? OR id=?)
            """
        var prepared: OpaquePointer?
        let preparation = sqlite3_prepare_v2(connection, sql, -1, &prepared, nil)
        guard preparation == SQLITE_OK, let statement = prepared else {
            if let prepared { sqlite3_finalize(prepared) }
            if preparation == SQLITE_BUSY || preparation == SQLITE_LOCKED { return nil }
            throw Failure.storage(preparation)
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in ([backend] + identifiers).enumerated() {
            let code = value.withCString { sqlite3_bind_text(statement, Int32(index + 1), $0, -1, transient) }
            guard code == SQLITE_OK else { throw Failure.storage(code) }
        }
        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        var result: [String: String] = [:]
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return Set(result.keys) == Set(identifiers) ? result : nil }
            if code == SQLITE_BUSY || code == SQLITE_LOCKED { return nil }
            guard code == SQLITE_ROW else { throw Failure.storage(code) }
            guard let identifier = text(0), identifiers.contains(identifier),
                  let payload = sqlite3_column_blob(statement, 1),
                  let desired = text(2), !desired.isEmpty else { throw Failure.invalidAcknowledgement }
            let data = Data(bytes: payload, count: Int(sqlite3_column_bytes(statement, 1)))
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == desired else { throw Failure.invalidAcknowledgement }
            guard let indexed = text(3), indexed == desired else { return nil }
            guard result.updateValue(indexed, forKey: identifier) == nil else {
                throw Failure.invalidAcknowledgement
            }
        }
    }
}
