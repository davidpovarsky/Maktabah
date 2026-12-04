import AppKit
import Foundation

struct SelectionCheck: Codable {
    let name: String
    let passed: Bool
    let observed: String
}

@main
struct AnnotationRTFSelectionCases {
    @MainActor
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        var checks: [SelectionCheck] = []
        func check(_ name: String, _ success: Bool, _ observed: String = "") {
            checks.append(.init(name: name, passed: success, observed: observed))
        }
        func annotation(_ id: Int64, context: String, book: Int = 41) -> AnnotationNode {
            let value = Annotation(id: id, bkId: book, contentId: Int(id),
                                   range: NSRange(location: 0, length: 1),
                                   rangeDiacritics: NSRange(location: 0, length: 1),
                                   colorHex: "#FF9300", type: .highlight, note: "note-\(id)",
                                   createdAt: 1_600_000_000, context: context,
                                   page: Int(id), part: 1, pageArb: "\(id)", partArb: "1",
                                   tags: ["fixture"], ckRecordId: "rtf-fixture-\(id)",
                                   lastModified: nil, backendLocator: nil)
            return AnnotationNode(title: value.displayTitle, kind: .annotation, annotation: value)
        }
        let a = "CONTEXT-A — אבג 😀"
        let b = "CONTEXT-B — דהו"
        let c = "CONTEXT-C — זחט"
        let d = "CONTEXT-D — יכל"
        let allContexts = [a, b, c, d]
        func group(_ title: String, _ children: [AnnotationNode],
                   kind: AnnotationNodeKind = .book) -> AnnotationNode {
            let node = AnnotationNode(title: title, kind: kind)
            node.children = children
            return node
        }
        func twoBooks() -> [AnnotationNode] {
            [group("HEADER-ALPHA", [annotation(1, context: a), annotation(2, context: b)]),
             group("HEADER-BETA", [annotation(3, context: c, book: 42),
                                   annotation(4, context: d, book: 42)])]
        }
        func reset() {
            precondition(NSSavePanel.pending.isEmpty)
            ReusableFunc.alerts = []
        }
        func select(_ owner: AnnotationsVC, _ rows: [Int], _ name: String) {
            owner.outlineView.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
            check(name + ".native-selection", owner.outlineView.selectedRowIndexes == IndexSet(rows),
                  "\(owner.outlineView.selectedRowIndexes)")
        }
        func verify(_ name: String, _ url: URL,
                    expected: [String], headers: [String] = []) {
            let bytes = try? Data(contentsOf: url)
            check(name + ".file-written", bytes != nil)
            var decoded: NSAttributedString?
            if let bytes {
                decoded = try? NSAttributedString(data: bytes,
                    options: [.documentType: NSAttributedString.DocumentType.rtf],
                    documentAttributes: nil)
            }
            check(name + ".actual-rtf-decode", decoded != nil)
            let text = decoded?.string ?? ""
            for (index, marker) in allContexts.enumerated() {
                let count = text.components(separatedBy: marker).count - 1
                let wanted = expected.filter { $0 == marker }.count
                check(name + ".context-\(index)", count == wanted, "observed \(count), expected \(wanted)")
            }
            for header in ["HEADER-ALPHA", "HEADER-BETA", "HEADER-TAG-ONE", "HEADER-TAG-TWO"] {
                let count = text.components(separatedBy: header).count - 1
                let wanted = headers.filter { $0 == header }.count
                check(name + "." + header, count == wanted, "observed \(count), expected \(wanted)")
            }
            var suffix = text[...]
            var ordered = true
            for marker in expected {
                guard let range = suffix.range(of: marker) else { ordered = false; break }
                suffix = suffix[range.upperBound...]
            }
            check(name + ".outline-order", ordered, text)
            check(name + ".no-error-alert", ReusableFunc.alerts.isEmpty)
        }
        func destination(_ name: String) -> URL { output.appendingPathComponent(name + ".rtf") }

