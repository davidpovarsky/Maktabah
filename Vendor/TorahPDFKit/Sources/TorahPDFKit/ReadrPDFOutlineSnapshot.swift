#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import PDFTextModel

@MainActor
struct ReadrPDFOutlineSnapshot {
    var items: [PDFOutlineItem] = []
    var destinations: [String: PDFDestination] = [:]

    private struct Frame {
        let node: PDFOutline
        let path: String
        var next = 0
        var children: [PDFOutlineItem] = []
    }

    static func items(in document: PDFDocument) async -> Self {
        guard let root = document.outlineRoot else { return Self() }
        var result = Self()
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        var stack = [Frame(node: root, path: "")]
        var slice = ContinuousClock.now
        // Iterate one child at a time so deep and very wide outlines both yield.
        while var frame = stack.popLast() {
            if Task.isCancelled { return Self() }
            if slice.duration(to: .now) >= .milliseconds(2) {
                await Task.yield()
                slice = .now
            }
            let node = frame.node
            if frame.next < node.numberOfChildren {
                let index = frame.next
                frame.next += 1
                stack.append(frame)
                if let child = node.child(at: index), seen.insert(ObjectIdentifier(child)).inserted {
                    stack.append(Frame(node: child, path: "\(frame.path)/\(index)"))
                }
                continue
            }
            if stack.isEmpty {
                result.items = frame.children
                break
            }
            let native = (node.action as? PDFActionGoTo)?.destination ?? node.destination
            var pageIndex: Int?
            if let native, let page = native.page, page.document === document,
               native.point.x.isFinite, native.point.y.isFinite, native.zoom.isFinite, native.zoom >= 0 {
                let index = document.index(for: page)
                if (0..<document.pageCount).contains(index) {
                    pageIndex = index
                    result.destinations[frame.path] = native
                }
            }
            stack[stack.count - 1].children.append(PDFOutlineItem(id: frame.path,
                title: (node.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                pageIndex: pageIndex, children: frame.children.isEmpty ? nil : frame.children))
        }
        return result
    }
}
#endif
