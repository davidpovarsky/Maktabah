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
        let rows = baselines(glyphs)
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
        let groups = sections(rows, rtl: rtl, source: source as NSString)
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

    private enum GutterEvidence { case none, compact, strong }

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
        if leftRuns && rightRuns { return .strong }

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
        let height = row[i].bounds.height
        if min(x, y) >= max(gap * 0.3, max(x, y) * 0.9, height * 2) { return .strong }
        // A narrower flow needs repeated facing lines. A short word
        // stranded across a gap much wider than itself is ambiguous.
        func continuous(_ side: ArraySlice<ReadrPDFGlyph>, _ runs: Bool, _ width: CGFloat) -> Bool {
            if runs { return true }
            return side.allSatisfy { $0.text.allSatisfy(\.isLetter) }
                && (width >= 2 * height || (side.count >= 3 && gap <= 2 * width))
        }
        return continuous(left, leftRuns, x) && continuous(right, rightRuns, y) ? .compact : .none
    }

    private static func gutter(_ rows: [Row], source: NSString) -> CGFloat? {
        guard rows.count > 1 else { return nil }
        let page = rows.reduce(CGRect.null) { page, row in
            row.reduce(page) { $0.union($1.bounds) }
        }
        // Find the widest recurring corridor in the middle half of the body.
        // One large justified space or a title cannot establish two columns.
        var edges = [(x: CGFloat, delta: Int)]()
        func addGap(_ a: CGRect, _ b: CGRect) {
            let left = max(a.maxX, page.midX - page.width * 0.25)
            let right = min(b.minX, page.midX + page.width * 0.25)
            if right - left >= min(a.height, b.height) * 1.2 {
                edges.append((left, 1))
                edges.append((right, -1))
            }
        }
        // One vote per baseline. Prefer two full text blocks to a wide
        // indentation inside one of them, even if that space is wider.
        for row in rows {
            func imbalance(_ i: Int) -> CGFloat {
                let left = row[i - 1].bounds.maxX - row[0].bounds.minX
                let right = row[row.count - 1].bounds.maxX - row[i].bounds.minX
                return abs(left - right)
            }
            let gaps = row.indices.dropFirst().filter { evidence(row, at: $0, source: source) != .none }
            if let i = gaps.min(by: { imbalance($0) < imbalance($1) }) {
                addGap(row[i - 1].bounds, row[i].bounds)
            }
        }
        // The two columns can start on different baselines. Count a facing
        // pair once when their vertical extents overlap.
        for (a, b) in zip(rows, rows.dropFirst()) {
            guard let last = a.last?.bounds, let first = b.first?.bounds,
                  last.minY < first.maxY else { continue }
            if last.maxX < page.midX, first.minX > page.midX,
               evidence(a + b, at: a.count, source: source) == .strong {
                addGap(last, first)
            } else if let end = b.last?.bounds, let start = a.first?.bounds,
                      end.maxX < page.midX, start.minX > page.midX,
                      evidence(b + a, at: b.count, source: source) == .strong {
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
        // Count only independently supported baselines at this corridor.
        var supported = 0, facing = 0
        for row in rows {
            let index = row.firstIndex { $0.bounds.midX >= split } ?? row.count
            switch evidence(row, at: index, source: source) {
            case .strong:
                supported += 1
                facing += 1
            case .compact:
                facing += 1
            case .none:
                if index > 0 && index < row.count { facing = 0 }
            }
            if facing >= 3 { return split }
        }
        // Staggered lines have no shared row but support the same corridor.
        let left = rows.filter { $0.count >= 2 && ($0.last?.bounds.maxX ?? split) < split }
        let right = rows.filter { $0.count >= 2 && ($0.first?.bounds.minX ?? split) > split }
        // A single short column can face several aligned continuation lines.
        let oneShort = supported == 1 && max(left.count, right.count) >= 3
        return supported >= 2 || oneShort || (left.count >= 2 && right.count >= 2) ? split : nil
    }
}
