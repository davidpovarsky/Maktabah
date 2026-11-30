import Foundation
import SQLite3
import XCTest

/// Read-only witness for the SAME original store used by the app and extension.
/// It has no create/insert/update/delete path and never creates a database.
struct SystemIntegrationOriginalStore {
    struct Note: Equatable, Codable {
        let id: Int64
        let note: String
        let locator: String
        let bookID: Int64
        let context: String
        let startWithDiacritics: Int
        let lengthWithDiacritics: Int
        let recordID: String
        let tags: [String]
        let requestID: String
    }
    struct Counts: Equatable, Codable {
        let annotations: Int64
        let receipts: Int64
    }
    private struct Publication: Decodable {
        let version: Int
        let phase: String
        let revision: UUID
        let folderPath: String
    }
    let input: SystemIntegrationRuntimeInput

    func publishedDatabaseURL() throws -> URL {
        let root = URL(fileURLWithPath: input.sharedUserDataRoot).resolvingSymlinksInPath()
        let container = root.deletingLastPathComponent().deletingLastPathComponent()
        let metadata = container.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        let dictionary = try XCTUnwrap(try PropertyListSerialization.propertyList(
            from: Data(contentsOf: metadata), options: [], format: nil) as? [String: Any])
        XCTAssertEqual(dictionary["MCMMetadataIdentifier"] as? String,
                       "group.com.davidpovarsky.chavrusatext")
        let location = try JSONDecoder().decode(Publication.self,
            from: Data(contentsOf: root.appendingPathComponent("location-v1.json")))
        XCTAssertEqual(location.version, 1); XCTAssertEqual(location.phase, "ready")
        let folder = URL(fileURLWithPath: location.folderPath).resolvingSymlinksInPath()
        XCTAssertTrue(folder.path.contains("/CoreSimulator/Devices/\(input.simulatorUDID)/data/"),
            "Never follow a publication outside the explicitly owned simulator.")
        let url = folder.appendingPathComponent("Annotations.sqlite")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        return url
    }

    func counts() throws -> Counts {
        try withDatabase { db in
            let notes = try scalar(db, "SELECT COUNT(*) FROM annotations")
            let receipts = try tableExists(db, name: "system_note_requests_v1")
                ? scalar(db, "SELECT COUNT(*) FROM system_note_requests_v1") : 0
            return .init(annotations: notes, receipts: receipts)
        }
    }

    func note(exactText text: String) throws -> Note? {
        try withDatabase { db in
            guard try tableExists(db, name: "system_note_requests_v1") else {
                XCTAssertEqual(try scalar(db, "SELECT COUNT(*) FROM annotations WHERE note = ?", text: text), 0,
                    "A native note must not exist without its durable same-transaction receipt.")
                return nil
            }
            let sql = """
                SELECT a.id, a.note, a.backendLocator, a.bkId, a.context,
                       a.startIndexDiac, a.lengthDiac, a.ckRecordId, r.request_id
                FROM annotations a
                JOIN system_note_requests_v1 r ON r.annotation_id = a.id AND r.record_id = a.ckRecordId
                WHERE a.note = ?
                """
            let rows = try query(db, sql, text: text) { statement -> Note in
                let id = sqlite3_column_int64(statement, 0)
                let locatorJSON = string(statement, 2)
                let locator = try JSONDecoder().decode(TextLocator.self, from: Data(locatorJSON.utf8))
                let tags = try query(db, """
                    SELECT t.name FROM tags t JOIN annotation_tags a ON a.tagId = t.id
                    WHERE a.annotationId = ? ORDER BY t.name
                    """, integer: id) { string($0, 0) }
                return Note(id: id, note: string(statement, 1), locator: locator.persistenceKey,
                    bookID: sqlite3_column_int64(statement, 3), context: string(statement, 4),
                    startWithDiacritics: Int(sqlite3_column_int64(statement, 5)),
                    lengthWithDiacritics: Int(sqlite3_column_int64(statement, 6)),
                    recordID: string(statement, 7), tags: tags, requestID: string(statement, 8))
            }
            XCTAssertLessThanOrEqual(rows.count, 1, "A single Save must not duplicate a note or receipt.")
            return rows.first
        }
    }

