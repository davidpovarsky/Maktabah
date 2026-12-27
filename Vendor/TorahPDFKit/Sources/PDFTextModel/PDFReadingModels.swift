#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public struct PDFOutlineItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let pageIndex: Int?
    public let children: [PDFOutlineItem]?

    public init(id: String, title: String, pageIndex: Int?, children: [PDFOutlineItem]? = nil) {
        self.id = id
        self.title = title
        self.pageIndex = pageIndex
        self.children = children
    }
}

public struct PDFSearchHit: Identifiable, Hashable, Sendable {
    public let id: String
    public let pageIndex: Int
    public let pageLabel: String
    public let snippet: String
    /// UTF-16 range within the snippet.
    public let matchRange: NSRange
    public let anchor: PDFTextAnchor

    public init(id: String, pageIndex: Int, pageLabel: String, snippet: String,
                matchRange: NSRange, anchor: PDFTextAnchor) {
        self.id = id
        self.pageIndex = pageIndex
        self.pageLabel = pageLabel
        self.snippet = snippet
        self.matchRange = matchRange
        self.anchor = anchor
    }
}

public struct PDFSelectionInfo: Equatable, Sendable {
    public let text: String
    public let anchor: PDFTextAnchor?
    public let viewRect: CGRect
    public let canHighlight: Bool

    public init(text: String, anchor: PDFTextAnchor?, viewRect: CGRect, canHighlight: Bool) {
        self.text = text
        self.anchor = anchor
        self.viewRect = viewRect
        self.canHighlight = canHighlight
    }
}

public struct ReadrPDFCapabilities: Sendable, Equatable {
    public let isAvailable: Bool
    public let isLocked: Bool
    public let allowsCopying: Bool
    public let allowsContentAccessibility: Bool
    public let allowsCommenting: Bool

    public var canReadText: Bool { isAvailable && !isLocked && (allowsCopying || allowsContentAccessibility) }
    public var canSelectText: Bool { isAvailable && !isLocked && allowsCopying }
    public var canSearchText: Bool { canSelectText }
    public var canCreateAnnotations: Bool { canSelectText && allowsCommenting }

    public static let unavailable = Self(isAvailable: false, isLocked: false, allowsCopying: false,
                                         allowsContentAccessibility: false, allowsCommenting: false)

    public init(isAvailable: Bool, isLocked: Bool, allowsCopying: Bool,
                allowsContentAccessibility: Bool, allowsCommenting: Bool) {
        self.isAvailable = isAvailable
        self.isLocked = isLocked
        self.allowsCopying = allowsCopying
        self.allowsContentAccessibility = allowsContentAccessibility
        self.allowsCommenting = allowsCommenting
    }
}
