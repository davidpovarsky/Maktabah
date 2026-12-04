import Foundation
import Combine

// Test-only class shell; original initializer, Store, queue and subscriptions are not executed.
final class AnnotationTreeBuilder {
    private var sortOption: AnnotationSortOption
    let diffPublisher = PassthroughSubject<AnnotationTreeDiff?, Never>()
    init(field: AnnotationSortField = .context, ascending: Bool = true) {
        sortOption = AnnotationSortOption(field: field, isAscending: ascending)
    }
    func fixturePopulate(root: AnnotationNode, annotations: [Annotation], titles: [Int: String]) {
        populateBookTree(root: root, annotations: annotations, bookTitles: titles)
    }
    func fixtureAdd(_ annotation: Annotation, root: AnnotationNode) {
        handleAddBookGrouping(annotation, root: root, annotationId: annotation.id!)
    }
    func fixtureGroup(_ id: Int, root: AnnotationNode) -> AnnotationNode {
        findOrCreateBookNode(for: id, in: root)
    }
    func fixtureSort(_ root: AnnotationNode) {
        sortNodeChildren(root)
    }

    private func populateBookTree(root: AnnotationNode, annotations: [Annotation], bookTitles: [Int: String]) {
        let grouped = Dictionary(grouping: annotations, by: { $0.bkId })

        for bkId in grouped.keys {
            let annsForBook = grouped[bkId] ?? []
            let bookTitle = bookTitles[bkId] ?? "Unknown Book (\(bkId))"
            let bookNode = AnnotationNode(
                title: bookTitle,
                kind: .book,
                bookId: bkId,
                bookTitle: bookTitle,
                normalizedBookTitle: bookTitle.normalizeArabic(false)
            )

            for ann in annsForBook {
                let child = AnnotationNode(
                    title: displayTitle(for: ann),
                    kind: .annotation,
                    annotation: ann,
                    bookTitle: bookTitle,
                    normalizedBookTitle: bookTitle.normalizeArabic(false)
                )
                bookNode.children.append(child)
            }

            root.children.append(bookNode)
        }
    }

    private func handleAddBookGrouping(_ annotation: Annotation, root: AnnotationNode, annotationId: Int64) {
        let bookNode = findOrCreateBookNode(for: annotation.bkId, in: root)
        let annotationNode = AnnotationNode(
            title: displayTitle(for: annotation),
            kind: .annotation,
            annotation: annotation,
            bookTitle: bookNode.title,
            normalizedBookTitle: bookNode.title.normalizeArabic(false)
        )

        let index = bookNode.children.insertionIndex(for: annotationNode, using: compareNodes)
        bookNode.children.insert(annotationNode, at: index)

        var oldParentIdx: Int?
        var newParentIdx: Int?

        if sortOption.field == .createdAt {
            if let oldIndex = root.children.firstIndex(where: { $0 === bookNode }) {
                oldParentIdx = oldIndex
                root.children.remove(at: oldIndex)
            }
            let newIndex = root.children.insertionIndex(for: bookNode, using: compareNodes)
            root.children.insert(bookNode, at: newIndex)
            newParentIdx = newIndex
        }

        let diff = AnnotationTreeDiff(
            changeType: .added,
            annotation: annotation,
            annotationId: annotationId,
            oldParentIndex: oldParentIdx,
            newParentIndex: newParentIdx
        )
        diffPublisher.send(diff)
    }

    private func findOrCreateBookNode(for bkId: Int, in root: AnnotationNode) -> AnnotationNode {
        if let existing = root.children.first(where: { node in
            if node.kind == .book, let nodeBkId = node.bookId, nodeBkId == bkId {
                return true
            }
            guard let firstChild = node.children.first,
                  let annotation = firstChild.annotation else { return false }
            return annotation.bkId == bkId
        }) {
            return existing
        }

        guard let book = LibraryDataManager.shared.getBook([bkId]).first else {
            let fallbackNode = AnnotationNode(title: "Unknown Book", kind: .book, bookId: bkId)
            let idx = root.children.insertionIndex(for: fallbackNode, using: compareNodes)
            root.children.insert(fallbackNode, at: idx)
            return fallbackNode
        }

        let bookNode = AnnotationNode(
            title: book.book,
            kind: .book,
            bookId: bkId,
            bookTitle: book.book,
            normalizedBookTitle: book.normalizedBook
        )
        let idx = root.children.insertionIndex(for: bookNode, using: compareNodes)
        root.children.insert(bookNode, at: idx)

        return bookNode
    }

