import AppKit
import Foundation

struct ExportCheck: Codable {
    let name: String
    let passed: Bool
    let observed: String
}
struct ExportResult: Codable {
    let checks: [ExportCheck]
    let passed: Int
    let failed: Int
    let scope: String
}

@main
struct AnnotationRTFBookTitleCases {
    @MainActor
    static func main() throws {
        var checks: [ExportCheck] = []
        func check(_ name: String, _ passed: Bool, _ observed: String = "") {
            checks.append(.init(name: name, passed: passed, observed: observed))
        }

        let legacyTitle = "ספר בראשית — מקור ישן"
        let crossTitle = "בראשית — ספריא 📚"
        let otzariaTitle = "מקור אוצריא"
        let legacyBook = ExportFixtureBook(book: legacyTitle)
        let otzariaBook = ExportFixtureBook(book: otzariaTitle)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        DateFormatter.mediumDateShortTime.locale = Locale(identifier: "en_US_POSIX")
        DateFormatter.mediumDateShortTime.timeZone = calendar.timeZone

        func locator(_ backend: BackendID, _ workKey: String) -> TextLocator {
            .init(backend: backend, workKey: workKey, position: .canonicalRef("Genesis 1:1"))
        }
        func annotation(_ bookID: Int, _ backend: TextLocator? = nil,
                        mode: AnnotationMode = .highlight, note: String? = "הערה מקורית") -> Annotation {
            Annotation(id: 9, bkId: bookID, contentId: 1,
                       range: NSRange(location: 0, length: 3),
                       rangeDiacritics: NSRange(location: 0, length: 3),
                       colorHex: "#FF9300", type: mode, note: note,
                       createdAt: 1_600_000_000, context: "טקסט מקור — אבג 😀",
                       page: 2, part: 1, pageArb: "ב", partArb: "א",
                       tags: ["לימוד", "תג שני"], ckRecordId: "fixture-document",
                       lastModified: nil, backendLocator: backend)
        }
        func configure(books: [Int: ExportFixtureBook]? = nil,
                       locators: [Int: TextLocator] = [:],
                       titles: [String: String] = [:]) {
            LibraryDataManager.shared.booksById = books ?? [42: legacyBook, 77: otzariaBook]
            LegacyIdentityRegistry.shared.fixtureLocators = locators
            LegacyIdentityRegistry.shared.fixtureTitles = titles
        }
        func verify(_ name: String, _ value: Annotation, title: String) throws {
            let node = AnnotationNode(title: value.displayTitle, kind: .annotation, annotation: value)
            let original = AnnotationRTFExporter.buildAttributedString(nodes: [node], calendar: calendar)
            guard let data = AnnotationRTFExporter.rtfData(for: [node], calendar: calendar) else {
                check(name + ".title", false, "rtfData returned nil")
                check(name + ".roundtrip", false, "rtfData returned nil")
                return
            }
            let decoded = try NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
            let titleLine = decoded.string.split(separator: "\n").first { $0.contains(" • ") }.map(String.init) ?? "<missing metadata>"
            check(name + ".title", titleLine.hasPrefix(title + " • "), titleLine)
            check(name + ".roundtrip", decoded.string == original.string, decoded.string)
        }

        configure()
        try verify("legacy-positive-book", annotation(42), title: legacyTitle)

        let sefaria = locator(.sefaria, "Genesis")
        configure(titles: [sefaria.persistenceKey: crossTitle])
        try verify("qualified-sefaria-cached", annotation(-1, sefaria), title: crossTitle)

        configure()
        try verify("qualified-sefaria-work-key", annotation(-2, sefaria), title: "Genesis")

        let embedded = locator(.sefariaEmbedded, "Genesis")
        configure(titles: [embedded.persistenceKey: crossTitle])
        try verify("qualified-embedded-cached", annotation(-3, embedded), title: crossTitle)

        configure()
        try verify("qualified-otzaria-prefixed-id", annotation(-4, locator(.otzaria, "book:77")), title: otzariaTitle)
        try verify("qualified-otzaria-numeric-id", annotation(-5, locator(.otzaria, "77")), title: otzariaTitle)

        configure(locators: [-6: embedded], titles: [embedded.persistenceKey: crossTitle])
        try verify("legacy-surrogate-cached-title", annotation(-6), title: crossTitle)

        configure(locators: [-7: sefaria])
        try verify("legacy-surrogate-work-key", annotation(-7), title: "Genesis")

        configure(titles: [embedded.persistenceKey: crossTitle])
        try verify("qualified-source-wins-legacy-id-collision", annotation(42, embedded), title: crossTitle)

        configure()
        try verify("missing-positive-source-fallback", annotation(404), title: "ספר #404")
        try verify("missing-negative-source-fallback", annotation(-404), title: "ספר לא מזוהה (-404)")

        let value = annotation(42)
        let node = AnnotationNode(title: value.displayTitle, kind: .annotation, annotation: value)
        let attributed = AnnotationRTFExporter.buildAttributedString(nodes: [node], calendar: calendar)
        let text = attributed.string
        check("original-context", text.hasPrefix(value.context + "\n"), text)
        check("original-note", text.contains("\"\(value.note!)\"\n"), text)
        check("original-part-page-tags", text.contains("الجزء: א • الصفحة: ב  -- לימוד  -- תג שני"), text)
        check("original-trailing-spacing", text.hasSuffix("\n\n\n\n"), text)
        let style = attributed.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        check("original-rtl-style", style?.alignment == .right && style?.baseWritingDirection == .rightToLeft)
        check("original-highlight-style", attributed.attribute(.backgroundColor, at: 0, effectiveRange: nil) is NSColor)
        let underlineValue = annotation(42, mode: .underline, note: nil)
        let underlineNode = AnnotationNode(title: "Underline", kind: .annotation, annotation: underlineValue)
        let underline = AnnotationRTFExporter.buildAttributedString(nodes: [underlineNode], calendar: calendar)
        check("original-underline-style",
              (underline.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int) == NSUnderlineStyle.single.rawValue)
        check("original-optional-note", !underline.string.contains("\""), underline.string)

        let root = AnnotationNode(title: "קבוצת ספרים", kind: .root)
        let group = AnnotationNode(title: "קבוצה מקורית", kind: .book)
        group.children = [node]
        root.children = [group, underlineNode]
        guard let nestedData = AnnotationRTFExporter.rtfData(for: [root], calendar: calendar) else {
            throw NSError(domain: "AnnotationRTFBookTitleExport", code: 1)
        }
        let nested = try NSAttributedString(data: nestedData,
                                          options: [.documentType: NSAttributedString.DocumentType.rtf],
                                          documentAttributes: nil)
        check("original-tree-order", nested.string.hasPrefix("קבוצת ספרים\nקבוצה מקורית\n" + value.context + "\n"), nested.string)
        check("original-tree-annotation-count", nested.string.components(separatedBy: legacyTitle + " • ").count - 1 == 2)

        let result = ExportResult(checks: checks, passed: checks.filter(\.passed).count,
                                  failed: checks.filter { !$0.passed }.count,
                                  scope: "Actual AppKit RTF exporter/decode; seven complete original source files; in-memory read-only metadata ports; no database, app UI or SDK execution")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let encoded = try encoder.encode(result)
        FileHandle.standardOutput.write(encoded)
        FileHandle.standardOutput.write(Data("\n".utf8))
        if result.failed != 0 { exit(1) }
    }
}
