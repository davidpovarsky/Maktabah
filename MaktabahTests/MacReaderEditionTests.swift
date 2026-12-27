import AppKit
@testable import Maktabah_Debug
import Testing

@MainActor
struct MacReaderEditionTests {
    private final class NoteView: IbarotTextView {
        var draft: Annotation?
        var marks: [Annotation] = []
        override var annotations: [Annotation] { marks }

        override func presentAnnotationEditor(_ annotation: Annotation, displayedRange: NSRange) {
            draft = annotation
        }
    }

    private final class NoteController: IbarotTextVC {
        override func loadView() {
            let reader = NoteView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
            textView = reader
            view = reader
        }
    }

    @Test func newNoteBelongsToTheSelectedSegment() throws {
        let controller = NoteController()
        let view = try #require(controller.view as? NoteView)
        let reader = controller.viewModel
        let work = "Mishnah Berakhot"
        // Drafting registers the title, so keep the fixture off real passages.
        let ref = "\(work) 9999"
        let chapter = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(ref))
        let segments = [1, 2].map { index in
            LibraryTextSegment(
                locator: TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef("\(ref):\(index)")),
                heRef: nil, primaryText: "אותן מילים", translation: nil)
        }
        let section = LibraryTextSection(locator: chapter, displayRef: work, heRef: nil, segments: segments,
            previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let model = LibraryReaderRenderModel(section: section, preferredMode: .source)
        // Use the local action owner without starting a backend fetch or opening a popover.
        reader.currentBook = BooksData(id: -901, title: work)
        reader.currentContentId = -902
        reader.currentPage = 7
        reader.currentPart = 3
        reader.backendRenderModel = model
        view.string = model.text
        view.setSelectedRange(model.renderedSegments[1].visualRange)
        withExtendedLifetime(controller) { view.annotateSelection(nil) }

        let draft = try #require(view.draft)
        #expect(draft.backendLocator == segments[1].locator)
        #expect(draft.context == "אותן מילים")
        #expect(draft.colorHex == view.state.lastUsedColor())
        #expect(draft.page == 7 && draft.part == 3)
        #expect(draft.id == nil && draft.note == nil)
        let result = CrossBackendAnnotationResolver.resolveSegments([draft], in: model.text,
            renderedSegments: model.renderedSegments)
        #expect(result.placed.first?.range == model.renderedSegments[1].visualRange)
        #expect(result.unplaced.isEmpty)

        var existing = draft
        existing.id = 42
        existing.note = "Existing"
        view.marks = [existing]
        withExtendedLifetime(controller) { view.annotateSelection(nil) }
        #expect(view.draft == existing)
    }

    @Test func searchKeepsTheOpenChoiceButReplacesAnEarlierHit() async {
        let controller = IbarotTextVC()
        let reader = controller.viewModel
        reader.recordHistory = false
        // Stop at the synchronous edition decision, before either provider task runs.
        reader.onPayloadChanged = { [weak reader] _ in
            reader?.contentLoadCoordinator.invalidate()
            reader?.tocViewModel.cleanUp()
        }

        func book(_ work: String, backend: BackendID = .sefaria) -> BooksData {
            BooksData(id: -903, title: work, backendLocator: TextLocator(
                backend: backend, workKey: work, position: .canonicalRef(work)))
        }
        func search(_ target: BooksData, _ title: String) async {
            let hit = SearchResultItem(archive: "", tableName: "", bookId: target.id,
                bookTitle: target.book, page: 1, part: 1,
                backendLocator: TextLocator(backend: .sefaria, workKey: target.book,
                    position: .canonicalRef("\(target.book) 1:1")),
                versionTitle: title, resultLanguage: "en")
            await controller.didSelectBackendResult(hit, book: target, query: "", mode: nil, nearDistance: 10)
        }

        let chosen = LibraryTextVersionSelection(title: "Chosen", language: "he")
        let listed = "Mishnah Berakhot"
        reader.currentBook = book(listed)
        reader.applyTextVersion(.exact(chosen))
        await search(book(listed), "Hit")
        #expect(reader.selectedTextVersion == chosen)

        let other = "Unlisted fixture"
        await search(book(other), "First")
        #expect(reader.selectedTextVersion == LibraryTextVersionSelection(title: "First", language: "en"))
        await search(book(other), "Second")
        #expect(reader.selectedTextVersion == LibraryTextVersionSelection(title: "Second", language: "en"))

        var tab = ReaderState()
        reader.updateState(&tab)
        controller.restore(from: tab)
        await search(book(other), "Third")
        #expect(reader.selectedTextVersion == LibraryTextVersionSelection(title: "Second", language: "en"))

        reader.applyTextVersion(.exact(chosen))
        await search(book(other), "Third")
        #expect(reader.selectedTextVersion == chosen)

        reader.currentBook = book(other, backend: .sefariaEmbedded)
        reader.applyTextVersion(.exact(chosen))
        await search(book(other), "Fourth")
        #expect(reader.selectedTextVersion == LibraryTextVersionSelection(title: "Fourth", language: "en"))
        await search(book(listed), "Hit")
        #expect(reader.selectedTextVersion == nil)
    }
}

