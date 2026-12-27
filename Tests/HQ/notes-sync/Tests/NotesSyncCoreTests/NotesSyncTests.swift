import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import NotesSyncCore
import XCTest

/// The rules of docs/PROTOCOL.md of itorah-sync-server, in memory.
private final class MemoryServer: NotesSyncServer, @unchecked Sendable {
    var epoch = "a"
    var records: [String: (seq: Int, record: NotesSyncRecord)] = [:]
    var seq = 0
    var pushed = 0
    /// Called in the middle of a push, as a change of the learner while it runs.
    var whilePushing: () -> Void = {}
    /// Called while the changes are on their way.
    var whileAsking: () -> Void = {}

    func changes(after cursor: String) async throws -> NotesSyncPage {
        defer { whileAsking() }
        let parts = cursor.split(separator: ".")
        if !cursor.isEmpty, parts[0] != epoch { throw NotesSyncError.cursorExpired }
        let seen = cursor.isEmpty ? 0 : Int(parts[1])!
        let found = records.values.filter { $0.seq > seen }.sorted { $0.seq < $1.seq }
        let page = found.prefix(3)
        return NotesSyncPage(records: page.map(\.record), cursor: "\(epoch).\(page.last?.seq ?? seen)", hasMore: found.count > 3)
    }

    func push(_ group: [NotesSyncRecord]) async throws -> [NotesSyncRecord?] {
        defer { whilePushing() }
        return group.map { record in
            pushed += 1
            if let current = records[record.id]?.record, current.modified >= record.modified {
                return current.modified == record.modified ? nil : current
            }
            seq += 1
            records[record.id] = (seq, record)
            return nil
        }
    }
}

/// The table of the notes and its queue, with the rules of AnnotationRepository.
final class MemoryStore: NotesSyncStore {
    var notes: [String: Annotation] = [:]
    var queues: [NotesSyncOperation: [String: Int64]] = [.upload: [:], .delete: [:]]

    func write(_ note: Annotation, at time: Int64) {
        var note = note
        note.lastModified = time
        notes[note.ckRecordId!] = note
        queues[.upload]![note.ckRecordId!] = time
    }

    func delete(_ id: String, at time: Int64) {
        notes[id] = nil
        queues[.upload]![id] = nil
        queues[.delete]![id] = time
    }

    func annotations(ids: [String]) -> [Annotation] { ids.compactMap { notes[$0] } }
    func queue(_ operation: NotesSyncOperation) -> [String: Int64] { queues[operation]! }
    func queueEverything() { for id in notes.keys { queues[.upload]![id] = 1 } }
    func removeFromQueue(_ ids: [String], _ operation: NotesSyncOperation) { ids.forEach { queues[operation]![$0] = nil } }
    func apply(saves: [Annotation], deletes: [String]) {
        saves.forEach { notes[$0.ckRecordId!] = $0 }
        deletes.forEach { notes[$0] = nil }
    }
}

private final class Device {
    let store = MemoryStore()
    var state = NotesSyncState()
    var library: AnnotationBookResolver.Library
    var libraryKey: String? = "one"

    init(_ library: AnnotationBookResolver.Library) { self.library = library }

    func sync(_ server: MemoryServer) async throws {
        let engine = NotesSyncEngine(server: server, store: store, resolver: AnnotationBookResolver(library: library)) { self.state = $0 }
        try await engine.run(state, library: libraryKey)
    }
}

private func makeLibrary(_ books: [Int: (title: String, lines: [String])]) -> AnnotationBookResolver.Library {
    .init(title: { books[$0]?.title },
          books: { title in books.filter { $0.value.title == title }.map(\.key).sorted() },
          line: { book, line in books[book].flatMap { $0.lines.indices.contains(line) ? $0.lines[line] : nil } },
          lines: { book in (books[book]?.lines ?? []).enumerated().map { (index: $0.offset, text: $0.element) } })
}

