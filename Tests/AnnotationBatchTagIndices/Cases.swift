import Cocoa
import Combine

private struct Check {
    let name: String
    let passed: Bool
    let detail: String
}
private struct GroupKey: Hashable {
    let kind: String
    let title: String
}
private struct ExpectedGroup {
    let key: GroupKey
    let ids: [Int64]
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
        lock.lock(); values.append(value); lock.unlock()
    }
    func clear() {
        lock.lock(); values.removeAll(); lock.unlock()
    }
    // The original builder publishes from its original serial queue.
    // Construct the sink outside MainActor; no actor-isolated callback double.
    func subscribe(to builder: AnnotationTreeBuilder) -> AnyCancellable {
        builder.diffPublisher.sink { [self] in record($0) }
    }
    func snapshot() -> [AnnotationTreeDiff?] {
        lock.lock(); defer { lock.unlock() }; return values
    }
}
@MainActor
private struct BeforeParent {
    let node: AnnotationNode
    let key: GroupKey
    let index: Int
    let children: [AnnotationNode]
    let values: [NodeValue]
}

@main @MainActor
struct AnnotationBatchTagControls {
    private static var checks: [Check] = []
    private static var setupChecks: [Check] = []
    private static var observations: [[String: Any]] = []
    private static var setupErrors: [String] = []
    private static var untitled: String { String(localized: .Annotation.untagged) }

