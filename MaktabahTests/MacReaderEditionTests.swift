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
