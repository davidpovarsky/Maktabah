@testable import Maayanot
import Combine
import XCTest

/// The sync over the real table of the notes and its queue. The rules of the sync itself, without the app, are in
/// Tests/HQ/notes-sync.
final class NotesSyncStoreTests: XCTestCase {
    private final class Server: NotesSyncServer, @unchecked Sendable {
        var records: [NotesSyncRecord] = []

        func changes(after cursor: String) async throws -> NotesSyncPage {
            NotesSyncPage(records: Array(records.dropFirst(Int(cursor) ?? 0)), cursor: String(records.count), hasMore: false)
        }

        func push(_ group: [NotesSyncRecord]) async throws -> [NotesSyncRecord?] {
            records += group
            return group.map { _ in nil }
        }
    }

    /// Used by one test at a time.
    private final class Device: @unchecked Sendable {
        // A folder of the test, so not under the guard of the folder of the learner.
        let repository = AnnotationRepository(connectionLifetime: { _ in nil })
        let store: AnnotationStore
        var state = NotesSyncState()

        init(_ folder: URL) throws {
            store = AnnotationStore(repository: repository)
            _ = try repository.setupAnnotationsDatabase(at: folder)
            try AnnotationSyncQueue(db: XCTUnwrap(repository.db)).configure(account: "fixture", cloud: false)
        }

        func sync(_ server: Server) async throws {
            let library = AnnotationBookResolver.Library(title: { _ in "ברכות" }, books: { _ in [] }, line: { _, _ in nil }, lines: { _ in [] })
            try await NotesSyncEngine(server: server, store: NotesSyncAppStore(store: store),
                                      resolver: AnnotationBookResolver(library: library)) { self.state = $0 }.run(state, library: "one")
        }
    }

    private var folders: [URL] = []
    private var wasOn = false
    private var usedCloud = false

    override func setUp() {
        // The changes of the test must not go to iCloud.
        usedCloud = AppConfig.useICloud
        AppConfig.useICloud = false
        wasOn = AppConfig.syncsNotesWithITorah
        AppConfig.syncsNotesWithITorah = false
    }

    override func tearDown() {
        AppConfig.syncsNotesWithITorah = wasOn
        AppConfig.useICloud = usedCloud
        folders.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    private func makeDevice() throws -> Device {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        folders.append(folder)
        return try Device(folder)
    }

    private func makeNote() -> Annotation {
        Annotation(id: nil, bkId: 7, contentId: 3, range: NSRange(location: 1, length: 4), rangeDiacritics: NSRange(location: 1, length: 6),
                   colorHex: "#FFFF00", type: .underline, note: "שאלה", createdAt: 100, context: "אמר רבא", page: 3, part: 1,
                   tags: ["עיון"], ckRecordId: nil, lastModified: nil,
                   backendLocator: TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(3)))
    }

    func testNotesAndDeletionsPassBetweenTwoDatabases() async throws {
        let server = Server(), one = try makeDevice(), two = try makeDevice()
        let id = try one.store.addAnnotation(makeNote())
        try await one.sync(server)
        XCTAssertTrue(try NotesSyncAppStore(store: one.store).queue(.upload).isEmpty)
        XCTAssertEqual(one.repository.fetchPendingSync(operation: "upload").count, 1)

        try await two.sync(server)
        let copy = try XCTUnwrap(two.repository.loadAllAnnotations().first)
        XCTAssertEqual([copy.note, copy.context, copy.colorHex], ["שאלה", "אמר רבא", "#FFFF00"])
        XCTAssertEqual(copy.tags, ["עיון"])
        XCTAssertEqual(copy.type, .underline)
        XCTAssertEqual(copy.rangeDiacritics, NSRange(location: 1, length: 6))
        XCTAssertTrue(try NotesSyncAppStore(store: two.store).queue(.upload).isEmpty)
        XCTAssertEqual(two.repository.fetchPendingSync(operation: "upload"), [try XCTUnwrap(copy.ckRecordId)])

        try one.store.deleteAnnotation(id: id)
        try await one.sync(server)
        try await two.sync(server)
        XCTAssertTrue(try two.repository.loadAllAnnotations().isEmpty)
        XCTAssertEqual(two.repository.fetchPendingSync(operation: "delete"), [try XCTUnwrap(copy.ckRecordId)])
    }

