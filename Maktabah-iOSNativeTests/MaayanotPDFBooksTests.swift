import PDFKit
import SwiftUI
import TorahPDFKit
import UIKit
import XCTest
@testable import Maayanot

/// The screens of the reader's own PDF books, shown in a real window with a real Hebrew file.
@MainActor
final class MaayanotPDFBooksTests: XCTestCase {
    private var folder = URL.temporaryDirectory
    private var window: UIWindow?

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appending(path: "pdf-books-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try? FileManager.default.removeItem(at: folder)
    }

    func testAnAddedBookCanBeReadSearchedAndMarked() async throws {
        let store = try PDFLibraryStore(rootURL: folder.appending(path: "store", directoryHint: .isDirectory))
        let book = try await store.importBook(from: makeBook())
        let session = PDFReadingSession(book: book, store: store)
        await session.open()
        XCTAssertEqual(session.state, .ready)

        try show(NavigationStack {
            MaayanotPDFReadingScreen(book: book, session: session)
                .navigationTitle(book.title).navigationBarTitleDisplayMode(.inline)
        })
        let view = try await wait("the page is on the screen") { self.find(PDFView.self) }
        try await settle()
        picture("reader")

        session.go(toPage: 2)
        try await waitUntil("the page changed") { session.currentPageIndex == 2 }

        var hits: [PDFSearchHit] = []
        for try await hit in session.search("תפילין") { hits.append(hit) }
        XCTAssertEqual(hits.map(\.pageIndex), [0, 1, 2, 3])

        let document = try XCTUnwrap(view.document)
        let line = try XCTUnwrap(document.page(at: 2)?.selectionForLine(at: CGPoint(x: 400, y: 842 - 175)))
        view.setCurrentSelection(line, animate: false)
        try await waitUntil("the selection was read") { session.selection?.canHighlight == true }
        XCTAssertTrue(session.selection?.text.contains("מצוות תפילין") == true, session.selection?.text ?? "nothing")
        let mark = try await session.addHighlight(colorHex: "#FFD60A", note: "הערה לבדיקה")
        try await settle()
        picture("reader-highlight")

        try show(MaayanotPDFPanel(session: session) { _ in })
        try await settle()
        picture("contents")
        try show(MaayanotPDFAnnotationSheet(session: session, annotation: mark))
        try await settle()
        picture("note")

        let model = MaayanotPDFSearchModel()
        model.query = "תפילין"
        model.search(in: session)
        try show(MaayanotPDFSearchView(session: session, model: model))
        try await waitUntil("the search ended") { !model.isSearching }
        XCTAssertEqual(model.hits.count, 4)
        try await settle()
        picture("search")

        await session.close()
        let kept = try await store.annotations(for: book.id)
        XCTAssertEqual(kept.map(\.note), ["הערה לבדיקה"])
        let place = await store.place(for: book.id)
        XCTAssertEqual(place?.pageIndex, 2)
    }

    /// The layout is replaced under an open book, which PDFKit answers by going to the first page.
    func testChangingTheLayoutKeepsThePage() async throws {
        let store = try PDFLibraryStore(rootURL: folder.appending(path: "store", directoryHint: .isDirectory))
        let book = try await store.importBook(from: makeBook())
        let session = PDFReadingSession(book: book, store: store)
        await session.open()
        func page(_ layout: MaayanotPDFLayout) -> some View {
            MaayanotPDFPageView(session: session, layout: layout, turnsRightToLeft: true,
                                text: StudyWorkspaceText(locale: .current), actions: .init()) { _ in }
        }
        let host = UIHostingController(rootView: page(.scroll))
        try show(host)
        let view = try await wait("the page is on the screen") { self.find(PDFView.self) }
        try await settle()
        session.go(toPage: 2)
        try await waitUntil("the page changed") { session.currentPageIndex == 2 }

        host.rootView = page(.pages)
        try await waitUntil("the pages turn") { view.isUsingPageViewController }
        try await settle()
        XCTAssertEqual(session.currentPageIndex, 2)
        XCTAssertTrue(view.displaysRTL)
        picture("page-by-page")

        host.rootView = page(.scroll)
        try await waitUntil("the pages scroll") { !view.isUsingPageViewController }
        try await settle()
        XCTAssertEqual(session.currentPageIndex, 2)
        await session.close()
    }

