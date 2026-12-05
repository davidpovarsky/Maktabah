import Foundation

/// Completes only the production query/filter combinations missing from the
/// unchanged FINAL01 corpus gate. It never creates or edits an index/database.
@main
enum ZayitProductionQueryAcceptance {
    enum Failure: Error { case assertion(String) }
    static func require(_ value: Bool, _ message: String) throws {
        guard value else { throw Failure.assertion(message) }
    }
    static func main() async throws {
        let args=CommandLine.arguments
        guard args.count == 5 else {
            throw Failure.assertion("usage: production-queries database lexical index report")
        }
        let bytes=(try FileManager.default.attributesOfItem(atPath:args[1])[.size] as! NSNumber).int64Value
        try require(bytes == 4_355_063_808,"Require prepared original full-v40 database")
        let paths=ZayitSearchDataPaths(seforimDb:args[1],lexicalDb:args[2],indexDir:args[3])
        let repository=ZayitSearchRepository()
        try await repository.configure(paths:paths)
        var cases:[[String:Any]]=[]
        for query in ["משה","שלום"] {
            let plain=try await repository.search(query:query,near:0,offset:0,limit:50,filters:.init())
            try require(!plain.hits.isEmpty,"Known original corpus query returned no results: "+query)
            let book=plain.hits[0].bookId
            let filtered=try await repository.search(query:query,near:0,offset:0,limit:50,filters:.init(bookIds:[book]))
            try require(!filtered.hits.isEmpty && filtered.hits.allSatisfy { $0.bookId == book },
                        "Original book filter did not retain its selected source")
            for (mode,page) in [("unfiltered",plain),("book-filtered",filtered)] {
                try require(Set(page.hits.map(\.lineId)).count == page.hits.count,"Duplicate source line IDs")
                try require(page.hits.allSatisfy { !$0.stableBookKey.isEmpty && !$0.reference.isEmpty
                    && !$0.snippetHtml.isEmpty && !$0.matchedTerms.isEmpty },"Missing original source metadata")
                cases.append(["query":query,"mode":mode,"selectedBook":book,
                              "page":try JSONSerialization.jsonObject(with:JSONEncoder().encode(page))])
            }
        }
        let report:[String:Any]=["status":"ORIGINAL_V40_QUERY_FILTER_COMPLETION_PASS",
            "cases":cases,"scope":"four original native calls; prior corpus gate owns בראשית with/without filter",
            "newRustBuild":false,"indexRebuilt":false]
        try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:args[4]))
        print("ORIGINAL_V40_QUERY_FILTER_COMPLETION_PASS")
    }
}
