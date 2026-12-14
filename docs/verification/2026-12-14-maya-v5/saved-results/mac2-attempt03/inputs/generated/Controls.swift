import AppKit
import Foundation
import Darwin

@MainActor final class Context {
    let outline: ObservedOutlineView
    let manager: ResultsViewManager
    let vm: ResultsViewModel

    init(writer: Bool = false) {
        let receiver = ResultsViewModel.shared
        receiver.folderRoots = []; receiver.folderResults = [:]
        receiver.folderById = [:]; receiver.parentById = [:]; receiver.resultById = [:]
        let view = ObservedOutlineView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        vm = receiver
        outline = view
        manager = ResultsViewManager(outlineView: view, writer: writer)
        outline.dataSource = manager
        outline.delegate = manager
        seed()
        outline.clearRequests()
    }

    func seed() {
        let a = FolderNode(id: 10, name: "Folder A")
        let b = FolderNode(id: 20, name: "Folder B")
        let nested = FolderNode(id: 11, name: "Nested")
        let empty = FolderNode(id: 12, name: "Empty")
        a.children = [nested, empty]
        vm.folderRoots = [a, b]
        vm.folderById = [10: a, 20: b, 11: nested, 12: empty]
        vm.parentById = [10: nil, 20: nil, 11: 10, 12: 10]
        vm.folderResults = [:]; vm.resultById = [:]
        addResult(1, parent: nil, name: "ALPHA root")
        addResult(2, parent: 10, name: "alpha nested")
        addResult(3, parent: 20, name: "beta other")
        addResult(4, parent: 11, name: "alpha deeper")
        addResult(5, parent: 10, name: "zzz other")
    }

    @discardableResult
    func addResult(_ id: Int64, parent: Int64?, name: String) -> ResultNode {
        let result = ResultNode(id: id, parentId: parent, name: name, items: [])
        vm.resultById[id] = result
        vm.folderResults[parent, default: []].append(result)
        return result
    }

    @discardableResult
    func removeResult(_ id: Int64) -> ResultNode {
        let result = vm.resultById.removeValue(forKey: id)!
        vm.folderResults[result.parentId]?.removeAll { $0.id == id }
        return result
    }

    @discardableResult
    func moveResult(_ id: Int64, to parent: Int64?) -> ResultNode {
        let result = vm.resultById[id]!
        vm.folderResults[result.parentId]?.removeAll { $0.id == id }
        result.parentId = parent
        vm.folderResults[parent, default: []].append(result)
        return result
    }

    func begin(_ query: String = "ALPHA") async throws {
        manager.searchResults(for: query)
        try await Task.sleep(nanoseconds: 400_000_000)
        outline.clearRequests()
    }

    func ids(_ parent: Int64?) -> [Int64] {
        manager.visibleItems(in: parent).map(\.id)
    }

    var rootFolderIDs: [Int64] {
        let count = manager.outlineView(outline, numberOfChildrenOfItem: nil)
        return (0..<count).compactMap {
            (manager.outlineView(outline, child: $0, ofItem: nil) as? FolderNode)?.id
        }
    }

    var childFolderIDs: [Int64] {
        manager.visibleFolders(in: vm.folderById[10]!).map(\.id)
    }

    func notify(_ change: BookmarkTreeChange) {
        // Uses the exact original notifyChange member and the real manager's
        // setupViewModelBindings closure, after a completed in-memory change.
        vm.notifyChange(change)
    }

    func observation(_ value: Any) -> [String: Any] {
        ["value": value, "requests": outline.requests]
    }
}

@main @MainActor enum SavedResultsSearchControls {
    static var cases: [[String: Any]] = []
    static var qualifications: [[String: Any]] = []
    static var outlines: [ObservedOutlineView] = []

    static func canonical(_ value: Any) -> Data {
        try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
    }

    static func check(_ name: String, _ actual: Any, _ expected: Any) {
        cases.append(["name": name, "actual": actual, "expected": expected,
                      "passed": canonical(actual) == canonical(expected)])
    }

    static func qualify(_ name: String, _ value: Bool) {
        qualifications.append(["name": name, "passed": value])
    }

    // The enum already runs on MainActor. Keep the actual thread observation
    // synchronous because the SDK marks Thread.isMainThread unavailable in async code.
    static func isOnMainThread() -> Bool {
        Thread.isMainThread
    }

    static func reloadOnly(_ value: Any) -> [String: Any] {
        ["value": value, "requests": ["reload": 1, "expand": 0, "scroll": 0]]
    }

    static func context(writer: Bool = false) -> Context {
        let context = Context(writer: writer)
        outlines.append(context.outline)
        return context
    }

