import Foundation

@main @MainActor struct TOCLegacyRootControls {
    struct Check: Codable { let name: String; let passed: Bool }
    struct CaseResult: Codable {
        let name: String
        let checks: [Check]
        var passed: Bool { checks.allSatisfy(\.passed) }
    }
    struct Result: Codable {
        let caseCount: Int
        let passed: Int
        let failed: Int
        let assertions: Int
        let passedAssertions: Int
        let failedAssertions: Int
        let cases: [CaseResult]
        let qualification: String
    }
    struct Walk {
        var ids: [Int] = []
        var paths: [[Int]] = []
        var repeatedObject = false
        var seen = Set<ObjectIdentifier>()
    }
    static var cases: [CaseResult] = []

    static func treeWalk(_ roots: [TOCNode]) -> Walk {
        var output = Walk()
        func visit(_ node: TOCNode, path: [Int]) {
            guard output.seen.insert(ObjectIdentifier(node)).inserted else {
                output.repeatedObject = true
                return
            }
            let next = path + [node.id]
            output.ids.append(node.id)
            output.paths.append(next)
            for child in node.children { visit(child, path: next) }
        }
        for root in roots { visit(root, path: []) }
        return output
    }
    static func node(_ roots: [TOCNode], id: Int) -> TOCNode? {
        var stack = Array(roots.reversed())
        var seen = Set<ObjectIdentifier>()
        while let next = stack.popLast() {
            guard seen.insert(ObjectIdentifier(next)).inserted else { continue }
            if next.id == id { return next }
            stack.append(contentsOf: next.children.reversed())
        }
        return nil
    }
    static func ids(_ roots: [TOCNode]) -> [Int] { roots.map(\.id) }
    static func check(_ name: String, _ passed: Bool) -> Check { .init(name: name, passed: passed) }
    static func record(_ name: String, _ checks: [Check]) { cases.append(.init(name: name, checks: checks)) }

