import Foundation

struct SortCheck: Codable {
    let name: String
    let passed: Bool
    let observed: String
}
struct SortResult: Codable {
    let checks: [SortCheck]
    let passed: Int
    let failed: Int
    let scope: String
}

@main
struct AnnotationSortOrderCases {
    static func main() throws {
        var checks: [SortCheck] = []
        func check(_ name: String, _ passed: Bool, _ observed: String) {
            checks.append(.init(name: name, passed: passed, observed: observed))
        }
        func annotation(_ id: Int64, created: Int64 = 100, context: String = "Alpha",
                        page: Int = 1, part: Int = 1, note: String? = nil) -> Annotation {
            Annotation(id: id, bkId: 42, contentId: 3,
                       range: NSRange(location: 2, length: 3),
                       rangeDiacritics: NSRange(location: 2, length: 3),
                       colorHex: "#FF9300", type: .highlight, note: note,
                       createdAt: created, context: context, page: page, part: part,
                       pageArb: nil, partArb: nil, tags: [], ckRecordId: nil,
                       lastModified: nil, backendLocator: nil)
        }
        func ids(_ values: [Annotation]) -> [Int64] { values.map { $0.id! } }
        let fields: [(AnnotationSortField, String)] = [
            (.createdAt, "createdAt"), (.context, "context"), (.page, "page"), (.part, "part")
        ]

        // Identical effective sort keys deliberately have different note identities,
        // private note content and case-equivalent context. There is no ID tie-break.
        for (field, fieldName) in fields {
            for ascending in [true, false] {
                let name = fieldName + (ascending ? ".ascending" : ".descending")
                let comparator = OriginalAnnotationComparator(field: field, ascending: ascending)
                let a = annotation(2, context: "Alpha", note: "first note")
                let b = annotation(1, context: "ALPHA", note: "second note")
                let selfBefore = comparator.before(a, a)
                check(name + ".strict-self", !selfBefore, "before(a,a)=\(selfBefore)")
                let ab = comparator.before(a, b)
                let ba = comparator.before(b, a)
                check(name + ".strict-equivalent", !ab && !ba, "before(a,b)=\(ab); before(b,a)=\(ba)")
                let equalRows = [a, b, annotation(3), annotation(4)]
                let sorted = equalRows.sorted(by: comparator.before)
                check(name + ".actual-sort-keeps-equal-row-order", ids(sorted) == [2, 1, 3, 4],
                      "actual IDs=\(ids(sorted))")
                let insertion = equalRows.insertionIndex(for: annotation(5), using: comparator.before)
                check(name + ".original-insertion-equal-boundary", insertion == 0,
                      "actual lower-bound index=\(insertion)")
            }
        }

        // Explicit expected precedence witnesses for every original primary and tie key.
        // The complete original insertion method and Swift sorting are both executed.
        let orderedPairs: [(AnnotationSortField, String, Annotation, Annotation)] = [
            (.createdAt, "createdAt.primary", annotation(10, created: 10, context: "Zulu"), annotation(20, created: 20, context: "Alpha")),
            (.createdAt, "createdAt.context-tie", annotation(10, context: "Alpha"), annotation(20, context: "Beta")),
            (.context, "context.primary", annotation(10, created: 90, context: "Alpha"), annotation(20, created: 10, context: "Beta")),
            (.context, "context.createdAt-tie", annotation(10, created: 10, context: "Alpha"), annotation(20, created: 20, context: "ALPHA")),
            (.page, "page.primary", annotation(10, created: 90, page: 1), annotation(20, created: 10, page: 2)),
            (.page, "page.createdAt-tie", annotation(10, created: 10, page: 4), annotation(20, created: 20, page: 4)),
            (.part, "part.primary", annotation(10, created: 90, page: 50, part: 1), annotation(20, created: 10, page: 1, part: 2)),
            (.part, "part.page-tie", annotation(10, created: 90, page: 1, part: 3), annotation(20, created: 10, page: 2, part: 3)),
            (.part, "part.createdAt-tie", annotation(10, created: 10, page: 5, part: 4), annotation(20, created: 20, page: 5, part: 4)),
        ]
        for (field, pairName, low, high) in orderedPairs {
            for ascending in [true, false] {
                let comparator = OriginalAnnotationComparator(field: field, ascending: ascending)
                let before = comparator.before(low, high)
                let reverse = comparator.before(high, low)
                let sortedIDs = ids([high, low].sorted(by: comparator.before))
                let expectedIDs: [Int64] = ascending ? [10, 20] : [20, 10]
                let index = [high].insertionIndex(for: low, using: comparator.before)
                let expectedIndex = ascending ? 0 : 1
                check(pairName + (ascending ? ".ascending" : ".descending"),
                      before == ascending && reverse == !ascending && sortedIDs == expectedIDs && index == expectedIndex,
                      "before=\(before); reverse=\(reverse); sorted=\(sortedIDs); insertion=\(index)")
            }
        }

        let result = SortResult(checks: checks, passed: checks.filter(\.passed).count,
                                failed: checks.filter { !$0.passed }.count,
                                scope: "Byte-exact original private comparator in declared sortOption class shell; four full original value/sort/insertion files; actual Swift sorting and original insertion. No database, tree store, UI or native execution.")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(result)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
        if result.failed > 0 { exit(1) }
    }
}