    static func main() async throws {
        _ = NSApplication.shared
        qualify("main_thread_at_start", isOnMainThread())

        do {
            let c = context(); try await c.begin()
            let r = c.addResult(6, parent: nil, name: "alpha new")
            c.notify(.insertResult(result: r, parentId: nil, index: 1))
            check("insert_root", c.observation(c.ids(nil)), reloadOnly([Int64(6), 1]))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.removeResult(1)
            c.notify(.removeResult(result: r, parentId: nil, index: 0))
            check("remove_root", c.observation(c.ids(nil)), reloadOnly([Int64]()))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.vm.resultById[1]!; r.name = "beta renamed"
            c.notify(.updateResult(result: r))
            check("rename_out", c.observation(c.ids(nil)), reloadOnly([Int64]()))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.vm.resultById[3]!; r.name = "alpha newly matched"
            c.notify(.updateResult(result: r))
            check("rename_in", c.observation(c.ids(20)), reloadOnly([Int64(3)]))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.moveResult(2, to: 20)
            c.notify(.moveResult(result: r, oldParentId: 10, oldIndex: 0, newParentId: 20, newIndex: 1))
            check("move_between_folders", c.observation([c.ids(10), c.ids(20)]),
                  reloadOnly([[Int64](), [Int64(2)]]))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.moveResult(2, to: nil)
            c.notify(.moveResult(result: r, oldParentId: 10, oldIndex: 0, newParentId: nil, newIndex: 1))
            check("move_to_root", c.observation([c.ids(10), c.ids(nil)]),
                  reloadOnly([[Int64](), [Int64(2), 1]]))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.moveResult(1, to: 20)
            c.notify(.moveResult(result: r, oldParentId: nil, oldIndex: 0, newParentId: 20, newIndex: 1))
            check("move_from_root", c.observation([c.ids(nil), c.ids(20)]),
                  reloadOnly([[Int64](), [Int64(1)]]))
        }
        do {
            let c = context(); try await c.begin()
            let f = c.vm.folderById[20]!; f.name = "alpha folder"
            c.notify(.updateFolder(folder: f))
            check("folder_rename_in", c.observation([c.rootFolderIDs, c.ids(20)]),
                  reloadOnly([[Int64(10), 20], [Int64(3)]]))
        }
        do {
            let c = context(); c.vm.folderById[20]!.name = "alpha folder"
            try await c.begin()
            let f = c.vm.folderById[20]!; f.name = "Folder B"
            c.notify(.updateFolder(folder: f))
            check("folder_rename_out", c.observation([c.rootFolderIDs, c.ids(20)]),
                  reloadOnly([[Int64(10)], [Int64]()]))
        }
        do {
            let c = context(); c.vm.resultById[5]!.name = "alpha z"
            try await c.begin()
            let r = c.vm.resultById[5]!; r.name = "Alpha a"
            c.notify(.updateResult(result: r))
            check("result_sort_refresh", c.observation(c.ids(10)), reloadOnly([Int64(5), 2]))
        }
        do {
            let c = context(); try await c.begin()
            let f = FolderNode(id: 10, name: "Replacement")
            c.vm.folderRoots = [f]; c.vm.folderById = [10: f]; c.vm.parentById = [10: nil]
            c.vm.folderResults = [:]; c.vm.resultById = [:]
            c.addResult(2, parent: 10, name: "replacement without match")
            c.notify(.fullReload)
            check("full_reload_new_objects", c.observation([c.rootFolderIDs, c.ids(nil), c.ids(10)]),
                  reloadOnly([[Int64](), [Int64](), [Int64]()]))
        }
        do {
            let c = context(); try await c.begin()
            c.removeResult(2); c.removeResult(4)
            c.notify(.fullReload)
            check("nested_ancestor_visibility", c.observation(c.rootFolderIDs), reloadOnly([Int64]()))
        }
        do {
            let c = context(); c.vm.folderById[10]!.name = "alpha parent"
            try await c.begin()
            let f = c.vm.folderById[10]!; f.name = "Folder A"
            c.notify(.updateFolder(folder: f))
            check("matching_parent_children", c.observation(c.childFolderIDs), reloadOnly([Int64(11)]))
        }
        do {
            let c = context(); c.vm.folderById[20]!.name = "alpha folder"
            try await c.begin()
            let f = FolderNode(id: 20, name: "Unrelated reused identifier")
            c.vm.folderById[20] = f; c.vm.folderRoots[1] = f
            c.notify(.fullReload)
            check("folder_id_reuse", c.observation([c.rootFolderIDs, c.ids(20)]),
                  reloadOnly([[Int64(10)], [Int64]()]))
        }
        do {
            let c = context(); try await c.begin()
            let r = c.vm.resultById[3]!; r.name = "gamma unrelated"
            c.notify(.updateResult(result: r))
            check("unrelated_change", c.observation([c.ids(nil), c.ids(10)]),
                  reloadOnly([[Int64(1)], [Int64(2)]]))
        }
        do {
            let c = context(writer: true); try await c.begin()
            let r = c.vm.resultById[3]!; r.name = "alpha newly matched"
            c.notify(.updateResult(result: r))
            let count = c.manager.outlineView(c.outline, numberOfChildrenOfItem: c.vm.folderById[20]!)
            check("writer_folder_visibility", c.observation(["folders": c.rootFolderIDs, "resultRows": count] as [String: Any]),
                  reloadOnly(["folders": [Int64(10), 20], "resultRows": 0] as [String: Any]))
        }
        do {
            let c = context(); try await c.begin()
            c.manager.searchResults(for: "beta")
            let r = c.addResult(6, parent: nil, name: "alpha new")
            c.notify(.insertResult(result: r, parentId: nil, index: 1))
            check("pending.applied_query_refresh", c.observation(c.ids(nil)), reloadOnly([Int64(6), 1]))
            c.outline.clearRequests()
            try await Task.sleep(nanoseconds: 400_000_000)
            check("pending.next_query_applies", ["root": c.ids(nil), "other": c.ids(20),
                  "reload": c.outline.reloadRequests] as [String: Any],
                  ["root": [Int64](), "other": [Int64(3)], "reload": 1] as [String: Any])
        }
        do {
            let c = context()
            c.manager.searchResults(for: "alpha")
            try await Task.sleep(nanoseconds: 100_000_000)
            check("debounce.no_early_application", ["other": c.ids(20), "reload": c.outline.reloadRequests] as [String: Any],
                  ["other": [Int64(3)], "reload": 0] as [String: Any])
            try await Task.sleep(nanoseconds: 300_000_000)
            check("debounce.initial_query_applies", ["root": c.ids(nil), "other": c.ids(20),
                  "reload": c.outline.reloadRequests, "queryUI": c.outline.expandRequests > 0 && c.outline.scrollRequests == 1] as [String: Any],
                  ["root": [Int64(1)], "other": [Int64](), "reload": 1, "queryUI": true] as [String: Any])
        }
        do {
            let c = context()
            c.manager.searchResults(for: "beta")
            try await Task.sleep(nanoseconds: 75_000_000)
            c.manager.searchResults(for: "alpha")
            try await Task.sleep(nanoseconds: 400_000_000)
            check("cancel.superseded_query", ["root": c.ids(nil), "other": c.ids(20),
                  "reload": c.outline.reloadRequests] as [String: Any],
                  ["root": [Int64(1)], "other": [Int64](), "reload": 1] as [String: Any])
        }
        do {
            let c = context(); try await c.begin()
            c.manager.searchResults(for: "beta")
            try await Task.sleep(nanoseconds: 75_000_000)
            c.manager.searchResults(for: "")
            check("reset.clears_filter", c.observation([c.rootFolderIDs, c.ids(20), c.ids(10)]),
                  reloadOnly([[Int64(10), 20], [Int64(3)], [Int64(2), 5]]))
            try await Task.sleep(nanoseconds: 400_000_000)
            check("reset.pending_query_stays_cancelled", c.observation([c.rootFolderIDs, c.ids(20), c.ids(10)]),
                  reloadOnly([[Int64(10), 20], [Int64(3)], [Int64(2), 5]]))
            c.outline.clearRequests()
            c.addResult(7, parent: 20, name: "gamma after reset")
            c.notify(.fullReload)
            check("reset.tree_change_after_clear", c.observation(c.ids(20)), reloadOnly([Int64(3), 7]))
        }

        qualify("main_thread_after_async_cases", isOnMainThread())
        qualify("unmounted_without_windows", outlines.allSatisfy { $0.window == nil } && NSApplication.shared.windows.isEmpty)
        qualify("explicit_nib_port_only", ResourceBoundary.nibRegistrations == outlines.count * 2)
        let report: [String: Any] = [
            "scope": "ORIGINAL_MANAGER_SEARCH_HELPERS_AND_MODELS_WITH_APPKIT_OUTLINE_AND_EXPLICIT_MEMORY_RESOURCE_PORTS",
            "cases": cases, "qualification": qualifications,
            "database": "NOT_RUN", "nib_loading": "NOT_RUN", "visible_UI": "NOT_RUN",
            "full_application": "NOT_RUN", "physical": "NOT_RUN", "testflight": "NOT_RUN"
        ]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])
        print(String(decoding: bytes, as: UTF8.self))
        exit(qualifications.contains { ($0["passed"] as? Bool) != true } ? 2 :
             cases.contains { ($0["passed"] as? Bool) != true } ? 1 : 0)
    }
}