    private static func check(_ group: String, _ name: String, _ value: Bool, _ detail: String = "") {
        checks.append(.init(name: group + ": " + name, passed: value, detail: detail))
    }
    private static func setup(_ name: String, _ value: Bool) {
        setupChecks.append(.init(name: name, passed: value, detail: "Declared component boundary"))
        if !value { setupErrors.append(name) }
    }
    private static func key(_ node: AnnotationNode) -> GroupKey {
        GroupKey(kind: String(describing: node.kind), title: node.title)
    }
    private static func g(_ tag: String, _ ids: [Int64]) -> ExpectedGroup {
        .init(key: .init(kind: "tag", title: tag), ids: ids)
    }
    private static func u(_ ids: [Int64]) -> ExpectedGroup {
        .init(key: .init(kind: "untagged", title: untitled), ids: ids)
    }
    private static func annotation(_ id: Int64, _ tags: [String]) -> Annotation {
        Annotation(id: id, bkId: 71, contentId: 811,
                   range: NSRange(location: 7, length: 13),
                   rangeDiacritics: NSRange(location: 9, length: 17),
                   colorHex: "#FFE900", type: .highlight, note: "Note \(id) הערה",
                   createdAt: 1_700_000_123, context: "Context \(id) מקור بسم الله 😀",
                   page: 12, part: 2, pageArb: "١٢", partArb: "٢", tags: tags,
                   ckRecordId: String(format: "00000000-0000-4000-8000-%012lld", id),
                   lastModified: 1_700_000_125,
                   backendLocator: TextLocator(backend: .otzaria, workKey: "book:71",
                                               position: .legacyLine(11)))
    }
    private static func changed(_ ann: Annotation, tags: [String], noteEdit: Bool = false) -> Annotation {
        var value = ann
        value.tags = tags
        value.lastModified = 1_700_000_999
        if noteEdit {
            value.note = "Updated \(ann.id!) הערה"
            value.colorHex = "#00FF00"
            value.type = .underline
        }
        return value
    }
    private static func identities(_ nodes: [AnnotationNode]) -> [ObjectIdentifier] {
        nodes.map(ObjectIdentifier.init)
    }
    private static func reset(_ fixture: [Annotation], _ builder: AnnotationTreeBuilder,
                              _ recorder: Recorder) -> AnnotationNode {
        AnnotationStore.shared.fixture(fixture)
        builder.updateGroupingMode(.tag)
        builder.updateSorting(field: .context, isAscending: true)
        AnnotationStore.shared.events.send(.treeInvalidated)
        let root = builder.currentRootNode()!
        recorder.clear()
        return root
    }
    private static func snapshot(_ root: AnnotationNode) -> [BeforeParent] {
        root.children.enumerated().map {
            .init(node: $0.element, key: key($0.element), index: $0.offset,
                  children: $0.element.children, values: $0.element.children.map(NodeValue.init))
        }
    }
    private static func outline(_ name: String, _ before: [BeforeParent],
                                collapsed: Set<String> = []) -> RecordingOutlineView {
        let view = RecordingOutlineView(frame: NSRect(x: 0, y: 0, width: 400, height: 240))
        view.addTableColumn(NSTableColumn(identifier: .init("source")))
        view.addTableColumn(NSTableColumn(identifier: .init("metadata")))
        var visible: [AnnotationNode] = []
        for parent in before {
            visible.append(parent.node)
            if !collapsed.contains(parent.key.title) {
                view.fixtureExpanded.insert(ObjectIdentifier(parent.node))
                visible.append(contentsOf: parent.children)
            }
        }
        view.fixtureRows = Dictionary(uniqueKeysWithValues: visible.enumerated().map { (ObjectIdentifier($0.element), $0.offset) })
        view.calls.removeAll()
        setup(name + ": unattached outline", view.window == nil)
        setup(name + ": actual two columns", view.numberOfColumns == 2)
        return view
    }
    private static func runCase(_ name: String, fixture: [Annotation],
                                updates: [(Int64, [String])], single: Bool = false,
                                noteEdit: Bool = false, expected: [ExpectedGroup],
                                collapsed: Set<String> = [],
                                builder: AnnotationTreeBuilder, recorder: Recorder) {
        let root = reset(fixture, builder, recorder)
        let before = snapshot(root)
        let changedValues = updates.map { id, tags in
            changed(fixture.first { $0.id == id }!, tags: tags, noteEdit: noteEdit)
        }
        let updatesByID = Dictionary(uniqueKeysWithValues: changedValues.map { ($0.id!, $0) })
        let fixtureByID = Dictionary(uniqueKeysWithValues: fixture.map { ($0.id!, $0) })
        let wanted = Dictionary(uniqueKeysWithValues: expected.map { ($0.key, $0.ids) })
        let beforeByKey = Dictionary(uniqueKeysWithValues: before.map { ($0.key, $0) })
        let view = outline(name, before, collapsed: collapsed)
        let consumer = OriginalBatchConsumer(outlineView: view, treeBuilder: builder)
        if single {
            precondition(changedValues.count == 1)
            AnnotationStore.shared.events.send(.updated(changedValues[0]))
        } else {
            AnnotationStore.shared.events.send(.batchUpdated(changedValues))
        }
        let after = builder.currentRootNode()!
        let events = recorder.snapshot()
        guard events.count == 1, let event = events.first!, let diff = event.tagDiff else {
            setupErrors.append(name + ": original event/tag diff absent")
            return
        }
        let afterByKey = Dictionary(uniqueKeysWithValues: after.children.map { (key($0), $0) })
        let updatedIDs = Set(updatesByID.keys)
        var removedExpected: [(parent: BeforeParent, child: AnnotationNode, childIndex: Int, rootRemoved: Bool)] = []
        var updatedExpected: [AnnotationNode] = []
        for parent in before {
            let retainedIDs = Set(wanted[parent.key] ?? [])
            let wholeParentGone = wanted[parent.key] == nil
            for (index, child) in parent.children.enumerated() {
                let id = child.annotation!.id!
                if !retainedIDs.contains(id) {
                    // The original immediate-removal helper emits child entries
                    // first and a single root entry for the last remaining child.
                    removedExpected.append((parent, child, index, wholeParentGone && index == 0))
                } else if updatedIDs.contains(id) {
                    updatedExpected.append(child)
                }
            }
        }
        let removedByNode = Dictionary(uniqueKeysWithValues: removedExpected.map { (ObjectIdentifier($0.child), $0) })
        var addedExpected: [(node: AnnotationNode, parent: AnnotationNode, isNew: Bool)] = []
        for group in expected {
            guard let parent = afterByKey[group.key] else { continue }
            let oldIDs = Set(beforeByKey[group.key]?.children.compactMap { $0.annotation?.id } ?? [])
            let newIDs = group.ids.filter { !oldIDs.contains($0) }
            let firstID = changedValues.first { newIDs.contains($0.id!) }?.id
            for child in parent.children where newIDs.contains(child.annotation!.id!) {
                addedExpected.append((child, parent, beforeByKey[group.key] == nil && child.annotation?.id == firstID))
            }
        }
        let expectedRepID = changedValues.count == 1 ? changedValues.first?.id : nil
        check(name, "original update envelope", event.changeType == .updated && event.annotation == changedValues.first && event.annotationId == expectedRepID)
        check(name, "final root order", after.children.map(key) == expected.map(\.key),
              "actual=" + after.children.map { key($0).kind + "/" + $0.title }.joined(separator: ","))
        check(name, "final children values and titles", expected.allSatisfy { group in
            guard let parent = afterByKey[group.key],
                  parent.children.compactMap({ $0.annotation?.id }) == group.ids else { return false }
            return parent.children.allSatisfy { child in
                guard let id = child.annotation?.id, let value = updatesByID[id] ?? fixtureByID[id] else { return false }
                return child.annotation == value && child.title == (value.note ?? value.context)
            }
        })
        check(name, "surviving parent identity", before.allSatisfy { parent in
            wanted[parent.key] == nil || afterByKey[parent.key] === parent.node
        })
        check(name, "surviving child identity", before.allSatisfy { parent in
            let ids = Set(wanted[parent.key] ?? [])
            return parent.children.filter { ids.contains($0.annotation!.id!) }.allSatisfy { child in
                afterByKey[parent.key]?.children.contains { $0 === child } == true
            }
        })
        check(name, "unaffected values preserved", before.allSatisfy { parent in
            zip(parent.children, parent.values).allSatisfy { child, value in
                updatedIDs.contains(child.annotation!.id!) || NodeValue(child) == value
            }
        })
        check(name, "removed exact membership", Set(diff.removed.map { ObjectIdentifier($0.annotationNode) }) == Set(removedByNode.keys) && diff.removed.count == removedExpected.count)
        check(name, "removed original indices and parent flags", diff.removed.allSatisfy { entry in
            guard let e = removedByNode[ObjectIdentifier(entry.annotationNode)] else { return false }
            let oldIndex = e.rootRemoved ? e.parent.index : e.childIndex
            return entry.tagNode === e.parent.node && entry.tagNodeBecomesEmpty == e.rootRemoved && entry.oldIndex == oldIndex
        }, "actualRootIndices=" + String(describing: diff.removed.filter(\.tagNodeBecomesEmpty).map(\.oldIndex)))
        check(name, "inner child removal order", before.allSatisfy { parent in
            let expectedNodes = parent.children.reversed().filter { removedByNode[ObjectIdentifier($0)] != nil }
            return identities(diff.removed.filter { $0.tagNode === parent.node }.map(\.annotationNode)) == identities(Array(expectedNodes))
        })
        check(name, "retained updated identities and metadata", Set(identities(diff.updated)) == Set(identities(updatedExpected)) && diff.updated.count == updatedExpected.count && diff.updated.allSatisfy {
            guard let id = $0.annotation?.id, let value = updatesByID[id] else { return false }
            return $0.annotation == value && $0.title == (value.note ?? value.context)
        })
        check(name, "added identities and creation flags", diff.added.count == addedExpected.count && addedExpected.allSatisfy { e in
            diff.added.filter { $0.annotationNode === e.node && $0.tagNode === e.parent && $0.tagNodeIsNew == e.isNew }.count == 1
        })
        let modelBeforeConsumer = snapshot(after)
        let modelIDs = identities(after.children) + after.children.flatMap { identities($0.children) }
        consumer.apply(diff)
        let calls = view.calls
        let ranks = ["begin": 0, "reloadRows": 1, "remove": 2, "insert": 3, "reloadItem": 3, "end": 4]
        let phases = calls.compactMap { ranks[$0.kind] }
        check(name, "consumer phase order and balance", calls.first?.kind == "begin" && calls.last?.kind == "end" && calls.filter { $0.kind == "begin" }.count == 1 && calls.filter { $0.kind == "end" }.count == 1 && phases.count == calls.count && zip(phases, phases.dropFirst()).allSatisfy { $0 <= $1 })
        let rowCalls = calls.filter { $0.kind == "reloadRows" }
        let expectedRows = updatedExpected.compactMap { view.fixtureRows[ObjectIdentifier($0)] }
        check(name, "consumer visible updated row reloads", Set(rowCalls.flatMap { Array($0.indexes) }) == Set(expectedRows) && rowCalls.count == expectedRows.count && rowCalls.allSatisfy { $0.indexes.count == 1 && $0.columns == IndexSet(integersIn: 0..<2) })
        let removedRoots = IndexSet(before.filter { wanted[$0.key] == nil }.map(\.index))
        let rootCalls = calls.filter { $0.kind == "remove" && $0.parent == nil }
        let actualRootIndices = rootCalls.reduce(into: IndexSet()) { $0.formUnion($1.indexes) }
        check(name, "consumer pre-update root IndexSet", actualRootIndices == removedRoots && rootCalls.count == (removedRoots.isEmpty ? 0 : 1),
              "expected=" + String(describing: Array(removedRoots)) + " actual=" + String(describing: Array(actualRootIndices)))
        var expectedChildRemovals: [ObjectIdentifier: IndexSet] = [:]
        for e in removedExpected where !e.rootRemoved { expectedChildRemovals[ObjectIdentifier(e.parent.node), default: []].insert(e.childIndex) }
        var actualChildRemovals: [ObjectIdentifier: IndexSet] = [:]
        let childCalls = calls.filter { $0.kind == "remove" && $0.parent != nil }
        for call in childCalls { actualChildRemovals[ObjectIdentifier(call.parent!), default: []].formUnion(call.indexes) }
        check(name, "consumer original child removal groups", actualChildRemovals == expectedChildRemovals && childCalls.count == expectedChildRemovals.count)
        let expectedNewRoots = IndexSet(expected.enumerated().filter { beforeByKey[$0.element.key] == nil }.map(\.offset))
        let insertedRootCalls = calls.filter { $0.kind == "insert" && $0.parent == nil }
        let insertedRootIndices = insertedRootCalls.reduce(into: IndexSet()) { $0.formUnion($1.indexes) }
        var expectedChildInsertions: [ObjectIdentifier: IndexSet] = [:]
        var expectedReloadCounts: [ObjectIdentifier: Int] = [:]
        for e in addedExpected where !e.isNew {
            if view.fixtureExpanded.contains(ObjectIdentifier(e.parent)) {
                let index = e.parent.children.firstIndex { $0 === e.node }!
                expectedChildInsertions[ObjectIdentifier(e.parent), default: []].insert(index)
            } else { expectedReloadCounts[ObjectIdentifier(e.parent), default: 0] += 1 }
        }
        var actualChildInsertions: [ObjectIdentifier: IndexSet] = [:]
        let childInsertCalls = calls.filter { $0.kind == "insert" && $0.parent != nil }
        for call in childInsertCalls { actualChildInsertions[ObjectIdentifier(call.parent!), default: []].formUnion(call.indexes) }
        var actualReloadCounts: [ObjectIdentifier: Int] = [:]
        for call in calls where call.kind == "reloadItem" { actualReloadCounts[ObjectIdentifier(call.parent!), default: 0] += 1 }
        check(name, "consumer original addition and collapsed routes", insertedRootIndices == expectedNewRoots && insertedRootCalls.count == expectedNewRoots.count && insertedRootCalls.allSatisfy { $0.indexes.count == 1 } && actualChildInsertions == expectedChildInsertions && childInsertCalls.count == expectedChildInsertions.values.reduce(0, { $0 + $1.count }) && actualReloadCounts == expectedReloadCounts)
        check(name, "consumer original animation options", calls.filter { $0.kind == "remove" }.allSatisfy { $0.animation == .slideUp } && calls.filter { $0.kind == "insert" }.allSatisfy { $0.animation == .slideDown })
        let projected = NSMutableArray(array: before.map(\.node))
        var projectionValid = actualRootIndices.allSatisfy { $0 >= 0 && $0 < projected.count }
        if projectionValid {
            projected.removeObjects(at: actualRootIndices)
            for index in insertedRootIndices {
                if index < after.children.count && index <= projected.count { projected.insert(after.children[index], at: index) }
                else { projectionValid = false }
            }
        }
        let projectedNodes = projected.compactMap { $0 as? AnnotationNode }
        check(name, "independent pre-update root projection", projectionValid && identities(projectedNodes) == identities(after.children),
              "before=" + String(before.count) + " projected=" + String(projected.count) + " after=" + String(after.children.count))
        check(name, "removed payloads retain original values", removedExpected.allSatisfy { e in NodeValue(e.child) == e.parent.values[e.childIndex] })
        check(name, "consumer leaves model unchanged", modelIDs == identities(after.children) + after.children.flatMap { identities($0.children) } && zip(modelBeforeConsumer, after.children).allSatisfy { old, now in old.values == now.children.map(NodeValue.init) })
        observations.append(["case": name, "event": single ? "updated" : "batchUpdated",
                             "rootIndices": diff.removed.filter(\.tagNodeBecomesEmpty).map(\.oldIndex),
                             "expectedRootIndices": Array(removedRoots), "actualConsumerRootIndices": Array(actualRootIndices),
                             "removed": diff.removed.count, "updated": diff.updated.count, "added": diff.added.count,
                             "calls": calls.map(\.kind)])
    }

