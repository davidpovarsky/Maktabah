import Foundation

/// A presentation-only partition of one original sibling array. No catalog
/// entry is dropped or flattened. Large ranges get another deferred submenu,
/// so construction remains bounded even for a provider with many siblings.
enum MaktabahSystemMenuPage {
    static let maximumItems = 40
    static let maximumTreeDepth = 64

    static func groups(in bounds: Range<Int>, maximumItems: Int = maximumItems) -> [Range<Int>] {
        guard bounds.lowerBound >= 0, !bounds.isEmpty, maximumItems >= 2 else { return [] }
        let count = bounds.count
        guard count > maximumItems else { return [bounds] }

        var span = maximumItems
        while (count - 1) / span + 1 > maximumItems {
            let (larger, overflow) = span.multipliedReportingOverflow(by: maximumItems)
            if overflow { span = count; break }
            span = larger
        }

        var result: [Range<Int>] = []
        var lower = bounds.lowerBound
        while lower < bounds.upperBound {
            let size = min(span, bounds.upperBound - lower)
            let upper = lower + size
            result.append(lower..<upper)
            lower = upper
        }
        return result
    }
}
