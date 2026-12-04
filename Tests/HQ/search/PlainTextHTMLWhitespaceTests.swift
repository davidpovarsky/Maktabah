import Foundation

// Compile this harness together with the complete original
// Source/Otzaria/Core/String+OtzariaText.swift.
//
// The independent expected text follows the existing plain-text contract:
// supported br/p/h1-h4 boundaries become LF; tag stripping precedes entity decoding.
// HTML allows these five ASCII whitespace characters before the tag terminator:
// https://html.spec.whatwg.org/multipage/syntax.html#start-tags
// https://html.spec.whatwg.org/multipage/syntax.html#end-tags
// https://infra.spec.whatwg.org/#ascii-whitespace
@main
struct PlainTextHTMLWhitespaceTests {
    static func main() {
        var passed = 0
        var failed = 0

        func expect(_ name: String, _ actual: String, _ expected: String) {
            if actual == expected {
                passed += 1
                print("PASS \(name)")
            } else {
                failed += 1
                print("FAIL \(name): expected \(expected.debugDescription), got \(actual.debugDescription)")
            }
        }

        let whitespace: [(String, String)] = [
            ("none", ""), ("space", " "), ("tab", "\t"), ("lf", "\n"),
            ("ff", "\u{000C}"), ("cr", "\r"), ("mixed", " \t\r\n\u{000C}  ")
        ]
        let boundaries: [(String, String, String)] = [
            ("br", "<br", ">"), ("br-solidus", "<br", "/>"),
            ("p", "</p", ">"), ("h1", "</h1", ">"), ("h2", "</h2", ">"),
            ("h3", "</h3", ">"), ("h4", "</h4", ">")
        ]
        for (tagName, start, end) in boundaries {
            for (spaceName, space) in whitespace {
                let source = "ראשון\(start)\(space)\(end)שני"
                expect("\(tagName)-\(spaceName)", source.otsariaPlainText, "ראשון\nשני")
            }
            expect("\(tagName)-uppercase",
                   "א\(start.uppercased()) \t\r\n\u{000C}\(end)ב".otsariaPlainText,
                   "א\nב")
        }

        let cases: [(String, String, String)] = [
            ("original-br-space-solidus", "א<br />ב", "א\nב"),
            ("paragraphs", "<p>שלום</p \t><p>עולם</p >", "שלום\nעולם"),
            ("headings", "<h1>א</h1 ><h2>ב</h2\t><h3>ג</h3\n><h4>ד</h4\r>ה", "א\nב\nג\nד\nה"),
            ("retain-two-breaks", "א</p ><br >ב", "א\n\nב"),
            ("collapse-many-breaks", "א<br ><br\t/><br\n/><br\u{000C}>ב", "א\n\nב"),
            ("trim-boundary-breaks", " \n<br \t/>א</p \r>\n", "א"),
            ("real-inline-tags", "אב<mark>גד</mark><em>הו</em>", "אבגדהו"),
            ("inline-at-boundary", "<mark>א</mark><br ><strong>ב</strong>", "א\nב"),
            ("literal-br-entity", "א&lt;br &gt;ב", "א<br >ב"),
            ("literal-end-entity", "א&lt;/p &gt;ב", "א</p >ב"),
            ("real-and-literal", "א&lt;br &gt;<br >ב", "א<br >\nב"),
            ("encoded-ampersand-order", "&amp;lt;br &amp;gt;", "&lt;br &gt;"),
            ("existing-entities", "&quot;א&nbsp;ב&quot; &apos;ג&#39; &amp;", "\"א ב\" 'ג' &"),
            ("emoji-and-combining", "👩🏽‍💻e\u{0301}<br \t/>🇮🇱שָׁלוֹם", "👩🏽‍💻e\u{0301}\n🇮🇱שָׁלוֹם"),
            ("hebrew-punctuation", "בְּמִדְבַּר ׆<br >יָהּ־סֶלָה׃", "בְּמִדְבַּר ׆\nיָהּ־סֶלָה׃"),
            ("embedded-nul", "א\0<br >ב\0", "א\0\nב\0"),
            ("plain-text", "טקסט מקורי 👨‍👩‍👧‍👦 ׆", "טקסט מקורי 👨‍👩‍👧‍👦 ׆"),
            ("empty", "", ""),
            ("literal-incomplete-tag", "א<br ", "א<br")
        ]
        for (name, source, expected) in cases {
            expect(name, source.otsariaPlainText, expected)
        }

        // Similar tag names must keep the original generic tag-stripping behavior.
        for tag in ["<break>", "<bravo >", "</paragraph >", "</h10 >", "</h4-extra >", "</h5 >"] {
            expect("prefix-name-\(tag)", "א\(tag)ב".otsariaPlainText, "אב")
        }

        // These characters are whitespace in other contexts, but are not HTML ASCII
        // whitespace. Do not broaden boundary recognition with Foundation's \s.
        for (name, space) in [("vt", "\u{000B}"), ("nbsp", "\u{00A0}"),
                              ("em-space", "\u{2003}"), ("line-separator", "\u{2028}")] {
            expect("non-html-\(name)-br", "א<br\(space)>ב".otsariaPlainText, "אב")
            expect("non-html-\(name)-p", "א</p\(space)>ב".otsariaPlainText, "אב")
        }

        let display = "👨‍👩‍👧‍👦<br >שָׁלוֹם ׆".otsariaPlainText
        let ranges = display.findHebrewMatchingRanges(keywords: ["שלום"])
        let expectedRange = (display as NSString).range(of: "שָׁלוֹם")
        expect("post-transform-utf16-highlight",
               ranges.map(NSStringFromRange).joined(separator: ","),
               NSStringFromRange(expectedRange))

        print("RESULT passed=\(passed) failed=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
