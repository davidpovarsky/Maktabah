import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Input rectangles are in PDF page space (larger y is higher on the page).
/// Graphemes already have their native Unicode order within each text run.
enum ReadrPDFReadingOrder {
    typealias Row = [ReadrPDFGlyph]

    static func lines(_ glyphs: [ReadrPDFGlyph], source: String) -> [ReadrPDFOrderedLine] {
        guard !glyphs.isEmpty, !source.isEmpty else { return [] }
        let rtl = hasHebrew(source)
        // A source gap between consecutive graphemes was whitespace. Neighbours
        // in visual order can be at opposite ends of two such native words.
        var tokens = [Int: Int]()
        var end = 0
        var token = 0
        for glyph in glyphs.sorted(by: { $0.range.location < $1.range.location }) {
            if glyph.range.location > end { token += 1 }
            tokens[glyph.range.location] = token
            end = NSMaxRange(glyph.range)
        }
        let groups = sections(baselines(glyphs), rtl: rtl, source: source as NSString)
        return groups.enumerated().flatMap { column, rows in
            rows.map { ReadrPDFOrderedLine(column: column, words: words($0, tokens: tokens)) }
        }
    }

    private static func baselines(_ glyphs: Row) -> [Row] {
        var rows = [Row]()
        for glyph in glyphs.sorted(by: { $0.bounds.midY > $1.bounds.midY }) {
            // Small references share the body baseline. Anchoring each row
            // at its first glyph prevents cumulative drift into the next row.
            if let anchor = rows.last?.first?.bounds,
               anchor.midY - glyph.bounds.midY < max(anchor.height, glyph.bounds.height) * 0.45 {
                rows[rows.count - 1].append(glyph)
            } else {
                rows.append([glyph])
            }
        }
        return rows.map { row in row.sorted { $0.bounds.midX < $1.bounds.midX } }
    }

    private static func sections(_ rows: [Row], rtl: Bool, source: NSString) -> [[Row]] {
        guard let split = gutter(rows, source: source) else { return [rows] }
        var groups = [[Row]]()
        var left = [Row]()
        var right = [Row]()
        var full = [Row]()
        func flushColumns() {
            for column in rtl ? [right, left] : [left, right] where !column.isEmpty {
                groups.append(column)
            }
            left = []
            right = []
        }
        for (line, row) in rows.enumerated() {
            // A detached folio follows both columns, regardless of alignment.
            if line == rows.count - 1, line > 0, let previous = rows[line - 1].first,
               let first = row.first, previous.bounds.midY - first.bounds.midY > 2 * first.bounds.height,
               row.allSatisfy({ $0.text.allSatisfy(\.isNumber) }) {
                flushColumns()
                if !full.isEmpty { groups.append(full); full = [] }
                groups.append([row])
                continue
            }
            let index = row.firstIndex { $0.bounds.midX >= split } ?? row.count
            if index > 0, index < row.count {
                let a = row[index - 1].bounds
                let b = row[index].bounds
                if b.minX - a.maxX < min(a.height, b.height) {
                    // A line running through the gutter closes the preceding
                    // two-column block (e.g. full-width footnotes).
                    flushColumns()
                    full.append(row)
                    continue
                }
            }
            // A short final footnote line may fit entirely on one side.
            // Keep close continuations of the same size in the spanning block.
            if let previous = full.last?.first?.bounds, let box = row.first?.bounds,
               index == 0 || index == row.count,
               abs(previous.height - box.height) <= previous.height * 0.25,
               previous.midY - box.midY <= previous.height * 2 {
                full.append(row)
                continue
            }
            if !full.isEmpty {
                groups.append(full)
                full = []
            }
            if index > 0 { left.append(Array(row[..<index])) }
            if index < row.count { right.append(Array(row[index...])) }
        }
        flushColumns()
        if !full.isEmpty { groups.append(full) }
        return groups
    }

    private enum GutterEvidence {
        case none, isolated, compact, strong, parallel

        var isStrong: Bool { self == .strong || self == .parallel }
    }

