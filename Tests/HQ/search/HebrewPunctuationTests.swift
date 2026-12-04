import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

/// Compile with the complete original Source/Otzaria/Core/String+OtzariaText.swift.
/// The independent Unicode category oracle comes from the runtime UCD properties:
/// https://www.unicode.org/Public/UCD/latest/ucd/UnicodeData.txt
/// 05C6;HEBREW PUNCTUATION NUN HAFUKHA;Po;0;R;;;;;N;;;;;
@main
enum HebrewPunctuationTests {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let detail: String
    }

    static func main() throws {
        var checks: [Check] = []
        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            checks.append(Check(name: name, passed: condition, detail: detail))
        }
        func bytesEqual(_ first: String, _ second: String) -> Bool {
            Data(first.utf8) == Data(second.utf8)
        }
        func ranges(_ text: String, _ keywords: [String], _ expected: [NSRange], _ name: String) {
            let actual = text.findHebrewMatchingRanges(keywords: keywords)
            check(name, actual == expected, "actual=\(actual); expected=\(expected)")
            check(name + " stays within original UTF16", actual.allSatisfy {
                $0.location >= 0 && $0.length >= 0 && NSMaxRange($0) <= text.utf16.count
            })
        }

        // Check the entire established Hebrew mark block against Unicode data,
        // rather than duplicating the production predicate's exclusion list.
        var marks = String.UnicodeScalarView()
        for value in UInt32(0x0591)...UInt32(0x05C7) {
            let scalar = UnicodeScalar(value)!
            let isMark = scalar.properties.generalCategory == .nonspacingMark
            check(String(format: "U+%04X follows Unicode general category", value),
                  scalar.isHebrewNikudOrTaamim == isMark)
            if isMark { marks.append(scalar) }
        }
        check("all original nikud/taamim remove while nun hafukha survives",
              bytesEqual(("א" + String(marks) + "׆ב").removingHebrewNikudAndTaamim(), "א׆ב"))

        for punctuation in ["־", "׀", "׃", "׆", "׳", "״"] {
            let text = "אָ" + punctuation + "בּ"
            check("preserve punctuation \(punctuation) during normalization",
                  bytesEqual(text.removingHebrewNikudAndTaamim(), "א" + punctuation + "ב"))
            ranges(text, [punctuation], [NSRange(location: 2, length: 1)],
                   "explicit punctuation query \(punctuation)")
            ranges(text, ["אב"], [], "do not concatenate across punctuation \(punctuation)")
        }

        ranges("׆א׆", ["׆"], [NSRange(location: 0, length: 1), NSRange(location: 2, length: 1)],
               "both nun hafukha markers remain searchable")
        ranges("׆א׆", ["׆", "׆"], [NSRange(location: 0, length: 1), NSRange(location: 2, length: 1)],
               "duplicate punctuation keywords retain deduplication")
        ranges("אָ׆בּ", ["א׆ב"], [NSRange(location: 0, length: 5)],
               "explicit punctuation phrase retains trailing nikud")
        ranges("אָבּ", ["א׆ב"], [], "punctuation query cannot match absent punctuation")
        ranges("אָבּ׆", ["אב"], [NSRange(location: 0, length: 4)],
               "word highlight stops before trailing nun hafukha")

        let prefixed = "👩🏽‍💻 🇮🇱 e\u{0301} אָ׆בּ"
        let markerRange = (prefixed as NSString).range(of: "׆")
        ranges(prefixed, ["׆"], [markerRange], "punctuation after emoji/flag/combining text uses UTF16")
        let wordStart = (prefixed as NSString).range(of: "אָ").location
        ranges(prefixed, ["א׆ב"], [NSRange(location: wordStart, length: 5)],
               "pointed phrase after multiscalar prefix uses original coordinates")

        ranges("שָׁלוֹם שָׁלוֹם", ["שלום"],
               [NSRange(location: 0, length: 7), NSRange(location: 8, length: 7)],
               "ordinary repeated pointed Hebrew remains searchable")
        ranges("שָׁלוֹם", ["ָ", "֑", " ", ""], [], "mark-only and empty queries stay empty")
        ranges("", ["׆"], [], "empty source stays empty")
        check("non-Hebrew combining marks/emoji preserve exact UTF8",
              bytesEqual("e\u{0301} 👩🏽‍💻 🇮🇱 العربية".removingHebrewNikudAndTaamim(),
                         "e\u{0301} 👩🏽‍💻 🇮🇱 العربية"))
        check("original HTML/entity transformation remains unchanged",
              bytesEqual("<p>&lt;׆&gt;&amp;</p>".otsariaPlainText, "<׆>&"))

        let failed = checks.filter { !$0.passed }.count
        let result = try JSONSerialization.data(withJSONObject: [
            "passed": checks.count - failed,
            "failed": failed,
            "unicodeCategory05C6": String(describing: UnicodeScalar(0x05C6)!.properties.generalCategory),
            "checks": try JSONSerialization.jsonObject(with: JSONEncoder().encode(checks))
        ], options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(result)
        FileHandle.standardOutput.write(Data([0x0A]))
        if failed != 0 { exit(1) }
    }
}
