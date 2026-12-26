#if os(iOS) && canImport(NotebookKit)
import XCTest
import Combine
import Foundation
import UIKit
import NotebookKit
import TorahInspectorCore
@testable import Maayanot

/// The note sheet's expanded editor over the original SQLite tables, ledger and
/// save receipts, in a temporary database. The views themselves are not shown.
@MainActor
final class NotebookExpandedNoteTests: XCTestCase {
    // MARK: Without the Anytype framework

    func testNotebookIsRegisteredAsTheSingleExpandedEditorWithoutAnytype() throws {
        #if canImport(AnytypeOriginalEditor)
        throw XCTSkip("This build has the Anytype editor and keeps its editor chooser.")
        #else
        let registry = AnnotationEditorViewRegistry.shared
        let factory = try XCTUnwrap(registry.factory(for: .notebook))
        XCTAssertNil(registry.factory(for: .pinkha))
        XCTAssertFalse(registry.offersEditorChoice)
        // A sidebar editor would attach the empty iPad column again.
        XCTAssertEqual(factory.presentationModes, [.fullScreen])
        XCTAssertTrue(factory is any AnnotationEditorSavedPlainDraftViewFactory)
        #endif
    }

    func testFormattingOfAnotherEditorIsForeignAndRefused() throws {
        let fixture = try Fixture(note: "מקור")
        let saved = try fixture.persistence.commit(fixture.persistence.prepare(
            snapshot: fixture.persistence.read(), mutationID: UUID(),
            body: .init(format: Fixture.foreignFormat, formatVersion: 1, bytes: Data([0, 1, 2])),
            textPreview: "מקור", editorRevision: nil)).snapshot
        XCTAssertTrue(NotebookAnnotationProjection.isForeign(saved))
        XCTAssertThrowsError(try NotebookAnnotationProjection.source(in: saved))
    }

    /// The app's own repository keeps to the user's folder: the fixture's guard is not the app's.
    func testTheAppsGuardStillRefusesAnotherFolder() throws {
        guard let storage = MaayanotUserDataEnvironment.storage, try storage.publishedLocation() != nil else {
            throw XCTSkip("The app has not set up its notes folder on this device.")
        }
        let elsewhere = FileManager.default.temporaryDirectory
            .appendingPathComponent("not-the-notes-" + UUID().uuidString, isDirectory: true)
        XCTAssertThrowsError(try AnnotationRepository().setupAnnotationsDatabase(at: elsewhere)) {
            guard case MaayanotUserDataStorageError.wrongLocation = $0 else { return XCTFail("\($0)") }
        }
        let folder = try XCTUnwrap(storage.publishedFolder())
        XCTAssertNoThrow(try storage.connectionLease(for: folder.appendingPathComponent("Annotations.sqlite"),
                                                     extensionProcess: false))
    }

    // MARK: Readable text

    func testListsAndSearchGetWordsWithoutMarks() {
        let source = "# כותרת\n\n**מודגש** ו*נטוי* ו~~מחוק~~ ו`קוד`\n\n- פריט\n- [ ] לעשות\n- [x] נעשה\n1. ראשון\n\n> ציטוט\n"
        let text = NotebookAnnotationProjection.readableText(of: source, syntax: .markdown)
        for mark in ["#", "**", "~~", "`", "[ ]", "[x]", ">"] { XCTAssertFalse(text.contains(mark), mark + " in " + text) }
        for word in ["כותרת", "מודגש", "נטוי", "מחוק", "קוד", "פריט", "לעשות", "נעשה", "ראשון", "ציטוט"] {
            XCTAssertTrue(text.contains(word), word)
        }
        XCTAssertFalse(NotebookAnnotationProjection.isPlain(source, syntax: .markdown))
    }

    func testOrdinaryTextIsPlainAndKeepsEveryByte() {
        for text in ["", "שורה אחת", "שורה\nועוד שורה\n\nפסקה  \n", "a\r\nב\r\n", "3 * 4 = 12, ו-5_6", "Cafe\u{0301} 📖",
                     "מה דין זה? (עי' שם) \"וכו'\""] {
            XCTAssertTrue(NotebookAnnotationProjection.isPlain(text, syntax: .markdown), text)
            XCTAssertEqual(Data(NotebookAnnotationProjection.readableText(of: text, syntax: .markdown).utf8), Data(text.utf8))
        }
    }