    static func main() async {
        let connection = BookConnection()
        // Every case owns a distinct synthetic key. No baseline failure can be
        // hidden by a previously cached candidate tree or another test's input.
        for key in 410_001...410_007 { BookConnection.invalidateTOC(for: key) }

        do {
            let roots = await connection.buildTOCTree(from: [
                TOC(bab: "Chapter 1", level: 1, sub: 2, id: 10)
            ], bookId: 410_001)
            let first = roots.first
            record("single_level_one_root", [
                check("returned roots include the sole legacy chapter", ids(roots) == [10]),
                check("root retains original model fields and real digit conversion", first?.bab == "Chapter ١" && first?.level == 1 && first?.sub == 2 && first?.entryId == 10 && first?.parentId == nil && first?.children.isEmpty == true),
                check("chapter is reachable exactly once from returned roots", treeWalk(roots).ids == [10] && !treeWalk(roots).repeatedObject)
            ])
        }

        do {
            let flat = [
                TOC(bab: "A", level: 1, sub: 0, id: 10),
                TOC(bab: "A1", level: 2, sub: 0, id: 11),
                TOC(bab: "A1a", level: 3, sub: 0, id: 12),
                TOC(bab: "A2", level: 2, sub: 0, id: 15),
                TOC(bab: "B", level: 1, sub: 0, id: 20),
                TOC(bab: "B1", level: 2, sub: 0, id: 21),
                TOC(bab: "B1a", level: 4, sub: 0, id: 22),
                TOC(bab: "C", level: 1, sub: 0, id: 30)
            ]
            let roots = await connection.buildTOCTree(from: flat, bookId: 410_002)
            let walk = treeWalk(roots)
            record("multiple_roots_and_original_nested_parent_selection", [
                check("all level1 roots retain source order", ids(roots) == [10, 20, 30]),
                check("first root retains both original children", node(roots, id: 10).map { ids($0.children) } == [11, 15]),
                check("third level is reachable through its real parent", node(roots, id: 11).map { ids($0.children) } == [12]),
                check("skipped level stays under the preceding heading of the current branch", node(roots, id: 20).map { ids($0.children) } == [21] && node(roots, id: 21).map { ids($0.children) } == [22]),
                check("all input nodes are reachable once", walk.ids.sorted() == flat.map(\.id).sorted() && !walk.repeatedObject),
                check("complete returned tree has the expected root-to-leaf paths", walk.paths == [[10], [10, 11], [10, 11, 12], [10, 15], [20], [20, 21], [20, 21, 22], [30]])
            ])
        }

        do {
            let roots = await connection.buildTOCTree(from: [
                TOC(bab: "orphanA", level: 2, sub: 0, id: 40),
                TOC(bab: "child", level: 3, sub: 0, id: 41),
                TOC(bab: "deep", level: 4, sub: 0, id: 42),
                TOC(bab: "orphanB", level: 2, sub: 0, id: 50),
                TOC(bab: "new branch child", level: 4, sub: 0, id: 51)
            ], bookId: 410_003)
            record("higher_level_orphans_preserve_original_behavior", [
                check("higher orphan roots are preserved without level1", ids(roots) == [40, 50]),
                check("higher hierarchy follows its current branch", treeWalk(roots).paths == [[40], [40, 41], [40, 41, 42], [50], [50, 51]]),
                check("higher orphan begins a new parent branch", node(roots, id: 50).map { ids($0.children) } == [51]),
                check("all orphan-tree objects are reachable once", treeWalk(roots).ids.sorted() == [40, 41, 42, 50, 51] && !treeWalk(roots).repeatedObject)
            ])
        }

        do {
            let roots = await connection.buildTOCTree(from: [
                TOC(bab: "explicit child", level: 1, sub: 0, id: 81, parentId: 800, entryId: 810),
                TOC(bab: "explicit root", level: 1, sub: 0, id: 80, entryId: 800),
                TOC(bab: "missing explicit parent", level: 4, sub: 0, id: 90, parentId: 999, entryId: 900)
            ], bookId: 410_004)
            let child = node(roots, id: 81)
            record("explicit_parent_authority_and_distinct_entry_ids", [
                check("explicit child is not added as a second level1 root", ids(roots) == [80, 90]),
                check("parent link resolves entryId rather than content id", node(roots, id: 80).map { ids($0.children) } == [81]),
                check("child keeps explicit model identity", child?.entryId == 810 && child?.parentId == 800 && child?.level == 1),
                check("missing explicit parent remains an orphan root", roots.last?.id == 90 && roots.last?.parentId == 999 && roots.last?.level == 4),
                check("explicit tree is reachable exactly once", treeWalk(roots).paths == [[80], [80, 81], [90]] && !treeWalk(roots).repeatedObject)
            ])
        }

        do {
            let first = await connection.buildTOCTree(from: [
                TOC(bab: "cached", level: 1, sub: 0, id: 100, entryId: 1000),
                TOC(bab: "child", level: 1, sub: 0, id: 101, parentId: 1000, entryId: 1010)
            ], bookId: 410_005)
            let replacement = [TOC(bab: "replacement", level: 2, sub: 0, id: 200)]
            let cached = await connection.buildTOCTree(from: replacement, bookId: 410_005)
            BookConnection.invalidateTOC(for: 410_005)
            let refreshed = await connection.buildTOCTree(from: replacement, bookId: 410_005)
            record("cache_identity_and_explicit_invalidation", [
                check("cache seed is the original explicit tree", ids(first) == [100] && treeWalk(first).ids == [100, 101]),
                check("same book keeps exact node objects before invalidation", ids(cached) == [100] && first.first != nil && first.first === cached.first),
                check("invalidation rebuilds the new original input", ids(refreshed) == [200] && refreshed.first != nil && refreshed.first !== first.first)
            ])
        }

        do {
            let coldEmpty = await connection.buildTOCTree(from: [], bookId: 410_006)
            let zeroOnly = await connection.buildTOCTree(from: [TOC(bab: "zero", level: 0, sub: 0, id: 300)], bookId: 410_006)
            BookConnection.invalidateTOC(for: 410_006)
            let mixed = await connection.buildTOCTree(from: [
                TOC(bab: "zero", level: 0, sub: 0, id: 300),
                TOC(bab: "higher orphan", level: 2, sub: 0, id: 302)
            ], bookId: 410_006)
            let emptyWhileCached = await connection.buildTOCTree(from: [], bookId: 410_006)
            let afterEmpty = await connection.buildTOCTree(from: [TOC(bab: "unused", level: 2, sub: 0, id: 400)], bookId: 410_006)
            record("zero_level_and_empty_input_policy_unchanged", [
                check("empty input stays empty", coldEmpty.isEmpty),
                check("level0-only policy is unchanged", zeroOnly.isEmpty),
                check("level0 is not invented as a parent for a higher orphan", ids(mixed) == [302] && treeWalk(mixed).ids == [302]),
                check("empty input bypasses a populated cache as before", emptyWhileCached.isEmpty),
                check("empty request does not invalidate an existing cached tree", ids(afterEmpty) == [302] && mixed.first != nil && mixed.first === afterEmpty.first)
            ])
        }

        do {
            let roots = await connection.buildTOCTree(from: [
                TOC(bab: "root", level: 2, sub: 0, id: 40),
                TOC(bab: "earlier sibling", level: 3, sub: 0, id: 41),
                TOC(bab: "earlier deep child", level: 4, sub: 0, id: 42),
                TOC(bab: "later sibling", level: 3, sub: 0, id: 43),
                TOC(bab: "later deep child", level: 5, sub: 0, id: 44)
            ], bookId: 410_007)
            record("later_sibling_closes_the_previous_deep_branch", [
                check("higher orphan root remains reachable", ids(roots) == [40]),
                check("both siblings retain source order", node(roots, id: 40).map { ids($0.children) } == [41, 43]),
                check("new deep child belongs to the newer shallow sibling", node(roots, id: 43).map { ids($0.children) } == [44] && node(roots, id: 42)?.children.isEmpty == true),
                check("complete hierarchy follows the current branch only", treeWalk(roots).paths == [[40], [40, 41], [40, 41, 42], [40, 43], [40, 43, 44]] && !treeWalk(roots).repeatedObject)
            ])
        }

        for key in 410_001...410_007 { BookConnection.invalidateTOC(for: key) }
        let allChecks = cases.flatMap(\.checks)
        let output = Result(caseCount: cases.count, passed: cases.filter(\.passed).count,
            failed: cases.filter { !$0.passed }.count, assertions: allChecks.count,
            passedAssertions: allChecks.filter(\.passed).count,
            failedAssertions: allChecks.filter { !$0.passed }.count, cases: cases,
            qualification: "Original source-bound TOC construction/cache members and complete original models/digit conversion; synthetic valid TOC inputs. No archive SQL, real corpus, full BookConnection/app/SDK/UI, native or physical-device acceptance. Existing69-case scroll evidence not rerun or transferred.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            print(String(decoding: try encoder.encode(output), as: UTF8.self))
        } catch { print("Output encoding failed: \(error)"); exit(2) }
        exit(output.failed == 0 && output.caseCount == 7 && output.assertions == 30 ? 0 : 1)
    }
}
