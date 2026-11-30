import Foundation

/// Executes the production Foundation planner. The small-case oracle enumerates
/// every possible cut set; it does not reimplement the planner's dynamic program.
@main
struct StudyColumnChecks {
    struct Failed: Error {}
    static var assertions = 0
    static var failures: [String] = []

    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        assertions += 1
        if !condition() { failures.append(message) }
    }

    static func cost(_ ranges: [Range<Int>], heights: [Double], spacing: Double) -> Double {
        ranges.map { range in
            range.reduce(0.0) { $0 + max(0, heights[$1]) }
                + Double(max(0, range.count - 1)) * max(0, spacing)
        }.max() ?? 0
    }

    static func exhaustiveMinimum(_ heights: [Double], columns: Int, spacing: Double) -> Double {
        precondition(!heights.isEmpty && heights.count <= 9)
        var best = Double.infinity
        for mask in 0..<(1 << max(0, heights.count - 1)) where mask.nonzeroBitCount == columns - 1 {
            var start = 0
            var ranges: [Range<Int>] = []
            for boundary in 1..<heights.count where mask & (1 << (boundary - 1)) != 0 {
                ranges.append(start..<boundary)
                start = boundary
            }
            ranges.append(start..<heights.count)
            best = min(best, cost(ranges, heights: heights, spacing: spacing))
        }
        return best
    }

    static func checkPartition(_ heights: [Double], columns: Int, spacing: Double, named name: String) {
        let actual = LibraryStudyColumnPlan.partition(heights: heights, columns: columns, spacing: spacing)
        if heights.isEmpty {
            require(actual.isEmpty, "\(name): empty input creates no phantom columns")
            return
        }
        let expectedColumns = max(1, min(columns, heights.count))
        require(actual.count == expectedColumns, "\(name): nonempty column count")
        require(actual.allSatisfy { !$0.isEmpty && $0.lowerBound >= 0 && $0.upperBound <= heights.count },
                "\(name): every measured block belongs to a valid nonempty range")
        require(actual.flatMap(Array.init) == Array(heights.indices),
                "\(name): original order and exact once-only coverage")
        guard actual.count == expectedColumns, actual.allSatisfy({ !$0.isEmpty && $0.upperBound <= heights.count }) else { return }
        if heights.count <= 9 {
            let expected = exhaustiveMinimum(heights, columns: expectedColumns, spacing: spacing)
            require(abs(cost(actual, heights: heights, spacing: spacing) - expected) < 0.000_01,
                    "\(name): minimum tallest measured column against exhaustive cuts")
        }
    }

    static func partitions() {
        checkPartition([], columns: 3, spacing: 20, named: "empty")
        checkPartition([74], columns: 3, spacing: 20, named: "single actual block")
        checkPartition([90, 100, 280, 30, 40, 45], columns: 2, spacing: 20, named: "unequal actual heights")
        checkPartition([0, -10, 44, 0, 500], columns: 0, spacing: -20, named: "negative inputs are clamped")
        checkPartition([1, 2, 3], columns: 9, spacing: 20, named: "more columns than blocks")
        checkPartition([10_000, 1, 1, 1, 1, 1], columns: 3, spacing: 20, named: "unsplittable tall paragraph")
        checkPartition([0, 0, 0, 0], columns: 3, spacing: 0, named: "zero height ties")
        checkPartition([12.5, 21.75, 8.125, 60.25, 7.5], columns: 2, spacing: 3.25, named: "fractional native measurements")
        // Deterministic inputs exercise spacing-sensitive cuts, every small
        // population size and all available column counts without random seeds.
        for seed in 0..<96 {
            let count = seed % 8 + 1
            let heights = (0..<count).map { Double((seed * 37 + $0 * $0 * 17 + $0 * 11) % 313) }
            for columns in 1...min(3, count) {
                checkPartition(heights, columns: columns, spacing: Double(seed % 4) * 7.5,
                               named: "measured-\(seed)-columns-\(columns)")
            }
        }
        checkPartition(Array(repeating: [19.0, 200, 51, 7], count: 40).flatMap { $0 },
                       columns: 3, spacing: 20, named: "long commentary collection")
    }

    static func adaptiveColumns() {
        let cases: [(Double, Int, Double, Bool, Int, String)] = [
            (0, 0, 18, false, 1, "zero width"),
            (-100, 3, 18, false, 1, "negative proposed width"),
            (499.9, 3, 18, false, 1, "just below two columns"),
            (500, 3, 18, false, 2, "two-column boundary includes one gap"),
            (759.9, 3, 18, false, 2, "just below three columns"),
            (760, 3, 18, false, 3, "three-column boundary includes two gaps"),
            (3_000, 0, 18, false, 2, "automatic never exceeds two columns"),
            (3_000, 1, 18, false, 1, "explicit single column"),
            (3_000, 99, 18, false, 3, "requested count capped"),
            (3_000, -2, 18, false, 1, "invalid requested count"),
            (799.9, 3, 30, false, 1, "large commentary font below boundary"),
            (800, 3, 30, false, 2, "large commentary font boundary"),
            (1_209.9, 3, 30, false, 2, "large font below three columns"),
            (1_210, 3, 30, false, 3, "large font three-column boundary"),
            (3_000, 3, 18, true, 1, "accessibility text is a single column"),
            (.infinity, 3, 18, false, 1, "unbounded layout proposal is conservative"),
            (.nan, 3, 18, false, 1, "unknown geometry is conservative"),
            (.greatestFiniteMagnitude, 3, 18, false, 3, "huge finite width cannot overflow Int"),
            (800, 3, .infinity, false, 2, "nonfinite font uses actual fallback size"),
            (800, 3, .greatestFiniteMagnitude, false, 1, "overflowing font minimum stays one column")
        ]
        for (width, requested, font, accessible, expected, name) in cases {
            require(LibraryStudyColumnPlan.columns(width: width, requested: requested, fontSize: font,
                                                  accessibility: accessible) == expected, name)
        }
        for font in [12.0, 20, 32, 48] {
            var previous = 1
            for width in stride(from: 0.0, through: 2_000, by: 37) {
                let actual = LibraryStudyColumnPlan.columns(width: width, requested: 3, fontSize: font, accessibility: false)
                require((1...3).contains(actual) && actual >= previous, "column count grows monotonically at font \(font)")
                previous = actual
            }
        }
    }

    static func readingDirectionAndPullGeometry() {
        for count in 1...3 {
            let ltr = (0..<count).map { LibraryStudyColumnPlan.physicalColumnIndex(logicalIndex: $0, count: count, rightToLeft: false) }
            let rtl = (0..<count).map { LibraryStudyColumnPlan.physicalColumnIndex(logicalIndex: $0, count: count, rightToLeft: true) }
            require(ltr == Array(0..<count), "LTR starts at physical left and preserves logical reading order")
            require(rtl == Array((0..<count).reversed()), "Hebrew starts at physical right and preserves logical reading order")
            require(Set(rtl).count == count, "RTL never overlays two different columns")
        }
        require(LibraryStudyColumnPlan.physicalColumnIndex(logicalIndex: 0, count: 0, rightToLeft: true) == 0,
                "empty layout direction is safe")
        require(LibraryStudyColumnPlan.physicalColumnIndex(logicalIndex: -1, count: 3, rightToLeft: true) == 2,
                "RTL negative logical index is bounded")
        require(LibraryStudyColumnPlan.physicalColumnIndex(logicalIndex: 99, count: 3, rightToLeft: true) == 0,
                "RTL excessive logical index is bounded")
        let cases: [(Double, Double, Double, Double, Double, Double, String)] = [
            (0, 100, 800, 0, 0, 0, "short chapter at rest"),
            (0, 0, 800, 0, 0, 0, "empty chapter at rest"),
            (-24, 100, 800, 24, 30, 0, "short chapter with safe area at rest"),
            (-134, 100, 800, 24, 30, -110, "short chapter top pull"),
            (16, 100, 800, 24, 30, 40, "short chapter small bottom pull is only forty points"),
            (-24, 2_000, 800, 24, 30, 0, "long chapter top rest"),
            (500, 2_000, 800, 24, 30, 0, "ordinary interior scroll never pulls"),
            (1_230, 2_000, 800, 24, 30, 0, "long chapter bottom rest"),
            (1_300, 2_000, 800, 24, 30, 70, "long chapter subthreshold bottom pull"),
            (1_341, 2_000, 800, 24, 30, 111, "long chapter committed bottom pull"),
            (-135, 2_000, 800, 24, 30, -111, "long chapter committed top pull"),
            (1_230, 2_000, 800, 24, 30, 0, "retreat to edge clears committed pull geometry")
        ]
        for (offset, height, viewport, top, bottom, expected, name) in cases {
            let actual = LibraryStudyScrollGeometry.overscroll(offset: offset, contentHeight: height,
                viewportHeight: viewport, topInset: top, bottomInset: bottom)
            require(abs(actual - expected) < 0.000_01, name)
        }
    }

    static func checkParagraphs(_ text: String, threshold: Int, name: String) {
        let ranges = LibraryStudyParagraphs.ranges(in: text, threshold: threshold)
        let original = text as NSString
        if text.isEmpty {
            require(ranges.isEmpty, "\(name): empty text has no fragments")
            return
        }
        require(!ranges.isEmpty, "\(name): nonempty text remains visible")
        var next = 0
        var fragments: [String] = []
        for range in ranges {
            require(range.location == next && range.length > 0 && NSMaxRange(range) <= original.length,
                    "\(name): contiguous UTF-16 coverage, including whitespace")
            guard range.location >= 0, range.length > 0, NSMaxRange(range) <= original.length else { return }
            require(Range(range, in: text) != nil, "\(name): never cuts a surrogate or composed character")
            fragments.append(original.substring(with: range))
            next = NSMaxRange(range)
            if next < original.length {
                let previous = original.character(at: next - 1)
                require([0x0A, 0x0D, 0x2028, 0x2029].contains(previous), "\(name): cut occurs only after a real paragraph boundary")
                require(!(previous == 0x0D && original.character(at: next) == 0x0A), "\(name): CRLF is indivisible")
            }
        }
        require(next == original.length, "\(name): final paragraph and trailing separators retained")
        require(fragments.joined() == text, "\(name): exact original bytes after fragment round trip")
    }

    static func paragraphs() {
        checkParagraphs("", threshold: 1_200, name: "empty")
        checkParagraphs("א", threshold: 1_200, name: "short source")
        let unsplittable = String(repeating: "בְּרֵאשִׁית 👨‍👩‍👧‍👦 ", count: 400)
        checkParagraphs(unsplittable, threshold: 1_200, name: "very long unbroken paragraph")
        require(LibraryStudyParagraphs.ranges(in: unsplittable).count == 1,
                "a long paragraph is not cut by an arbitrary character threshold")
        let unicode = [
            "בְּרֵאשִׁית בָּרָא אֱלֹהִים 👨‍👩‍👧‍👦\r\n",
            "\r\n", "  second paragraph: e\u{301} 🏳️‍🌈\n",
            "السَّلَامُ عَلَيْكُمْ\u{2029}", "line separator\u{2028}still retained\n",
            "סוף ללא מפריד"
        ].joined()
        for threshold in [1, 7, 24, 1200] {
            checkParagraphs(unicode, threshold: threshold, name: "mixed Unicode threshold \(threshold)")
        }
        let longText = (0..<160).map { "פסקה \($0): " + String(repeating: "מילה ", count: $0 % 31 + 1) + "\n\n" }.joined()
        checkParagraphs(longText, threshold: 1_200, name: "long commentary and blank paragraphs")
        require(LibraryStudyParagraphs.ranges(in: longText).count > 1, "real paragraph boundaries permit balancing long commentary")
        checkParagraphs("\n\r\n\u{2029}", threshold: 1, name: "separator-only content")
    }

    static func main() throws {
        partitions()
        adaptiveColumns()
        readingDirectionAndPullGeometry()
        paragraphs()
        let report: [String: Any] = [
            "suite": "StudyColumnChecks", "assertions": assertions,
            "failures": failures, "passed": failures.isEmpty,
            "scope": "Actual Foundation partition/paragraph/adaptive-column code; no SwiftUI or device acceptance claim"
        ]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        print(String(decoding: bytes, as: UTF8.self))
        if !failures.isEmpty { throw Failed() }
    }
}
