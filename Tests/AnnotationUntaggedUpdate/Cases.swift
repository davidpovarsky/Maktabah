import Foundation
import Combine

private struct Check: Codable {
    let name: String
    let passed: Bool
    let detail: String
}

private struct NodeValue: Equatable {
    let title: String
    let kind: String
    let annotation: Annotation?
    let bookId: Int?
    let bookTitle: String?
    let normalizedBookTitle: String?
    let children: [NodeValue]

    init(_ node: AnnotationNode) {
        title = node.title
        kind = String(describing: node.kind)
        annotation = node.annotation
        bookId = node.bookId
        bookTitle = node.bookTitle
        normalizedBookTitle = node.normalizedBookTitle
        children = node.children.map(NodeValue.init)
    }
}

private struct AddedValue: Equatable {
    let key: String
    let annotation: NodeValue
    let parent: NodeValue
    let isNew: Bool
}
private struct RemovedValue: Equatable {
    let key: String
    let annotation: NodeValue
    let parent: NodeValue
    let becomesEmpty: Bool
    let oldIndex: Int
}
private struct DiffValue: Equatable {
    let annotation: Annotation?
    let annotationID: Int64?
    let added: [AddedValue]
    let removed: [RemovedValue]
    let updated: [NodeValue]

    init?(_ diff: AnnotationTreeDiff?) {
        guard let diff, let tags = diff.tagDiff else { return nil }
        annotation = diff.annotation
        annotationID = diff.annotationId
        added = tags.added.map {
            AddedValue(key: Self.key($0.tagNode, $0.annotationNode),
                       annotation: NodeValue($0.annotationNode), parent: NodeValue($0.tagNode),
                       isNew: $0.tagNodeIsNew)
        }.sorted { $0.key < $1.key }
        removed = tags.removed.map {
            RemovedValue(key: Self.key($0.tagNode, $0.annotationNode),
                         annotation: NodeValue($0.annotationNode), parent: NodeValue($0.tagNode),
                         becomesEmpty: $0.tagNodeBecomesEmpty, oldIndex: $0.oldIndex)
        }.sorted { $0.key < $1.key }
        updated = tags.updated.map(NodeValue.init).sorted {
            ($0.annotation?.id ?? -1) < ($1.annotation?.id ?? -1)
        }
    }

    private static func key(_ parent: AnnotationNode, _ child: AnnotationNode) -> String {
        "\(parent.kind)|\(parent.title)|\(child.annotation?.id ?? -1)"
    }
}

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [AnnotationTreeDiff?] = []

    func record(_ value: AnnotationTreeDiff?) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }
    func clear() {
        lock.lock()
        values.removeAll()
        lock.unlock()
    }
    // Construct this subscriber in a nonisolated fixture context: the original
    // builder publishes on its own serial queue, not the main actor.
    func subscribe(to builder: AnnotationTreeBuilder) -> AnyCancellable {
        builder.diffPublisher.sink { [self] value in record(value) }
    }

    func snapshot() -> [AnnotationTreeDiff?] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

private struct Member {
    let group: String
    let node: AnnotationNode
}

@main
@MainActor
struct AnnotationUntaggedUpdateControls {
    private static var checks: [Check] = []

    private static func check(_ group: String, _ name: String, _ value: Bool, _ detail: String = "") {
        checks.append(.init(name: group + ": " + name, passed: value, detail: detail))
    }

    private static func annotation(id: Int64? = 101, note: String? = "הערה ישנה", tags: [String] = [],
                                   book: Int = 71, context: String = "מקור מקורי בְּרֵאשִׁית😀") -> Annotation {
        Annotation(id: id, bkId: book, contentId: 811, range: NSRange(location: 7, length: 13),
                   rangeDiacritics: NSRange(location: 9, length: 17), colorHex: "#FFE900",
                   type: .highlight, note: note, createdAt: 1_700_000_123, context: context,
                   page: 12, part: 2, pageArb: "١٢", partArb: "٢", tags: tags,
                   ckRecordId: String(format: "00000000-0000-4000-8000-%012lld", id ?? 0), lastModified: 1_700_000_125,
                   backendLocator: TextLocator(backend: .otzaria, workKey: "book:\(book)", position: .legacyLine(11)))
    }

    private static func groupKey(_ parent: AnnotationNode) -> String {
        "\(parent.kind)|\(parent.title)"
    }

    private static func members(_ root: AnnotationNode) -> [Member] {
        root.children.flatMap { parent in
            parent.children.map { Member(group: groupKey(parent), node: $0) }
        }
    }

    private static func reset(_ fixture: [Annotation], builder: AnnotationTreeBuilder,
                              recorder: Recorder) -> AnnotationNode {
        AnnotationStore.shared.fixture(fixture)
        AnnotationStore.shared.events.send(.treeInvalidated)
        // This original sync accessor drains the queued rebuild before reading.
        let root = builder.currentRootNode()!
        recorder.clear()
        return root
    }