private let text = ["תנו רבנן", "אמר רבא הלכה", "אמר אביי הלכה"]
private let first = makeLibrary([7: ("ברכות", text), 8: ("שבת", ["במה מדליקין"])])
/// Other numbers for the same books, and a line that was added.
private let second = makeLibrary([70: ("ברכות", ["כותרת"] + text), 7: ("שבת", ["במה מדליקין"])])

private func makeNote(_ name: String = "a", book: Int = 7, line: Int = 1, words: String = "רבא", note: String? = nil) -> Annotation {
    let range = (text[line] as NSString).range(of: words)
    return Annotation(id: nil, bkId: book, contentId: line, range: range, rangeDiacritics: range, colorHex: "#FFFF00",
                      type: .highlight, note: note, createdAt: 100, context: words, page: line, part: 1, tags: ["עיון"],
                      ckRecordId: "study.segment.v1." + name, lastModified: 100,
                      backendLocator: TextLocator(backend: .otzaria, workKey: "book:\(book)", position: .legacyLine(line)))
}

private let recordName = "study.segment.v1.a"

final class NotesSyncTests: XCTestCase {
    private let server = MemoryServer()

    func testANoteFindsItsBookByTitleInAnotherLibrary() async throws {
        let one = Device(first), two = Device(second)
        one.store.write(makeNote(note: "שאלה"), at: 100)
        try await one.sync(server)
        try await two.sync(server)
        let note = try XCTUnwrap(two.store.notes[recordName])
        XCTAssertEqual([note.bkId, note.contentId, note.page], [70, 2, 2])
        XCTAssertEqual(note.backendLocator, TextLocator(backend: .otzaria, workKey: "book:70", position: .legacyLine(2)))
        XCTAssertEqual(note.note, "שאלה")
        XCTAssertEqual(note.tags, ["עיון"])

        // The answer returns to its place in the first library.
        var answer = note
        answer.note = "תשובה"
        two.store.write(answer, at: 200)
        try await two.sync(server)
        try await one.sync(server)
        let back = try XCTUnwrap(one.store.notes[recordName])
        XCTAssertEqual([back.bkId, back.contentId], [7, 1])
        XCTAssertEqual(back.note, "תשובה")
    }

    func testNothingIsSentTwice() async throws {
        let one = Device(first), two = Device(second)
        one.store.write(makeNote(), at: 100)
        for _ in 0 ..< 3 { try await one.sync(server); try await two.sync(server) }
        // Once more at most, when the other device joins with nothing of its own.
        XCTAssertEqual(server.pushed, 1)
        XCTAssertTrue(one.store.queue(.upload).isEmpty && two.store.queue(.upload).isEmpty)
    }

    func testADeletionReachesTheOtherDevice() async throws {
        let one = Device(first), two = Device(first)
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        try await two.sync(server)
        two.store.delete(recordName, at: 100)
        try await two.sync(server)
        try await one.sync(server)
        XCTAssertTrue(one.store.notes.isEmpty && two.store.notes.isEmpty)
        // iCloud has to be told when it is used again.
        XCTAssertEqual(one.state.deleted, [recordName])
        XCTAssertEqual(two.state.deleted, [recordName])
    }

    func testTheLaterChangeWins() async throws {
        let one = Device(first), two = Device(first)
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        try await two.sync(server)
        one.store.delete(recordName, at: 150)
        two.store.write(makeNote(note: "חשוב"), at: 200)
        try await one.sync(server)
        try await two.sync(server)
        try await one.sync(server)
        XCTAssertEqual(one.store.notes[recordName]?.note, "חשוב")
        XCTAssertEqual(two.store.notes[recordName]?.note, "חשוב")
        XCTAssertTrue(one.state.deleted.isEmpty)
    }

