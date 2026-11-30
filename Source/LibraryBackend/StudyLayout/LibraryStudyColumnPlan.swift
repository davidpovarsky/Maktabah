import Foundation

/// Contiguous minimax partition preserves commentary order down each column.
/// This receives measured native text heights; character counts do not size UI.
enum LibraryStudyColumnPlan {
    static func partition(heights: [Double], columns requested: Int, spacing: Double) -> [Range<Int>] {
        guard !heights.isEmpty else { return [] }
        let n = heights.count, k = max(1, min(requested, heights.count))
        var prefix = [0.0]
        for height in heights { prefix.append(prefix.last! + max(0, height) + max(0, spacing)) }
        var costs = Array(repeating: Array(repeating: Double.infinity, count: n + 1), count: k + 1)
        var cuts = Array(repeating: Array(repeating: 0, count: n + 1), count: k + 1)
        costs[0][0] = 0
        for column in 1...k {
            for end in column...n {
                for start in (column - 1)..<end {
                    let height = prefix[end] - prefix[start] - max(0, spacing)
                    let candidate = max(costs[column - 1][start], height)
                    if candidate < costs[column][end] {
                        costs[column][end] = candidate
                        cuts[column][end] = start
                    }
                }
            }
        }
        var result: [Range<Int>] = [], end = n
        for column in stride(from: k, through: 1, by: -1) {
            let start = cuts[column][end]
            result.append(start..<end); end = start
        }
        return result.reversed()
    }

    static func columns(width: Double, requested: Int, fontSize: Double, accessibility: Bool) -> Int {
        guard !accessibility else { return 1 }
        let finiteWidth = width.isFinite ? max(0, width) : 0
        let finiteFontSize = fontSize.isFinite ? max(0, fontSize) : 20
        let minimum = max(240, finiteFontSize * 13)
        // Clamp before integer conversion, including unbounded layout proposals.
        let rawCapacity = finiteWidth / (minimum + 20) + 20 / (minimum + 20)
        let capacity = Int(max(1, min(3, rawCapacity)))
        return requested == 0 ? min(2, capacity) : min(max(1, requested), capacity)
    }

    static func physicalColumnIndex(logicalIndex: Int, count: Int, rightToLeft: Bool) -> Int {
        guard count > 0 else { return 0 }
        let index = min(max(0, logicalIndex), count - 1)
        return rightToLeft ? count - 1 - index : index
    }
}

enum LibraryStudyScrollGeometry {
    static func overscroll(offset: Double, contentHeight: Double, viewportHeight: Double,
                           topInset: Double, bottomInset: Double) -> Double {
        let fromTop = offset + topInset
        let scrollableHeight = max(0, contentHeight + topInset + bottomInset - viewportHeight)
        return fromTop < 0 ? fromTop : max(0, fromTop - scrollableHeight)
    }
}

/// Split only at real paragraph boundaries. Ranges remain offsets into the
/// original segment, including whitespace and Unicode combining characters.
enum LibraryStudyParagraphs {
    static func ranges(in text: String, threshold: Int = 1_200) -> [NSRange] {
        let source = text as NSString
        guard source.length > threshold else { return source.length == 0 ? [] : [.init(location: 0, length: source.length)] }
        var result: [NSRange] = [], start = 0
        source.enumerateSubstrings(in: NSRange(location: 0, length: source.length), options: .byParagraphs) { _, range, enclosing, _ in
            let end = NSMaxRange(enclosing)
            if end - start >= threshold {
                result.append(.init(location: start, length: end - start)); start = end
            }
            _ = range
        }
        if start < source.length { result.append(.init(location: start, length: source.length - start)) }
        return result
    }
}