    private static func extraControls(_ builder: AnnotationTreeBuilder, _ recorder: Recorder) {
        let root = reset([annotation(101, ["alpha"])], builder, recorder)
        let view = outline("nil diff", snapshot(root))
        let consumer = OriginalBatchConsumer(outlineView: view, treeBuilder: builder)
        consumer.apply(nil)
        check("nil diff", "original full reload", view.calls.map(\.kind) == ["reloadAll"])

        let many = (1...101).map { annotation(Int64($0), ["alpha"]) }
        let bigRoot = reset(many, builder, recorder)
        let bigView = outline("large batch", snapshot(bigRoot))
        let changedMany = many.map { changed($0, tags: ["alpha", "beta"]) }
        AnnotationStore.shared.events.send(.batchUpdated(changedMany))
        let after = builder.currentRootNode()!
        let event = recorder.snapshot().first!
        let diff = event!.tagDiff!
        check("large batch", "actual original diff exceeds threshold", diff.updated.count == 101 && diff.added.count == 101 && diff.removed.isEmpty)
        OriginalBatchConsumer(outlineView: bigView, treeBuilder: builder).apply(diff)
        check("large batch", "original full reload above threshold", bigView.calls.map(\.kind) == ["reloadAll"] && after.children.count == 2)

        let emptyRoot = reset([annotation(101, ["alpha"])], builder, recorder)
        let oldIDs = identities(emptyRoot.children) + emptyRoot.children.flatMap { identities($0.children) }
        AnnotationStore.shared.events.send(.batchUpdated([]))
        let same = builder.currentRootNode()!
        check("empty batch", "original no-op", recorder.snapshot().isEmpty && oldIDs == identities(same.children) + same.children.flatMap { identities($0.children) })

        var nilID = annotation(101, ["alpha"]); nilID.id = nil
        recorder.clear()
        AnnotationStore.shared.events.send(.updated(nilID))
        let rebuilt = builder.currentRootNode()!
        let values = recorder.snapshot()
        check("nil ID single update", "original rebuild and nil diff", values.count == 1 && values[0] == nil && rebuilt.children.flatMap(\.children).compactMap { $0.annotation?.id } == [101])
    }