extension MacReaderEditionTests {
    private func withSavedMark(work: String = "Mishnah Berakhot",
                               check: (AnnotationStore, Annotation) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let repository = AnnotationRepository(connectionLifetime: { _ in nil })
        defer {
            repository.disconnect()
            try? FileManager.default.removeItem(at: folder)
        }
        _ = try repository.setupAnnotationsDatabase(at: folder)
        let locator = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef("\(work) 1:2"))
        // The old coordinates now land on the same words in the wrong segment.
        let old = NSRange(location: 1, length: 4)
        let mark = Annotation(id: nil, bkId: -901, contentId: -902, range: old, rangeDiacritics: old,
                              colorHex: "#FF9300", type: .highlight, note: "Original", createdAt: 1,
                              context: "שלום", page: 1, part: 1, backendLocator: locator)
        let saved = try repository.addAnnotation(mark).saved
        try check(AnnotationStore(repository: repository), saved)
    }

    private func show(_ second: String, in reader: ReaderViewModel, work: String = "Mishnah Berakhot") {
        let chapter = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef("\(work) 1"))
        let segments = ["שלום בָּרוּךְ", second].enumerated().map { index, text in
            LibraryTextSegment(locator: TextLocator(backend: .sefaria, workKey: work,
                position: .canonicalRef("\(work) 1:\(index + 1)")), heRef: nil, primaryText: text, translation: nil)
        }
        let section = LibraryTextSection(locator: chapter, displayRef: work, heRef: nil, segments: segments,
                                         previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let model = LibraryReaderRenderModel(section: section, preferredMode: .source)
        reader.recordHistory = false
        reader.currentBook = BooksData(id: -901, title: work, backendLocator: chapter)
        reader.backendSection = section
        reader.backendRenderModel = model
        reader.updateContentState(with: BookContent(id: -902, nash: model.text, backendLocator: chapter))
    }

    @Test func movedMarkDrawsAndJumpsToItsOwnSegmentWithAndWithoutVowels() throws {
        try withSavedMark { store, saved in
            let reader = ReaderViewModel(annotationStore: store)
            show("וְעַתָּה § שָׁלוֹם", in: reader)
            let visible = try #require(reader.currentAnnotations.first)
            #expect(reader.annotationForJump(saved) == visible)
            #expect(reader.unplacedAnnotations.isEmpty)
            #expect(visible.rangeDiacritics != visible.range)
            let renderer = ArabicTextRenderer()
            for showVowels in [true, false] {
                let rendered = renderer.render(text: reader.contentText, showHarakat: showVowels)
                let storage = NSMutableAttributedString(attributedString: rendered.attributedString)
                renderer.applyAnnotations([visible], to: storage, showHarakat: showVowels,
                    replacementEvents: rendered.replacementEvents, cleaningEvents: rendered.cleaningEvents)
                let expected = (storage.string as NSString).range(of: showVowels ? "שָׁלוֹם" : "שלום", options: .backwards)
                try #require(expected.location != NSNotFound)
                var actual = NSRange()
                let key = NSAttributedString.Key("annotationID")
                let id = storage.attribute(key, at: expected.location, effectiveRange: &actual) as? Int64
                #expect(id == saved.id && actual == expected)
                #expect(storage.attribute(key, at: saved.range.location, effectiveRange: nil) == nil)
                #expect(rendered.remapSourceRange(expected) == visible.rangeDiacritics)
            }
        }
    }

    @Test func ambiguousMarkStaysInNotesAndPlacementsBelongToEachReader() throws {
        try withSavedMark { store, saved in
            let first = ReaderViewModel(annotationStore: store)
            let second = ReaderViewModel(annotationStore: store)
            show("שלום", in: first)
            show("שלום שלום", in: second)
            #expect(first.currentAnnotations.first?.id == saved.id)
            #expect(second.currentAnnotations.isEmpty)
            #expect(second.unplacedAnnotations.map(\.id) == [saved.id])
            #expect(second.annotationForJump(saved) == nil)
            #expect(store.loadAnnotations(bkId: saved.bkId).first?.note == saved.note)
            show("היום שלום", in: second)
            #expect(second.unplacedAnnotations.isEmpty)
            #expect(second.currentAnnotations.first?.range != first.currentAnnotations.first?.range)
            let id = try #require(saved.id)
            _ = try store.repository.deleteAnnotationRow(id: id)
            store.events.send(.deleted(id: id, annotation: saved))
            #expect(first.currentAnnotations.isEmpty && second.currentAnnotations.isEmpty)
        }
    }

    @Test func editingMovedMarkKeepsTheSavedCoordinatesInStorageAndExport() throws {
        try withSavedMark { store, saved in
            let reader = ReaderViewModel(annotationStore: store)
            show("בָּא שָׁלוֹם", in: reader)
            var edit = try #require(reader.currentAnnotations.first)
            #expect(edit.range != saved.range && edit.rangeDiacritics != saved.rangeDiacritics)
            edit.note = "Edited"
            edit.type = .underline
            // Exercise the value sent to SQLite and sync without uploading a fixture.
            let value = try store.macAnnotationForUpdate(edit)
            #expect(value.range == saved.range && value.rangeDiacritics == saved.rangeDiacritics)
            let updated = try store.repository.updateAnnotationRow(value)
            store.events.send(.updated(updated))
            #expect(reader.currentAnnotations.first?.note == "Edited")
            let id = try #require(saved.id)
            let row = try #require(try store.repository.loadAnnotationById(id))
            #expect(row.type == .underline && row.backendLocator == saved.backendLocator)
            let exported = AnnotationJsonSerializer.object(for: row)
            #expect(exported["rangeLocation"] as? Int == saved.range.location)
            #expect(exported["rangeDiacLocation"] as? Int == saved.rangeDiacritics.location)
        }
    }

    @Test func syncedSelectionReplacesTheStoredRangeAndInvalidatesPlacement() throws {
        try withSavedMark { store, saved in
            let reader = ReaderViewModel(annotationStore: store)
            show("כאן שלום", in: reader)
            let before = try #require(reader.annotationForJump(saved))
            var incoming = saved
            incoming.backendLocator = reader.backendRenderModel?.renderedSegments.first?.locator
            incoming.range = NSRange(location: 27, length: 4)
            incoming.rangeDiacritics = NSRange(location: 31, length: 7)
            incoming.lastModified = (saved.lastModified ?? 0) + 1
            try #require(store.applyCloudKitChanges(annotationsToSave: [incoming], recordIdsToDelete: []))
            let id = try #require(saved.id)
            let stored = try #require(try store.repository.loadAnnotationById(id))
            #expect(stored.range == incoming.range && stored.rangeDiacritics == incoming.rangeDiacritics)
            let after = try #require(reader.annotationForJump(stored))
            #expect(after.range != before.range)
            #expect(after.rangeDiacritics == (reader.contentText as NSString).range(of: "שלום"))
        }
    }

    @Test func unlistedWorkKeepsStoredRanges() throws {
        let work = "Unlisted fixture"
        try withSavedMark(work: work) { store, saved in
            let reader = ReaderViewModel(annotationStore: store)
            show("כאן שלום", in: reader, work: work)
            #expect(reader.currentAnnotations == store.loadAnnotations(bkId: saved.bkId, contentId: saved.contentId))
            #expect(reader.currentAnnotations.first?.range == saved.range)
            #expect(reader.unplacedAnnotations.isEmpty)
        }
    }
}
