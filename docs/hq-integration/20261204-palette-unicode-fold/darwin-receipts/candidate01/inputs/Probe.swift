import Foundation
import SwiftUI
import Darwin

@main
struct PaletteUnicodeProbe {
    @MainActor static func main() throws {
        var checks: [[String: Any]] = []
        var failures = 0
        var observations: [[String: Any]] = []
        func check(_ name: String, _ passed: Bool, _ expected: Any, _ observed: Any) {
            checks.append(["name": name, "passed": passed, "expected": expected, "observed": observed])
            if !passed { failures += 1 }
            print("\(passed ? "PASS" : "FAIL") \(name)")
        }
        func pairs(_ ranges: [Range<Int>]) -> [[Int]] {
            ranges.map { [$0.lowerBound, $0.upperBound] }
        }
        func boldRanges(_ value: AttributedString) -> [[Int]] {
            value.runs.compactMap { run in
                guard run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true else { return nil }
                return [
                    value.characters.distance(from: value.startIndex, to: run.range.lowerBound),
                    value.characters.distance(from: value.startIndex, to: run.range.upperBound)
                ]
            }
        }
        let foldCases: [(String, Character, String)] = [
            ("sharp_s", "ß", "ss"), ("capital_sharp_s", "ẞ", "ss"),
            ("ffi_ligature", "ﬃ", "ffi"), ("accented_e", "É", "e"),
            ("arabic_mark_retained", "كِ", "كِ")
        ]
        var folds: [[String: String]] = []
        for (name, character, expected) in foldCases {
            let actual = FuzzyMatcher.fold(character)
            folds.append(["name": name, "original": String(character), "folded": actual])
            check("foundation_fold." + name, actual == expected, expected, actual)
        }

        // Independent original-Character offsets, not a second implementation of folding or matching.
        let expanded: [(String, String, String, [[Int]])] = [
            ("sharp_s_candidate", "ss", "ß", [[0, 1]]),
            ("sharp_s_query", "ß", "ss", [[0, 2]]),
            ("street_candidate", "STRASSE", "Straße", [[0, 6]]),
            ("street_query", "Straße", "STRASSE", [[0, 7]]),
            ("office_candidate", "office", "oﬃce", [[0, 4]]),
            ("office_query", "oﬃce", "office", [[0, 6]]),
            ("ffi_candidate", "ffi", "ﬃ", [[0, 1]]),
            ("ffi_query", "ﬃ", "ffi", [[0, 3]]),
            ("noncontiguous_original_offsets", "ffis", "ﬃ Straße", [[0, 1], [2, 3]]),
            ("adjacent_after_expansion", "ssb", "AßB", [[1, 3]]),
            ("adjacent_before_expansion", "ass", "Aß", [[0, 2]]),
            ("query_expansion_in_context", "ßb", "ASSB", [[1, 4]]),
            ("emoji_prefix", "ss", "📚 Straße", [[6, 7]]),
            ("emoji_grapheme_prefix", "ffi", "👩🏽‍💻 oﬃce", [[3, 4]]),
            ("decomposed_prefix", "ess", "e\u{301}ß", [[0, 2]]),
            ("hebrew_prefix", "ss", "בראשית Straße", [[11, 12]]),
            ("arabic_prefix", "ffi", "كتاب oﬃce", [[6, 7]]),
            ("two_expansions", "ssffi", "ßﬃ", [[0, 2]])
        ]
        for (name, query, title, expected) in expanded {
            let result = FuzzyMatcher.match(query, in: title)
            let actual = result.map { pairs($0.ranges) }
            check("expansion." + name + ".ranges", actual == expected, expected, actual as Any? ?? NSNull())
            let rendered = HighlightedText.attributed(title, highlights: result?.ranges ?? [])
            let displayed = String(rendered.characters)
            check("expansion." + name + ".original_utf8", Array(displayed.utf8) == Array(title.utf8),
                  Array(title.utf8), Array(displayed.utf8))
            let styled = boldRanges(rendered)
            check("expansion." + name + ".renderer_ranges", styled == expected, expected, styled)
            observations.append(["name": name, "query": query, "candidate": title,
                                 "ranges": actual as Any? ?? NSNull(), "score": result.map { $0.score } as Any? ?? NSNull()])
        }

        // Literal scores from the unchanged public weights; none of these inputs expands to multiple Characters.
        let unchanged: [(String, String, String, Int, [[Int]])] = [
            ("empty_query", "", "Any book", 0, []),
            ("spaces_only", "   ", "Any book", 0, []),
            ("ascii_exact", "bold", "Bold", 305, [[0, 4]]),
            ("ascii_prefix", "bold", "Bold Italic", 255, [[0, 4]]),
            ("word_initials", "nn", "New Note", 98, [[0, 1], [4, 5]]),
            ("later_word", "note", "Rename Note", 183, [[7, 11]]),
            ("camel_case", "tv", "tableView", 85, [[0, 1], [5, 6]]),
            ("diacritic_prefix", "cafe", "Café Recipes", 255, [[0, 4]]),
            ("hebrew", "תורה", "תורה", 305, [[0, 4]]),
            ("arabic_marks", "كِتَاب", "كِتَاب", 305, [[0, 4]]),
            ("emoji_grapheme", "👩🏽‍💻", "👩🏽‍💻", 161, [[0, 1]]),
            ("full_width", "cafe", "Ｃａｆé", 305, [[0, 4]]),
            ("canonical_combining", "cafe", "cafe\u{301}", 305, [[0, 4]]),
            ("standalone_mark", "\u{301}", "\u{301}", 161, [[0, 1]]),
            ("ordinary_double_s", "ss", "ss", 209, [[0, 2]]),
            ("ordinary_ffi", "ffi", "ffi", 257, [[0, 3]])
        ]
        for (name, query, title, score, expected) in unchanged {
            let result = FuzzyMatcher.match(query, in: title)
            let actual = result.map { pairs($0.ranges) }
            let rendered = HighlightedText.attributed(title, highlights: result?.ranges ?? [])
            let observed: [String: Any] = ["score": result.map { $0.score } as Any? ?? NSNull(),
                                           "ranges": actual as Any? ?? NSNull(),
                                           "utf8": Array(String(rendered.characters).utf8)]
            check("unchanged." + name, result?.score == score && actual == expected
                  && Array(String(rendered.characters).utf8) == Array(title.utf8),
                  ["score": score, "ranges": expected, "utf8": Array(title.utf8)], observed)
            observations.append(["name": name, "query": query, "candidate": title,
                                 "ranges": actual as Any? ?? NSNull(), "score": result.map { $0.score } as Any? ?? NSNull()])
        }
        let rejected: [(String, String, String)] = [
            ("cannot_reuse_expansion", "ssss", "ß"),
            ("out_of_order_expansion", "if", "ﬃ"),
            ("absent_after_expansion", "sx", "ß"),
            ("missing_original_letter", "ffi", "fi"),
            ("ordinary_missing_letter", "new", "Rename Note"),
            ("standalone_mark_not_empty_query", "\u{301}", "Alpha"),
            ("different_emoji", "😀", "😃"),
            ("hebrew_out_of_order", "רות", "תורה"),
            ("arabic_unequal_marks", "كتاب", "كِتَاب")
        ]
        for (name, query, title) in rejected {
            let actual = FuzzyMatcher.match(query, in: title)
            check("negative." + name, actual == nil, "no match",
                  actual.map { ["score": $0.score, "ranges": pairs($0.ranges)] as [String: Any] } as Any? ?? "no match")
        }

        // The complete original section/row producer sees the same commands and stable IDs used by its view.
        let commands = [
            Command("Straße", id: "book:street", section: "Books"),
            Command("Unrelated title", id: "book:keyword", section: "Books", keywords: ["Straße Guide"]),
            Command("Other title", id: "book:other", section: "Other")
        ]
        let sections = CommandPaletteResults.sections(for: "strasse", in: commands)
        let rows = CommandPaletteResults.rows(for: sections)
        let items = rows.compactMap(\.item)
        check("original_results.match_membership", items.map(\.command.id) == ["book:street", "book:keyword"],
              ["book:street", "book:keyword"], items.map(\.command.id))
        check("original_results.stable_row_ids", rows.map(\.id) == ["header:section:Books", "section:Books/book:street", "section:Books/book:keyword"],
              ["header:section:Books", "section:Books/book:street", "section:Books/book:keyword"], rows.map(\.id))
        check("original_results.title_highlight", items.first.map { pairs($0.titleHighlights) } == [[0, 6]],
              [[0, 6]], items.first.map { pairs($0.titleHighlights) } as Any? ?? NSNull())
        let keyword = items.first { $0.command.id == "book:keyword" }
        let keywordMatch = FuzzyMatcher.match("strasse", in: "Straße Guide")
        check("original_results.keyword_half_score_no_highlight",
              keyword != nil && keyword?.titleHighlights.isEmpty == true
                && keyword?.score == keywordMatch.map { $0.score / 2 },
              "same original keyword score / 2; no title highlight",
              ["score": keyword.map { $0.score } as Any? ?? NSNull(),
               "sourceScore": keywordMatch.map { $0.score } as Any? ?? NSNull(),
               "ranges": keyword.map { pairs($0.titleHighlights) } as Any? ?? NSNull()])

        let report: [String: Any] = [
            "passed": checks.count - failures, "failed": failures, "checks": checks,
            "observations": observations, "foundationFolds": folds,
            "locale": Locale.current.identifier,
            "scope": "Five complete original source files. Headless matcher, original sections/rows and attributed renderer only. No View lifecycle, UIKit/AppKit window, app, engine, corpus, database, or native producer execution."
        ]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try bytes.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        print("RESULT \(checks.count - failures) PASS / \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
