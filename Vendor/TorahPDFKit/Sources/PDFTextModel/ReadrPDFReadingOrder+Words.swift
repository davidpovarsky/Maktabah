import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

extension ReadrPDFReadingOrder {
    static func words(_ row: Row, tokens: [Int: Int]) -> [Row] {
        let rtl = row.contains { hasHebrew($0.text) }
        if rtl, let runs = overlappingRuns(row, tokens: tokens) { return runs }
        func jumped(_ a: ReadrPDFGlyph, _ b: ReadrPDFGlyph) -> Bool {
            guard NSMaxRange(a.range) < b.range.location else { return false }
            // The glyph at a visual seam may be the trailing comma or period
            // of the right-hand run. Compare the letters on either side.
            func letter(_ g: ReadrPDFGlyph, left: Bool) -> ReadrPDFGlyph? {
                if g.text.contains(where: \.isLetter) { return g }
                guard g.text.allSatisfy(\.isPunctuation) else { return nil }
                let candidates = row.filter { tokens[$0.range.location] == tokens[g.range.location]
                    && $0.text.contains(where: \.isLetter)
                    && (left ? $0.bounds.midX < g.bounds.midX : $0.bounds.midX > g.bounds.midX) }
                return left ? candidates.last : candidates.first
            }
            guard let l = letter(a, left: true), let r = letter(b, left: false) else { return false }
            return hasHebrew(l.text) && hasHebrew(r.text) && NSMaxRange(l.range) < r.range.location
                && l.bounds.midX < r.bounds.midX
        }
        // Mirrored brackets can be at the opposite end of their Latin phrase.
        // Group them by their native token, independently of the physical gap.
        let brackets = "()[]{}<>"
        let byToken = Dictionary(grouping: row) { tokens[$0.range.location] }
        let attached = row.filter { glyph in
            brackets.contains(glyph.text) && byToken[tokens[glyph.range.location]]?.contains {
                !$0.text.isEmpty && !brackets.contains($0.text) && !hasHebrew($0.text)
                    && $0.text.contains { $0.isLetter || $0.isNumber }
            } == true
        }
        let omit = Set(attached.map(\.range))
        let body = row.filter { !omit.contains($0.range) }
        // Justified word spaces must stand out from normal letter tracking.
        let tracking = zip(body, body.dropFirst()).compactMap { a, b -> CGFloat? in
            guard tokens[a.range.location] == tokens[b.range.location] else { return nil }
            return b.bounds.minX - a.bounds.maxX
        }.sorted()
        let baseline = tracking.count >= 2 ? max(0, tracking[tracking.count / 2]) : 0
        let repeated = rtl ? repeatedGaps(body) : []
        let disorder = zip(body, body.dropFirst()).contains { a, b in
            jumped(a, b) && tokens[a.range.location] == tokens[b.range.location]
        }
        var words = [Row]()
        for (index, glyph) in body.enumerated() {
            if let previous = words.last?.last {
                let height = min(previous.bounds.height, glyph.bounds.height)
                let gap = glyph.bounds.minX - previous.bounds.maxX
                let separated = tokens[glyph.range.location] != tokens[previous.range.location]
                // Touching boxes alone never erase native spaces. A glued,
                // reversed run on this same baseline is independent evidence.
                let broken = disorder && abs(gap) < height * 0.007
                    && NSMaxRange(glyph.range) + 1 == previous.range.location
                let boundary = (separated && !broken) || (rtl
                    && (jumped(previous, glyph) || repeated.contains(index) || gap > baseline + height * 0.10))
                if !boundary {
                    words[words.count - 1].append(glyph)
                    continue
                }
            }
            words.append([glyph])
        }
        for mark in attached {
            let token = tokens[mark.range.location]
            if let at = words.indices.first(where: { words[$0].contains { tokens[$0.range.location] == token } }) {
                words[at].append(mark)
            }
        }
        for index in words.indices { words[index].sort { $0.range.location < $1.range.location } }
        guard rtl else { return words }
        words.reverse()
        var start = 0
        for index in 0...words.count {
            guard index == words.count || words[index].contains(where: { hasHebrew($0.text) }) else { continue }
            let part = start..<index
            // Neutral tokens and numbers retain native order relative to
            // complete Latin phrases, whose words read from left to right.
            words[part].sort { $0[0].range.location < $1[0].range.location }
            var run = start
            while run < index {
                let end = (run..<index).first { i in
                    !words[i].contains { $0.text.contains(where: \.isLetter) }
                } ?? index
                if end > run {
                    words[run..<end].sort { a, b in
                        let x = a.first { $0.text.contains(where: \.isLetter) }?.bounds.midX ?? 0
                        let y = b.first { $0.text.contains(where: \.isLetter) }?.bounds.midX ?? 0
                        return x < y
                    }
                }
                run = end + 1
            }
            start = index + 1
        }
        return words
    }

