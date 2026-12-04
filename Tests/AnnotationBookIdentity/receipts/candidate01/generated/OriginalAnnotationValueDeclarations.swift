import Foundation

enum AnnotationSearchScope: Int, CaseIterable, Identifiable {
    case all = 0
    case book = 1
    case context = 2
    case note = 3
    case tag = 4

    var id: Int {
        rawValue
    }

    var title: String {
        switch self {
        case .all: String(localized: .Annotation.searchScopeAll)
        case .book: String(localized: .Annotation.searchScopeBook)
        case .context: String(localized: .Annotation.searchScopeContext)
        case .note: String(localized: .Annotation.searchScopeNote)
        case .tag: String(localized: .Annotation.searchScopeTag)
        }
    }
}

struct SwiftUIAnnotationNode: Identifiable {
    let id: String
    let title: String
    let kind: AnnotationNodeKind
    let annotation: Annotation?
    let bookTitle: String?
    var children: [SwiftUIAnnotationNode]?

    init(
        id: String,
        title: String,
        kind: AnnotationNodeKind,
        annotation: Annotation?,
        bookTitle: String? = nil,
        children: [SwiftUIAnnotationNode]? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.annotation = annotation
        self.bookTitle = bookTitle
        self.children = children
    }

    static func id(from node: AnnotationNode) -> String {
        if node.kind == .annotation, let ann = node.annotation, let annId = ann.id {
            return "ann-\(annId)"
        }
        if node.kind == .book, let bkId = node.bookId ?? node.children.first?.annotation?.bkId {
            return "group-book-\(bkId)"
        }
        return "group-\(node.kind)-\(node.title)"
    }

    /// Convert the core AppKit/Foundation AnnotationNode to SwiftUI identifiable node
    init(from node: AnnotationNode, parentId: String? = nil) {
        let baseId = SwiftUIAnnotationNode.id(from: node)
        id = (parentId != nil && node.kind == .annotation) ? "\(parentId!)-\(baseId)" : baseId
        title = node.title
        kind = node.kind
        annotation = node.annotation
        bookTitle = node.bookTitle
        let currentId = id
        children = node.children.isEmpty ? nil : node.children.map { SwiftUIAnnotationNode(from: $0, parentId: currentId) }
    }
}
