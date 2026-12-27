import Foundation
import Synchronization
import SQLite3

// These boundaries do not render UIKit, navigate a real reader, publish CloudKit,
// or execute the original whole AnnotationStore. The unchanged original queue,
// saved-note callbacks, repository capture/disconnect methods, lifetime and
// SQLiteDatabase execute below. The original plain-write guard is also retained.
struct Annotation: Sendable {
    var id: Int64?
    var bkId = 17
    var contentId = 23
    var ckRecordId: String?
    var note: String?
}
final class SyncPendingStore: @unchecked Sendable {
    let database: SQLiteDatabase
    init(database: SQLiteDatabase) { self.database = database }
}
final class AnnotationRepository: @unchecked Sendable {
    static let shared = AnnotationRepository()
    private struct State: Sendable {
        var db: SQLiteDatabase?
        var syncPendingStore: SyncPendingStore?
        var dbURL: URL?
        var localEditorLifetime = AnnotationLocalEditorLifetime()
    }
    private let state = Mutex(State())
    var dbURL: URL? { state.withLock { $0.dbURL } }
    private func makeAnnotation(from row: SQLiteRow, tags: [String]) -> Annotation {
        Annotation(id: row.int64(at: 0), ckRecordId: row.string(at: 1), note: row.string(at: 2))
    }
    // Test setup models the original main-app folder-switch route: disconnect
    // the old captured database first, then connect the selected real SQLite file.
    func selectTestLibrary(_ url: URL) throws {
        disconnect()
        let db = try SQLiteDatabase(path: url.path)
        try db.execute(query: "CREATE TABLE IF NOT EXISTS annotations(id INTEGER PRIMARY KEY, ckRecordId TEXT NOT NULL, note TEXT);")
        state.withLock {
            $0.localEditorLifetime.retire()
            $0.localEditorLifetime = AnnotationLocalEditorLifetime()
            $0.db = db
            $0.syncPendingStore = SyncPendingStore(database: db)
            $0.dbURL = url
        }
    }
    // __ORIGINAL_REPOSITORY_METHODS__
}
@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    let repository = AnnotationRepository.shared
    func updateAnnotation(_ annotation: Annotation) throws {
        let connection = try repository.captureLocalEditorConnection()
        guard let id = annotation.id else { throw AnnotationLocalEditorError.missingAnnotation }
        try connection.database.transaction {
            try AnnotationLocalEditorStoragePolicy.requirePlainWrite(
                database: connection.database, annotationID: id, originalRecordID: annotation.ckRecordId)
            try connection.database.execute(query: "UPDATE annotations SET note = ? WHERE id = ?;",
                parameters: [annotation.note ?? "", id])
        }
    }
    func deleteAnnotation(id: Int64) throws {
        // Same original legacy delete boundary: the source API accepts only ID.
        // Real SQLite makes a wrong-library callback observable in row contents.
        let connection = try repository.captureLocalEditorConnection()
        try connection.database.execute(query: "DELETE FROM annotations WHERE id = ?;", parameters: [id])
    }
}
enum AnnotationExchangeError: Error { case corruptRecord }
struct AnnotationExchangePlatformDigest {}
struct TestVersion { let payload: Data; let destinationsJSON: String }
struct TestEnvelope { let deletionState: TestDeletionState; let richBody: Data? }
enum TestDeletionState { case active }
enum TestDecode { case supported(TestEnvelope, Int), unsupported }
enum TorahAnnotationEnvelopeCodec {
    static func decode(_ data: Data) throws -> TestDecode {
        preconditionFailure("Rich-body decoding is outside these plain-note presentation controls")
    }
}
struct AnnotationExchangeLedger {
    let database: SQLiteDatabase
    init(database: SQLiteDatabase, digest: AnnotationExchangePlatformDigest) { self.database = database }
    func hasInstalledSchema() throws -> Bool {
        let tables = try database.fetch(query: "SELECT COUNT(*) FROM sqlite_master WHERE name LIKE 'otzaria_%';") { $0.int(at: 0) }
        precondition(tables == [0], "This boundary fixture has no rich-body schema")
        return false
    }
    func currentVersion(namespace: String, annotationUUID: UUID) throws -> TestVersion? {
        preconditionFailure("Rich-body lookup is outside these plain-note presentation controls")
    }
}
enum AnnotationExchangeIdentity {
    static func resolve(database: SQLiteDatabase, annotationID: Int64, originalRecordID: String?) throws -> UUID? {
        preconditionFailure("Rich-body aliases are outside these plain-note presentation controls")
    }
}
enum OtzariaMiniAppsError: Error { case differentLibrary, missingDocument, changedDocument, unavailable }