    func testMarksAloneNeverLeaveAnEmptyLookingNote() {
        XCTAssertEqual(NotebookAnnotationProjection.preview(of: "---\n"), "---\n")
    }

    // MARK: Opening, closing and saving

    func testClosingWithoutChangesLeavesTheStoredNoteAsItWas() async throws {
        let fixture = try Fixture(note: "**כבר** היה כאן\r\n")
        let before = try fixture.stored()
        var outcomes: [AnnotationExpandedNoteReturn.Outcome] = []
        let model = try fixture.presentation { outcomes.append($0) }
        await model.begin()
        XCTAssertEqual(model.stage, .editing)
        XCTAssertFalse(model.session.hasUnsavedChanges)
        XCTAssertFalse(model.canSave)
        try model.close()
        XCTAssertEqual(try fixture.stored(), before)
        XCTAssertFalse(try fixture.ledger.hasInstalledSchema(), "Reading must not install the editor's tables")
        XCTAssertEqual(outcomes, [])
    }

    func testFormattedTextIsSavedReadableAndReopensExactly() async throws {
        let fixture = try Fixture(note: "שלום")
        var outcomes: [AnnotationExpandedNoteReturn.Outcome] = []
        let model = try fixture.presentation { outcomes.append($0) }
        await model.begin()
        try model.type("# כותרת\n\n**שלום** עולם")
        model.save()
        await model.waitUntilFinished()
        XCTAssertEqual(outcomes, [.saved])
        XCTAssertEqual(try fixture.note(), "כותרת\n\nשלום עולם")

        let reopened = try fixture.presentation(canReceiveText: true) { _ in }
        await reopened.begin()
        XCTAssertEqual(reopened.session.source, "# כותרת\n\n**שלום** עולם")
        // The quick form's write path must refuse to replace this body.
        XCTAssertThrowsError(try fixture.database.transaction {
            try AnnotationLocalEditorPersistence.requirePlainWrite(database: fixture.database,
                annotationID: fixture.annotationID, originalRecordID: fixture.recordID)
        })
    }

    /// The code tool is hidden in the note sheet's editor; notes that already have code are not touched by that.
    func testANoteWithCodeOpensAndSavesUnchangedWithoutACodeTool() async throws {
        let source = "לפני `קוד` אחרי\n\n```swift\nlet a = 1\n```\n\nסוף"
        let fixture = try Fixture(note: "שלום")
        try fixture.commit(source)
        let model = try fixture.presentation { _ in }
        await model.begin()
        XCTAssertEqual(model.stage, .editing)
        XCTAssertEqual(model.session.source, source)
        XCTAssertFalse(model.session.hasUnsavedChanges)

        let commands = model.session.configuration.supportedCommands
        XCTAssertFalse(commands.contains(.code))
        XCTAssertTrue(commands.isSuperset(of: [.title, .bold, .italic, .strikethrough, .highlight, .bulletedList, .table]))
        try model.session.select(NSRange(location: 0, length: 4))
        model.session.perform(.code)
        XCTAssertEqual(model.session.source, source)

        try model.type(source + " ועוד")
        model.save()
        await model.waitUntilFinished()
        let reopened = try fixture.presentation { _ in }
        await reopened.begin()
        XCTAssertEqual(reopened.session.source, source + " ועוד")
    }

    func testTextWithoutFormattingGoesBackToTheSheetAndNothingIsWritten() async throws {
        let fixture = try Fixture(note: "שלום")
        let before = try fixture.stored()
        var outcomes: [AnnotationExpandedNoteReturn.Outcome] = []
        let model = try fixture.presentation { outcomes.append($0) }
        await model.begin()
        try model.type("שלום עולם\nשורה שנייה")
        model.save()
        await model.waitUntilFinished()
        XCTAssertEqual(outcomes, [.plainText("שלום עולם\nשורה שנייה")])
        XCTAssertEqual(try fixture.stored(), before)
        XCTAssertFalse(try fixture.ledger.hasInstalledSchema())
    }