    func testTheShelfShowsAddedBooksAndSaysWhyAFileWasRefused() async throws {
        let model = MaayanotPDFShelfModel()
        await model.reload()
        let before = Set(model.books.map(\.id))
        try show(ScrollView { MaayanotPDFShelf() }.background(Color.appBackground))
        try await settle()
        picture("shelf-before")

        let notPDF = folder.appending(path: "מכתב.pdf")
        try Data("not a pdf".utf8).write(to: notPDF)
        await model.add([try makeBook(), notPDF])
        XCTAssertEqual(model.problem, .notAdded(names: ["מכתב.pdf"], reason: .notPDF))
        let added = try XCTUnwrap(model.books.first { !before.contains($0.id) })
        try await settle(2)
        picture("shelf")
        try show(MaayanotPDFLibraryView())
        try await settle(2)
        picture("library")

        await model.rename(added, to: "הלכות תפילין")
        XCTAssertEqual(model.books.first { $0.id == added.id }?.title, "הלכות תפילין")
        await model.delete(added)
        XCTAssertEqual(Set(model.books.map(\.id)), before)
    }

    // MARK: Helpers

    private func makeBook() throws -> URL {
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        style.alignment = .right
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for number in 1...4 {
                context.beginPage()
                ("פרק \(number)" as NSString).draw(in: CGRect(x: 60, y: 80, width: 475, height: 50), withAttributes: [
                    .font: UIFont.boldSystemFont(ofSize: 30), .paragraphStyle: style
                ])
                let words = "מצוות תפילין של יד ושל ראש.\n"
                    + String(repeating: "וקשרתם לאות על ידך והיו לטוטפות בין עיניך. ", count: 14)
                (words as NSString).draw(in: CGRect(x: 60, y: 160, width: 475, height: 600), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 20), .paragraphStyle: style
                ])
            }
        }
        let document = try XCTUnwrap(PDFDocument(data: data))
        let root = PDFOutline()
        for index in 0..<document.pageCount {
            let item = PDFOutline()
            item.label = "פרק \(index + 1)"
            item.destination = PDFDestination(page: try XCTUnwrap(document.page(at: index)), at: CGPoint(x: 0, y: 842))
            root.insertChild(item, at: index)
        }
        document.outlineRoot = root
        document.documentAttributes = [PDFDocumentAttribute.titleAttribute: "ספר המצוות"]
        let url = folder.appending(path: "ספר המצוות.pdf")
        XCTAssertTrue(document.write(to: url))
        return url
    }

    private func show(_ page: some View) throws {
        try show(UIHostingController(rootView: page.environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)))
    }

    private func show(_ controller: UIViewController) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window?.isHidden = true
        let window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
    }

    private func find<V: UIView>(_ type: V.Type) -> V? {
        func first(in view: UIView) -> V? {
            if let found = view as? V { return found }
            for child in view.subviews { if let found = first(in: child) { return found } }
            return nil
        }
        return window.flatMap { first(in: $0) }
    }

    private func wait<T>(_ what: String, _ value: () -> T?) async throws -> T {
        for _ in 0..<200 {
            if let found = value() { return found }
            try await Task.sleep(for: .milliseconds(50))
        }
        return try XCTUnwrap(nil as T?, "Not reached: \(what)")
    }

    private func waitUntil(_ what: String, _ isTrue: () -> Bool) async throws {
        try await wait(what) { isTrue() ? () : nil }
    }

    private func settle(_ seconds: Double = 0.8) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }

    private func picture(_ name: String) {
        guard let window else { return }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