@MainActor final class UIView {}
@MainActor class UIViewController {
    let view = UIView()
    var modalPresentationStyle = "pageSheet"
    var sheetPresentationController: TestSheet? = TestSheet()
    var presented: UIViewController?
    func present(_ controller: UIViewController, animated: Bool) { presented = controller }
}
@MainActor final class TestSheet {
    struct Detent {
        static func medium() -> Self { .init() }
        static func large() -> Self { .init() }
    }
    var detents: [Detent] = []
}
extension String {
    #if os(Linux)
    init(localized key: String, table: String) { self = key }
    #endif
    static var pageSheet: String { "pageSheet" }
}
@MainActor final class UIWindowScene {
    struct Session { let persistentIdentifier = "original-scene" }
    let session = Session()
    enum Activation { case foregroundActive }
    var activationState = Activation.foregroundActive
}
@MainActor final class UIApplication {
    static let shared = UIApplication()
    var connectedScenes: [AnyObject] = []
}
struct TestBook { let id: Int }
struct ReaderAnnotationEvent { let annotation: Annotation }
struct OpenBookOptions {
    let contentId: Int
    let annotationEvent: ReaderAnnotationEvent
}
@MainActor final class iOSNavigationManager {
    struct Tab { let book: TestBook }
    var openTabs: [Tab] = []
    var openedBooks = 0
    var onOpen: (() -> Void)?
    func openBook(_ book: TestBook, options: OpenBookOptions) { openedBooks += 1; onOpen?() }
}
@MainActor final class LibraryCatalogStore {
    static let shared = LibraryCatalogStore()
    func getBook(_ ids: [Int]) -> [TestBook] { ids.map(TestBook.init(id:)) }
}
@MainActor struct iOSAnnotationEditorSheet {
    let annotation: Annotation
    let onSave: (Annotation) throws -> Void
    let onDelete: (Int64) throws -> Void
}
@MainActor final class OtzariaMiniAppsResultHost<Content>: UIViewController {
    let rootView: Content
    var onDismiss: (() -> Void)?
    init(rootView: Content) { self.rootView = rootView; super.init() }
}
struct TestCommitted { let annotation: Annotation }
struct TestResult { let requestID: UUID }
struct TestDocument { let profile: String }

// __ORIGINAL_QUEUE_FIXTURE__

@main @MainActor enum SavedNotePresentationChecks {
    struct Fixture {
        let root: URL
        let original: URL
        let replacement: URL
        let originalDatabase: SQLiteDatabase
        let replacementDatabase: SQLiteDatabase
        let annotation = Annotation(id: 42, ckRecordId: "same-imported-record", note: "saved MiniApp output")
        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("miniapps-result-lifetime-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            original = root.appendingPathComponent("original.sqlite")
            replacement = root.appendingPathComponent("replacement.sqlite")
            try AnnotationRepository.shared.selectTestLibrary(original)
            originalDatabase = try AnnotationRepository.shared.captureLocalEditorConnection().database
            try originalDatabase.execute(query: "INSERT INTO annotations VALUES (42, ?, ?);",
                parameters: [annotation.ckRecordId!, annotation.note!])
            try AnnotationRepository.shared.selectTestLibrary(replacement)
            replacementDatabase = try AnnotationRepository.shared.captureLocalEditorConnection().database
            try replacementDatabase.execute(query: "INSERT INTO annotations VALUES (42, ?, ?);",
                parameters: [annotation.ckRecordId!, "replacement library text"])
            try AnnotationRepository.shared.selectTestLibrary(original)
        }
        func selectReplacement() throws { try AnnotationRepository.shared.selectTestLibrary(replacement) }
        func reconnectOriginal() throws { try AnnotationRepository.shared.selectTestLibrary(original) }
        func text(_ db: SQLiteDatabase) throws -> [String] {
            try db.fetch(query: "SELECT note FROM annotations WHERE id = 42;") { $0.string(at: 0) ?? "" }
        }
        func clean() { AnnotationRepository.shared.disconnect(); try? FileManager.default.removeItem(at: root) }
    }