    private func sortNodeChildren(_ node: AnnotationNode) {
        var maxCreatedAtCache = [ObjectIdentifier: Int64]()
        sortNodeChildrenInternal(node, cache: &maxCreatedAtCache)
    }

    private func sortNodeChildrenInternal(_ node: AnnotationNode, cache: inout [ObjectIdentifier: Int64]) {
        if !node.children.isEmpty {
            node.children.sort { compareNodes($0, $1, cache: &cache) }
        }
        for child in node.children {
            sortNodeChildrenInternal(child, cache: &cache)
        }
    }

    private func compareNodes(_ lhs: AnnotationNode, _ rhs: AnnotationNode) -> Bool {
        var cache = [ObjectIdentifier: Int64]()
        return compareNodes(lhs, rhs, cache: &cache)
    }

    private func compareNodes(_ lhs: AnnotationNode, _ rhs: AnnotationNode, cache: inout [ObjectIdentifier: Int64]) -> Bool {
        if let left = lhs.annotation, let right = rhs.annotation {
            return compareAnnotationProperties(left, right)
        }

        if lhs.annotation == nil, rhs.annotation == nil {
            return compareGroupNodes(lhs, rhs, cache: &cache)
        }

        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private func compareAnnotationProperties(_ lhs: Annotation, _ rhs: Annotation) -> Bool {
        let (left, right) = sortOption.isAscending ? (lhs, rhs) : (rhs, lhs)
        let orderedAscending: Bool
        switch sortOption.field {
        case .createdAt:
            orderedAscending = left.createdAt == right.createdAt
                ? left.context.localizedCaseInsensitiveCompare(right.context) == .orderedAscending
                : left.createdAt < right.createdAt
        case .context:
            let contextOrder = left.context.localizedCaseInsensitiveCompare(right.context)
            orderedAscending = contextOrder == .orderedSame
                ? left.createdAt < right.createdAt
                : contextOrder == .orderedAscending
        case .page:
            orderedAscending = left.page == right.page
                ? left.createdAt < right.createdAt
                : left.page < right.page
        case .part:
            if left.part == right.part {
                orderedAscending = left.page == right.page
                    ? left.createdAt < right.createdAt
                    : left.page < right.page
            } else {
                orderedAscending = left.part < right.part
            }
        }
        return orderedAscending
    }

    private func maxCreatedAt(for node: AnnotationNode, cache: inout [ObjectIdentifier: Int64]) -> Int64 {
        let id = ObjectIdentifier(node)
        if let cached = cache[id] { return cached }
        let maxTime = node.children.compactMap { $0.annotation?.createdAt }.max() ?? 0
        cache[id] = maxTime
        return maxTime
    }

    private func compareGroupNodes(_ lhs: AnnotationNode, _ rhs: AnnotationNode, cache: inout [ObjectIdentifier: Int64]) -> Bool {
        if lhs.kind == .dateBucket, rhs.kind == .dateBucket {
            let leftTime = maxCreatedAt(for: lhs, cache: &cache)
            let rightTime = maxCreatedAt(for: rhs, cache: &cache)
            if leftTime != rightTime {
                let orderedAscending = leftTime < rightTime
                return sortOption.isAscending ? orderedAscending : !orderedAscending
            }
        }
        if sortOption.field == .createdAt {
            let leftLatest = maxCreatedAt(for: lhs, cache: &cache)
            let rightLatest = maxCreatedAt(for: rhs, cache: &cache)
            if leftLatest != rightLatest {
                let orderedAscending = leftLatest < rightLatest
                return sortOption.isAscending ? orderedAscending : !orderedAscending
            }
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private func displayTitle(for annotation: Annotation) -> String {
        annotation.displayTitle
    }
}