    func testAnOlderChangeTakesTheLaterOneOfTheServer() async throws {
        let one = Device(first), two = Device(first)
        one.store.write(makeNote(note: "חדש"), at: 300)
        try await one.sync(server)
        two.store.write(makeNote(note: "ישן"), at: 200)
        try await two.sync(server)
        XCTAssertEqual(two.store.notes[recordName]?.note, "חדש")
        XCTAssertTrue(two.store.queue(.upload).isEmpty)
    }

    func testAChangeWhileItIsSentWaitsForTheNextTime() async throws {
        let one = Device(first)
        one.store.write(makeNote(), at: 100)
        server.whilePushing = { one.store.write(makeNote(note: "עכשיו"), at: 100) }
        try await one.sync(server)
        XCTAssertEqual(Array(one.store.queue(.upload).keys), [recordName])
    }

    func testAnAnswerAfterItIsTurnedOffChangesNothing() async throws {
        let one = Device(first), two = Device(first)
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        let turnOff: () -> Void = { withUnsafeCurrentTask { $0?.cancel() } }
        func stops(_ device: Device) async {
            // Only this task touches it, and it is waited for.
            nonisolated(unsafe) let device = device
            let isStopped = await Task { [server] in
                do { try await device.sync(server); return false } catch { return error is CancellationError }
            }.value
            XCTAssertTrue(isStopped)
        }

        server.whileAsking = turnOff
        await stops(two)
        XCTAssertTrue(two.store.notes.isEmpty)
        XCTAssertEqual(two.state.cursor, "")

        // Sent, but still in the queue: iCloud takes it from there.
        server.whileAsking = {}
        server.whilePushing = turnOff
        two.store.delete(recordName, at: 200)
        await stops(two)
        XCTAssertEqual(Array(two.store.queue(.delete).keys), [recordName])
    }

    func testANoteWithoutAPlaceWaitsForALibraryThatHasIt() async throws {
        let one = Device(first), two = Device(makeLibrary([1: ("שבת", ["במה מדליקין"])]))
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        try await two.sync(server)
        XCTAssertTrue(two.store.notes.isEmpty)
        XCTAssertEqual(two.state.missing, [recordName])
        two.library = second
        two.libraryKey = "two"
        try await two.sync(server)
        XCTAssertEqual(two.store.notes[recordName]?.bkId, 70)
        XCTAssertTrue(two.state.missing.isEmpty)
    }

    func testWithoutALibraryNotesWaitUntilItOpens() async throws {
        let one = Device(first), two = Device(makeLibrary([:]))
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        // It was open once, and now it isn't. The same one opens later.
        two.state.library = "two"
        two.libraryKey = nil
        two.store.write(makeNote("b", line: 2, words: "אביי"), at: 100)
        try await two.sync(server)
        XCTAssertEqual(two.state.missing, [recordName])
        // Without the name of its book it isn't sent, and isn't lost.
        XCTAssertEqual(server.records.count, 1)
        XCTAssertEqual(Array(two.store.queue(.upload).keys), ["study.segment.v1.b"])
        two.library = first
        two.libraryKey = "two"
        try await two.sync(server)
        XCTAssertEqual(two.store.notes.count, 2)
        XCTAssertTrue(two.state.missing.isEmpty)
        XCTAssertEqual(server.records.count, 2)
    }

    func testAServerThatWasReplacedGetsEverythingAgain() async throws {
        let one = Device(first)
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        server.records = [:]
        server.seq = 0
        server.epoch = "b"
        try await one.sync(server)
        XCTAssertEqual(server.records.count, 1)
        XCTAssertEqual(one.store.notes.count, 1)
    }

    func testAVeryLongNoteDoesNotStopTheOthers() async throws {
        let one = Device(first)
        one.store.write(makeNote(note: String(repeating: "א", count: NotesSyncEngine.maxNoteLetters + 1)), at: 100)
        one.store.write(makeNote("b"), at: 100)
        try await one.sync(server)
        XCTAssertEqual(Array(server.records.keys), ["study.segment.v1.b"])
    }

