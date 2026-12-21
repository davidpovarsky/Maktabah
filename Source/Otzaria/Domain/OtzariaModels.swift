import Foundation

public struct OtzariaLibraryCategory: Identifiable, Hashable, Sendable {
    public let id: Int
    public let parentId: Int?
    public let title: String
    public let level: Int
    public let orderIndex: Int
}

public struct OtzariaBook: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let categoryId: Int
    public let orderIndex: Int
    public let totalLines: Int
    public let shortDescription: String?
    public let filePath: String?
    public let fileType: String?
    public let isBaseBook: Bool
    public let hasTeamim: Bool
    public let hasNekudot: Bool
    public let hasLinks: Bool

    public var subtitle: String {
        if let shortDescription, !shortDescription.isEmpty {
            return shortDescription
        }
        if totalLines > 0 {
            return "\(totalLines) שורות"
        }
        return filePath ?? ""
    }
}

public struct OtzariaAuthor: Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let bookCount: Int
}

public struct OtzariaBookLine: Identifiable, Hashable, Sendable {
    public let id: Int
    public let bookId: Int
    public let lineIndex: Int
    public let content: String
    public let heRef: String?

    public var text: String { content.otsariaPlainText }
    public var isHeading: Bool { content.otsariaLooksLikeHTMLHeading }
}

public struct OtzariaTOCEntry: Identifiable, Hashable, Sendable {
    public let id: Int
    public let bookId: Int
    public let parentId: Int?
    public let title: String
    public let level: Int
    public let lineId: Int?
    public let lineIndex: Int?
    public let hasChildren: Bool

    public var menuTitle: String {
        String(repeating: "  ", count: max(0, min(level, 4))) + title
    }
}

/// Where the linked book stands towards the open one. A link's type alone is
/// not enough: a commentary on another book that cites this passage is stored
/// with the same type as a commentary on the passage itself.
enum OtzariaBookRelation: Int, Sendable {
    case unknown = 0, commentsOnCurrent, baseOfCurrent, elsewhere
}

public struct OtzariaLinkedSource: Identifiable, Hashable, Sendable {
    public let id: Int
    public let connectionType: String
    public let linkedLineId: Int
    public let linkedBookId: Int
    public let linkedLineIndex: Int
    public let bookTitle: String
    public let bookPath: String?
    public let linkedCategoryId: Int?
    public let linkedCategoryPath: [String]
    public let linkedBookOrderIndex: Int?
    public let heRef: String?
    public let content: String
    public let rawConnectionType: String
    public let matchedSide: Int
    public let sourceBookId: Int
    public let targetBookId: Int
    public let linkedBookIsBaseBook: Bool
    public let linkedBookDependenceType: String?
    /// Whether the linked book comments on the open one; see `OtzariaBookRelation`.
    var relation: OtzariaBookRelation = .unknown

    init(
        id: Int,
        connectionType: String,
        linkedLineId: Int,
        linkedBookId: Int,
        linkedLineIndex: Int,
        bookTitle: String,
        bookPath: String?,
        linkedCategoryId: Int?,
        linkedCategoryPath: [String],
        linkedBookOrderIndex: Int?,
        heRef: String?,
        content: String,
        rawConnectionType: String? = nil,
        matchedSide: Int = 0,
        sourceBookId: Int? = nil,
        targetBookId: Int? = nil,
        linkedBookIsBaseBook: Bool = false,
        linkedBookDependenceType: String? = nil
    ) {
        self.id = id
        self.connectionType = connectionType
        self.linkedLineId = linkedLineId
        self.linkedBookId = linkedBookId
        self.linkedLineIndex = linkedLineIndex
        self.bookTitle = bookTitle
        self.bookPath = bookPath
        self.linkedCategoryId = linkedCategoryId
        self.linkedCategoryPath = linkedCategoryPath
        self.linkedBookOrderIndex = linkedBookOrderIndex
        self.heRef = heRef
        self.content = content
        self.rawConnectionType = rawConnectionType ?? connectionType
        self.matchedSide = matchedSide
        self.sourceBookId = sourceBookId ?? (matchedSide == 0 ? 0 : linkedBookId)
        self.targetBookId = targetBookId ?? (matchedSide == 0 ? linkedBookId : 0)
        self.linkedBookIsBaseBook = linkedBookIsBaseBook
        self.linkedBookDependenceType = linkedBookDependenceType
    }

    public var text: String { content.otsariaPlainText }

    public var localizedConnectionType: String {
        switch connectionType {
        case "COMMENTARY": return "מפרשים"
        case "SOURCE": return "מקורות"
        case "TARGUM": return "תרגום"
        case "REFERENCE": return "מראי מקום"
        case "OTHER": return "אחר"
        default: return connectionType
        }
    }

    public var systemImage: String {
        switch connectionType {
        case "COMMENTARY": return "text.quote"
        case "TARGUM": return "character.book.closed"
        case "REFERENCE": return "link"
        case "SOURCE": return "doc.text"
        default: return "arrow.triangle.branch"
        }
    }
}

public struct OtzariaSourceSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let items: [OtzariaLinkedSource]
}

public struct OtzariaLibraryNode: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let systemImage: String
    public let book: OtzariaBook?
    public let children: [OtzariaLibraryNode]?

    public var isBook: Bool { book != nil }
}
