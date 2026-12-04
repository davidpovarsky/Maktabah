import Cocoa

// Explicit API sink boundary. The original consumer method is compiled
// verbatim. This subclass records the real NSOutlineView method dispatch
// without calling super or performing an invalid/rendered outline transaction.
@MainActor
final class RecordingOutlineView: NSOutlineView {
    struct Call {
        let indexes: IndexSet
        let parent: Any?
        let animation: NSTableView.AnimationOptions
    }
    var recordedCalls: [Call] = []

    override func removeItems(at indexes: IndexSet, inParent parent: Any?,
                              withAnimation animationOptions: NSTableView.AnimationOptions) {
        recordedCalls.append(Call(indexes: indexes, parent: parent, animation: animationOptions))
    }
}