    // MARK: Places

    func testTheTitleIsInTheFileAndIsReadFromIt() throws {
        let resolver = AnnotationBookResolver(library: first), other = AnnotationBookResolver(library: second)
        let data = try XCTUnwrap(AnnotationJsonSerializer.encodeToData(annotations: [makeNote()], bookTitle: resolver.title))
        XCTAssertTrue(try XCTUnwrap(String(data: data, encoding: .utf8)).contains("\"bookTitle\" : \"ברכות\""))
        XCTAssertEqual(try AnnotationJsonSerializer.decode(from: data).map(\.bkId), [7])
        XCTAssertEqual(try AnnotationJsonSerializer.decode(from: data, resolve: other.resolve).map(\.bkId), [70])
        // Never under the book that has its number here.
        let without = AnnotationBookResolver(library: makeLibrary([7: ("שבת", text)]))
        XCTAssertEqual(try AnnotationJsonSerializer.decode(from: data, resolve: without.resolve).count, 0)
    }

    func testASegmentWaitsWhenOnlyTheBookNumberAndTitleStillMatch() async throws {
        let one = Device(first), two = Device(makeLibrary([7: ("ברכות", ["כותרת", "אמר אביי"])]))
        one.store.write(makeNote(), at: 100)
        try await one.sync(server)
        try await two.sync(server)
        XCTAssertNil(two.store.notes[recordName])
        XCTAssertEqual(two.state.missing, [recordName])

        two.libraryKey = "ambiguous"
        two.library = makeLibrary([7: ("ברכות", ["אמר רבא", "אמר אביי", "אמר רבא"])])
        try await two.sync(server)
        XCTAssertNil(two.store.notes[recordName])
        XCTAssertEqual(two.state.missing, [recordName])

        two.libraryKey = "unique"
        two.library = makeLibrary([7: ("ברכות", ["כותרת"] + text)])
        try await two.sync(server)
        XCTAssertEqual(two.store.notes[recordName]?.contentId, 2)
        XCTAssertTrue(two.state.missing.isEmpty)
    }

    func testASegmentWithADeviceLocalContentIDUsesItsSavedLine() throws {
        var object = AnnotationJsonSerializer.object(for: makeNote())
        object["contentId"] = -42
        let note = AnnotationJsonSerializer.annotation(from: object)
        let repeated = makeLibrary([7: ("ברכות", text + ["אמר רבא עוד"])])
        let placed = try XCTUnwrap(AnnotationBookResolver(library: repeated).resolve(note, bookTitle: "ברכות"))
        XCTAssertEqual(placed.contentId, 1)
        XCTAssertEqual(placed.backendLocator, note.backendLocator)

        let shifted = makeLibrary([7: ("ברכות", ["כותרת"] + text + ["אמר רבא עוד"])])
        XCTAssertNil(AnnotationBookResolver(library: shifted).resolve(note, bookTitle: "ברכות"))
    }

    func testAnOverflowingImportedRangeDoesNotStopTheNextNote() throws {
        let resolver = AnnotationBookResolver(library: first)
        var broken = makeNote()
        broken.rangeDiacritics = NSRange(location: Int.max - 1, length: 3)
        let data = try XCTUnwrap(AnnotationJsonSerializer.encodeToData(
            annotations: [broken, makeNote("valid")], bookTitle: resolver.title))
        let notes = try AnnotationJsonSerializer.decode(from: data, resolve: resolver.resolve)
        XCTAssertEqual(notes.compactMap(\.ckRecordId), ["study.segment.v1.valid"])
    }