    func assertSelection(_ row: Note, witness: SystemIntegrationSelectionWitness?) {
        XCTAssertEqual(row.locator, input.source.locator)
        if let expectedBookID = input.source.bookID { XCTAssertEqual(row.bookID, Int64(expectedBookID)) }
        XCTAssertNotNil(UUID(uuidString: row.requestID))
        let document = LibraryStudyTextRanges.DirectionalProjection(input.source.text).text
        XCTAssertTrue(LibraryStudyTextRanges.sameBytes(document, input.source.projectedText))
        let expected: NSRange
        let selected: String
        if let witness {
            let raw = NSRange(location: witness.rawRange.location, length: witness.rawRange.length)
            guard let prefix = LibraryStudyTextRanges.substring(input.source.text,
                      range: NSRange(location: 0, length: raw.location)),
                  let fragment = LibraryStudyTextRanges.substring(input.source.text, range: raw) else {
                XCTFail("Observed native selection is outside independent source bytes"); return
            }
            let start = LibraryStudyTextRanges.DirectionalProjection(prefix).text.utf16.count
            selected = LibraryStudyTextRanges.DirectionalProjection(fragment).text
            expected = NSRange(location: start, length: selected.utf16.count)
        } else {
            expected = NSRange(location: 0, length: document.utf16.count); selected = document
        }
        XCTAssertEqual(row.startWithDiacritics, expected.location)
        XCTAssertEqual(row.lengthWithDiacritics, expected.length)
        XCTAssertTrue(LibraryStudyTextRanges.sameBytes(row.context, selected),
            "Persist the selected occurrence's exact source bytes, including combining marks.")
        XCTAssertTrue(row.recordID.contains(input.source.projectedSHA256),
            "Original scoped annotation record must bind the full source document digest.")
    }

    func favorite() throws -> Bool {
        _ = try publishedDatabaseURL()
        let path = URL(fileURLWithPath: input.sharedUserDataRoot)
            .appendingPathComponent("State/qualified-locators-v1.json")
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: path)) as? [String: Any])
        let favorites = try XCTUnwrap(object["favorites"] as? [String: Any])
        guard let value = favorites[input.source.locator] else { return false }
        let locator = try JSONDecoder().decode(TextLocator.self,
            from: JSONSerialization.data(withJSONObject: value))
        XCTAssertEqual(locator.persistenceKey, input.source.locator)
        return true
    }

    private func withDatabase<T>(_ body: (OpaquePointer) throws -> T) throws -> T {
        let url = try publishedDatabaseURL()
        var db: OpaquePointer?
        let code = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard code == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw SystemIntegrationRuntimeFailure.condition("Original read-only SQLite open failed: \(code)")
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 2_000)
        // A consistent SQLite read transaction observes the WAL through the
        // original SQLite engine. Never use immutable=1 on this live user store.
        guard sqlite3_exec(db, "BEGIN", nil, nil, nil) == SQLITE_OK else {
            throw SystemIntegrationRuntimeFailure.condition("Cannot begin original read snapshot")
        }
        defer { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) }
        let value = try body(db)
        XCTAssertEqual(try publishedDatabaseURL(), url, "Original folder changed during verification")
        return value
    }

    private func tableExists(_ db: OpaquePointer, name: String) throws -> Bool {
        try scalar(db, "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name=?", text: name) == 1
    }

    private func scalar(_ db: OpaquePointer, _ sql: String, text: String? = nil) throws -> Int64 {
        try XCTUnwrap(query(db, sql, text: text) { sqlite3_column_int64($0, 0) }.first)
    }

    private func query<T>(_ db: OpaquePointer, _ sql: String, text: String? = nil, integer: Int64? = nil,
                          _ decode: (OpaquePointer) throws -> T) throws -> [T] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw SystemIntegrationRuntimeFailure.condition("Original read query failed: \(String(cString: sqlite3_errmsg(db)))")
        }
        defer { sqlite3_finalize(statement) }
        if let text {
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(statement, 1, text, -1, transient) == SQLITE_OK else {
                throw SystemIntegrationRuntimeFailure.condition("Read query text bind failed")
            }
        }
        if let integer { XCTAssertEqual(sqlite3_bind_int64(statement, 1, integer), SQLITE_OK) }
        var result: [T] = []
        var code = sqlite3_step(statement)
        while code == SQLITE_ROW { result.append(try decode(statement)); code = sqlite3_step(statement) }
        guard code == SQLITE_DONE else {
            throw SystemIntegrationRuntimeFailure.condition("Original read query stopped: \(code)")
        }
        return result
    }

    private func string(_ statement: OpaquePointer, _ column: Int32) -> String {
        guard let value = sqlite3_column_text(statement, column) else { return "" }
        return String(cString: value)
    }
}
