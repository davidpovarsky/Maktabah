#!/usr/bin/env python3
"""Run original TOC lookup and iOS row-selection bodies with a recording scroll endpoint."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile

from TOCStructureSelectionControls import member


def original_controls(repo: Path) -> tuple[str, list[Path]]:
    def source(path: str) -> str:
        return (repo / path).read_text(encoding="utf-8")

    reader = "Source/Features/Reader/"
    models = source("Source/LibraryBackend/LibraryBackendModels.swift")
    ref = source("Source/Sefaria/Domain/SefariaModels.swift")
    model = source(reader + "ViewModel/BookTOCViewModel.swift")
    view = source(reader + "iOS/Toolbar/iOSTOCView.swift")
    row = source(reader + "iOS/Toolbar/TOCNodeRow.swift")
    arabic = source("Source/Core/TextProcessing/String+Arabic.swift")
    style = re.search(r"\.foregroundColor\(\s*(.*?) \? \.accentColor : \.primary", row)[1]
    scroll_id = re.search(r"\.id\((item\.[\w]+)\)", row)[1]
    selected_row = "    private var selectedRowIdentity:"
    view_members = [
        "    var identifiableNodes:", "    func computeExpandedPaths()",
        "    private func cancelPendingSelectionScroll()", "    private func scrollSelected(proxy:",
    ]
    if selected_row in view:
        view_members.append(selected_row)
    model_members = [
        "    nonisolated private static func flattenNodes(", "    nonisolated private static func computeEndIDs(",
        "    nonisolated private static func buildRanges(", "    func findNodeById(",
        "    func findMatchingNode(", "    func pathToNode(", "    private func findPath(",
        "    nonisolated private static func buildNodeIdCache(", "    func setTOCData(",
    ]
    model_fields = """
    var tocNodes: [TOCNode] = []
    private(set) var tocRanges: [TOCRange] = []
    private var nodeIdCache: [Int: TOCNode] = [:]
    """
    row_selection = f"return {style}"
    if style == "isSelected":
        row_selection = member(row, "    private var isSelected:").split("{", 1)[1].rsplit("}", 1)[0]
    foreach_key_is_row = r"ForEach(identifiableNodes, id: \.rowIdentity)" in view
    child_key_is_row = r"ForEach(item.children, id: \.rowIdentity)" in row
    traits_use_selection = '.accessibilityAddTraits(isSelected ?' in row and '.accessibilityValue(isSelected ?' in row
    filter_stays_flat = "showsChildren: searchText.isEmpty" in view and "if showsChildren, isExpanded" in row
    ui_facts = [
        foreach_key_is_row and child_key_is_row,
        traits_use_selection,
        filter_stays_flat,
    ]
    controls = [
        "import Foundation",
        *(member(models, name) for name in ("enum BackendID:", "enum TextPosition:", "struct TextLocator:")),
        "enum SefariaRef {" + member(ref, "    static func canonicalInput(")
        + "\n" + member(ref, "    static func sectionAncestors(") + "}",
        "extension String {" + member(arabic, "    func normalizeArabic(") + "}",
        "extension UnicodeScalar {" + member(arabic, "    var isArabicHarakat:") + "}",
        member(model, "struct TOCRange"),
        "@MainActor final class BookTOCViewModel {\n" + model_fields
        + "\n".join(member(model, name) for name in model_members) + "\n}",
        """
        // Foundation boundary. SwiftUI's proxy and animation are replaced by
        // one recording endpoint. The source bodies keep their normal delay.
        enum UnitPoint { case center }
        @MainActor final class ScrollViewProxy {
            var requests: [AnyHashable] = []
            func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint) { requests.append(AnyHashable(id)) }
        }
        @MainActor func withAnimation(_ action: () -> Void) { action() }
        @MainActor final class SelectionSurface {
            let tocViewModel = BookTOCViewModel()
            var selectedId: Int?
            var searchText = ""
            var expandedPaths: Set<ObjectIdentifier> = []
            var selectionScrollTask: Task<Void, Never>?
        """,
        *(member(view, name) for name in view_members),
        "    func follow(_ proxy: ScrollViewProxy) { scrollSelected(proxy: proxy) }",
        f"    func highlights(_ item: TOCNode) -> Bool {{ {row_selection} }}",
        f"    func scrollIdentity(of item: TOCNode) -> AnyHashable {{ AnyHashable({scroll_id}) }}",
        "}",
        "let originalUIFacts = [" + ", ".join(str(value).lower() for value in ui_facts) + "]",
    ]
    whole_sources = [
        reader + "Models/TOC.swift",
        reader + "Models/TOCNode.swift",
        "Source/ChavrusaText/Navigation/TOCReadingLocationTracker.swift",
        "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    ]
    return "\n".join(controls), [repo / path for path in whole_sources]


DRIVER = r'''
@main struct TOCSelectionFixture {
    @MainActor static func main() async {
        let surface = SelectionSurface()
        let proxy = ScrollViewProxy()
        let model = surface.tocViewModel
        let locator: (Int) -> TextLocator = {
            .init(backend: .otzaria, workKey: "book:42", position: .legacyLine($0))
        }
        let chapter = TOCNode(backendTitle: "Chapter", level: 1, sub: 0, id: -1)
        let first = TOCNode(backendTitle: "Chapter first", level: 2, sub: 0, id: -1)
        let second = TOCNode(backendTitle: "Chapter second", level: 2, sub: 0, id: -2)
        let appendix = TOCNode(backendTitle: "Appendix", level: 1, sub: 0, id: -3)
        chapter.children = [first, second]
        chapter.backendLocator = locator(10)
        first.backendLocator = locator(10)
        second.backendLocator = locator(20)
        appendix.backendLocator = locator(30)
        model.setTOCData(nodes: [chapter, appendix])

        var failures = 0
        func check(_ condition: Bool, _ name: String) {
            if !condition { failures += 1 }
            print("\(condition ? "PASS" : "FAIL") \(name)")
        }
        check(model.findMatchingNode(for: locator(10)) === first, "Exact anchor resolves shared leaf")
        check(model.findMatchingNode(for: locator(11)) === first, "Page inside leaf resolves nearest preceding anchor")
        surface.selectedId = model.findMatchingNode(for: locator(11))?.id
        surface.follow(proxy)
        await surface.selectionScrollTask?.value
        check(surface.expandedPaths.contains(ObjectIdentifier(chapter)), "Shared leaf expands its parent")
        check(surface.highlights(first) && !surface.highlights(chapter), "Only the shared leaf is highlighted")
        check(surface.scrollIdentity(of: chapter) != surface.scrollIdentity(of: first), "Parent and leaf have distinct scroll destinations")
        check(proxy.requests == [AnyHashable(ObjectIdentifier(first))], "Delayed follow targets the exact shared leaf")

        surface.selectedId = model.findMatchingNode(for: locator(21))?.id
        surface.follow(proxy)
        await surface.selectionScrollTask?.value
        check(surface.highlights(second) && !surface.highlights(first), "Page turn highlights the next leaf")
        surface.selectedId = model.findMatchingNode(for: locator(31))?.id
        surface.follow(proxy)
        await surface.selectionScrollTask?.value
        check(surface.highlights(appendix) && !surface.highlights(second), "Page turn to standalone heading highlights its row")
        check(proxy.requests.suffix(2).elementsEqual(
            [AnyHashable(ObjectIdentifier(second)), AnyHashable(ObjectIdentifier(appendix))]),
            "Page turns scroll to the new exact destinations")

        surface.selectedId = first.id
        surface.searchText = "chapter"
        let filtered = surface.identifiableNodes
        check(filtered.map(ObjectIdentifier.init) == [chapter, first, second].map(ObjectIdentifier.init),
            "Filter keeps the original matching row identities in display order")
        check(filtered.filter(surface.highlights).first === first && filtered.filter(surface.highlights).count == 1,
            "Filter also highlights only the resolved leaf")
        check(originalUIFacts[0], "Root and child lists use unique row identity")
        check(originalUIFacts[1], "Accessibility value and trait use resolved row selection")
        check(originalUIFacts[2], "Filtered rows suppress child presentation")
        if failures != 0 { exit(1) }
    }
}
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--swiftc", default="swiftc")
    args = parser.parse_args()
    controls, inputs = original_controls(args.repo.resolve())
    with tempfile.TemporaryDirectory(prefix="toc-live-row-") as temp:
        source = Path(temp) / "Controls.swift"
        source.write_text(controls + DRIVER, encoding="utf-8")
        # The Windows compiler appends .exe to an output path without a suffix.
        binary = Path(temp) / "controls.exe"
        subprocess.run([args.swiftc, "-swift-version", "6", "-o", str(binary), str(source), *map(str, inputs)], check=True)
        return subprocess.run([str(binary)]).returncode


if __name__ == "__main__":
    raise SystemExit(main())
