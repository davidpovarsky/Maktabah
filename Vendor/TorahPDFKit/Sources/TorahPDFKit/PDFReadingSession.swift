import Foundation
import Observation
import PDFTextModel
#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import UIKit
#endif

@MainActor @Observable
public final class PDFReadingSession {
    public enum State: Equatable {
        case opening
        case needsPassword(wrong: Bool)
        case ready
        case failed(PDFOpenFailure)
    }

    public enum PDFOpenFailure: Error, Equatable {
        case missingFile, damaged
    }

    public private(set) var state: State = .opening
    public private(set) var pageCount: Int
    public private(set) var currentPageIndex: Int = 0
    public private(set) var outline: [PDFOutlineItem] = []
    public private(set) var hasReadableText: Bool?
    public private(set) var capabilities: ReadrPDFCapabilities = .unavailable
    public private(set) var selection: PDFSelectionInfo?
    public private(set) var annotations: [PDFUserAnnotation] = []

    private let id: String
    private let store: PDFLibraryStore
    #if canImport(PDFKit) && canImport(UIKit)
    @ObservationIgnored private var source: PDFDocumentSource?
    @ObservationIgnored private var document: PDFDocument?
    @ObservationIgnored private var scan: Task<Void, Never>?
    @ObservationIgnored private var observe: Task<Void, Never>?
    @ObservationIgnored private var requestedRevision = 0
    @ObservationIgnored private var appliedRevision = 0
    @ObservationIgnored private var generation = UUID()
    private let surface = PDFSessionSurface()

    isolated deinit {
        observe?.cancel()
        scan?.cancel()
        surface.close()
    }
    #endif

    public init(book: PDFBook, store: PDFLibraryStore) {
        id = book.id
        self.store = store
        pageCount = book.pageCount
        #if canImport(PDFKit) && canImport(UIKit)
        surface.onPage = { [weak self] in self?.currentPageIndex = $0 }
        surface.onSelection = { [weak self] in self?.selection = $0 }
        surface.onSave = { [store, id = book.id] place in try? await store.setPlace(place, for: id) }
        #endif
    }

    public func open() async {
        #if canImport(PDFKit) && canImport(UIKit)
        guard document == nil else { return }
        await load(password: nil)
        #else
        state = .failed(.damaged)
        #endif
    }

    public func unlock(password: String) async {
        #if canImport(PDFKit) && canImport(UIKit)
        guard case .needsPassword = state else { return }
        await load(password: password)
        #endif
    }

    public func close() async {
        #if canImport(PDFKit) && canImport(UIKit)
        generation = UUID()
        scan?.cancel()
        observe?.cancel()
        surface.close()
        let flush = surface.saved
        document = nil
        source = nil
        state = .opening
        outline = []
        hasReadableText = nil
        capabilities = .unavailable
        annotations = []
        await flush?.value
        #endif
    }

    #if canImport(PDFKit) && canImport(UIKit)
    private func load(password: String?) async {
        let ticket = UUID()
        generation = ticket
        state = .opening
        await surface.saved?.value
        guard let url = try? await store.fileURL(for: id) else {
            if generation == ticket { state = .failed(.missingFile) }
            return
        }
        let source = PDFDocumentSource()
        let result = await source.load(url: url, password: password)
        guard generation == ticket else { return }
        guard let pdf = result else {
            state = .failed(.damaged)
            return
        }
        if pdf.isLocked {
            capabilities = .init(isAvailable: true, isLocked: true, allowsCopying: false,
                                 allowsContentAccessibility: false, allowsCommenting: false)
            pageCount = 0
            state = .needsPassword(wrong: password != nil)
            return
        }
        guard pdf.pageCount > 0 else { state = .failed(.damaged); return }
        if password != nil { try? await store.unlocked(id, pageCount: pdf.pageCount) }
        let changes = store.changes()
        let place = await store.place(for: id)
        let records = try? await store.annotations(for: id)
        try? await store.recordOpened(id)
        guard generation == ticket else { return }
        self.source = source
        PDFPageProjection.register(pdf, source: source)
        document = pdf
        capabilities = .init(isAvailable: true, isLocked: false, allowsCopying: pdf.allowsCopying,
                             allowsContentAccessibility: pdf.allowsContentAccessibility,
                             allowsCommenting: pdf.allowsCommenting)
        pageCount = pdf.pageCount
        currentPageIndex = min(max(0, place?.pageIndex ?? 0), pageCount - 1)
        annotations = records ?? []
        surface.load(pdf, place: place, records: annotations)
        state = .ready
        observe = Task { [weak self, id] in
            for await change in changes {
                guard !Task.isCancelled, self?.generation == ticket else { return }
                if case .annotations(let bookID) = change, bookID == id {
                    try? await self?.reload()
                }
            }
        }
        scan = Task { [weak self] in
            let items = await ReadrPDFOutlineSnapshot.items(in: pdf)
            guard self?.document === pdf, !Task.isCancelled else { return }
            self?.outline = items.items
            self?.surface.destinations = items.destinations
            let result = try? await PDFPageProjection.readable(in: pdf)
            guard self?.document === pdf, !Task.isCancelled else { return }
            self?.hasReadableText = result
        }
    }