    private static func runCase(_ name: String, original: Annotation, updated: Annotation,
                                other: [Annotation], expectedGroups: [String],
                                builder: AnnotationTreeBuilder, recorder: Recorder) {
        let fixture = [original] + other
        let root = reset(fixture, builder: builder, recorder: recorder)
        let before = members(root)
        let originalTarget = before.filter { $0.node.annotation?.id == original.id }
        let oldGroups = Set(originalTarget.map(\.group))
        let newGroups = Set(expectedGroups)
        let retained = oldGroups.intersection(newGroups)
        let untouched = before.filter { $0.node.annotation?.id != original.id }
        let untouchedValues = untouched.map { ($0.group, ObjectIdentifier($0.node), NodeValue($0.node)) }

        AnnotationStore.shared.events.send(.updated(updated))
        let after = builder.currentRootNode()!
        let emitted = recorder.snapshot()
        let singleDiff = emitted.last.flatMap { $0 }
        let actualMembers = members(after)
        let targets = actualMembers.filter { $0.node.annotation?.id == updated.id }

        check(name, "one original updated publication", emitted.count == 1 && singleDiff?.changeType == .updated)
        check(name, "same original root object", after === root)
        check(name, "target groups are exact", Set(targets.map(\.group)) == newGroups,
              targets.map(\.group).sorted().joined(separator: ", "))
        check(name, "one target per expected group", targets.count == expectedGroups.count)
        check(name, "complete updated annotation survives", targets.allSatisfy { $0.node.annotation == updated })
        check(name, "updated title uses original display title", targets.allSatisfy { $0.node.title == updated.displayTitle })
        check(name, "retained nodes keep original identity", retained.allSatisfy { key in
            guard let old = originalTarget.first(where: { $0.group == key }),
                  let new = targets.first(where: { $0.group == key }) else { return false }
            return old.node === new.node
        })
        check(name, "other nodes and metadata stay exact", untouchedValues.allSatisfy { key, identity, value in
            actualMembers.contains { $0.group == key && ObjectIdentifier($0.node) == identity && NodeValue($0.node) == value }
        })
        check(name, "updated diff contains every retained node", singleDiff?.tagDiff?.updated.count == retained.count,
              "actual=\(singleDiff?.tagDiff?.updated.count ?? -1), expected=\(retained.count)")
        check(name, "updated diff carries the new full value", singleDiff?.tagDiff?.updated.allSatisfy { $0.annotation == updated } == true)
        check(name, "only departing memberships removed", singleDiff?.tagDiff?.removed.count == oldGroups.subtracting(newGroups).count)
        check(name, "only new memberships added", singleDiff?.tagDiff?.added.count == newGroups.subtracting(oldGroups).count)
        check(name, "no empty groups remain", after.children.allSatisfy { !$0.children.isEmpty })

        let singleState = NodeValue(after)
        let singleValue = DiffValue(singleDiff)
        _ = reset(fixture, builder: builder, recorder: recorder)
        AnnotationStore.shared.events.send(.batchUpdated([updated]))
        let batchAfter = builder.currentRootNode()!
        let batchEvents = recorder.snapshot()
        let batchDiff = batchEvents.last.flatMap { $0 }
        check(name, "unchanged batch path reaches expected model",
              members(batchAfter).filter { $0.node.annotation?.id == updated.id }.allSatisfy { $0.node.annotation == updated })
        check(name, "single state agrees with original batch state", singleState == NodeValue(batchAfter))
        check(name, "single diff agrees with original batch diff", singleValue == DiffValue(batchDiff))
    }

