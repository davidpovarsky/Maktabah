import Foundation

// Compile with the complete String+OtzariaText.swift and OtzariaModels.swift.
// This checks the original BookLine classification, not rendered Reader UI.
// Preserve the existing h1-h4 heuristic; require the heading tag name to end
// before a delimiter instead of accepting another tag with the same prefix.
// https://html.spec.whatwg.org/multipage/syntax.html#start-tags
// https://infra.spec.whatwg.org/#ascii-whitespace
@main
enum HTMLHeadingBoundaryTests {
    static func main() {
        var passed = 0, failed = 0
        func line(_ content: String) -> OtzariaBookLine {
            .init(id: 12, bookId: 7, lineIndex: 9, content: content, heRef: "מקור")
        }
        func check(_ value: Bool, _ label: String) {
            if value { passed += 1 } else { failed += 1 }
            print("\(value ? "PASS" : "FAIL") \(label)")
        }
        func heading(_ source: String, _ expected: Bool, _ label: String) {
            let actual = line(source).isHeading
            check(actual == expected, "\(label): expected=\(expected) actual=\(actual)")
        }

        let spaces = [("tab", "\t"), ("lf", "\n"), ("ff", "\u{000C}"),
                      ("cr", "\r"), ("space", " ")]
        let otherSpaces = [("vt", "\u{000B}"), ("nbsp", "\u{00A0}"),
                           ("em-space", "\u{2003}"), ("line-separator", "\u{2028}")]
        for level in 1...4 {
            heading("<h\(level)>כותרת</h\(level)>", true, "h\(level)-standard")
            heading("<H\(level)>כותרת</H\(level)>", true, "h\(level)-uppercase")
            heading(" \t\n<h\(level) class='original'>כותרת</h\(level)>", true,
                    "h\(level)-leading-whitespace-and-attribute")
            // The existing helper accepts a solidus after the heading name.
            // Retain that heuristic; this is not a complete HTML parser.
            heading("<h\(level)/>כותרת", true, "h\(level)-existing-solidus-delimiter")
            for (name, space) in spaces {
                heading("<h\(level)\(space)class='original'>כותרת</h\(level)>", true,
                        "h\(level)-ascii-\(name)")
            }
            for suffix in ["0", "x", "-note", ":note", "שם"] {
                heading("<h\(level)\(suffix)>טקסט</h\(level)\(suffix)>", false,
                        "h\(level)-different-tag-\(suffix)")
            }
            for (name, space) in otherSpaces {
                heading("<h\(level)\(space)class='original'>טקסט", false,
                        "h\(level)-non-html-\(name)")
            }
            heading("<h\(level)", false, "h\(level)-unfinished-name")
        }

        for (name, source) in [
            ("empty", ""), ("plain-hebrew", "כותרת רגילה"),
            ("literal-encoded-heading", "&lt;h1&gt;כותרת&lt;/h1&gt;"),
            ("closing-heading", "</h1>טקסט"), ("comment", "<!-- <h1>כותרת -->"),
            ("unsupported-h5", "<h5>טקסט</h5>"), ("unsupported-h6", "<h6>טקסט</h6>"),
            ("heading-not-first", "👩🏽‍💻<h1>כותרת</h1>"),
            ("not-a-heading-name", "<header>טקסט</header>"),
            ("missing-level", "<h>טקסט</h>")
        ] {
            heading(source, false, name)
        }
        // A delimiter completes the name even when the attribute text is unfinished.
        // Retain the original heuristic rather than adding attribute parsing.
        heading("<h1 class='unfinished", true, "existing-attribute-heuristic")
        heading("<H2\u{00A0}extra>", false, "uppercase-other-tag-boundary")

        let original = "<h1>שָׁלוֹם ׆</h1 >פסקה"
        let originalLine = line(original)
        check(originalLine.content == original, "original raw content remains exact")
        check(originalLine.text == "שָׁלוֹם ׆\nפסקה",
              "prior punctuation and HTML whitespace corrections remain")
        check(line("&lt;h1&gt;טקסט&lt;/h1&gt;").text == "<h1>טקסט</h1>",
              "encoded literal heading is decoded only for display")

        print("RESULT \(passed) PASS \(failed) FAIL")
        if failed != 0 { exit(1) }
    }
}
