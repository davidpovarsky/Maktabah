import Cocoa

// Test-only AppKit API sink. All three original consumer methods are verbatim.
// No super call, native row mutation, window, focus or rendered transaction.
@MainActor
final class RecordingOutlineView: NSOutlineView {
    struct Call {
        let kind: String
        let indexes: IndexSet
        let columns: IndexSet
        let parent: AnnotationNode?
        let animation: NSTableView.AnimationOptions
    }
    var calls: [Call] = []
    var fixtureRows: [ObjectIdentifier: Int] = [:]
    var fixtureExpanded: Set<ObjectIdentifier> = []

    private func record(_ kind: String, _ indexes: IndexSet = [], _ parent: Any? = nil,
                        _ animation: NSTableView.AnimationOptions = [], _ columns: IndexSet = []) {
        calls.append(.init(kind: kind, indexes: indexes, columns: columns,
                           parent: parent as? AnnotationNode, animation: animation))
    }
    override func row(forItem item: Any?) -> Int {
        guard let node = item as? AnnotationNode else { return -1 }
        return fixtureRows[ObjectIdentifier(node)] ?? -1
    }
    override func isItemExpanded(_ item: Any?) -> Bool {
        guard let node = item as? AnnotationNode else { return false }
        return fixtureExpanded.contains(ObjectIdentifier(node))
    }
    override func beginUpdates() { record("begin") }
    override func endUpdates() { record("end") }
    override func reloadData() { record("reloadAll") }
    override func reloadData(forRowIndexes rowIndexes: IndexSet, columnIndexes: IndexSet) {
        record("reloadRows", rowIndexes, nil, [], columnIndexes)
    }
    override func reloadItem(_ item: Any?, reloadChildren: Bool) {
        precondition(!reloadChildren)
        record("reloadItem", [], item)
    }
    override func removeItems(at indexes: IndexSet, inParent parent: Any?,
                              withAnimation animationOptions: NSTableView.AnimationOptions) {
        record("remove", indexes, parent, animationOptions)
    }
    override func insertItems(at indexes: IndexSet, inParent parent: Any?,
                              withAnimation animationOptions: NSTableView.AnimationOptions) {
        record("insert", indexes, parent, animationOptions)
    }
}