    static func main() throws {
        guard CommandLine.arguments.count == 2 else { fatalError("Expected own result path") }
        let defaults = UserDefaults.standard
        let prior = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        var volatile = prior
        volatile["selectedAnnGroupingMode"] = AnnotationGroupingMode.tag.rawValue
        volatile["selectedAnnSortField"] = AnnotationSortField.context.rawValue
        volatile["selectedAnnAscending"] = true
        volatile["hideMissingBookAnnotations"] = false
        defaults.setVolatileDomain(volatile, forName: UserDefaults.argumentDomain)
        defer { defaults.setVolatileDomain(prior, forName: UserDefaults.argumentDomain) }

        let builder = AnnotationTreeBuilder.shared
        let recorder = Recorder()
        let token = recorder.subscribe(to: builder)
        defer { token.cancel() }
        _ = builder.currentRootNode()
        builder.updateGroupingMode(.tag)
        builder.updateSorting(field: .context, isAscending: true)
        _ = builder.currentRootNode()

        let untitled = String(localized: .Annotation.untagged)
        let untagged = "untagged|\(untitled)"
        let old = annotation()
        let neighbor = annotation(id: 202, note: "הערה שכנה", book: 72)
        let taggedNeighbor = annotation(id: 203, note: "נפרד", tags: ["alpha"], book: 72)

        var value = old
        value.note = "טיוטה חדשה محفوظة😀"
        runCase("untagged note edit", original: old, updated: value, other: [neighbor, taggedNeighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = old; value.colorHex = "#2166AF"; value.type = .underline
        runCase("untagged color and type", original: old, updated: value, other: [neighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = annotation(context: "הקשר מעודכן محفوظ😀")
        value.range = NSRange(location: 23, length: 5)
        value.rangeDiacritics = NSRange(location: 29, length: 9)
        value.pageArb = "٣٤"; value.partArb = "٥"; value.lastModified = 1_700_000_999
        value.backendLocator = TextLocator(backend: .otzaria, workKey: "book:71", position: .legacyLine(23))
        runCase("untagged full value", original: old, updated: value, other: [neighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = old; value.note = nil
        runCase("untagged clear note nil", original: old, updated: value, other: [neighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = old; value.note = ""
        runCase("untagged clear note empty", original: old, updated: value, other: [],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = old; value.note = "same untagged"; value.tags = [" ", "\n", "\t"]
        runCase("whitespace tags remain untagged", original: old, updated: value, other: [neighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        runCase("unchanged untagged value", original: old, updated: old, other: [neighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)

        let named = annotation(tags: ["alpha", "beta"])
        value = named; value.note = "named changed"; value.colorHex = "#774411"
        runCase("same named tags", original: named, updated: value, other: [neighbor, taggedNeighbor],
                expectedGroups: ["tag|alpha", "tag|beta"], builder: builder, recorder: recorder)
        value = named; value.note = "sanitized"; value.tags = [" alpha ", "ALPHA", " beta ", "BETA", "\n"]
        runCase("duplicate and whitespace tag sanitizer", original: named, updated: value, other: [neighbor],
                expectedGroups: ["tag|alpha", "tag|beta"], builder: builder, recorder: recorder)
        value = old; value.note = "new membership"; value.tags = ["alpha", "beta"]
        runCase("untagged to named", original: old, updated: value, other: [neighbor, taggedNeighbor],
                expectedGroups: ["tag|alpha", "tag|beta"], builder: builder, recorder: recorder)
        value = named; value.note = "remove membership"; value.tags = []
        runCase("named to untagged", original: named, updated: value, other: [neighbor, taggedNeighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = named; value.note = "sanitized remove"; value.tags = ["  ", "\n"]
        runCase("named to whitespace untagged", original: named, updated: value, other: [taggedNeighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        value = named; value.note = "retained and new"; value.tags = ["beta", "gamma"]
        runCase("partial tag reparent", original: named, updated: value, other: [taggedNeighbor],
                expectedGroups: ["tag|beta", "tag|gamma"], builder: builder, recorder: recorder)
        value = annotation(tags: ["gamma"]); value.note = "complete reparent"
        runCase("complete tag reparent", original: annotation(tags: ["alpha"]), updated: value, other: [neighbor],
                expectedGroups: ["tag|gamma"], builder: builder, recorder: recorder)

        let namedUntitled = annotation(id: 205, note: "genuine tag", tags: [untitled], book: 72)
        value = old; value.note = "real untagged changed"
        runCase("named Untagged is distinct", original: old, updated: value, other: [namedUntitled, neighbor],
                expectedGroups: [untagged], builder: builder, recorder: recorder)
        var namedEdit = namedUntitled; namedEdit.note = "genuine tag changed"
        runCase("actual Untagged tag edit", original: namedUntitled, updated: namedEdit, other: [old, neighbor],
                expectedGroups: ["tag|\(untitled)"], builder: builder, recorder: recorder)

        let nilRoot = reset([old, neighbor, namedUntitled], builder: builder, recorder: recorder)
        let nilBefore = NodeValue(nilRoot)
        let invalid = annotation(id: nil, note: "must not install")
        AnnotationStore.shared.events.send(.updated(invalid))
        let nilAfter = builder.currentRootNode()!
        let nilEvents = recorder.snapshot()
        check("nil ID", "original public route emits one reload", nilEvents.count == 1 && nilEvents[0] == nil)
        check("nil ID", "existing model stays unchanged", NodeValue(nilAfter) == nilBefore)
        check("nil ID", "no nil-ID annotation installed", members(nilAfter).allSatisfy { $0.node.annotation?.id != nil })

        let result: [String: Any] = [
            "cases": checks.map { ["name": $0.name, "passed": $0.passed, "detail": $0.detail] },
            "passed": checks.filter(\.passed).count,
            "failed": checks.filter { !$0.passed }.count,
            "boundary": "Whole original TreeBuilder, original Combine queue/event/diff, original full models. Memory-only store/library read ports, exact pure sanitizer/defaults declarations and volatile process-local defaults. No database, persistent defaults, mounted UI, App or SDK."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("CASES \(checks.filter(\.passed).count) PASS / \(checks.filter { !$0.passed }.count) FAIL")
        for row in checks where !row.passed { print("FAIL \(row.name): \(row.detail)") }
        if checks.contains(where: { !$0.passed }) { exit(1) }
    }
}
