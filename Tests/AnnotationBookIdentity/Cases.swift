import Combine
import Foundation

private struct Check: Codable {
    let name: String
    let passed: Bool
    let expected: String
    let actual: String
}

@MainActor
private final class Checks {
    var rows: [Check] = []
    func equal<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
        rows.append(Check(name: name, passed: actual == expected,
                          expected: String(describing: expected), actual: String(describing: actual)))
    }
    func yes(_ name: String, _ value: Bool) { equal(name, value, true) }
}

@main
@MainActor
private struct AnnotationBookIdentityCases {
    static func annotation(_ id: Int64, book: Int, context: String = "needle",
                           note: String? = nil, tags: [String] = ["focus"],
                           created: Int64 = 100) -> Annotation {
        Annotation(id: id, bkId: book, contentId: Int(id),
                   range: NSRange(location: 0, length: 2),
                   rangeDiacritics: NSRange(location: 0, length: 2),
                   colorHex: "#FFFF00", type: .highlight, note: note,
                   createdAt: created, context: context, page: 1, part: 1, tags: tags)
    }

    static let knownTitles = [41: "Shared title", 42: "Shared title", 43: "Other title", 44: "أَلِف"]

    static func makeTree(_ mode: String, ids: [Int], field: AnnotationSortField = .context,
                         ascending: Bool = true) -> (AnnotationTreeBuilder, AnnotationNode) {
        let builder = AnnotationTreeBuilder(field: field, ascending: ascending)
        let root = AnnotationNode(title: "All Annotations", kind: .root)
        let annotations = [
            annotation(101, book: ids[0], context: "needle one", note: "note one", tags: ["focus", "shared"], created: 100),
            annotation(102, book: ids[1], context: "needle two", note: "note two", tags: ["focus", "second"], created: 300),
            annotation(103, book: ids[0], context: "unrelated", tags: ["other"], created: 200),
        ]
        if mode == "full" {
            builder.fixturePopulate(root: root, annotations: annotations, titles: knownTitles)
            builder.fixtureSort(root)
        } else {
            for ann in annotations { builder.fixtureAdd(ann, root: root) }
        }
        return (builder, root)
    }

    static func group(_ id: Int, in root: AnnotationNode) -> AnnotationNode {
        root.children.first { $0.children.first?.annotation?.bkId == id }!
    }

    static func projectedID(_ node: AnnotationNode) -> String {
        SwiftUIAnnotationNode.id(from: node)
    }

