import Foundation

private var checks = 0
private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    guard condition() else { fatalError(message) }
}

private func inspect(_ bounds: Range<Int>, limit: Int = 40) {
    let groups = MaktabahSystemMenuPage.groups(in: bounds, maximumItems: limit)
    if bounds.isEmpty {
        expect(groups.isEmpty, "Empty source must produce no ranges")
        return
    }
    expect(!groups.isEmpty && groups.count <= limit, "Every menu has bounded fanout")
    expect(groups.first?.lowerBound == bounds.lowerBound, "First sibling is preserved")
    expect(groups.last?.upperBound == bounds.upperBound, "Last sibling is preserved")
    var cursor = bounds.lowerBound
    for group in groups {
        expect(!group.isEmpty, "No empty range menu")
        expect(group.lowerBound == cursor, "No gap, duplicate or reorder at a range boundary")
        expect(group.upperBound <= bounds.upperBound, "No invented sibling index")
        if bounds.count > limit {
            expect(group.count < bounds.count, "Opening a range must make progress")
        }
        cursor = group.upperBound
    }
}

for count in [0, 1, 2, 39, 40, 41, 79, 80, 81, 1599, 1600, 1601, 63999, 64000, 64001, 1_000_000] {
    inspect(0..<count)
    inspect(123..<(123 + count))
}
for limit in [2, 3, 7, 40, 101] {
    for count in 1...2_000 { inspect(0..<count, limit: limit) }
}

// Recursively expanding a wide actual catalog must enumerate each original
// occurrence exactly once, including duplicate titles/IDs at different indexes.
func leaves(_ bounds: Range<Int>) -> [Int] {
    if bounds.count <= MaktabahSystemMenuPage.maximumItems { return Array(bounds) }
    return MaktabahSystemMenuPage.groups(in: bounds).flatMap(leaves)
}
for count in [41, 1600, 1601, 80_003] {
    expect(leaves(0..<count) == Array(0..<count), "All original occurrences remain reachable")
}

// The arithmetic must remain bounded without allocating a synthetic catalog.
for bounds in [0..<Int.max, (Int.max - 1_000_000)..<Int.max, (Int.max - 1)..<Int.max] {
    inspect(bounds)
    for chooseLast in [false, true] {
        var current = bounds
        var levels = 0
        while current.count > MaktabahSystemMenuPage.maximumItems {
            let children = MaktabahSystemMenuPage.groups(in: current)
            current = chooseLast ? children.last! : children.first!
            levels += 1
            expect(levels < 32, "Extreme range must reach a leaf with bounded menu depth")
            inspect(current)
        }
    }
}
expect(MaktabahSystemMenuPage.groups(in: 0..<20, maximumItems: 1).isEmpty, "Invalid fanout is rejected")
expect(MaktabahSystemMenuPage.groups(in: -1..<20).isEmpty, "Negative source indexes are rejected")
print("PASS: system-menu partition invariants (\(checks) checks)")