    func testPlainTextIsNotHandedBackOverANoteThatChangedMeanwhile() async throws {
        let fixture = try Fixture(note: "שלום")
        var outcomes: [AnnotationExpandedNoteReturn.Outcome] = []
        let model = try fixture.presentation { outcomes.append($0) }
        await model.begin()
        try model.type("הנוסח שלי")
        try fixture.database.execute(query: "UPDATE annotations SET note = 'ממכשיר אחר';")
        model.save()
        await model.waitUntilIdle()
        XCTAssertEqual(outcomes, [])
        XCTAssertFalse(model.isFinished)
        XCTAssertEqual(model.session.source, "הנוסח שלי", "The draft stays")
        XCTAssertEqual(try fixture.note(), "ממכשיר אחר")
    }

    func testAFormattedNoteStaysFormattedWhenItsFormattingIsRemoved() async throws {
        let fixture = try Fixture(note: "שלום")
        try fixture.commit("**שלום**")
        var outcomes: [AnnotationExpandedNoteReturn.Outcome] = []
        let model = try fixture.presentation(startsPlain: false) { outcomes.append($0) }
        await model.begin()
        try model.type("שלום")
        model.save()
        await model.waitUntilFinished()
        XCTAssertEqual(outcomes, [.saved])
        XCTAssertEqual(try fixture.persistence.read().revision, 2)
    }

    /// The study panel said "no notes" after a note was saved in the expanded
    /// editor: its loaded notes were dropped only by the ordinary form.
    func testTheStudyPanelDropsItsNotesWhenAnyEditorSaves() async throws {
        let session = MaayanotTorahInspectorSession()
        let repository = session.repository
        let dropped = expectation(forNotification: .torahInspectorNotesDidChange, object: nil)
        dropped.assertForOverFulfill = false
        AnnotationStore.shared.events.send(.treeInvalidated)
        await fulfillment(of: [dropped], timeout: 5)
        withExtendedLifetime((session, repository)) {}
    }

    // MARK: Tags, colour and the cloud

    func testTagsOfAFormattedNoteChangeWithoutTouchingItsTextButColourDoesNot() throws {
        let fixture = try Fixture(note: "שלום")
        try fixture.commit("**שלום**")
        _ = try fixture.repository.addTags(["הלכה", "אגדה"], toAnnotationIDs: [fixture.annotationID])
        _ = try fixture.repository.removeTags(["אגדה"], fromAnnotationIDs: [fixture.annotationID])
        let tagged = try fixture.persistence.read()
        XCTAssertEqual(tagged.annotation.tags, ["הלכה"])
        XCTAssertEqual(try NotebookAnnotationProjection.source(in: tagged).0, "**שלום**")

        var recoloured = tagged.annotation
        recoloured.colorHex = "#ABCDEF"
        XCTAssertThrowsError(try fixture.repository.updateAnnotationRow(recoloured))
        var overwritten = tagged.annotation
        overwritten.note = "דריסה"
        XCTAssertThrowsError(try fixture.repository.updateAnnotationRow(overwritten))
        let after = try fixture.persistence.read()
        XCTAssertEqual(after.annotation.colorHex, "#123456")
        XCTAssertEqual(after.annotation.note, "שלום")
    }

    func testAFormattedNoteIsDeletedLikeAnyOther() throws {
        let fixture = try Fixture(note: "שלום")
        try fixture.commit("**שלום**")
        XCTAssertEqual(try fixture.repository.deleteAnnotationRow(id: fixture.annotationID)?.ckRecordId, fixture.recordID)
        XCTAssertNil(try fixture.repository.loadAnnotationById(fixture.annotationID))
        XCTAssertEqual(fixture.connection.syncPending.fetchPendingSync(operation: "delete"), [fixture.recordID])
    }