    // Index references can repeat or restart. Judge the entire margin
    // before trusting the order in which the PDF emitted its columns.
    private static func numbered(_ sides: [ArraySlice<ReadrPDFGlyph>], leadingText: Bool) -> Bool {
        guard sides.count >= 2 else { return false }
        var numerals = 0
        var explicit = false
        for side in sides {
            let raw = side.sorted { $0.range.location < $1.range.location }.map(\.text).joined()
            let word = raw.filter { $0.isLetter || $0.isNumber }
            guard !word.isEmpty else { continue }
            if word.allSatisfy(\.isNumber) {
                explicit = true
            } else if word.first?.isASCII == true {
                guard word.uppercased().wholeMatch(of: #/M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})/#) != nil
                else { continue }
            } else {
                guard word.wholeMatch(of: #/[קרשת]*(טו|טז|[יכלמנסעפצ]?[אבגדהוזחט]?)/#) != nil else { continue }
            }
            numerals += 1
            if raw != word { explicit = true }
        }
        // Without numeral notation, keep the ordinary gutter vote if the
        // column also contains prose. Bare words can be short verse.
        return explicit ? numerals * 2 > sides.count : !leadingText && numerals == sides.count
    }

    // Facing lines need text on both sides. A leader and folio can have
    // separate native runs and a wide gap without any second text flow.
    private static func evidence(_ row: Row, at i: Int, source: NSString) -> GutterEvidence {
        guard i >= 2, row.count - i >= 2 else { return .none }
        let gap = row[i].bounds.minX - row[i - 1].bounds.maxX
        guard gap >= row[i].bounds.height else { return .none }
        let left = row[..<i], right = row[i...]
        guard left.contains(where: { $0.text.contains(where: \.isLetter) }),
              right.contains(where: { $0.text.contains(where: \.isLetter) }) else { return .none }
        let a = left.dropFirst().reduce(left[0].range) { NSUnionRange($0, $1.range) }
        let b = right.dropFirst().reduce(right[i].range) { NSUnionRange($0, $1.range) }
        let start = min(NSMaxRange(a), NSMaxRange(b)), end = max(a.location, b.location)
        guard end > start, end <= source.length,
              source.rangeOfCharacter(from: .newlines, options: [],
                range: NSRange(location: start, length: end - start)).location != NSNotFound else { return .none }

        func multipleRuns(_ side: ArraySlice<ReadrPDFGlyph>, _ span: NSRange) -> Bool {
            span.length > side.reduce(0) { $0 + $1.range.length }
                || zip(side, side.dropFirst()).contains { NSMaxRange($0.range) < $1.range.location }
        }
        let leftRuns = multipleRuns(left, a), rightRuns = multipleRuns(right, b)

        // For compact parallel lines, compare the continuous text facing
        // the gap. A detached run beyond that text cannot change its width.
        func ink(_ indices: some Sequence<Int>) -> CGFloat {
            var width: CGFloat = 0
            var previous: CGRect?
            for index in indices {
                let glyph = row[index], box = glyph.bounds
                if let p = previous, max(p.minX - box.maxX, box.minX - p.maxX) >= box.height { break }
                if glyph.text.contains(where: { $0.isLetter || $0.isNumber }) { width += box.width }
                previous = box
            }
            return width
        }
        let x = ink(left.indices.reversed()), y = ink(right.indices)
        // At an outer margin, two runs can be a label and its number.
        // Require comparable continuous text on both sides of the gap.
        if leftRuns && rightRuns { return min(x, y) * 2 >= max(x, y) ? .parallel : .strong }
        let height = row[i].bounds.height
        if min(x, y) >= max(gap * 0.3, max(x, y) * 0.9, height * 2) { return .strong }
        // A narrower flow needs repeated facing lines. A short word
        // stranded across a gap much wider than itself is ambiguous.
        func continuous(_ side: ArraySlice<ReadrPDFGlyph>, _ runs: Bool, _ width: CGFloat) -> Bool {
            if runs { return true }
            return side.allSatisfy { $0.text.allSatisfy(\.isLetter) }
                && (width >= 2 * height || (side.count >= 3 && gap <= 2 * width))
        }
        if continuous(left, leftRuns, x) && continuous(right, rightRuns, y) { return .compact }
        // A wide stanza gap can dwarf a three-letter word. Only native
        // column-major order can corroborate these otherwise isolated runs.
        return left.count >= 3 && right.count >= 3 ? .isolated : .none
    }

    private static func gutter(_ rows: [Row], source: NSString) -> CGFloat? {
        guard rows.count > 1 else { return nil }
        let page = rows.reduce(CGRect.null) { page, row in
            row.reduce(page) { $0.union($1.bounds) }
        }
        // Find a recurring corridor between independent text flows.
        // One large justified space or a title cannot establish two columns.
        var edges = [(x: CGFloat, delta: Int)]()
        typealias Gap = (left: CGRect, right: CGRect)
        func addGap(_ a: CGRect, _ b: CGRect, alternative: Gap? = nil) {
            let left = max(a.maxX, page.midX - page.width / 4)
            let right = min(b.minX, page.midX + page.width / 4)
            if right - left >= min(a.height, b.height) * 1.2 {
                // An alternative can redirect a vote, but cannot revive a clipped-out gap.
                edges.append((alternative?.left.maxX ?? left, 1))
                edges.append((alternative?.right.minX ?? right, -1))
            }
        }
        // Vote for the most balanced gap first. A label indent can be more
        // central than the real gutter, but only a repeated pair can replace it.
        var alternatives = [(balanced: Gap, pair: Gap)]()
        var pairs = [Gap]()
        for row in rows {
            func gap(_ i: Int) -> Gap { (row[i - 1].bounds, row[i].bounds) }
            func imbalance(_ i: Int) -> CGFloat {
                let left = row[i - 1].bounds.maxX - row[0].bounds.minX
                let right = row[row.count - 1].bounds.maxX - row[i].bounds.minX
                return abs(left - right)
            }
            let candidates = row.indices.dropFirst().compactMap { i -> (index: Int, strength: GutterEvidence)? in
                let strength = evidence(row, at: i, source: source)
                return strength == .none ? nil : (i, strength)
            }
            let ordinary = candidates.filter { $0.strength != .isolated }
            guard let best = (ordinary.isEmpty ? candidates : ordinary).min(by: {
                imbalance($0.index) < imbalance($1.index)
            }) else { continue }
            let balanced = gap(best.index)
            if ordinary.count > 1, let pair = ordinary.filter({ $0.strength == .parallel }).min(by: {
                imbalance($0.index) < imbalance($1.index)
            }) {
                let facing = gap(pair.index)
                pairs.append(facing)
                if !best.strength.isStrong {
                    alternatives.append((balanced, facing))
                    continue
                }
            }
            addGap(balanced.left, balanced.right)
        }
        // Only rows with competing gaps count, even if a change in caption
        // width made the parallel gap the balanced choice on some rows.
        let commonLeft = pairs.map { $0.left.maxX }.max() ?? 0
        let commonRight = pairs.map { $0.right.minX }.min() ?? 0
        let canOverride = pairs.count >= 3 && commonLeft < commonRight
        for (balanced, pair) in alternatives {
            addGap(balanced.left, balanced.right, alternative: canOverride ? pair : nil)
        }
        // The two columns can start on different baselines. Count a facing
        // pair once when their vertical extents overlap.
        for (a, b) in zip(rows, rows.dropFirst()) {
            guard let last = a.last?.bounds, let first = b.first?.bounds,
                  last.minY < first.maxY else { continue }
            if last.maxX < page.midX, first.minX > page.midX,
               evidence(a + b, at: a.count, source: source).isStrong {
                addGap(last, first)
            } else if let end = b.last?.bounds, let start = a.first?.bounds,
                      end.maxX < page.midX, start.minX > page.midX,
                      evidence(b + a, at: b.count, source: source).isStrong {
                addGap(end, start)
            }
        }
        var previous: CGFloat = 0
        var active = 0
        var best = 0
        var width: CGFloat = 0
        var split: CGFloat?
        for edge in edges.sorted(by: { $0.x < $1.x }) {
            let gap = edge.x - previous
            if gap > 0, active > 0, active > best || (active == best && gap > width) {
                best = active
                width = gap
                split = (previous + edge.x) / 2
            }
            previous = edge.x
            active += edge.delta
        }
        guard let split else { return nil }
        // Keep all facing rows for the margin check, including short numerals.
        var firstSide = [ArraySlice<ReadrPDFGlyph>]()
        var secondSide = [ArraySlice<ReadrPDFGlyph>]()
        var supported = 0, facing = 0, longest = 0, candidates = 0
        for row in rows {
            let i = row.firstIndex { $0.bounds.midX >= split } ?? row.count
            guard i > 0, i < row.count else { continue }
            if row[i].bounds.minX - row[i - 1].bounds.maxX >= row[i].bounds.height {
                firstSide.append(row[..<i])
                secondSide.append(row[i...])
            }
            switch evidence(row, at: i, source: source) {
            case .parallel, .strong:
                supported += 1
                facing += 1
            case .compact:
                facing += 1
            case .isolated:
                facing = 0
            case .none:
                facing = 0
                continue
            }
            candidates += 1
            longest = max(longest, facing)
        }
        // Only native column order can corroborate isolated words.
        func precedes(_ a: [ArraySlice<ReadrPDFGlyph>], _ b: [ArraySlice<ReadrPDFGlyph>]) -> Bool {
            guard let end = a.joined().lazy.map({ $0.range.location }).max(),
                  let start = b.joined().lazy.map({ $0.range.location }).min() else { return false }
            return end < start
        }
        let leftFirst = precedes(firstSide, secondSide), rightFirst = precedes(secondSide, firstSide)
        guard !numbered(firstSide, leadingText: leftFirst), !numbered(secondSide, leadingText: rightFirst) else {
            return nil
        }
        // Three short facing rows suffice unless one side repeats the same
        // caption throughout. In that case retain the longer run requirement.
        func varies(_ sides: [ArraySlice<ReadrPDFGlyph>]) -> Bool {
            guard let first = sides.first else { return false }
            return sides.dropFirst().contains { !$0.elementsEqual(first, by: { $0.text == $1.text }) }
        }
        if candidates >= 3 && (leftFirst || rightFirst) { return split }
        if longest >= 5 || (longest >= 3 && (supported > 0 || (varies(firstSide) && varies(secondSide)))) {
            return split
        }
        // Staggered lines have no shared row but support the same corridor.
        let left = rows.filter { $0.count >= 2 && ($0.last?.bounds.maxX ?? split) < split }
        let right = rows.filter { $0.count >= 2 && ($0.first?.bounds.minX ?? split) > split }
        // A single short column can face several aligned continuation lines.
        let oneShort = supported == 1 && max(left.count, right.count) >= 3
        return supported >= 2 || oneShort || (left.count >= 2 && right.count >= 2) ? split : nil
    }
}
