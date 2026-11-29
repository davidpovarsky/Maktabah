import Foundation
import SQLite3

enum StudyActionsError: Error { case failed(String), rollback }

@main struct StudyActionsAcceptance {
    static func expect(_ value: @autoclosure () -> Bool, _ message: String) throws {
        guard value() else { throw StudyActionsError.failed(message) }
    }

    static func main() throws {
        let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Rashi on Genesis",
                                  position: .canonicalRef("Rashi on Genesis 1:1:1"))
        let text = "רֵאשִׁית 😀\n\nרֵאשִׁית שנית"
        let firstLength = "רֵאשִׁית 😀\n\n".utf16.count
        let fragment = NSRange(location: firstLength, length: "רֵאשִׁית שנית".utf16.count)
        let readerText = "prefix\n" + text + "\nsuffix"
        let context = LibraryStudyTextContext(locator: locator, title: "רש״י", documentText: text,
            fragmentRange: fragment, readerRange: NSRange(location: 7, length: text.utf16.count))
        try expect(context.text == "רֵאשִׁית שנית", "exact second repeated paragraph")
        let selection = NSRange(location: 0, length: "רֵאשִׁית".utf16.count)
        try expect(context.documentRange(forFragmentRange: selection)?.location == firstLength,
                   "paragraph translation retains second occurrence without search")
        try expect(context.verifiedReaderRange(in: readerText)?.location == 7, "verified whole-reader range")
        try expect(context.verifiedReaderRange(in: "x" + readerText) == nil, "stale reader rejected")
        try expect(context.documentRange(forFragmentRange: NSRange(location: Int.max, length: 2)) == nil,
                   "overflow is rejected")
        try expect(!LibraryStudyTextRanges.valid(NSRange(location: 0, length: 1), in: "😀"), "split surrogate rejected")
        try expect(!LibraryStudyTextRanges.valid(NSRange(location: -1, length: 1), in: text), "negative rejected")
        try expect(LibraryStudyTextRanges.clipped(NSRange(location: 4, length: 10), to: NSRange(location: 9, length: 3))
            == NSRange(location: 0, length: 3), "cross-paragraph annotation clips exactly")
        let projection = LibraryStudyTextRanges.DirectionalProjection("\u{202B}אב 😀\u{202C}\n\u{202A}abc\u{202C}")
        try expect(projection.text == "אב 😀\nabc", "only declared bidi controls removed")
        let abc = NSRange(location: "אב 😀\n".utf16.count, length: 3)
        try expect(projection.sourceRange(for: abc) == NSRange(location: "\u{202B}אב 😀\u{202C}\n\u{202A}".utf16.count, length: 3),
                   "bilingual annotation maps through renderer controls")
        let quote = LibraryStudySelectionDraft(context: context, fragmentRange: selection)!
        try expect(quote.locator == locator && quote.composerText.contains("ספריא")
            && quote.composerText.contains("Rashi on Genesis 1:1:1") && quote.selectedText == "רֵאשִׁית",
                   "Hanlin and share retain exact target identity and text")
        let foreign = LibraryStudyTextContext(locator: .init(backend: .sefaria, workKey: locator.workKey,
            position: locator.position), title: context.title, documentText: text, fragmentRange: fragment, readerRange: nil)
        try expect(foreign != context, "providers with same ref are distinct")
        let uuid = UUID(uuidString: "12345678-1234-4234-9234-123456789ABC")!
        let scope = LibraryStudyAnnotationScope(digest: String(repeating: "a", count: 64), uuid: uuid)!
        try expect(scope.recordID.utf8.count < 512 && LibraryStudyAnnotationScope(recordID: scope.recordID) == scope,
                   "strict scope round trip within original record-name budget")
        try expect(LibraryStudyAnnotationScope(recordID: scope.recordID.lowercased()) == nil, "noncanonical UUID refused")
        try expect(LibraryStudyAnnotationScope(digest: String(repeating: "A", count: 64)) == nil, "noncanonical hash refused")
        try expect(LibraryStudyAnnotationScope(recordID: scope.recordID + ".trailing") == nil, "unknown suffix refused")
        try expect(LibraryStudyAnnotationScope.isStudyRecord("study.segment.v2.unknown"), "unknown scope stays excluded from legacy offsets")