    /// Documents the present rule, so that changing it is a decision: a synced
    /// ordinary note that becomes formatted waits for a review before upload.
    func testFirstFormattingOfAnAlreadySyncedNoteIsHeldForReview() throws {
        let fixture = try Fixture(note: "שלום")
        let plain = try fixture.persistence.read().annotation
        let committed = try fixture.commit("**שלום**")
        let store = AnnotationCloudEnvelopeStore(connection: fixture.connection, digest: AnnotationExchangePlatformDigest())
        let value = try AnnotationCloudUploadValue.committed(committed, digest: AnnotationExchangePlatformDigest())
        let destination = try AnnotationExchangeDestination(destination: "cloudkit", account: AnnotationExchangePlatformDigest().sha256(Data("fixture".utf8)), space: "fixture")
        let account = AnnotationLocalEditorLifetime()
        XCTAssertTrue(try store.authorizeUpload(value, remote: .missing, destination: destination, account: account))
        XCTAssertFalse(try store.authorizeUpload(value, remote: .plain(plain, changeTag: "1"),
                                                 destination: destination, account: account))
    }

    /// Also documents the present rule: another device receives a formatted note,
    /// but its later versions wait for a review there and are not applied.
    func testAnotherDeviceReceivesTheFormattedNoteButHoldsItsLaterVersions() throws {
        let digest = AnnotationExchangePlatformDigest()
        let sender = try Fixture(note: "שלום"), receiver = try Fixture(note: "הערה אחרת")
        let destination = try AnnotationExchangeDestination(destination: "cloudkit", account: AnnotationExchangePlatformDigest().sha256(Data("fixture".utf8)), space: "fixture")
        let store = AnnotationCloudEnvelopeStore(connection: receiver.connection, digest: digest)
        func deliver(_ source: String, tag: String) throws -> String? {
            let value = try AnnotationCloudUploadValue.committed(sender.commit(source), digest: digest)
            let incoming = AnnotationCloudIncoming(annotation: value.annotation,
                envelope: try XCTUnwrap(value.envelope), changeTag: tag)
            _ = try store.importChanges(annotations: [value.annotation], incoming: [sender.recordID: incoming],
                deletions: [], account: AnnotationLocalEditorLifetime(), destination: destination,
                repository: receiver.repository)
            return try store.annotation(record: sender.recordID)?.note
        }
        XCTAssertEqual(try deliver("**שלום**", tag: "1"), "שלום")
        XCTAssertEqual(try deliver("**שלום** ועוד", tag: "2"), "שלום", "The second version is kept aside")
        XCTAssertEqual(try store.reviews(destination: destination).count, 1)
    }

    // MARK: Colours and heading

