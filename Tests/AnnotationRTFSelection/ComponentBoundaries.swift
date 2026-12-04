// Explicit component boundaries. Only the panel completion and read-only
// metadata are controlled. NSOutlineView, its native selection/parent mapping,
// Foundation file writes, original RTF serialization and decoding are real.
import AppKit
import Foundation
import OSLog
import UniformTypeIdentifiers

@MainActor
final class NSSavePanel {
    static var pending: [NSSavePanel] = []
    var allowedContentTypes: [UTType] = []
    var nameFieldStringValue = ""
    var url: URL?
    private var completion: ((NSApplication.ModalResponse) -> Void)?

    func begin(_ completionHandler: @escaping (NSApplication.ModalResponse) -> Void) {
        completion = completionHandler
        Self.pending.append(self)
    }
    @discardableResult
    static func complete(_ response: NSApplication.ModalResponse, url: URL?) -> Bool {
        guard !pending.isEmpty else { return false }
        let panel = pending.removeFirst()
        panel.url = url
        let callback = panel.completion
        panel.completion = nil
        callback?(response)
        return true
    }
}

@MainActor
enum ReusableFunc {
    static var alerts: [(String, String)] = []
    static func showAlert(title: String, message: String) {
        alerts.append((title, message))
    }
}
extension Logger {
    static let annotations = Logger(subsystem: "org.otzaria.component.rtf-selection",
                                    category: "annotation-export")
}

@MainActor
final class OutlineFixtureModel {
    var filteredNodes: [AnnotationNode]
    init(_ nodes: [AnnotationNode]) { filteredNodes = nodes }
}

@MainActor
final class AnnotationsVC: NSObject {
    let outlineView: NSOutlineView
    let dataSource: AnnotationOutlineDataSource

    init(nodes: [AnnotationNode]) {
        let outline = NSOutlineView(frame: NSRect(x: 0, y: 0, width: 420, height: 600))
        let column = NSTableColumn(identifier: .init("original-annotation-fixture"))
        column.width = 400
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.allowsMultipleSelection = true
        outlineView = outline
        dataSource = AnnotationOutlineDataSource(nodes: nodes)
        super.init()
        dataSource.outlineView = outline
        outline.dataSource = dataSource
        outline.reloadData()
        outline.expandItem(nil, expandChildren: true)
    }
}
