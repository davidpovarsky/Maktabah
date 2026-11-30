import Foundation

enum StudyEmbeddedTestError: Error { case failed(String) }

@main struct StudyEmbeddedDecoderAcceptance {
    static func expect(_ value: @autoclosure () throws -> Bool, _ name: String) throws {
        guard try value() else { throw StudyEmbeddedTestError.failed(name) }
    }
    static func decode(_ row: ActionObject, catalog: Set<String> = ["Rashi on Genesis"]) throws -> [LibraryRelatedSource] {
        try SefariaEmbeddedRelationshipsAdapter.decodeLinks(.object(["links": .array([.object(row)])]), catalogWorkKeys: catalog)
    }
    static func main() throws {
        let base: ActionObject = ["sourceRef": .string("Rashi on Genesis 1:1:1"),
            "sourceWorkKey": .string("Rashi on Genesis"), "anchorRef": .string("Genesis 1"),
            "category": .string("Commentary"), "type": .string("commentary")]
        var expanded = base
        expanded["anchorRefExpanded"] = .array([.string("Genesis 1:1"), .string("Genesis 1:3")])
        let rows = try decode(expanded)
        try expect(rows.count == 1 && rows[0].anchorRefs == ["Genesis 1:1", "Genesis 1:3"], "expanded anchors override broad anchor")
        try expect(rows[0].locator.backend == .sefariaEmbedded && rows[0].locator.workKey == "Rashi on Genesis", "exact original catalog identity")
        expanded["anchorRefExpanded"] = .string("Genesis 1:2")
        try expect(try decode(expanded)[0].anchorRefs == ["Genesis 1:2"], "single expanded ref")
        expanded["anchorRefExpanded"] = .array([])
        try expect(try decode(expanded)[0].anchorRefs == ["Genesis 1"], "empty expanded ref fallback")
        var missing = base; missing.removeValue(forKey: "anchorRef")
        try expect(try decode(missing)[0].anchorRefs.isEmpty, "missing anchors remain missing")
        let negatives: [ActionObject] = [
            base.merging(["anchorRefExpanded": .array([.integer(1)])]) { _, new in new },
            base.merging(["anchorRefExpanded": .string("")]) { _, new in new },
            base.merging(["backend": .string("sefaria")]) { _, new in new },
            base.merging(["sourceWorkKey": .string("Genesis")]) { _, new in new }
        ]
        for row in negatives {
            do { _ = try decode(row); throw StudyEmbeddedTestError.failed("malformed/foreign identity accepted") }
            catch LibraryBackendError.invalidResponse {}
        }
        print("PASS actual embedded decoder: expanded/single/empty/missing anchors, canonical work identity, malformed anchors and foreign identities rejected")
    }
}