    private func reload() async throws {
        guard let current = document else { return }
        requestedRevision += 1
        let token = requestedRevision
        let records = try await store.annotations(for: id)
        // A broadcast may race the writer. Only a snapshot already published
        // to the caller can supersede the writer's own refresh.
        guard document === current, token > appliedRevision else { return }
        appliedRevision = token
        annotations = records
        surface.renderer.restore(records, in: current)
    }

    public func attach(_ view: PDFView) {
        surface.attach(view, document: document)
    }

    public func thumbnail(page: Int, size: CGSize) async -> CGImage? {
        guard let source else { return nil }
        let image = await source.thumbnail(page: page, size: size)
        return self.source === source && !Task.isCancelled ? image : nil
    }
    #endif

    public func detach() {
        #if canImport(PDFKit) && canImport(UIKit)
        surface.detach()
        #endif
    }

    public func pageLabel(at index: Int) -> String {
        guard (0..<pageCount).contains(index) else { return "" }
        #if canImport(PDFKit) && canImport(UIKit)
        if let label = document?.page(at: index)?.label, !label.isEmpty { return label }
        #endif
        return String(index + 1)
    }

    public func clearSelection() {
        selection = nil
        #if canImport(PDFKit) && canImport(UIKit)
        surface.clearSelection()
        #endif
    }

    public func addHighlight(colorHex: String, note: String?) async throws -> PDFUserAnnotation {
        guard capabilities.canCreateAnnotations, let selected = selection, selected.canHighlight,
              let anchor = selected.anchor else { throw CocoaError(.fileWriteNoPermission) }
        let record = PDFUserAnnotation(anchor: anchor, colorHex: colorHex, note: note)
        try await store.save(record, for: id)
        #if canImport(PDFKit) && canImport(UIKit)
        if selection == selected { clearSelection() }
        try await reload()
        #endif
        return record
    }

    public func update(_ annotation: PDFUserAnnotation) async throws {
        guard capabilities.canCreateAnnotations,
              annotations.contains(where: { $0.id == annotation.id && $0.anchor == annotation.anchor })
        else { throw CocoaError(.fileWriteNoPermission) }
        var record = annotation
        record.modifiedAt = .now
        try await store.save(record, for: id)
        #if canImport(PDFKit) && canImport(UIKit)
        try await reload()
        #endif
    }

    public func remove(_ id: UUID) async throws {
        guard state == .ready else { throw CocoaError(.fileWriteNoPermission) }
        try await store.deleteAnnotation(id, for: self.id)
        #if canImport(PDFKit) && canImport(UIKit)
        try await reload()
        #endif
    }

    public func annotation(at pointInView: CGPoint) -> PDFUserAnnotation? {
        #if canImport(PDFKit) && canImport(UIKit)
        guard let hit = surface.hit(at: pointInView) else { return nil }
        return annotations.first { $0.id == hit }
        #else
        return nil
        #endif
    }

    public func go(toPage index: Int) {
        #if canImport(PDFKit) && canImport(UIKit)
        surface.go(toPage: index)
        #endif
    }

    public func go(to item: PDFOutlineItem) {
        #if canImport(PDFKit) && canImport(UIKit)
        if let index = item.pageIndex { surface.go(toPage: index, outlineID: item.id) }
        #endif
    }

    public func go(to hit: PDFSearchHit) {
        #if canImport(PDFKit) && canImport(UIKit)
        surface.go(toPage: hit.pageIndex, anchor: hit.anchor, paint: true)
        #endif
    }

    public func go(to annotation: PDFUserAnnotation) {
        #if canImport(PDFKit) && canImport(UIKit)
        surface.go(toPage: annotation.anchor.pageIndex, anchor: annotation.anchor)
        #endif
    }

    public func search(_ query: String) -> AsyncThrowingStream<PDFSearchHit, Error> {
        #if canImport(PDFKit) && canImport(UIKit)
        guard capabilities.canSearchText, let document,
              !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return AsyncThrowingStream { $0.finish() }
        }
        let cursor = PDFSearchCursor(query: query, document: document) { [weak self, weak document] index in
            guard let self, let document, self.document === document else { return nil }
            return self.pageLabel(at: index)
        }
        return AsyncThrowingStream(unfolding: { try await cursor.next() })
        #else
        return AsyncThrowingStream { $0.finish() }
        #endif
    }
}
