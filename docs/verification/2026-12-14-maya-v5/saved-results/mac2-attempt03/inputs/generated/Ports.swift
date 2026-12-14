import AppKit
import Foundation

// Only the original in-memory receiver state and notifyChange members are
// inserted here. Database construction, global notifications and load tasks
// are deliberately absent. Results+Search.swift and Results+Tree.swift are
// compiled whole and unchanged against these original fields.
@MainActor final class ResultsViewModel {
    static let shared: ResultsViewModel = .init()
    // sumber data
    var folderRoots: [FolderNode] = []
    var folderResults: [Int64?: [ResultNode]] = [:] // hasil per folder (nullable key -> root)

    // CACHE STRUKTURAL (index untuk operasi cepat)
    var folderById: [Int64: FolderNode] = [:]
    var parentById: [Int64: Int64?] = [:] // parentById[childId] = parentId (nil = root)
    var resultById: [Int64: ResultNode] = [:] // lookup ResultNode by id
    var onTreeChange: ((BookmarkTreeChange) -> Void)?

    func notifyChange(_ change: BookmarkTreeChange) {
        onTreeChange?(change)
    }
}

// The original SearchMode declaration is compiled whole. Its backend enum
// return type is a value-only port; backend dispatch is never executed.
enum LibrarySearchMode { case phrase, contains, or, near }

@MainActor enum ResourceBoundary {
    static var nibRegistrations = 0
}

@MainActor enum ReusableFunc {
    static func registerNib(tableView: NSOutlineView!, nibName: CellIViewIdentifier,
                            cellIdentifier: CellIViewIdentifier) {
        // No nib, application resource or presentation is loaded by this test.
        ResourceBoundary.nibRegistrations += 1
    }
    static func showAlert(title: String, message: String, style: NSAlert.Style) {
        fatalError("The search-cache component must not present an alert")
    }
}

// Optional AppKit delegate protocols normally supplied by separate editing
// extensions. Their menu/text-editing operations are outside this component.
extension ResultsViewManager: NSMenuDelegate, NSTextFieldDelegate {}

@MainActor final class ObservedOutlineView: NSOutlineView {
    var reloadRequests = 0
    var expandRequests = 0
    var scrollRequests = 0

    override func reloadData() {
        reloadRequests += 1
        super.reloadData()
    }
    override func expandItem(_ item: Any?) {
        // Observe the original request without presenting or expanding UI.
        expandRequests += 1
    }
    override func scrollRowToVisible(_ row: Int) {
        // Observe the original request without claiming viewport acceptance.
        scrollRequests += 1
    }
    func clearRequests() {
        reloadRequests = 0; expandRequests = 0; scrollRequests = 0
    }
    var requests: [String: Int] {
        ["reload": reloadRequests, "expand": expandRequests, "scroll": scrollRequests]
    }
}