    static func main() async throws {
        var passed = 0
        var failed = 0
        func check(_ condition: Bool, _ name: String) {
            if condition { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        }
        func throwsError(_ operation: () throws -> Void) -> Bool {
            do { try operation(); return false } catch { return true }
        }

        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            try owner.enqueue(f.annotation, profile: f.original.path)
            let editor = owner.shownEditor!
            var edited = f.annotation; edited.note = "edited in original library"
            try editor.rootView.onSave(edited)
            check(try f.text(f.originalDatabase) == ["edited in original library"]
                && f.text(f.replacementDatabase) == ["replacement library text"],
                "same_library_save_keeps_original_store_and_foreign_rows")
            try editor.rootView.onDelete(42)
            check(try f.text(f.originalDatabase).isEmpty
                && f.text(f.replacementDatabase) == ["replacement library text"],
                "same_library_delete_uses_original_numeric_row")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            owner.presenterAvailable = false
            try owner.enqueue(f.annotation, profile: f.original.path)
            check(owner.pendingCount == 1 && owner.shownEditor == nil, "cold_window_keeps_result_in_original_queue")
            try f.selectReplacement()
            owner.presenterAvailable = true; owner.drain()
            check(owner.shownEditor == nil && owner.errorCount == 1 && owner.manager.openedBooks == 0,
                "queued_note_cannot_appear_or_navigate_in_replacement_library")
            owner.finishError()
            await Task.yield()
            check(owner.pendingCount == 0 && owner.queuedCount == 0 && !owner.isPresenting,
                "stale_queue_error_releases_original_presentation_slot")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            try owner.enqueue(f.annotation, profile: f.original.path)
            let editor = owner.shownEditor!
            try f.selectReplacement()
            var edited = f.annotation; edited.note = "must not escape old editor"
            check(throwsError { try editor.rootView.onSave(edited) },
                "open_note_save_refuses_retired_library_lifetime")
            check(try f.text(f.originalDatabase) == ["saved MiniApp output"]
                && f.text(f.replacementDatabase) == ["replacement library text"],
                "refused_save_preserves_both_real_sqlite_libraries")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            try owner.enqueue(f.annotation, profile: f.original.path)
            let editor = owner.shownEditor!
            try f.selectReplacement()
            check(throwsError { try editor.rootView.onDelete(42) },
                "open_note_delete_refuses_retired_library_lifetime")
            check(try f.text(f.originalDatabase) == ["saved MiniApp output"]
                && f.text(f.replacementDatabase) == ["replacement library text"],
                "refused_delete_preserves_foreign_row_with_same_numeric_id")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            owner.presenterAvailable = false
            try owner.enqueue(f.annotation, profile: f.original.path)
            try f.reconnectOriginal()
            owner.presenterAvailable = true; owner.drain()
            check(owner.shownEditor == nil && owner.errorCount == 1,
                "same_path_reconnect_cannot_revive_queued_connection")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            try owner.enqueue(f.annotation, profile: f.original.path)
            let editor = owner.shownEditor!
            try f.reconnectOriginal()
            check(throwsError { try editor.rootView.onSave(f.annotation) }
                && throwsError { try editor.rootView.onDelete(42) },
                "same_path_reconnect_cannot_revive_open_save_or_delete")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            try owner.enqueue(f.annotation, profile: f.original.path)
            let editor = owner.shownEditor!
            try f.originalDatabase.execute(query: "UPDATE annotations SET ckRecordId = 'foreign-record' WHERE id = 42;")
            let refused = throwsError { try editor.rootView.onSave(f.annotation) }
            check(try refused && f.text(f.originalDatabase) == ["saved MiniApp output"],
                "unchanged_original_plain_write_guard_still_refuses_replaced_record")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            check(throwsError { try owner.enqueue(f.annotation, profile: f.replacement.path) }
                && owner.shownEditor == nil && owner.manager.openedBooks == 0,
                "saved_result_must_match_original_document_profile_before_queueing")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            owner.manager.onOpen = { try! f.selectReplacement() }
            try owner.enqueue(f.annotation, profile: f.original.path)
            check(owner.shownEditor == nil && owner.errorCount == 1,
                "synchronous_navigation_retirement_cannot_mount_stale_editor")
        }
        do {
            let f = try Fixture(); defer { f.clean() }
            let owner = SavedNoteQueueFixture()
            try owner.enqueue(f.annotation, profile: f.original.path)
            let editor = owner.shownEditor!
            try f.originalDatabase.execute(query: "DROP TABLE annotations;")
            check(throwsError { try editor.rootView.onSave(f.annotation) }
                && throwsError { try editor.rootView.onDelete(42) },
                "original_database_errors_propagate_to_editor_callbacks")
        }
        print("RESULT \(passed) PASS / \(failed) FAIL")
        if failed > 0 { exit(1) }
    }
}