    static func main() throws {
        let application = NSApplication.shared
        _ = application.setActivationPolicy(.prohibited)
        setup("process initially inactive", !application.isActive)
        setup("process initially no windows", application.windows.isEmpty)
        let defaults = UserDefaults.standard
        let saved = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        var isolated = saved
        isolated["selectedAnnGroupingMode"] = AnnotationGroupingMode.tag.rawValue
        isolated["selectedAnnSortField"] = AnnotationSortField.context.rawValue
        isolated["selectedAnnAscending"] = true
        isolated["hideMissingBookAnnotations"] = false
        defaults.setVolatileDomain(isolated, forName: UserDefaults.argumentDomain)
        defer { defaults.setVolatileDomain(saved, forName: UserDefaults.argumentDomain) }
        let builder = AnnotationTreeBuilder.shared
        let recorder = Recorder()
        let subscription = recorder.subscribe(to: builder)
        defer { subscription.cancel() }

        func run(_ name: String, _ fixture: [Annotation], _ updates: [(Int64, [String])],
                 _ expected: [ExpectedGroup], single: Bool = false,
                 noteEdit: Bool = false, collapsed: Set<String> = []) {
            runCase(name, fixture: fixture, updates: updates, single: single,
                    noteEdit: noteEdit, expected: expected, collapsed: collapsed,
                    builder: builder, recorder: recorder)
        }
        run("single two tag roots", [annotation(101, ["alpha", "beta"])], [(101, [])], [u([101])], single: true)
        run("batch singleton two roots", [annotation(101, ["alpha", "beta"])], [(101, [])], [u([101])])
        run("batch multiple children emptied", [annotation(101, ["alpha", "beta"]), annotation(202, ["alpha", "beta"])], [(101, []), (202, [])], [u([101, 202])])
        run("adjacent emptied roots", [annotation(101, ["alpha", "beta"]), annotation(202, ["gamma"])], [(101, [])], [g("gamma", [202]), u([101])])
        run("nonadjacent emptied roots", [annotation(101, ["alpha", "gamma"]), annotation(202, ["beta"])], [(101, [])], [g("beta", [202]), u([101])])
        run("mixed retained updates and additions", [annotation(101, ["alpha", "beta"]), annotation(202, ["alpha", "delta"]), annotation(303, ["gamma"])], [(101, ["gamma", "epsilon"]), (202, ["alpha", "delta", "epsilon"])], [g("alpha", [202]), g("delta", [202]), g("epsilon", [101, 202]), g("gamma", [101, 303])])
        run("existing expanded destination", [annotation(101, ["alpha", "beta"]), annotation(202, ["gamma"])], [(101, ["gamma"])], [g("gamma", [101, 202])])
        run("existing collapsed destination", [annotation(101, ["alpha", "beta"]), annotation(202, ["gamma"])], [(101, ["gamma"])], [g("gamma", [101, 202])], collapsed: ["gamma"])
        run("new and existing destinations", [annotation(101, ["beta", "delta"]), annotation(202, ["gamma"])], [(101, ["alpha", "gamma", "zeta"])], [g("alpha", [101]), g("gamma", [101, 202]), g("zeta", [101])])
        run("untagged to tags", [annotation(101, []), annotation(202, ["beta"])], [(101, ["alpha", "beta"])], [g("alpha", [101]), g("beta", [101, 202])])
        run("metadata only single update", [annotation(101, ["alpha", "beta"])], [(101, ["alpha", "beta"])], [g("alpha", [101]), g("beta", [101])], single: true, noteEdit: true)
        run("partial multi-child removals", [annotation(101, ["alpha", "beta"]), annotation(202, ["alpha", "beta"]), annotation(303, ["alpha"])], [(101, ["beta"]), (202, ["beta"])], [g("alpha", [303]), g("beta", [101, 202])])
        run("original tag sanitizer", [annotation(101, ["alpha", "beta"]), annotation(202, ["gamma"])], [(101, [" gamma ", "gamma", "gamma"])], [g("gamma", [101, 202])])
        run("true tag named Untagged", [annotation(101, [untitled, "alpha"]), annotation(202, [])], [(101, [])], [u([101, 202])])
        extraControls(builder, recorder)

        setup("process remains inactive", !application.isActive)
        setup("process remains no windows", application.windows.isEmpty)
        let passed = checks.filter(\.passed).count
        let failed = checks.count - passed
        let result: [String: Any] = [
            "cases": checks.map { ["name": $0.name, "passed": $0.passed, "detail": $0.detail] as [String: Any] },
            "passed": passed, "failed": failed,
            "setupChecks": setupChecks.map { ["name": $0.name, "passed": $0.passed, "detail": $0.detail] as [String: Any] },
            "setupErrors": setupErrors, "observations": observations,
            "scope": "Whole original builder/Combine queue and full three-method consumer. Explicit memory read/event ports and NSOutlineView API recorder without super/window. No database/import, rendered UI, App, SDK or release acceptance."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("PRODUCT \(checks.count) PASS \(passed) FAIL \(failed) SETUP \(setupChecks.count)/\(setupErrors.count)")
        if checks.count != 285 || failed > 0 || !setupErrors.isEmpty { exit(1) }
    }
}
