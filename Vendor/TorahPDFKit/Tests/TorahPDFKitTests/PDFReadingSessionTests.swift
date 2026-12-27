#if canImport(PDFKit) && canImport(UIKit)
import Foundation
import PDFKit
import Testing
import UIKit
@testable import TorahPDFKit

@MainActor
struct PDFReadingSessionTests {
    private func withSession(data: Data,
                             run: @MainActor (PDFReadingSession, PDFView, PDFBook, PDFLibraryStore) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = root.appendingPathComponent("file.pdf")
        try data.write(to: original)
        let store = try PDFLibraryStore(rootURL: root.appendingPathComponent("shelf"))
        let book = try await store.importBook(from: original)
        let session = PDFReadingSession(book: book, store: store)
        let view = PDFView(frame: CGRect(x: 0, y: 0, width: 500, height: 700))
        view.displayMode = .singlePage
        view.autoScales = true
        session.attach(view)
        await session.open()
        try await run(session, view, book, store)
        await session.close()
        let local = try await store.fileURL(for: book.id)
        #expect(try Data(contentsOf: original) == data)
        #expect(try Data(contentsOf: local) == data)
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        let end = ContinuousClock.now.advanced(by: .seconds(5))
        while !condition(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(15)) }
        try #require(condition())
    }

    @Test func searchPageOrderRepeatedOccurrenceAndIndependentPaint() async throws {
        let fixture = try ReadrPDFSelectionFixture.document(texts: ["needle first needle second", "needle"])
        try await withSession(data: #require(fixture.dataRepresentation())) { session, view, _, _ in
            #expect(session.state == .ready)
            let document = try #require(view.document)
            let page = try #require(document.page(at: 0))
            var results: [PDFSearchHit] = []
            for try await hit in session.search("needle") { results.append(hit) }
            try #require(results.map(\.pageIndex) == [0, 0, 1])
            let source = try #require(page.string) as NSString
            let user = try #require(page.selection(for: source.range(of: "first")))
            view.setCurrentSelection(user, animate: false)
            let selected = view.currentSelection
            session.go(to: results[1])
            try await waitFor { view.highlightedSelections?.count == 1 }
            let paint = try #require(view.highlightedSelections?.first)
            #expect(paint.range(at: 0, on: page) == source.range(of: "needle", options: .backwards))
            #expect(view.currentSelection === selected)
            try await waitFor { session.hasReadableText == true }
            let image = await session.thumbnail(page: 0, size: CGSize(width: 120, height: 180))
            #expect(image != nil)
            session.go(toPage: 1)
            #expect(view.highlightedSelections?.isEmpty != false)
            #expect(session.currentPageIndex == 1)
        }
    }

    @Test func unavailablePageDoesNotHideLaterMatchesOrRenumberThem() async throws {
        let pdf = try ReadrPDFSelectionFixture.document(texts: ["match", "unavailable", "match"])
        let cursor = PDFSearchCursor(query: "match", document: pdf, pageAt: { document, index in
            index == 1 ? nil : document.page(at: index)
        }, label: { String($0 + 1) })
        let first = try await cursor.next()
        let last = try await cursor.next()
        #expect(first?.pageIndex == 0)
        #expect(last?.pageIndex == 2)
        #expect(last?.pageLabel == "3")
    }

    @Test func cancelAndCloseDiscardBufferedSearchHits() async throws {
        let fixture = try ReadrPDFSelectionFixture.document(texts: ["repeat repeat repeat"])
        try await withSession(data: #require(fixture.dataRepresentation())) { session, view, _, _ in
            let stream = session.search("repeat")
            let cancelled = Task { @MainActor in
                var iterator = stream.makeAsyncIterator()
                return try? await iterator.next()
            }
            cancelled.cancel()
            let missing = await cancelled.value
            #expect(missing == nil)
            var iterator = session.search("repeat").makeAsyncIterator()
            let first = try await iterator.next()
            #expect(first != nil)
            await session.close()
            let next = try await iterator.next()
            #expect(next == nil)
            #expect(view.document == nil)
        }
    }

    @Test func queuedNavigationSurvivesCloseBeforeLayoutAndWhileDetached() async throws {
        let fixture = try ReadrPDFSelectionFixture.document(texts: ["one", "two", "three"])
        try await withSession(data: #require(fixture.dataRepresentation())) { session, view, book, store in
            session.detach()
            view.frame = .zero
            session.attach(view)
            session.go(toPage: 1)
            await session.close()
            let queued = await store.place(for: book.id)
            #expect(queued?.pageIndex == 1)
            await session.open()
            #expect(session.currentPageIndex == 1)
            session.go(toPage: 2)
            await session.close()
            let detached = await store.place(for: book.id)
            #expect(detached?.pageIndex == 2)
        }
    }

    @Test func lockedDocumentRestoresAfterFirstLayoutAndRejectsCopy() async throws {
        let fixture = try ReadrPDFSelectionFixture.document(texts: ["private", "page two"])
        let data = try #require(fixture.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption: "fixture-user",
            PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner",
            PDFDocumentWriteOption.accessPermissionsOption: NSNumber(
                value: PDFAccessPermissions.allowsContentAccessibility.rawValue)
        ]))
        try await withSession(data: data) { session, view, book, store in
            #expect(book.needsPassword && book.pageCount == 0)
            #expect(session.state == .needsPassword(wrong: false))
            await session.unlock(password: "incorrect")
            #expect(session.state == .needsPassword(wrong: true))
            await session.unlock(password: "fixture-user")
            try #require(session.state == .ready)
            #expect(!view.isFindInteractionEnabled)
            #expect(!session.capabilities.canSearchText)
            #expect(!session.capabilities.canSelectText)
            #expect(!session.capabilities.canCreateAnnotations)
            for try await _ in session.search("private") { Issue.record("Unexpected restricted search result") }
            session.go(toPage: 1)
            session.detach()
            await session.close()
            let saved = await store.place(for: book.id)
            #expect(saved?.pageIndex == 1)
            view.frame = .zero
            session.attach(view)
            await session.open()
            #expect(session.state == .needsPassword(wrong: false))
            await session.unlock(password: "fixture-user")
            view.frame = CGRect(x: 0, y: 0, width: 600, height: 800)
            view.layoutIfNeeded()
            try await waitFor { view.currentPage === view.document?.page(at: 1) }
            #expect(session.currentPageIndex == 1)
        }
    }

    @Test func annotationLifecycleAndStaleQuoteFallback() async throws {
        let fixture = try ReadrPDFSelectionFixture.document(texts: ["first page", "second page"])
        try await withSession(data: #require(fixture.dataRepresentation())) { session, view, book, store in
            let document = try #require(view.document)
            session.go(toPage: 1)
            let page = try #require(document.page(at: 1))
            let selected = try ReadrPDFSelectionFixture.selection(in: document, pages: [1])
            view.setCurrentSelection(selected, animate: false)
            NotificationCenter.default.post(name: .PDFViewSelectionChanged, object: view)
            try await waitFor { session.selection?.canHighlight == true }
            var mark = try await session.addHighlight(colorHex: "#F0D080", note: nil)
            #expect(session.annotations.contains(where: { $0.id == mark.id }))
            mark.note = "a"
            try await session.update(mark)
            #expect(session.annotations.first?.note == "a")
            try await waitFor { !page.annotations.isEmpty }
            let bounds = try #require(page.annotations.first?.bounds)
            let point = view.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: page)
            #expect(session.annotation(at: point)?.id == mark.id)
            try await session.remove(mark.id)
            #expect(session.annotations.isEmpty)
            try await waitFor { page.annotations.isEmpty && session.annotations.isEmpty }
            let segment = try #require(mark.anchor.segments.first)
            let stale = PDFTextAnchor.Segment(pageIndex: 1, start: segment.start, length: segment.length,
                quote: "wrong quote", pageTextSHA256: segment.pageTextSHA256, rects: segment.rects)
            let record = PDFUserAnnotation(anchor: PDFTextAnchor(segments: [stale]), colorHex: "#F0D080")
            try await store.save(record, for: book.id)
            try await waitFor { session.annotations == [record] }
            session.go(toPage: 0)
            session.go(to: record)
            #expect(view.currentPage === page)
            #expect(page.annotations.isEmpty)
            #expect(view.highlightedSelections?.isEmpty != false)
        }
    }

    @Test func nestedOutlineDestinationZoomAndFit() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["first", "second"])
        let parent = PDFOutline()
        parent.label = "chapter"
        let child = PDFOutline()
        child.label = "section"
        let page = try #require(document.page(at: 1))
        let point = CGPoint(x: kPDFDestinationUnspecifiedValue, y: kPDFDestinationUnspecifiedValue)
        parent.destination = PDFDestination(page: page, at: point)
        child.destination = PDFDestination(page: page, at: CGPoint(x: 40, y: 250))
        child.destination?.zoom = 1.75
        parent.insertChild(child, at: 0)
        let root = PDFOutline()
        root.insertChild(parent, at: 0)
        document.outlineRoot = root
        let snapshot = await ReadrPDFOutlineSnapshot.items(in: document)
        let section = try #require(snapshot.items.first?.children?.first)
        #expect(section.title == "section")
        #expect(section.pageIndex == 1)
        let view = ReadrPDFSelectionFixture.view(document: document)
        view.autoScales = true
        let surface = PDFSessionSurface()
        surface.attach(view, document: nil)
        surface.load(document, place: nil, records: [])
        defer { surface.close() }
        surface.destinations = snapshot.destinations
        surface.go(toPage: 1, outlineID: snapshot.items[0].id)
        #expect(view.autoScales)
        surface.go(toPage: 1, outlineID: section.id)
        #expect(abs(view.scaleFactor - 1.75) < 0.001)
        #expect(!view.autoScales)
    }
}
#endif