    /// Without this Notebook draws its caret, check marks and buttons in its own blue.
    func testTheEditorTakesTheThemeAccentAndShowsNoSecondHeading() async throws {
        let fixture = try Fixture(note: "שלום")
        let model = try fixture.presentation { _ in }
        await model.begin()
        XCTAssertFalse(model.session.configuration.showsTitle)
        XCTAssertEqual(model.session.source, "שלום", "The place is never part of the note")
        guard !UserDefaults.standard.bool(forKey: "useDefaultTheme") else { return }
        let accent = try XCTUnwrap(NotebookEditorAppearance.accent)
        let onAccent = try XCTUnwrap(NotebookEditorAppearance.onAccent)
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let fill = MaayanotCoverPalette.rgb(accent.resolvedColor(with: traits))
            XCTAssertEqual(fill, MaayanotCoverPalette.rgb(UIColor.iosTint.resolvedColor(with: traits)))
            XCTAssertGreaterThanOrEqual(MaayanotCoverPalette.contrast(
                MaayanotCoverPalette.rgb(onAccent.resolvedColor(with: traits)), fill), 4.5)
        }
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertGreaterThanOrEqual(MaayanotCoverPalette.contrast(
            MaayanotCoverPalette.rgb(accent.resolvedColor(with: dark)),
            MaayanotCoverPalette.rgb(UIColor.appCellBackground.resolvedColor(with: dark))), 4.5)
    }

    /// Without this the note's text is Notebook's blue-grey on the warm page, and the bar's tools black.
    func testTheEditorTakesTheAppTextColourAndTheBarTheTint() throws {
        _ = try Fixture(note: "שלום").presentation { _ in }
        XCTAssertEqual(NotebookEditorAppearance.text, .label)
        XCTAssertEqual(NotebookEditorAppearance.barTools, NotebookEditorAppearance.accent)
    }

    // MARK: The source above the note

    func testTheSourceNamesTheVerseOnlyWhenTheNoteHoldsIt() {
        func reference(_ place: String) -> String {
            NoteSourceReference.text(for: Annotation(id: nil, bkId: -7, contentId: 1,
                range: NSRange(location: 0, length: 4), rangeDiacritics: NSRange(location: 0, length: 4),
                colorHex: "#FFCC00", type: .highlight, note: nil, createdAt: 1, context: "וידבר", page: 1, part: 1,
                backendLocator: TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef(place))))
        }
        let hebrew = LibraryPresentationPolicy.prefersHebrew()
        XCTAssertTrue(reference("Exodus 6:2").hasSuffix(hebrew ? " ו׳, ב׳" : " 6:2"), reference("Exodus 6:2"))
        XCTAssertTrue(reference("Exodus 6").hasSuffix(hebrew ? " פרק ו׳" : " 6"), reference("Exodus 6"))
        XCTAssertFalse(reference("Exodus 6").contains(hebrew ? "," : ":"), "No verse is made up for a chapter")
    }

    func testTheSourceNamesTheBookOnce() {
        XCTAssertEqual(NoteSourceReference.joined(title: "שמות", place: "ו׳, ב׳"), "שמות ו׳, ב׳")
        XCTAssertEqual(NoteSourceReference.joined(title: "שמות", place: "שמות ו, ב"), "שמות ו, ב")
        XCTAssertEqual(NoteSourceReference.joined(title: "שמות", place: "שמות רבה א, ב"), "שמות רבה א, ב")
        XCTAssertEqual(NoteSourceReference.joined(title: "שמות", place: nil), "שמות")
    }

    // MARK: The quick form after Cancel

    func testCancelGivesTheQuickFormItsKeyboardBack() throws {
        let window = UIWindow(frame: .init(x: 0, y: 0, width: 300, height: 300))
        let view = UITextView(frame: window.bounds)
        window.addSubview(view)
        view.text = "טיוטה"
        let control = AnnotationOriginalEditorPlainDraftControl()
        control.attach(view, id: UUID())
        let access = try control.makeAccess { "טיוטה" }
        access.setEditingEnabled(false)
        XCTAssertTrue(control.isLocked)
        XCTAssertFalse(view.isEditable)
        control.resumeAfterReturn()
        XCTAssertFalse(control.isLocked)
        XCTAssertTrue(view.isEditable)
        XCTAssertTrue(view.isUserInteractionEnabled)
        XCTAssertNoThrow(try control.makeAccess { "טיוטה" }, "The note can be expanded again")
    }

    // MARK: -

    @MainActor
    private final class Fixture {
        static let foreignFormat = "anytype.native-protobuf-archive"
        let repository: AnnotationRepository
        let database: SQLiteDatabase
        let connection: AnnotationLocalEditorConnection
        let persistence: AnnotationLocalEditorPersistence
        let annotationID: Int64
        let recordID = UUID().uuidString
        var ledger: AnnotationExchangeLedger { .init(database: database, digest: AnnotationExchangePlatformDigest()) }

        init(note: String) throws {
            // Once the app has set up its own notes folder, its guard rightly refuses any other
            // ("wrongLocation"), so the test's folder has the same guard over a root of its own.
            let storage = MaayanotUserDataStorage(root: FileManager.default.temporaryDirectory
                .appendingPathComponent("expanded-note-" + UUID().uuidString, isDirectory: true))
            repository = AnnotationRepository(connectionLifetime: {
                try storage.connectionLease(for: $0, extensionProcess: false)
            })
            _ = try repository.setupAnnotationsDatabase(at: storage.defaultFolder)
            connection = try repository.captureLocalEditorConnection()
            database = connection.database
            annotationID = try repository.insertAnnotationRow(Annotation(id: nil, bkId: 28, contentId: 42,
                range: NSRange(location: 7, length: 11), rangeDiacritics: NSRange(location: 9, length: 15),
                colorHex: "#123456", type: .highlight, note: note, createdAt: 1_700_000_001,
                context: "מקור", page: 12, part: 2, ckRecordId: recordID, lastModified: 1_700_000_001),
                into: database)
            var formats = try NotebookAnnotationProjection.supportedFormats
            formats.insert(try .init(identifier: Self.foreignFormat, version: 1))
            persistence = try .init(connection: connection, annotationID: annotationID,
                annotationUUID: UUID(uuidString: recordID)!, sessionID: UUID(), owner: AnnotationLocalEditorLifetime(),
                formats: formats, digest: AnnotationExchangePlatformDigest())
        }

        @discardableResult
        func commit(_ source: String) throws -> AnnotationLocalEditorCommitted {
            try persistence.commit(persistence.prepare(snapshot: persistence.read(), mutationID: UUID(),
                body: NotebookAnnotationProjection.body(source: source, syntax: .markdown),
                textPreview: NotebookAnnotationProjection.preview(of: source), editorRevision: nil))
        }

        func presentation(startsPlain: Bool = true, canReceiveText: Bool = true,
                          finish: @escaping @MainActor (AnnotationExpandedNoteReturn.Outcome) -> Void) throws
            -> NotebookAnnotationEditorPresentation {
            let snapshot = try persistence.read()
            let storage = try NotebookAnnotationStorage(local: Port(persistence),
                sourceOwner: Scope(id: annotationID, uuid: snapshot.annotationUUID), inspected: snapshot)
            return .init(annotation: snapshot.annotation, storage: storage, lifetime: AnnotationLocalEditorLifetime(),
                returnToNote: .init(canReceiveText: { canReceiveText }, finish: finish), startsPlain: startsPlain)
        }

        func note() throws -> String? {
            try database.fetch(query: "SELECT note FROM annotations;") { $0.string(at: 0) }.first ?? nil
        }

        /// Every column as SQLite stores it, and the upload queue.
        func stored() throws -> [String] {
            let columns = try database.fetch(query: "SELECT name FROM pragma_table_info('annotations');") { $0.string(at: 0) ?? "" }
                .map { "quote(\($0))" }.joined(separator: "||'|'||")
            return try database.fetch(query: "SELECT \(columns) FROM annotations;") { $0.string(at: 0) ?? "" }
                + database.fetch(query: "SELECT ck_record_id||operation||queued_at FROM sync_pending;") { $0.string(at: 0) ?? "" }
        }
    }

    /// The original persistence, without the app-wide store that normally owns it.
    private final class Port: NotebookAnnotationLocalSession {
        let persistence: AnnotationLocalEditorPersistence
        var annotationUUID: UUID { persistence.annotationUUID }
        var databaseURL: URL { persistence.connection.databaseURL }
        var isCurrent = true
        init(_ persistence: AnnotationLocalEditorPersistence) { self.persistence = persistence }
        func read() async throws -> AnnotationLocalEditorSnapshot { try persistence.read() }
        func prepareSave(snapshot: AnnotationLocalEditorSnapshot, mutationID: UUID,
                         body: TorahAnnotationEnvelope.RichBody, textPreview: String,
                         editorRevision: String?) throws -> AnnotationLocalEditorIntent {
            try persistence.prepare(snapshot: snapshot, mutationID: mutationID, body: body,
                                    textPreview: textPreview, editorRevision: editorRevision)
        }
        func save(_ intent: AnnotationLocalEditorIntent) async throws -> AnnotationLocalEditorOutcome {
            .committed(try persistence.commit(intent))
        }
        func retire() { isCurrent = false }
    }

    private final class Scope: NotebookAnnotationSourceOwner {
        let annotationID: Int64
        let annotationUUID: UUID
        let profileID = UUID()
        var isCurrent = true
        init(id: Int64, uuid: UUID) { annotationID = id; annotationUUID = uuid }
        func requireCurrent() throws { if !isCurrent { throw AnnotationLocalEditorError.retired } }
        func retire() { isCurrent = false }
    }
}

private extension NotebookAnnotationEditorPresentation {
    /// Through the editor's own selection and input, not by assigning its text.
    func type(_ text: String) throws {
        try session.select(NSRange(location: 0, length: (session.source as NSString).length))
        try session.replaceSelection(with: text)
    }

    func waitUntilFinished() async {
        for _ in 0..<2_000 where !isFinished { await Task.yield() }
    }

    func waitUntilIdle() async {
        for _ in 0..<2_000 { await Task.yield() }
    }
}
#endif