    func testAPlaceIsNeverGuessed() {
        let twice = AnnotationBookResolver(library: makeLibrary([1: ("ברכות", ["כותרת", "אמר רבא", "אמר רבא"]), 2: ("שבת", [])]))
        var note = makeNote(line: 0, words: "תנו")
        XCTAssertNil(twice.resolve(note, bookTitle: "ברכות"))
        note = Annotation(id: nil, bkId: 9, contentId: 9, range: NSRange(location: 4, length: 3), rangeDiacritics: NSRange(location: 4, length: 3),
                          colorHex: "", type: .highlight, note: nil, createdAt: 0, context: "רבא", page: 9, part: 1, ckRecordId: recordName)
        XCTAssertNil(twice.resolve(note, bookTitle: "ברכות"))
        // Counted in a section and not in a line, so the words in other line prove nothing.
        note.ckRecordId = "legacy"
        XCTAssertNil(AnnotationBookResolver(library: first).resolve(note, bookTitle: "ברכות"))
        // The book is the same one, so the note stays as it is, as before.
        note.bkId = 7
        XCTAssertEqual(AnnotationBookResolver(library: first).resolve(note, bookTitle: "ברכות"), note)
    }

    func testNotesOfOtherLibrariesStayAsTheyAre() {
        var note = makeNote()
        note.backendLocator = TextLocator(backend: .sefaria, workKey: "Berakhot", position: .canonicalRef("Berakhot 2a:1"))
        let resolver = AnnotationBookResolver(library: second)
        XCTAssertNil(resolver.title(of: note))
        XCTAssertEqual(resolver.resolve(note, bookTitle: "ברכות"), note)
    }

    // MARK: Sign-in

    func testSignInWaitsForTheLearner() async throws {
        let secrets = MemorySecrets()
        let answers = Answers([
            (200, #"{"client_id":"c"}"#),
            (200, #"{"device_code":"d","user_code":"AB","verification_uri_complete":"https://x.invalid/a","interval":5,"expires_in":600}"#),
            (400, #"{"error":"authorization_pending"}"#), (0, ""), (400, #"{"error":"slow_down"}"#),
            (200, #"{"access_token":"t","refresh_token":"r","expires_in":900}"#),
        ])
        let account = NotesSyncAccount(server: URL(string: "https://x.invalid")!, secrets: secrets, transport: answers.next)
        let request = try await account.start(name: "מעיינות")
        XCTAssertEqual(request.code, "AB")
        let pauses = Answers([])
        try await account.finish(request) { pauses.pauses.append($0) }
        XCTAssertEqual(pauses.pauses, [5, 5, 5, 10])
        let token = try await account.accessToken()
        XCTAssertEqual(token, "t")
        XCTAssertNotNil(secrets.data)
    }

    func testOnlyARefusalDisconnects() async throws {
        let secrets = MemorySecrets()
        secrets.data = Data(#"{"client":"c","refresh":"r"}"#.utf8)
        let answers = Answers([(503, ""), (0, ""), (400, #"{"error":"invalid_grant"}"#)])
        let account = NotesSyncAccount(server: URL(string: "https://x.invalid")!, secrets: secrets, transport: answers.next)
        for _ in 0 ..< 2 {
            do { _ = try await account.accessToken(); XCTFail("no answer") } catch {}
            XCTAssertNotNil(secrets.data)
        }
        do { _ = try await account.accessToken(); XCTFail("refused") } catch { XCTAssertEqual(error as? NotesSyncError, .signedOut) }
        XCTAssertNil(secrets.data)
    }
}

final class MemorySecrets: NotesSyncSecretStore, @unchecked Sendable {
    var data: Data?
    func load() -> Data? { data }
    func save(_ data: Data?) { self.data = data }
}

private final class Answers: @unchecked Sendable {
    var answers: [(Int, String)]
    var pauses: [Double] = []
    init(_ answers: [(Int, String)]) { self.answers = answers }

    @Sendable func next(_: URLRequest) async throws -> (Data, Int) {
        let (status, body) = answers.removeFirst()
        if status == 0 { throw URLError(.notConnectedToInternet) }
        return (Data(body.utf8), status)
    }
}