    /// Closed notes look empty, and that must not be taken for notes that are gone.
    func testClosedNotesAreNotEmptyNotes() async throws {
        let server = Server(), one = try makeDevice()
        try one.store.addAnnotation(makeNote())
        one.repository.disconnect()
        do {
            try await one.sync(server)
            XCTFail("the notes are closed")
        } catch { XCTAssertEqual(error as? NotesSyncError, .notesUnavailable) }
        XCTAssertTrue(server.records.isEmpty)
    }

    /// A file of notes from Maayanot on Linux, and the library that they were written in. Both are given to the test, as the
    /// library is too big to keep here. The numbers are spoiled first, so each place is found by the title and the words.
    func testNotesFromLinuxFindTheirPlacesInARealLibrary() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["NOTES_SYNC_LIBRARY"].map({ URL(fileURLWithPath: $0) }) else { throw XCTSkip("no library") }
        let database = try SQLiteDatabase(path: folder.appendingPathComponent("seforim.db").path)
        let library = AnnotationBookResolver.Library { try $0(database) }
        let data = try Data(contentsOf: folder.appendingPathComponent("notes.json"))
        let resolver = AnnotationBookResolver(library: library)
        let original = try AnnotationJsonSerializer.decode(from: data)
        XCTAssertGreaterThan(original.count, 30)
        for note in original {
            XCTAssertEqual(try XCTUnwrap(library.line(note.bkId, note.contentId) as NSString?).substring(with: note.rangeDiacritics), note.context)
            XCTAssertNotNil(resolver.title(of: note))
        }
        var waiting = 0
        let found = try AnnotationJsonSerializer.decode(from: data) { note, title in
            let spoiled = Annotation(id: nil, bkId: 900_000 + note.bkId, contentId: 900_000, range: note.range, rangeDiacritics: note.rangeDiacritics,
                                     colorHex: note.colorHex, type: note.type, note: note.note, createdAt: note.createdAt, context: note.context,
                                     page: note.page, part: note.part, tags: note.tags, ckRecordId: note.ckRecordId, lastModified: note.lastModified,
                                     backendLocator: note.backendLocator)
            let place = resolver.resolve(spoiled, bookTitle: title)
            if place == nil { waiting += 1 }
            return place
        }
        let places = Dictionary(uniqueKeysWithValues: original.map { ($0.ckRecordId, [$0.bkId, $0.contentId]) })
        for note in found { XCTAssertEqual([note.bkId, note.contentId], places[note.ckRecordId]) }
        XCTAssertEqual(found.count + waiting, original.count)
        XCTAssertLessThan(waiting, original.count / 10, "only words that open several lines may wait")
    }

    func testCloudAndAccountSwitchesAreIndependent() {
        AppConfig.syncsNotesWithITorah = true
        XCTAssertFalse(AppConfig.syncsNotesWithICloud)
        AppConfig.useICloud = true
        XCTAssertTrue(AppConfig.syncsNotesWithITorah)
        XCTAssertTrue(AppConfig.syncsNotesWithICloud)
        AppConfig.syncsNotesWithITorah = false
        XCTAssertEqual(AppConfig.syncsNotesWithICloud, AppConfig.useICloud)
    }

    /// The service is there for whoever turns it on. Until then the notes stay in the channel that they had.
    @MainActor func testTheServiceIsOfferedAndOffUntilTheLearnerTurnsItOn() {
        XCTAssertEqual(NotesSync.serverURL?.absoluteString, "https://api.itorah.pp.ua")
        XCTAssertTrue(NotesSync.shared.isAvailable)
        XCTAssertFalse(NotesSync.shared.isOn)
    }

    /// iCloud and the sync itself write notes away from the main thread. The app closed there in build 11306.
    @MainActor func testAChangeOnAnotherThreadDoesNotStopTheApp() async {
        NotesSync.shared.start()
        await Task.detached { AnnotationStore.shared.events.send(.treeInvalidated) }.value
    }
}
