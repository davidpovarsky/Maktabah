import Foundation
import HanlinMiniAppsBridge

@main
enum OtzariaMiniAppsPersistenceIdentityChecks {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("annotations.sqlite")
        let database = try SQLiteDatabase(path: url.path)
        for sql in [
            "CREATE TABLE annotations(id INTEGER PRIMARY KEY, ckRecordId TEXT, note TEXT, lastModified INTEGER);",
            "CREATE TABLE tags(id INTEGER PRIMARY KEY, name TEXT, normalizedName TEXT);",
            "CREATE TABLE annotation_tags(annotationId INTEGER, tagId INTEGER);",
            "CREATE TABLE pending(record_id TEXT, operation TEXT);",
            "CREATE TABLE miniapps_result_receipts(request_id TEXT PRIMARY KEY, result_json TEXT NOT NULL, annotation_id INTEGER NOT NULL, annotation_uuid TEXT NOT NULL);"
        ] { try database.execute(query: sql) }
        let connection = AnnotationLocalEditorConnection(database: database, url: url)
        let repository = AnnotationRepository(connection: connection)
        var passed = 0, failed = 0
        func check(_ value: Bool, _ label: String) {
            if value { passed += 1; print("PASS " + label) }
            else { failed += 1; print("FAIL " + label) }
        }
        func count(_ table: String) throws -> Int {
            try database.fetch(query: "SELECT COUNT(*) FROM \(table);") { $0.int(at: 0) }.first ?? -1
        }
        func note() throws -> String? {
            try database.fetch(query: "SELECT note FROM annotations WHERE id = 1;") { $0.string(at: 0) }.first ?? nil
        }
        func reset(_ id: String) throws {
            for table in ["annotations", "pending", "miniapps_result_receipts"] {
                try database.execute(query: "DELETE FROM \(table);")
            }
            try database.execute(query: "INSERT INTO annotations(id, ckRecordId, note) VALUES (1, ?, 'before');", parameters: [id])
        }
        func document(_ id: String, note: String = "before") -> OtzariaMiniAppsDocument {
            .init(profile: url.standardizedFileURL.resolvingSymlinksInPath().path,
                annotationID: 1, annotationUUID: id, bookID: 17, contentID: 23,
                rangeLocation: 4, rangeLength: 3, diacriticsLocation: 4, diacriticsLength: 3,
                context: "מקור", page: 1, part: 1, color: "#FFFFFF", annotationType: 0, createdAt: 101,
                originalNote: note, draftNote: note, tags: [], locatorJSON: nil, title: "מקור",
                isReaderSelection: false, editorID: nil, selection: nil)
        }
        let pairs = [
            ("Latin", "note-\u{00E9}", "note-e\u{0301}"),
            ("Hebrew presentation", "note-\u{FB2A}", "note-\u{05E9}\u{05C1}"),
            ("Hebrew marks", "note-\u{05E9}\u{05C1}\u{05B0}", "note-\u{05E9}\u{05B0}\u{05C1}")
        ]
        for (label, original, foreign) in pairs {
            try reset(original)
            let result = MiniAppResult(requestID: UUID(), operation: .replaceDocument,
                                       items: [.init(kind: .text, text: "after")])
            var changed = false
            do { _ = try OtzariaMiniAppsPersistence.apply(result, document: document(foreign), text: "after", repository: repository) }
            catch OtzariaMiniAppsError.changedDocument { changed = true }
            catch AnnotationLocalEditorError.wrongOwner { changed = true }
            check(changed, label + " foreign record cannot receive false successful UPDATE")
            check(try note() == "before" && count("miniapps_result_receipts") == 0 && count("pending") == 0,
                  label + " refused update leaves no success receipt or upload")

            var wrongSaved = false
            do { _ = try OtzariaMiniAppsPersistence.savedAnnotation(document: document(foreign), repository: repository) }
            catch OtzariaMiniAppsError.changedDocument { wrongSaved = true }
            check(wrongSaved, label + " saved annotation requires exact record identity")

            try reset(original)
            let first = try OtzariaMiniAppsPersistence.apply(result, document: document(original), text: "after", repository: repository)
            check(try !first.replayed && first.annotation.note == "after" && note() == "after"
                  && count("miniapps_result_receipts") == 1 && count("pending") == 1,
                  label + " same exact record updates original SQLite and commits once")
            let same = try OtzariaMiniAppsPersistence.committed(result, document: document(original), repository: repository)
            check(same?.replayed == true && same?.annotation.note == "after",
                  label + " same exact record retains durable replay")

            var wrongReceipt = false
            do { _ = try OtzariaMiniAppsPersistence.committed(result, document: document(foreign), repository: repository) }
            catch MiniAppBridgeError.conflictingResult { wrongReceipt = true }
            check(wrongReceipt, label + " committed receipt rejects foreign document")

            var wrongReplay = false
            do { _ = try OtzariaMiniAppsPersistence.apply(result, document: document(foreign), text: "must not replace", repository: repository) }
            catch MiniAppBridgeError.conflictingResult { wrongReplay = true }
            check(wrongReplay, label + " repeated callback rejects foreign document")
            check(try note() == "after" && count("miniapps_result_receipts") == 1 && count("pending") == 1,
                  label + " foreign replay never dispatches another edit or upload")

            var invalidFiles = false
            let foreignAnnotation = try document(foreign, note: "after").annotation(note: "after")
            do { _ = try OtzariaMiniAppsPersistence.retainedFiles(for: foreignAnnotation, repository: repository) }
            catch OtzariaMiniAppsError.missingDocument { invalidFiles = true }
            check(invalidFiles, label + " retained files require original saved note identity")

            try database.execute(query: "UPDATE annotations SET ckRecordId = ? WHERE id = 1;", parameters: [foreign])
            var replacedRow = false
            do { _ = try OtzariaMiniAppsPersistence.committed(result, document: document(original), repository: repository) }
            catch MiniAppBridgeError.conflictingResult { replacedRow = true }
            check(replacedRow, label + " original receipt cannot acknowledge a replacement row")
        }
        print("RESULT \(passed) PASS / \(failed) FAIL")
        if failed > 0 { exit(1) }
    }
}