    // PDFKit can stretch both end glyphs of a reversed join across
    // neighbouring letters. The shared edge still faces the wrong way.
    // Split in native order before those oversized boxes can mix the runs.
    private static func overlappingRuns(_ row: Row, tokens: [Int: Int]) -> [Row]? {
        guard zip(row, row.dropFirst()).contains(where: {
            $0.bounds.intersection($1.bounds).width > min($0.bounds.width, $1.bounds.width) / 2
        }), row.allSatisfy({ hasHebrew($0.text) || $0.text.allSatisfy(\.isPunctuation) }) else { return nil }
        var runs = [Row]()
        var joined = false
        for g in row.sorted(by: { $0.range.location < $1.range.location }) {
            if let last = runs.last?.last, tokens[last.range.location] == tokens[g.range.location] {
                if abs(last.bounds.maxX - g.bounds.minX) > 0.001 * g.bounds.height {
                    runs[runs.count - 1].append(g)
                    continue
                }
                joined = true
            }
            runs.append([g])
        }
        guard joined, runs.allSatisfy({ $0.count >= 2 && $0.contains { hasHebrew($0.text) } }) else { return nil }
        let centers = runs.map { run in run.reduce(CGFloat.zero) { $0 + $1.bounds.midX } / CGFloat(run.count) }
        guard zip(centers, centers.dropFirst()).allSatisfy(<) else { return nil }
        return runs.reversed()
    }

    /// A tightly justified line can have sub-point or negative word spaces.
    /// Look for repeated advances, leaving isolated kerning and uniform
    /// inter-letter tracking alone. The set contains right-hand glyph indices.
    private static func repeatedGaps(_ row: Row) -> Set<Int> {
        guard let height = row.first?.bounds.height, row.count > 3 else { return [] }
        let epsilon = height * 0.007
        var gaps = [(index: Int, width: CGFloat)]()
        for index in 1..<row.count {
            let gap = row[index].bounds.minX - row[index - 1].bounds.maxX
            if abs(gap) > epsilon, abs(gap) < height * 0.4 {
                gaps.append((index, gap))
            }
        }
        gaps.sort { $0.width < $1.width }
        var result = Set<Int>()
        var start = 0
        while start < gaps.count {
            var end = start + 1
            while end < gaps.count, gaps[end].width - gaps[start].width < epsilon {
                end += 1
            }
            // Tiny repeated kerning is common within short words. Require
            // three substantial runs before inferring tight justification.
            let indices = [0] + gaps[start..<end].map(\.index).sorted() + [row.count]
            if end - start >= 2, zip(indices, indices.dropFirst()).allSatisfy({ $1 - $0 >= 3 }) {
                result.formUnion(indices.dropFirst().dropLast())
            }
            start = end
        }
        return result
    }

    static func hasHebrew(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) || (0xFB1D...0xFB4F).contains($0.value) }
    }
}