    static func main() throws {
        let c = Checks()

        for mode in ["full", "incremental"] {
            for (label, ids) in [("known", [41, 42]), ("missing", [-701, -702])] {
                let prefix = "\(mode).\(label)"
                let (builder, root) = makeTree(mode, ids: ids)
                c.equal(prefix + ".group-count", root.children.count, 2)
                let projected = root.children.map { SwiftUIAnnotationNode(from: $0) }
                c.equal(prefix + ".distinct-root-section-ids", Set(projected.map(\.id)).count, 2)
                c.equal(prefix + ".annotation-count", root.children.flatMap(\.children).count, 3)
                for id in ids {
                    let node = group(id, in: root)
                    let expected = "group-book-\(id)"
                    c.equal(prefix + ".id.\(id)", projectedID(node), expected)
                    c.equal(prefix + ".value-projection.\(id)", SwiftUIAnnotationNode(from: node).id, expected)
                    let expectedTitle = label == "known" ? "Shared title" :
                        (mode == "full" ? "Unknown Book (\(id))" : "Unknown Book")
                    c.equal(prefix + ".original-title.\(id)", node.title, expectedTitle)
                    let oldTitle = node.title
                    node.title = "Renamed by view"
                    c.equal(prefix + ".title-independent.\(id)", projectedID(node), expected)
                    node.title = oldTitle
                    let savedChildren = node.children
                    node.children.reverse()
                    c.equal(prefix + ".child-order-independent.\(id)", projectedID(node), expected)
                    node.children.removeAll()
                    c.equal(prefix + ".empty-id.\(id)", projectedID(node), expected)
                    let previousCount = root.children.count
                    let reused = builder.fixtureGroup(id, root: root)
                    c.yes(prefix + ".empty-group-reused.\(id)", reused === node)
                    c.equal(prefix + ".no-duplicate-empty-group.\(id)", root.children.count, previousCount)
                    node.children = savedChildren
                }
            }
        }

        // Real original incremental member sends actual original diff values through Combine.
        do {
            let builder = AnnotationTreeBuilder(field: .createdAt, ascending: false)
            let root = AnnotationNode(title: "All Annotations", kind: .root)
            var events: [AnnotationTreeDiff] = []
            let token = builder.diffPublisher.sink { if let value = $0 { events.append(value) } }
            builder.fixtureAdd(annotation(201, book: 41, context: "first", created: 100), root: root)
            builder.fixtureAdd(annotation(202, book: 42, context: "second", created: 200), root: root)
            builder.fixtureAdd(annotation(203, book: 41, context: "third", created: 300), root: root)
            c.equal("incremental.original-diff-count", events.count, 3)
            c.equal("incremental.original-diff-ids", events.compactMap(\.annotationId), [201, 202, 203])
            c.yes("incremental.original-diff-added", events.allSatisfy { $0.changeType == .added })
            c.equal("incremental.original-reorder", root.children.map { $0.children.first!.annotation!.bkId }, [41, 42])
            c.equal("incremental.original-annotation-order", group(41, in: root).children.compactMap { $0.annotation?.id }, [203, 201])
            c.equal("incremental.original-child-prefix", SwiftUIAnnotationNode(from: group(41, in: root)).children!.first!.id,
                    "group-book-41-ann-203")
            c.equal("incremental.original-new-parent-index", events.last!.newParentIndex, 0)
            withExtendedLifetime(token) {}
        }

        // Preserve all three original filter copy routes, including empty groups and a combined pass.
        for route in ["tags", "query-self", "query-child", "combined", "query-empty-self"] {
            let (_, root) = makeTree("full", ids: [41, 42])
            if route == "query-empty-self" { root.children.forEach { $0.children.removeAll() } }
            let copies: [AnnotationNode]
            switch route {
            case "tags":
                copies = AnnotationTreeFilter.filterByTags(root.children, tags: ["focus"], mode: .or)
            case "query-self", "query-empty-self":
                copies = AnnotationTreeFilter.filterByQuery(root.children, query: "Shared title", scope: .book)
            case "query-child":
                copies = AnnotationTreeFilter.filterByQuery(root.children, query: "needle", scope: .context)
            default:
                copies = AnnotationTreeFilter.filter(nodes: root.children, selectedTags: ["focus"],
                    tagFilterMode: .and, searchText: "needle", searchScope: .context)
            }
            c.equal("filter.\(route).group-count", copies.count, 2)
            c.equal("filter.\(route).distinct-ids", Set(copies.map(projectedID)).count, 2)
            c.equal("filter.\(route).expected-identities", Set(copies.map(projectedID)),
                    Set(["group-book-41", "group-book-42"]))
            c.yes("filter.\(route).copies-not-original-objects",
                  copies.allSatisfy { copy in !root.children.contains { $0 === copy } })
            c.equal("filter.\(route).child-count", copies.flatMap(\.children).count,
                    route == "query-empty-self" ? 0 : (route == "query-self" ? 3 : 2))
            copies.forEach { $0.children.removeAll(); $0.title = "Same changed title" }
            c.equal("filter.\(route).identity-survives-empty-renamed-copy", Set(copies.map(projectedID)),
                    Set(["group-book-41", "group-book-42"]))
        }

        // A stale first child must not replace the book metadata supplied by the producer.
        do {
            let (builder, root) = makeTree("full", ids: [41, 42])
            let original = group(41, in: root)
            original.children = [AnnotationNode(title: "foreign", kind: .annotation,
                                                annotation: annotation(301, book: 99))]
            c.equal("metadata.before-child-id-priority", projectedID(original), "group-book-41")
            c.yes("metadata.before-child-reuse-priority", builder.fixtureGroup(41, root: root) === original)
            c.equal("metadata.before-child-root-count", root.children.count, 2)
        }

        // The original upstream fallback keeps legacy nodes without book metadata usable.
        do {
            let legacy = AnnotationNode(title: "Legacy title", kind: .book)
            legacy.children = [AnnotationNode(title: "legacy note", kind: .annotation,
                                              annotation: annotation(401, book: 88))]
            c.equal("legacy.child-fallback-identity", projectedID(legacy), "group-book-88")
            let root = AnnotationNode(title: "root", kind: .root)
            root.children = [legacy]
            c.yes("legacy.child-fallback-reuse",
                  AnnotationTreeBuilder().fixtureGroup(88, root: root) === legacy)
            c.equal("legacy.child-fallback-no-duplicate", root.children.count, 1)
            legacy.children.removeAll()
            c.equal("legacy.empty-title-fallback", projectedID(legacy), "group-book-Legacy title")
            c.equal("legacy.empty-value-children", SwiftUIAnnotationNode(from: legacy).children?.count, nil)
        }

        // Unrelated group, annotation, and reference identity behavior stays original.
        do {
            let ann = annotation(501, book: 41)
            let node = AnnotationNode(title: "first", kind: .annotation, annotation: ann)
            c.equal("controls.annotation-id", projectedID(node), "ann-501")
            c.equal("controls.annotation-parent-prefix", SwiftUIAnnotationNode(from: node, parentId: "parent").id,
                    "parent-ann-501")
            var updated = ann
            updated.note = "updated note"
            node.update(with: updated)
            c.equal("controls.annotation-update-title", node.title, "updated note")
            c.equal("controls.annotation-update-identity", projectedID(node), "ann-501")
            for kind in [AnnotationNodeKind.root, .tag, .untagged, .dateBucket] {
                let group = AnnotationNode(title: "Stable label", kind: kind)
                group.children = [node]
                c.equal("controls.\(kind).existing-identity", projectedID(group), "group-\(kind)-Stable label")
            }
            let empty = AnnotationNode(title: "No metadata", kind: .book)
            c.equal("controls.empty-book-fallback", projectedID(empty), "group-book-No metadata")
            var pending = ann
            pending.id = nil
            let pendingNode = AnnotationNode(title: "Pending", kind: .annotation, annotation: pending)
            c.equal("controls.pending-annotation-fallback", projectedID(pendingNode), "group-annotation-Pending")
            let other = AnnotationNode(title: "updated note", kind: .annotation, annotation: updated)
            c.yes("controls.same-object-equality", node == node)
            c.yes("controls.distinct-object-inequality", node != other)
            c.equal("controls.reference-hashing", Set([node, node, other]).count, 2)
        }

        // Full original BooksData and original normalizer values reach incremental nodes unchanged.
        do {
            let root = AnnotationNode(title: "root", kind: .root)
            let node = AnnotationTreeBuilder().fixtureGroup(44, root: root)
            let originalBook = LibraryDataManager.shared.getBook([44]).first!
            c.equal("controls.original-book-value-title", node.title, originalBook.book)
            c.equal("controls.original-book-value-normalization", node.normalizedBookTitle, originalBook.normalizedBook)
            c.equal("controls.original-book-value-id", projectedID(node), "group-book-44")
            c.yes("controls.normalizer-retains-requested-diacritics",
                  originalBook.normalizedBook.unicodeScalars.contains { $0.value == 0x064E })
            c.equal("controls.original-digits", BooksData(id: 45, book: "digits", archive: 0, muallif: 0,
                                                        info: "12").info, "١٢")
        }

        // Existing filter semantics, strict sorting, and accepted reference-date behavior remain intact.
        do {
            let (_, root) = makeTree("full", ids: [41, 42])
            c.equal("controls.and-tags-match", AnnotationTreeFilter.filterByTags(root.children,
                    tags: ["focus", "shared"], mode: .and).flatMap(\.children).count, 1)
            c.equal("controls.unmatched-query", AnnotationTreeFilter.filterByQuery(root.children,
                    query: "absent text", scope: .note).count, 0)
            c.equal("controls.available-tags", AnnotationTreeFilter.availableTags(for: ["focus"], in: root.children,
                    allTags: ["focus", "other", "second", "shared"], mode: .and), ["focus", "second", "shared"])
            c.yes("controls.no-filter-original-objects",
                  AnnotationTreeFilter.filter(nodes: root.children, selectedTags: [], tagFilterMode: .or,
                    searchText: "", searchScope: .all).first === root.children.first)
            let calendar = Calendar(identifier: .gregorian)
            let now = calendar.date(from: DateComponents(year: 2001, month: 4, day: 4, hour: 12))!
            c.equal("controls.accepted-relative-date", DateBucket.bucket(for: Int64(now.timeIntervalSince1970),
                    relativeTo: now, calendar: calendar), .today)
            let ascending = makeTree("full", ids: [41, 42], field: .createdAt).1
            let descending = makeTree("full", ids: [41, 42], field: .createdAt, ascending: false).1
            c.equal("controls.original-ascending-book-order",
                    ascending.children.map { $0.children.first!.annotation!.bkId }, [41, 42])
            c.equal("controls.original-descending-book-order",
                    descending.children.map { $0.children.first!.annotation!.bkId }, [42, 41])
        }

        let failed = c.rows.filter { !$0.passed }.count
        let data = try JSONSerialization.data(withJSONObject: [
            "passed": c.rows.count - failed, "failed": failed,
            "checks": c.rows.map { ["name": $0.name, "passed": $0.passed,
                                    "expected": $0.expected, "actual": $0.actual] as [String: Any] },
        ], options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
