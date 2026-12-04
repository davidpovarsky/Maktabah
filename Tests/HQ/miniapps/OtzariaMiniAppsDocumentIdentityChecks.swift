import Foundation
import HanlinMiniAppsBridge

/// Runs the original receipt journal and SQLite handle against real files.
/// Bridge types are the original compiled module; no production writer is replaced.
@main
enum OtzariaMiniAppsDocumentIdentityChecks {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try SQLiteDatabase(path: directory.appendingPathComponent("receipts.sqlite").path)
        try database.execute(query: "CREATE TABLE notes (id INTEGER PRIMARY KEY, document_id TEXT NOT NULL, text TEXT NOT NULL);")
        var passed = 0, failed = 0
        func check(_ value: Bool, _ label: String) {
            if value { passed += 1; print("PASS " + label) }
            else { failed += 1; print("FAIL " + label) }
        }
        let pairs = [
            ("Latin", "note-\u{00E9}", "note-e\u{0301}"),
            ("Hebrew presentation", "note-\u{FB2A}", "note-\u{05E9}\u{05C1}"),
            ("Hebrew marks", "note-\u{05E9}\u{05C1}\u{05B0}", "note-\u{05E9}\u{05B0}\u{05C1}")
        ]
        for (label, original, foreign) in pairs {
            check(original == foreign && !original.utf8.elementsEqual(foreign.utf8),
                  label + " fixture has distinct original identity bytes")
            let request = UUID()
            var applications = 0
            func write(_ document: String, text: String) throws -> OtzariaMiniAppsReceiptJournal.Commit<String> {
                try OtzariaMiniAppsReceiptJournal.commit(requestID: request, resultJSON: "{\"result\":\"same\"}",
                    documentID: document, database: database, validate: {}, read: { id in
                        try database.fetch(query: "SELECT text FROM notes WHERE id = ?;", parameters: [id]) {
                            $0.string(at: 0) ?? ""
                        }.first
                    }, apply: {
                        applications += 1
                        try database.execute(query: "INSERT INTO notes(document_id, text) VALUES (?, ?);", parameters: [document, text])
                        return (database.lastInsertRowId(), text)
                    })
            }
            let first = try write(original, text: "original bytes")
            check(!first.replayed && applications == 1 && first.value == "original bytes",
                  label + " first original result commits once")
            let exact = try write(String(decoding: Array(original.utf8), as: UTF8.self), text: "must not replace")
            check(exact.replayed && applications == 1 && exact.value == "original bytes",
                  label + " identical bytes preserve replay behavior")
            let sqliteForeign = try database.fetch(query: "SELECT COUNT(*) FROM notes WHERE document_id = ?;", parameters: [foreign]) {
                $0.int(at: 0)
            }.first
            check(sqliteForeign == 0, label + " real SQLite retains distinct opaque IDs")

            var rejected = false
            do { _ = try write(foreign, text: "must not acknowledge") }
            catch MiniAppBridgeError.conflictingResult { rejected = true }
            check(rejected, label + " foreign document cannot inherit successful acknowledgment")
            let receipt = try database.fetch(query:
                "SELECT annotation_uuid FROM miniapps_result_receipts WHERE request_id = ?;", parameters: [request.uuidString]) {
                    $0.string(at: 0) ?? ""
                }.first
            let replay = try write(original, text: "must not replace")
            check(applications == 1 && receipt?.utf8.elementsEqual(original.utf8) == true
                  && replay.replayed && replay.value == "original bytes",
                  label + " rejection preserves durable receipt and original note")
        }
        let noteCount = try database.fetch(query: "SELECT COUNT(*) FROM notes;") { $0.int(at: 0) }.first
        let receiptCount = try database.fetch(query: "SELECT COUNT(*) FROM miniapps_result_receipts;") { $0.int(at: 0) }.first
        check(noteCount == 3 && receiptCount == 3, "all independent requests retain exactly one note and receipt")
        print("RESULT \(passed) PASS / \(failed) FAIL")
        if failed > 0 { exit(1) }
    }
}
