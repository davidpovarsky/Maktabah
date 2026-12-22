import Foundation

@main struct LibraryTextSectionWindowVerification {
    static func main() throws {
        func locator(_ line: Int) -> TextLocator {
            .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(line))
        }
        let original = LibraryTextSection(locator: locator(0), displayRef: "Original section", heRef: nil,
            segments: (1...6).map { .init(locator: locator($0), heRef: nil,
                primaryText: "source \($0)", translation: "translation \($0)") },
            previous: locator(0), next: locator(7), versions: [], links: [], origin: .offline)
        let first = try LibraryTextSectionWindow.make(section: original, focus: locator(0), maximumSegments: 2)
        precondition(first.segments.map(\.locator) == [locator(1), locator(2)] && first.isTruncated)
        let middle = try LibraryTextSectionWindow.make(section: original, focus: locator(4), maximumSegments: 2)
        precondition(middle.segments.map(\.locator) == [locator(4), locator(5)])
        precondition(middle.sourceStartIndex == 3 && middle.totalSegments == 6 && middle.isTruncated)
        precondition(middle.segments[0].primaryText == original.segments[3].primaryText)
        precondition(middle.segments[0].translation == original.segments[3].translation)
        let end = try LibraryTextSectionWindow.make(section: original, focus: locator(6), maximumSegments: 5)
        precondition(end.segments.map(\.locator) == [locator(6)] && end.totalSegments == 6 && end.isTruncated)
        let whole = try LibraryTextSectionWindow.make(section: original, focus: locator(0), maximumSegments: 100)
        precondition(whole.segments == original.segments && !whole.isTruncated)
        do {
            _ = try LibraryTextSectionWindow.make(section: original, focus: locator(99), maximumSegments: 2)
            fatalError("Unknown focus must not silently return a prefix")
        } catch LibraryBackendError.invalidLocator {}
        do {
            _ = try LibraryTextSectionWindow.make(section: original,
                focus: .init(backend: .sefaria, workKey: "book:1", position: .canonicalRef("book:1 4")), maximumSegments: 2)
            fatalError("Foreign backend must not enter the original source window")
        } catch LibraryBackendError.invalidLocator {}
        precondition(original.locator == locator(0) && original.previous == locator(0) && original.next == locator(7))
        print("PASS: root, middle, end, complete, missing and foreign focus; original identity/text and truncation retained")
    }
}
