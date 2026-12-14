import Foundation

/// Executes complete, byte-exact production methods with their original renderer.
/// Expected text, terms and UTF-16 ranges are literal fixtures, not derived by a decoder.
@main
enum OtzariaSnippetBoundaryControls {
    struct Fixture {
        let name: String
        let html: String
        let text: String
        let terms: [String]
        let bold: [String]
    }
    struct Check: Codable {
        let name: String
        let actual: [String]
        let expected: [String]
        let passed: Bool
    }
    struct CaseResult: Codable {
        let name: String
        let status: String
        let checks: [Check]
    }
    struct Report: Codable {
        let PASS: Int
        let FAIL: Int
        let SKIP: Int
        let NOT_RUN: Int
        let assertions: Int
        let qualification: [Check]
        let cases: [CaseResult]
    }
    static func check(_ name: String, _ actual: [String], _ expected: [String]) -> Check {
        let actualScalars = actual.map { $0.unicodeScalars.map(\.value) }
        let expectedScalars = expected.map { $0.unicodeScalars.map(\.value) }
        return Check(name: name, actual: actual, expected: expected, passed: actualScalars == expectedScalars)
    }
    static func boldRanges(_ value: NSAttributedString) -> [String] {
        var ranges: [String] = []
        value.enumerateAttribute(NSAttributedString.Key("NSBold"), in: NSRange(location: 0, length: value.length)) { attribute, range, _ in
            if (attribute as? Bool) == true {
                ranges.append("\(range.location):\(range.length)")
            }
        }
        return ranges
    }
    static func main() throws {
        let sentinel = NSMutableAttributedString(string: "😀א")
        sentinel.addAttribute(NSAttributedString.Key("NSBold"), value: true, range: NSRange(location: 2, length: 1))
        let qualification = [
            check("native UTF-16 length", [String(sentinel.length)], ["3"]),
            check("native attributed range", boldRanges(sentinel), ["2:1"])
        ]
        let fixtures: [Fixture] = [
            .init(name: "Hebrew surrounding spaces", html: "לפני <font color=red>מילה</font> אחרי", text: "לפני מילה אחרי", terms: ["מילה"], bold: ["5:4"]),
            .init(name: "English surrounding spaces", html: "one <font color=red>two</font> three", text: "one two three", terms: ["two"], bold: ["4:3"]),
            .init(name: "Leading separator", html: "one <font color=red>two</font>", text: "one two", terms: ["two"], bold: ["4:3"]),
            .init(name: "Trailing separator", html: "<font color=red>one</font> two", text: "one two", terms: ["one"], bold: ["0:3"]),
            .init(name: "Highlight within a word", html: "ab<font color=red>cd</font>ef", text: "abcdef", terms: ["cd"], bold: ["2:2"]),
            .init(name: "Adjacent highlights within a word", html: "<font color=red>ab</font><font color=red>cd</font>", text: "abcd", terms: ["ab", "cd"], bold: ["0:4"]),
            .init(name: "Separated highlights", html: "<font color=red>ab</font> \t\n <font color=red>cd</font>", text: "ab cd", terms: ["ab", "cd"], bold: ["0:2", "3:2"]),
            .init(name: "Cross-fragment whitespace collapse", html: " a \t<font color=red> \n b \t</font>\t c ", text: "a b c", terms: ["b"], bold: ["2:2"]),
            .init(name: "Nonbreaking space entities", html: "a&nbsp;<font color=red>b</font>&nbsp;c", text: "a b c", terms: ["b"], bold: ["2:1"]),
            .init(name: "Encoded tags remain literal", html: "&lt;b&gt; <font color=red>c</font> &amp; d", text: "<b> c & d", terms: ["c"], bold: ["4:1"]),
            .init(name: "Single entity decode", html: "a <font color=red>&amp;lt;word&amp;gt;</font> z", text: "a &lt;word&gt; z", terms: ["lt", "word", "gt"], bold: ["2:12"]),
            .init(name: "Punctuation and term order", html: "x <font color=red>אב, אב. גד!</font> y", text: "x אב, אב. גד! y", terms: ["אב", "גד"], bold: ["2:11"]),
            .init(name: "Niqqud preserved", html: "אָב <font color=red>בְּרֵאשִׁית</font> סוף", text: "אָב בְּרֵאשִׁית סוף", terms: ["בְּרֵאשִׁית"], bold: ["4:11"]),
            .init(name: "Emoji UTF-16 prefix", html: "😀 <font color=red>מילה</font> סוף", text: "😀 מילה סוף", terms: ["מילה"], bold: ["3:4"]),
            .init(name: "Combining scalar preservation", html: "e\u{0301} <font color=red>A\u{030A}</font> z", text: "e\u{0301} A\u{030A} z", terms: ["A\u{030A}"], bold: ["3:2"]),
            .init(name: "Uppercase highlight tags", html: "x <FONT COLOR=RED>y</FONT> z", text: "x y z", terms: ["y"], bold: ["2:1"]),
            .init(name: "Empty input", html: "", text: "", terms: [], bold: []),
            .init(name: "Whitespace-only input", html: "\t \n", text: "", terms: [], bold: []),
            .init(name: "Empty highlight preserves separator", html: " a <font color=red></font> b ", text: "a b", terms: [], bold: []),
            .init(name: "Unterminated highlight preserves text", html: "a <font color=red>b c", text: "a b c", terms: [], bold: []),
            .init(name: "Unmatched closing tag", html: "a </font> b", text: "a b", terms: [], bold: []),
            .init(name: "Nested ordinary markup", html: "a <font color=red><b>x</b></font> z", text: "a x z", terms: ["x"], bold: ["2:2"]),
            .init(name: "Emoji UTF-16 suffix", html: "<font color=red>אב</font> 😀", text: "אב 😀", terms: ["אב"], bold: ["0:2"]),
            .init(name: "Plain unhighlighted markup", html: "  א<br>ב &lt;ג&gt;  ", text: "א ב <ג>", terms: [], bold: [])
        ]
        var cases: [CaseResult] = []
        if qualification.allSatisfy(\.passed) {
            let original = OriginalSnippetRepository()
            for fixture in fixtures {
                let (attributed, terms) = original.format(fixture.html)
                let checks = [
                    check("text scalars", [attributed.string], [fixture.text]),
                    check("highlight terms scalars", terms, fixture.terms),
                    check("bold UTF-16 ranges", boldRanges(attributed), fixture.bold)
                ]
                cases.append(CaseResult(name: fixture.name, status: checks.allSatisfy(\.passed) ? "PASS" : "FAIL", checks: checks))
            }
        }
        let passed = cases.filter { $0.status == "PASS" }.count
        let report = Report(PASS: passed, FAIL: cases.count - passed, SKIP: 0, NOT_RUN: fixtures.count - cases.count,
                            assertions: cases.reduce(0) { $0 + $1.checks.count }, qualification: qualification, cases: cases)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(report)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
        exit(qualification.allSatisfy(\.passed) ? 0 : 2)
    }
}
