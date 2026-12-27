#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public struct PDFBook: Codable, Identifiable, Hashable, Sendable {
    /// Lowercase hexadecimal SHA-256 of the original file.
    public let id: String
    public var title: String
    public var author: String?
    public var pageCount: Int
    public let byteCount: Int64
    public let addedAt: Date
    public var lastOpenedAt: Date?
    public var needsPassword: Bool

    public init(id: String, title: String, author: String? = nil, pageCount: Int,
                byteCount: Int64, addedAt: Date = .now, lastOpenedAt: Date? = nil,
                needsPassword: Bool = false) {
        self.id = id
        self.title = title
        self.author = author
        self.pageCount = pageCount
        self.byteCount = byteCount
        self.addedAt = addedAt
        self.lastOpenedAt = lastOpenedAt
        self.needsPassword = needsPassword
    }
}

public struct PDFReadingPlace: Codable, Hashable, Sendable {
    public var pageIndex: Int
    public var pointX: Double?
    public var pointY: Double?
    public var scale: Double?

    public init(pageIndex: Int, pointX: Double? = nil, pointY: Double? = nil, scale: Double? = nil) {
        self.pageIndex = pageIndex
        self.pointX = pointX
        self.pointY = pointY
        self.scale = scale
    }
}

public struct PDFTextAnchor: Codable, Hashable, Sendable {
    public struct Segment: Codable, Hashable, Sendable {
        public let pageIndex: Int
        /// UTF-16 offsets in the logical page text.
        public let start: Int
        public let length: Int
        public let quote: String
        public let pageTextSHA256: String
        /// Rectangles in page coordinates.
        public let rects: [CGRect]

        public init(pageIndex: Int, start: Int, length: Int, quote: String,
                    pageTextSHA256: String, rects: [CGRect]) {
            self.pageIndex = pageIndex
            self.start = start
            self.length = length
            self.quote = quote
            self.pageTextSHA256 = pageTextSHA256
            self.rects = rects
        }
    }

    public let segments: [Segment]
    public var quote: String { segments.map(\.quote).joined(separator: "\n") }
    public var pageIndex: Int { segments.first?.pageIndex ?? NSNotFound }

    public init(segments: [Segment]) {
        self.segments = segments
    }
}

public struct PDFUserAnnotation: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let anchor: PDFTextAnchor
    public var colorHex: String
    public var note: String?
    public let createdAt: Date
    public var modifiedAt: Date

    public init(id: UUID = UUID(), anchor: PDFTextAnchor, colorHex: String, note: String? = nil,
                createdAt: Date = .now, modifiedAt: Date = .now) {
        self.id = id
        self.anchor = anchor
        self.colorHex = colorHex
        self.note = note
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }
}

public enum PDFImportError: Error {
    case unreadable, notPDF, damaged, noSpace
}

public enum PDFLibraryChange: Sendable {
    case books
    case annotations(bookID: String)
}
