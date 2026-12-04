import AppKit
import Foundation
import OSLog
import UniformTypeIdentifiers

extension AnnotationsVC {
    func selectedOrEffectiveNodes() -> [AnnotationNode] {
        let selectedIndexes = outlineView.selectedRowIndexes
        if !selectedIndexes.isEmpty {
            return selectedIndexes.compactMap { outlineView.item(atRow: $0) as? AnnotationNode }
        }
        let clickedRow = outlineView.clickedRow
        if clickedRow >= 0, let item = outlineView.item(atRow: clickedRow) as? AnnotationNode {
            return [item]
        }
        return []
    }

    @IBAction func saveRTFToFile(_ sender: Any?) {
        let selectedNodes = selectedOrEffectiveNodes()
        let selectedNodeIDs = Set(selectedNodes.map { ObjectIdentifier($0) })
        let nodes = selectedNodes.filter { node in
            var parent = outlineView.parent(forItem: node) as? AnnotationNode
            while let ancestor = parent {
                if selectedNodeIDs.contains(ObjectIdentifier(ancestor)) {
                    return false
                }
                parent = outlineView.parent(forItem: ancestor) as? AnnotationNode
            }
            return true
        }
        guard !nodes.isEmpty, let data = dataSource.exportToRTF(nodes: nodes) else { return }

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.rtf]
        savePanel.nameFieldStringValue = "Exported_Annotations.rtf"

        savePanel.begin { [weak self] response in
            guard self != nil, response == .OK, let url = savePanel.url else { return }
            do {
                try data.write(to: url)
                Logger.annotations.debug("Berhasil ekspor ke: \(url.path, privacy: .public)")
            } catch {
                ReusableFunc.showAlert(title: "Error", message: error.localizedDescription)
            }
        }
    }
}

@MainActor
final class AnnotationOutlineDataSource: NSObject, NSOutlineViewDataSource {
    weak var outlineView: NSOutlineView?
    let viewModel: OutlineFixtureModel
    let calendar = Calendar.current
    init(nodes: [AnnotationNode]) {
        viewModel = OutlineFixtureModel(nodes)
        super.init()
    }

    func exportToRTF(nodes: [AnnotationNode]? = nil) -> Data? {
        guard let outlineView else { return nil }
        let row = outlineView.clickedRow == -1 ? outlineView.selectedRow : outlineView.clickedRow
        guard let item = outlineView.item(atRow: row) as? AnnotationNode else { return nil }

        let items = nodes ?? [item]
        return AnnotationRTFExporter.rtfData(for: items, calendar: calendar)
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if item == nil {
            return viewModel.filteredNodes.count
        }
        if let node = item as? AnnotationNode {
            return node.children.count
        }
        return 0
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        if let node = item as? AnnotationNode {
            return !node.children.isEmpty
        }
        return false
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if item == nil {
            return viewModel.filteredNodes[index]
        }
        if let node = item as? AnnotationNode {
            return node.children[index]
        }
        fatalError("Invalid item or index.")
    }
}