        let db = try SQLiteDatabase(path: CommandLine.arguments[1], flags: SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX)
        try db.execute(query: "CREATE TABLE annotations(id INTEGER PRIMARY KEY, ckRecordId TEXT);")
        try db.execute(query: "INSERT INTO annotations VALUES(1, ?);", parameters: [scope.recordID])
        let expected = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: scope.recordID)
        try expect(expected == uuid, "production Exchange expected identity")
        let absent = try AnnotationExchangeIdentity.resolve(database: db, annotationID: 1, originalRecordID: scope.recordID)
        try expect(absent == nil, "read-only lookup does not install alias")
        let before = try db.fetch(query: "SELECT name FROM sqlite_master WHERE name='otzaria_annotation_exchange_legacy_identities';") { $0.string(at: 0) }
        try expect(before.isEmpty, "lookup performs no schema mutation")
        let installed = try AnnotationExchangeIdentity.registerLegacy(database: db, annotationID: 1, originalRecordID: scope.recordID)
        let resolved = try AnnotationExchangeIdentity.resolve(database: db, annotationID: 1, originalRecordID: scope.recordID)
        let reversed = try AnnotationExchangeIdentity.originalRecordID(database: db, annotationUUID: uuid)
        try expect(installed == uuid && resolved == uuid && reversed == scope.recordID,
                   "real SQLite alias register/resolve/reverse preserves original record")
        let repeated = try AnnotationExchangeIdentity.registerLegacy(database: db, annotationID: 1, originalRecordID: scope.recordID)
        try expect(repeated == uuid, "alias registration is idempotent")
        let conflicting = LibraryStudyAnnotationScope(digest: String(repeating: "b", count: 64), uuid: uuid)!
        try db.execute(query: "INSERT INTO annotations VALUES(2, ?);", parameters: [conflicting.recordID])
        do {
            _ = try AnnotationExchangeIdentity.registerLegacy(database: db, annotationID: 2, originalRecordID: conflicting.recordID)
            throw StudyActionsError.failed("duplicate UUID alias accepted")
        } catch AnnotationExchangeError.ambiguousSource {}
        let second = LibraryStudyAnnotationScope(digest: String(repeating: "c", count: 64))!
        do {
            try db.transaction {
                try db.execute(query: "INSERT INTO annotations VALUES(3, ?);", parameters: [second.recordID])
                _ = try AnnotationExchangeIdentity.registerLegacy(database: db, annotationID: 3, originalRecordID: second.recordID)
                throw StudyActionsError.rollback
            }
        } catch StudyActionsError.rollback {}
        let rollbackRows = try db.fetch(query: "SELECT id FROM annotations WHERE id=3;") { $0.int(at: 0) }
        let rollbackAlias = try AnnotationExchangeIdentity.originalRecordID(database: db, annotationUUID: second.uuid)
        try expect(rollbackRows.isEmpty && rollbackAlias == nil, "alias and annotation rollback together")
        let ordinary = UUID().uuidString
        try db.execute(query: "INSERT INTO annotations VALUES(4, ?);", parameters: [ordinary])
        let direct = try AnnotationExchangeIdentity.resolve(database: db, annotationID: 4, originalRecordID: ordinary)
        try expect(direct == UUID(uuidString: ordinary), "existing UUID path unchanged")
        do {
            _ = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: "study.segment.v2.invalid")
            throw StudyActionsError.failed("unknown provenance accepted")
        } catch AnnotationExchangeError.invalidScope {}
        print("PASS actual study context + SQLite Exchange: repeated Hebrew paragraphs, UTF16 emoji, exact range clipping, bidi projection, provider identity, canonical scope, no-DDL lookup, alias register/reverse/idempotency/collision/rollback, existing UUID behavior")
    }
}