        LibraryDataManager.shared.booksById = [41: ExportFixtureBook(book: "ספר א"),
                                               42: ExportFixtureBook(book: "ספר ב")]
        DateFormatter.mediumDateShortTime.locale = Locale(identifier: "en_US_POSIX")
        DateFormatter.mediumDateShortTime.timeZone = TimeZone(secondsFromGMT: 0)
        check("no-foreground-window-before", app.windows.isEmpty)

        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [1, 2], "two-notes")
            owner.saveRTFToFile(nil)
            check("two-notes.dialog-requested", NSSavePanel.pending.count == 1)
            NSSavePanel.complete(.OK, url: destination("two-notes"))
            verify("two-notes", destination("two-notes"), expected: [a, b])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [0, 3], "two-books")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("two-books"))
            verify("two-books", destination("two-books"), expected: [a, b, c, d],
                   headers: ["HEADER-ALPHA", "HEADER-BETA"])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [0, 1, 5], "ancestor-and-child")
            check("ancestor-and-child.actual-parent",
                  (owner.outlineView.parent(forItem: owner.outlineView.item(atRow: 1)!) as? AnnotationNode)
                    === (owner.outlineView.item(atRow: 0) as? AnnotationNode))
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("ancestor-and-child"))
            verify("ancestor-and-child", destination("ancestor-and-child"), expected: [a, b, d],
                   headers: ["HEADER-ALPHA"])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [0, 1, 2, 3, 4, 5], "select-all")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("select-all"))
            verify("select-all", destination("select-all"), expected: [a, b, c, d],
                   headers: ["HEADER-ALPHA", "HEADER-BETA"])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: [
                group("HEADER-TAG-ONE", [annotation(1, context: a)], kind: .tag),
                group("HEADER-TAG-TWO", [annotation(1, context: a)], kind: .tag)])
            select(owner, [0, 2], "distinct-tag-groups")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("distinct-tag-groups"))
            verify("distinct-tag-groups", destination("distinct-tag-groups"), expected: [a, a],
                   headers: ["HEADER-TAG-ONE", "HEADER-TAG-TWO"])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [2, 4], "noncontiguous-order")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("noncontiguous-order"))
            verify("noncontiguous-order", destination("noncontiguous-order"), expected: [b, c])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [1, 2], "deselected-after-command")
            owner.saveRTFToFile(nil)
            owner.outlineView.deselectAll(nil)
            check("deselected-after-command.native-empty", owner.outlineView.selectedRowIndexes.isEmpty)
            NSSavePanel.complete(.OK, url: destination("deselected-after-command"))
            verify("deselected-after-command", destination("deselected-after-command"), expected: [a, b])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [1], "selection-changed-after-command")
            owner.saveRTFToFile(nil)
            owner.outlineView.selectRowIndexes(IndexSet(integer: 5), byExtendingSelection: false)
            NSSavePanel.complete(.OK, url: destination("selection-changed-after-command"))
            verify("selection-changed-after-command", destination("selection-changed-after-command"), expected: [a])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [4], "single-note")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("single-note"))
            verify("single-note", destination("single-note"), expected: [c])
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [1, 2], "cancel")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.cancel, url: destination("cancel"))
            check("cancel.no-file", !FileManager.default.fileExists(atPath: destination("cancel").path))
            check("cancel.no-error-alert", ReusableFunc.alerts.isEmpty)
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [1], "no-url")
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: nil)
            check("no-url.no-file", !FileManager.default.fileExists(atPath: destination("no-url").path))
            check("no-url.no-error-alert", ReusableFunc.alerts.isEmpty)
        }
        do {
            reset()
            var owner: AnnotationsVC? = AnnotationsVC(nodes: twoBooks())
            select(owner!, [1], "retired-owner")
            weak var weakOwner = owner
            owner!.saveRTFToFile(nil)
            owner = nil
            check("retired-owner.released", weakOwner == nil)
            NSSavePanel.complete(.OK, url: destination("retired-owner"))
            check("retired-owner.no-file", !FileManager.default.fileExists(atPath: destination("retired-owner").path))
            check("retired-owner.no-error-alert", ReusableFunc.alerts.isEmpty)
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            check("no-selection.native-empty", owner.outlineView.selectedRowIndexes.isEmpty)
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: destination("no-selection"))
            check("no-selection.no-file", !FileManager.default.fileExists(atPath: destination("no-selection").path))
            check("no-selection.no-error-alert", ReusableFunc.alerts.isEmpty)
        }
        do {
            reset()
            let owner = AnnotationsVC(nodes: twoBooks())
            select(owner, [1], "write-failure")
            let directory = output.appendingPathComponent("existing-directory", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            owner.saveRTFToFile(nil)
            NSSavePanel.complete(.OK, url: directory)
            check("write-failure.original-error-branch", ReusableFunc.alerts.count == 1)
            check("write-failure.directory-preserved",
                  (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true)
        }
        check("no-pending-dialog", NSSavePanel.pending.isEmpty)
        check("no-foreground-window-after", app.windows.isEmpty)
        let passed = checks.filter(\.passed).count
        let failed = checks.count - passed
        let object: [String: Any] = [
            "checks": checks.map { ["name": $0.name, "passed": $0.passed, "observed": $0.observed] as [String: Any] },
            "passed": passed, "failed": failed,
            "scope": "Actual NSOutlineView selection/parents and AppKit RTF encode/decode; exact original action/export/outline members; controlled unmounted dialog, read-only metadata; own output files only. No App, store, database, import, SDK or OS dialog journey."
        ]
        let result = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(result)
        FileHandle.standardOutput.write(Data("\n".utf8))
        exit(failed == 0 ? 0 : 1)
    }
}
