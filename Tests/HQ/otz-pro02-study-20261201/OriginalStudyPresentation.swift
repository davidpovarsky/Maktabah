import Foundation

struct LibraryStudySourceBlock: Identifiable {
    let locator: TextLocator
    let title: String
    let text: String
    let readerRange: NSRange?
    var id: String { locator.persistenceKey }
}

struct OriginalStudyPresentation {
    let blocks: [LibraryStudySourceBlock]
    let graph: LibraryStudyGraph?

    func links(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        graph?.orderedLinks(for: locator, groups: groups) ?? []
    }

    /// A range relationship is printed once, at its first real source anchor.
    /// Its complete coverage remains available to semantic scroll synchronization.
    func displayedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        links(for: locator, groups: groups).filter { link in
            blocks.first(where: { link.sourceLocators.contains($0.locator) })?.locator == locator
        }
    }

    func paneTarget(for locator: TextLocator?, groups: [String]) -> String? {
        guard let locator, let index = blocks.firstIndex(where: { $0.locator == locator }) else { return nil }
        let rows = blocks.enumerated().filter { !displayedLinks(for: $0.element.locator, groups: groups).isEmpty }
        if let covering = rows.first(where: { row in
            displayedLinks(for: row.element.locator, groups: groups).contains { $0.sourceLocators.contains(locator) }
        }) { return covering.element.id }
        return rows.last(where: { $0.offset <= index })?.element.id ?? rows.first?.element.id
    }

}
