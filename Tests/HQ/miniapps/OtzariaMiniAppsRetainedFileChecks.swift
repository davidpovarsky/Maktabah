import Foundation
import HanlinMiniAppsBridge

#if !os(Linux)
// The existing Linux support declares this same fail-only text-fixture boundary.
// Retained-file queries contain TEXT; compressed books are never exercised.
enum ZstdDecompressor {
    static func decompressData(from: UnsafeRawBufferPointer?) -> String {
        preconditionFailure("Compressed-book decoding is outside retained-file checks")
    }
}
#endif

/// Real original Bridge records and original SQLite receipt enumeration.
/// Repository/model/sync ports are the existing explicit component-test doubles.
@main
enum OtzariaMiniAppsRetainedFileChecks {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("annotations.sqlite")
        let database = try SQLiteDatabase(path: url.path)
        let journalMode = try database.fetch(query: "PRAGMA journal_mode = WAL;") { $0.string(at: 0) }.first ?? nil
        guard journalMode == "wal" else { throw MiniAppBridgeError.unsupportedSchema }
        for sql in [
            "CREATE TABLE annotations(id INTEGER PRIMARY KEY, ckRecordId TEXT, note TEXT, lastModified INTEGER);",
            "CREATE TABLE tags(id INTEGER PRIMARY KEY, name TEXT, normalizedName TEXT);",
            "CREATE TABLE annotation_tags(annotationId INTEGER, tagId INTEGER);",
            "CREATE TABLE miniapps_result_receipts(request_id TEXT PRIMARY KEY, result_json TEXT NOT NULL, annotation_id INTEGER NOT NULL, annotation_uuid TEXT NOT NULL);",
            "INSERT INTO annotations(id,ckRecordId,note) VALUES(1,'retained-note','saved');"
        ] { try database.execute(query: sql) }
        let repository = AnnotationRepository(connection: AnnotationLocalEditorConnection(database: database, url: url))
        let annotation = Annotation(id: 1, bkId: 17, contentId: 23,
            range: NSRange(location: 4, length: 3), rangeDiacritics: NSRange(location: 4, length: 3),
            colorHex: "#FFFFFF", type: .note, note: "saved", createdAt: 101,
            context: "מקור", page: 1, part: 1, tags: [], ckRecordId: "retained-note",
            backendLocator: nil, lastModified: nil)
        let bridge = try MiniAppBridgeStore(containerURL: directory.appendingPathComponent("shared"))
        let attachment = try bridge.writeAttachment(Data("original attachment".utf8), name: "first.txt",
                                                    typeIdentifier: "public.plain-text")
        let attachmentID = attachment.attachmentID!
        let alias = MiniAppContent(kind: .file, attachmentID: attachmentID,
                                   typeIdentifier: "public.plain-text", name: "second.txt")
        var passed = 0, failed = 0
        func check(_ value: Bool, _ label: String) {
            if value { passed += 1; print("PASS " + label) }
            else { failed += 1; print("FAIL " + label) }
        }
        func reset() throws { try database.execute(query: "DELETE FROM miniapps_result_receipts;") }
        func saveReceipt(_ result: MiniAppResult) throws {
            let bytes = try JSONEncoder().encode(result)
            try database.execute(query: """
                INSERT INTO miniapps_result_receipts(request_id,result_json,annotation_id,annotation_uuid)
                VALUES (?,?,1,'retained-note');
                """, parameters: [result.requestID.uuidString, String(decoding: bytes, as: UTF8.self)])
        }
        func rawReceipts() throws -> [String] {
            try database.fetch(query: "SELECT request_id || ':' || result_json FROM miniapps_result_receipts ORDER BY request_id;") {
                $0.string(at: 0) ?? ""
            }
        }
        let request = MiniAppInvocation(appID: "file-workshop",
            source: .init(appID: "com.davidpovarsky.chavrusatext", displayName: "Otzaria"),
            operation: .insert)
        _ = try bridge.enqueue(request)
        let duplicateNames = MiniAppResult(requestID: request.id, operation: .insert, items: [attachment, alias])
        try bridge.complete(duplicateNames)
        let delivered = try bridge.pendingResults(sourceAppID: request.source.appID)
        check(delivered == [duplicateNames], "original Bridge durably delivers repeated attachment identities")
        try saveReceipt(delivered[0])
        let rawBefore = try rawReceipts()
        let first = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation, repository: repository)
        check(first.count == 1, "same request and attachment has one retained file")
        check(first.first?.content.name == "first.txt", "first retained filename stays authoritative")
        check(try rawReceipts() == rawBefore, "enumeration preserves complete original receipt JSON")

        let reopened = try SQLiteDatabase(path: url.path)
        let coldRepository = AnnotationRepository(connection: AnnotationLocalEditorConnection(database: reopened, url: url))
        let cold = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation, repository: coldRepository)
        check(cold.count == 1 && cold.first?.content.name == "first.txt",
              "cold SQLite connection preserves one original retained file")

        let secondRequest = MiniAppResult(requestID: UUID(), operation: .insert, items: [alias])
        try saveReceipt(secondRequest)
        let acrossRequests = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation, repository: repository)
        check(acrossRequests.count == 2 && Set(acrossRequests.map(\.requestID)) == [request.id, secondRequest.requestID],
              "same attachment in separate request folders remains distinct")

        try reset()
        let otherID = UUID()
        let sameName = MiniAppContent(kind: .file, attachmentID: otherID, name: "first.txt")
        try saveReceipt(.init(requestID: UUID(), operation: .insert, items: [attachment, sameName]))
        let distinct = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation, repository: repository)
        check(distinct.count == 2 && Set(distinct.compactMap(\.content.attachmentID)) == [attachmentID, otherID],
              "different attachment identities retain both files despite equal names")

        try reset()
        try saveReceipt(.init(requestID: UUID(), operation: .insert, items: [attachment, attachment]))
        let repeated = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation, repository: repository)
        check(repeated.count == 1, "identical repeated file content has one share reference")

        try reset()
        let invalidAlias = MiniAppContent(kind: .file, text: "invalid duplicate", attachmentID: attachmentID, name: "second.txt")
        try saveReceipt(.init(requestID: UUID(), operation: .insert, items: [attachment, invalidAlias]))
        var rejected = false
        do { _ = try OtzariaMiniAppsPersistence.retainedFiles(for: annotation, repository: repository) }
        catch MiniAppBridgeError.invalidAttachment { rejected = true }
        check(rejected, "invalid later duplicate is validated before deduplication")

        print("RESULT \(passed) PASS / \(failed) FAIL")
        if failed > 0 { exit(1) }
    }
}
