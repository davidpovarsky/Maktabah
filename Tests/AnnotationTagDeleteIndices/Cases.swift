import Cocoa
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
    let bookID: Int?
    let bookTitle: String?
    let normalizedTitle: String?

    init(_ node: AnnotationNode) {
        title = node.title
        kind = String(describing: node.kind)
        annotation = node.annotation
        bookID = node.bookId
        bookTitle = node.bookTitle
        normalizedTitle = node.normalizedBookTitle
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
    // The original builder publishes on its own queue. This closure is
    // deliberately constructed outside the main actor.
    func subscribe(to builder: AnnotationTreeBuilder) -> AnyCancellable {
        builder.diffPublisher.sink { [self] in record($0) }
    }
    func snapshot() -> [AnnotationTreeDiff?] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

@MainActor
private struct ParentBefore {
    let node: AnnotationNode
    let index: Int
    let children: [AnnotationNode]
    let childValues: [NodeValue]
}

@main
@MainActor
struct AnnotationTagDeleteControls {
    private static var checks: [Check] = []
    private static var observations: [[String: String]] = []
    private static var setupErrors: [String] = []

    private static func check(_ group: String, _ name: String, _ value: Bool, _ detail: String = "") {
        checks.append(.init(name: group + ": " + name, passed: value, detail: detail))
    }

    private static func annotation(_ id: Int64, tags: [String], book: Int = 71,
                                   createdAt: Int64 = 1_700_000_123,
                                   context: String = "מקור מקורי بسم الله 😀") -> Annotation {
        Annotation(id: id, bkId: book, contentId: 811,
                   range: NSRange(location: 7, length: 13),
                   rangeDiacritics: NSRange(location: 9, length: 17),
                   colorHex: "#FFE900", type: .highlight, note: "הערה \(id)",
                   createdAt: createdAt, context: context,
                   page: 12, part: 2, pageArb: "١٢", partArb: "٢", tags: tags,
                   ckRecordId: String(format: "00000000-0000-4000-8000-%012lld", id),
                   lastModified: 1_700_000_125,
                   backendLocator: TextLocator(backend: .otzaria, workKey: "book:\(book)",
                                               position: .legacyLine(11)))
    }

    private static func reset(_ fixture: [Annotation], mode: AnnotationGroupingMode,
                              field: AnnotationSortField, ascending: Bool,
                              builder: AnnotationTreeBuilder, recorder: Recorder) -> AnnotationNode {
        AnnotationStore.shared.fixture(fixture)
        builder.updateGroupingMode(mode)
        builder.updateSorting(field: field, isAscending: ascending)
        AnnotationStore.shared.events.send(.treeInvalidated)
        // Original synchronous accessor drains the original queue.
        let root = builder.currentRootNode()!
        recorder.clear()
        return root
    }

    private static func identities(_ values: [AnnotationNode]) -> [ObjectIdentifier] {
        values.map(ObjectIdentifier.init)
    }

    private static func parentKey(_ node: AnnotationNode?) -> String {
        node.map { String(describing: ObjectIdentifier($0)) } ?? "<root>"
    }

    private static func runTagCase(
        _ name: String, fixture: [Annotation], targetID: Int64 = 101,
        expectedMemberships: Int, nilPayload: Bool = false,
        mode: AnnotationGroupingMode = .tag, field: AnnotationSortField = .context,
        ascending: Bool = true, builder: AnnotationTreeBuilder, recorder: Recorder
    ) {
        let root = reset(fixture, mode: mode, field: field, ascending: ascending,
                         builder: builder, recorder: recorder)
        let before = root.children.enumerated().map {
            ParentBefore(node: $0.element, index: $0.offset, children: $0.element.children,
                         childValues: $0.element.children.map(NodeValue.init))
        }
        let targeted = before.flatMap { p in p.children.filter { $0.annotation?.id == targetID } }
        let affected = before.filter { p in p.children.contains { $0.annotation?.id == targetID } }
        let emptied = affected.filter { $0.children.count == 1 }
        let expectedRemaining = before.filter { p in !emptied.contains { $0.node === p.node } }
        let payload = nilPayload ? nil : fixture.first { $0.id == targetID }
        let outline = RecordingOutlineView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
        if outline.window != nil { setupErrors.append(name + ": unexpected attached window") }
        if NSApp?.isActive == true { setupErrors.append(name + ": unexpected foreground application") }

        check(name, "original producer membership count", targeted.count == expectedMemberships,
              "actual \(targeted.count), expected \(expectedMemberships)")
        AnnotationStore.shared.fixture(fixture.filter { $0.id != targetID })
        AnnotationStore.shared.events.send(.deleted(id: targetID, annotation: payload))
        let after = builder.currentRootNode()!
        let published = recorder.snapshot()
        let nonnil = published.compactMap { $0 }
        check(name, "one original deletion event", published.count == 1 && nonnil.count == 1)
        guard let diff = nonnil.first, let tags = diff.tagDiff else {
            observations.append(["scenario": name, "failure": "original tag diff missing"])
            return
        }
        check(name, "event kind identity and payload preserved",
              diff.changeType == .deleted && diff.annotationId == targetID && diff.annotation == payload)
        check(name, "original root identity retained", after === root)
        check(name, "removed annotation identities exact",
              tags.removed.count == targeted.count &&
              Set(tags.removed.map { ObjectIdentifier($0.annotationNode) }) == Set(identities(targeted)))
        check(name, "removed parent identities exact",
              Set(tags.removed.map { ObjectIdentifier($0.tagNode) }) ==
              Set(affected.map { ObjectIdentifier($0.node) }))
        check(name, "empty-parent flags exact", tags.removed.allSatisfy { entry in
            guard let old = before.first(where: { $0.node === entry.tagNode }) else { return false }
            return entry.tagNodeBecomesEmpty == (old.children.count == 1)
        })
        let originalIndicesMatch = tags.removed.allSatisfy { entry in
            guard let old = before.first(where: { $0.node === entry.tagNode }),
                  let childIndex = old.children.firstIndex(where: { $0 === entry.annotationNode })
            else { return false }
            let expected = entry.tagNodeBecomesEmpty ? old.index : childIndex
            return entry.oldIndex == expected
        }
        check(name, "all removal indices use pre-delete positions", originalIndicesMatch,
              "received \(tags.removed.map(\.oldIndex)), expected root \(emptied.map(\.index))")
        check(name, "remaining root order exact",
              identities(after.children) == expectedRemaining.map { ObjectIdentifier($0.node) })
        check(name, "retained child order and identity exact", before.allSatisfy { old in
            identities(old.node.children) == identities(old.children.filter { $0.annotation?.id != targetID })
        })
        check(name, "unrelated original node values retained", before.allSatisfy { old in
            zip(old.children, old.childValues).allSatisfy { node, value in
                node.annotation?.id == targetID || NodeValue(node) == value
            }
        })
        check(name, "no added or updated entries", tags.added.isEmpty && tags.updated.isEmpty)

        OriginalRemovalConsumer().apply(tags.removed, to: outline)
        var expectedCalls: [String: IndexSet] = [:]
        for old in affected {
            if old.children.count == 1 {
                expectedCalls["<root>", default: IndexSet()].insert(old.index)
            } else if let childIndex = old.children.firstIndex(where: { $0.annotation?.id == targetID }) {
                expectedCalls[parentKey(old.node), default: IndexSet()].insert(childIndex)
            }
        }
        let calls = outline.recordedCalls
        let actualKeys = calls.map { parentKey($0.parent as? AnnotationNode) }
        check(name, "consumer calls once per affected parent",
              calls.count == expectedCalls.count && Set(actualKeys) == Set(expectedCalls.keys))
        check(name, "consumer IndexSets equal original positions", calls.allSatisfy { call in
            expectedCalls[parentKey(call.parent as? AnnotationNode)] == call.indexes
        })
        check(name, "consumer original animation option retained",
              calls.allSatisfy { $0.animation == .slideUp })

        // Independent standard Foundation array operation over captured old
        // identities. This is not an NSOutlineView rendering implementation.
        let oldIDs = before.map { String(describing: ObjectIdentifier($0.node)) }
        let projected = NSMutableArray(array: oldIDs)
        let rootCalls = calls.filter { $0.parent == nil }
        let validRootCalls = rootCalls.count <= 1 && rootCalls.allSatisfy {
            $0.indexes.allSatisfy { 0 <= $0 && $0 < oldIDs.count }
        }
        if validRootCalls, let rootCall = rootCalls.first {
            projected.removeObjects(at: rootCall.indexes)
        }
        let expectedIDs = expectedRemaining.map { String(describing: ObjectIdentifier($0.node)) }
        check(name, "Foundation consumer projection matches remaining model",
              validRootCalls && (projected as? [String]) == expectedIDs)
        check(name, "consumer does not mutate source nodes",
              identities(after.children) == expectedRemaining.map { ObjectIdentifier($0.node) } &&
              before.allSatisfy { old in
                  identities(old.node.children) == identities(old.children.filter { $0.annotation?.id != targetID })
              })

        observations.append([
            "scenario": name,
            "originalRootTitles": before.map { "\($0.node.kind)|\($0.node.title)" }.joined(separator: ";"),
            "expectedRootIndices": emptied.map { String($0.index) }.joined(separator: ","),
            "actualRootIndices": tags.removed.filter(\.tagNodeBecomesEmpty).map { String($0.oldIndex) }.joined(separator: ","),
            "consumerRootIndices": rootCalls.flatMap { Array($0.indexes) }.map(String.init).joined(separator: ","),
            "originalConsumerBoundary": "NSOutlineView.removeItems override records call without invoking super; no visual update"
        ])

        recorder.clear()
        let remainingIDs = identities(after.children)
        AnnotationStore.shared.events.send(.deleted(id: targetID, annotation: nil))
        _ = builder.currentRootNode()
        let repeated = recorder.snapshot()
        let repeatDiff = repeated.compactMap { $0 }.first
        check(name, "repeated absent deletion preserves original event",
              repeated.count == 1 && repeatDiff?.changeType == .deleted &&
              repeatDiff?.annotationId == targetID && repeatDiff?.annotation == nil)
        check(name, "repeated deletion emits empty diff and preserves roots",
              repeatDiff?.tagDiff?.removed.isEmpty == true &&
              repeatDiff?.tagDiff?.added.isEmpty == true &&
              repeatDiff?.tagDiff?.updated.isEmpty == true && identities(after.children) == remainingIDs)
        outline.recordedCalls.removeAll()
        if let repeatedTags = repeatDiff?.tagDiff {
            OriginalRemovalConsumer().apply(repeatedTags.removed, to: outline)
        }
        check(name, "repeated deletion produces no consumer removal", outline.recordedCalls.isEmpty)
    }

    private static func bookControl(builder: AnnotationTreeBuilder, recorder: Recorder) {
        let name = "book grouping preserved"
        let target = annotation(101, tags: ["alpha", "beta"])
        let other = annotation(202, tags: [], book: 72)
        let root = reset([target, other], mode: .book, field: .context, ascending: true,
                         builder: builder, recorder: recorder)
        let oldOther = root.children.flatMap(\.children).first { $0.annotation?.id == 202 }!
        let oldOtherValue = NodeValue(oldOther)
        check(name, "original book producer has one target",
              root.children.flatMap(\.children).filter { $0.annotation?.id == 101 }.count == 1)
        AnnotationStore.shared.fixture([other])
        AnnotationStore.shared.events.send(.deleted(id: 101, annotation: target))
        let after = builder.currentRootNode()!
        let events = recorder.snapshot()
        let diff = events.compactMap { $0 }.first
        check(name, "original deleted event retained",
              events.count == 1 && diff?.changeType == .deleted && diff?.annotationId == 101)
        check(name, "book event keeps its original non-tag shape", diff?.tagDiff == nil)
        check(name, "target absent from original book tree",
              !after.children.flatMap(\.children).contains { $0.annotation?.id == 101 })
        check(name, "unrelated book node identity and payload retained",
              after.children.flatMap(\.children).contains { $0 === oldOther } &&
              NodeValue(oldOther) == oldOtherValue)
        check(name, "surviving book identity retained",
              after === root && after.children.count == 1 && after.children.first?.bookId == 72)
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

        let untitled = String(localized: .Annotation.untagged)
        let pair = annotation(101, tags: ["alpha", "beta"])
        runTagCase("adjacent two emptied roots", fixture: [pair], expectedMemberships: 2,
                   builder: builder, recorder: recorder)
        runTagCase("three emptied roots", fixture: [annotation(101, tags: ["alpha", "beta", "gamma"])],
                   expectedMemberships: 3, builder: builder, recorder: recorder)
        let separated = [annotation(101, tags: ["alpha", "gamma", "omega"]),
                         annotation(202, tags: ["beta", "delta", "zulu"], book: 72)]
        runTagCase("nonadjacent emptied roots", fixture: separated, expectedMemberships: 3,
                   builder: builder, recorder: recorder)
        runTagCase("mixed root and child removals",
                   fixture: [annotation(101, tags: ["alpha", "beta", "gamma"]),
                             annotation(202, tags: ["beta"], book: 72, context: "A neighbor")],
                   expectedMemberships: 3, builder: builder, recorder: recorder)
        runTagCase("only child removals",
                   fixture: [pair, annotation(202, tags: ["alpha", "beta"], book: 72, context: "A neighbor")],
                   expectedMemberships: 2, builder: builder, recorder: recorder)
        runTagCase("one empty root amid retained roots",
                   fixture: [annotation(101, tags: ["beta"]), annotation(202, tags: ["alpha", "gamma"], book: 72)],
                   expectedMemberships: 1, builder: builder, recorder: recorder)
        runTagCase("original sanitizer deduplicates tags",
                   fixture: [annotation(101, tags: ["alpha", " alpha ", "beta", "beta"])],
                   expectedMemberships: 2, builder: builder, recorder: recorder)
        runTagCase("deleted event without annotation payload", fixture: [pair], expectedMemberships: 2,
                   nilPayload: true, builder: builder, recorder: recorder)
        runTagCase("absent annotation id", fixture: [pair], targetID: 9999, expectedMemberships: 0,
                   builder: builder, recorder: recorder)
        runTagCase("true tag named Untagged retained separately",
                   fixture: [annotation(101, tags: [untitled, "alpha"]), annotation(202, tags: [], book: 72)],
                   expectedMemberships: 2, builder: builder, recorder: recorder)
        runTagCase("untagged parent removal",
                   fixture: [annotation(101, tags: []), annotation(202, tags: [untitled, "beta"], book: 72)],
                   expectedMemberships: 1, builder: builder, recorder: recorder)
        runTagCase("descending root order", fixture: separated, expectedMemberships: 3,
                   ascending: false, builder: builder, recorder: recorder)
        runTagCase("createdAt sorting keeps original indices", fixture: separated, expectedMemberships: 3,
                   field: .createdAt, ascending: false, builder: builder, recorder: recorder)
        runTagCase("timeline empty bucket", fixture: [pair], expectedMemberships: 1,
                   mode: .timeline, builder: builder, recorder: recorder)
        runTagCase("timeline retained sibling",
                   fixture: [pair, annotation(202, tags: [], book: 72)], expectedMemberships: 1,
                   mode: .timeline, builder: builder, recorder: recorder)
        bookControl(builder: builder, recorder: recorder)

        let passed = checks.filter(\.passed).count
        let failed = checks.count - passed
        let result: [String: Any] = [
            "cases": checks.map { ["name": $0.name, "passed": $0.passed, "detail": $0.detail] as [String: Any] },
            "passed": passed, "failed": failed,
            "observations": observations, "setupErrors": setupErrors,
            "scope": "Whole original builder and queue, exact original consumer body; memory-only read/event ports and NSOutlineView API recorder. No DB, rendered UI, App or SDK acceptance."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("CHECKS \(checks.count) PASS \(passed) FAIL \(failed) SETUP \(setupErrors.count)")
        if checks.count != 306 || failed > 0 || !setupErrors.isEmpty { exit(1) }
    }
}
