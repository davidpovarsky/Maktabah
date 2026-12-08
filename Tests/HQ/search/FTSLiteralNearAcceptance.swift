import Foundation
import SQLite3

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}
private func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    if !value() { throw CheckFailure(description: message) }
}

@main
private enum FTSliteralNearAcceptance {
    static func main() throws {
        try require(CommandLine.arguments.count == 3, "Expected owned fixture and original oracle path")
        let owned = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let oracles = try JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
        ) as? [Any]
        try require(oracles?.isEmpty == true, "This suite does not open a production corpus")
        let databasePath = owned.appendingPathComponent("literal-near-fts5.sqlite").path
        try require(!FileManager.default.fileExists(atPath: databasePath), "Refusing an existing fixture")
        let database = try SQLiteDatabase(path: databasePath)
        try database.execute(query: "CREATE VIRTUAL TABLE documents USING fts5(body, tokenize='unicode61')")
        // Independently authored public text; expected document IDs below are literal or proximity oracles.
        let corpus = [
            (1, "near"), (2, "NEAR"), (3, "near east"), (4, "east"),
            (5, "east near"), (6, "far east"), (7, "near far east"), (8, "nearer east"),
            (9, "the near future"), (10, "alpha beta"), (11, "alpha one beta"),
            (12, "alpha one two three four beta"), (13, "שלום עולם"), (14, "كتاب علم"),
            (15, "alpha near"), (16, "near beta"), (17, "alpha"), (18, "unrelated"),
            (19, "near 3 east"), (20, "near one two three four east"), (21, "nearly")
        ]
        for (id, body) in corpus {
            try database.execute(query: "INSERT INTO documents(rowid,body) VALUES (?,?)", parameters: [id, body])
        }
        var results: [[String: Any]] = []
        func check(_ name: String, input: String, mode: SearchMode, expectedIDs: [Int],
                   expectedKeywords: [String], distance: Int = 10) {
            let compiled = FtsQueryParser.buildFtsQuery(query: input, mode: mode, nearDistance: distance)
            let keywords = FtsQueryParser.extractKeywords(query: input, mode: mode)
            var row: [String: Any] = [
                "name": name, "input": input, "mode": mode.rawValue, "distance": distance,
                "compiled_query": compiled, "actual_keywords": keywords,
                "expected_keywords": expectedKeywords, "expected_document_ids": expectedIDs
            ]
            do {
                let actual: [Int]
                if compiled.isEmpty {
                    actual = []
                } else {
                    actual = try database.fetch(
                        query: "SELECT rowid FROM documents WHERE documents MATCH ? ORDER BY rowid",
                        parameters: [compiled]
                    ) { $0.int(at: 0) }
                }
                row["actual_document_ids"] = actual
                try require(actual == expectedIDs,
                            "Actual FTS5 documents \(actual) differ from independent expected \(expectedIDs)")
                try require(keywords == expectedKeywords,
                            "Original reader keywords \(keywords) differ from \(expectedKeywords)")
                row["status"] = "PASS"
            } catch {
                row["status"] = "FAIL"
                row["error"] = String(describing: error)
            }
            results.append(row)
        }
        let allNear = [1,2,3,5,7,9,15,16,19,20]
        for mode in SearchMode.allCases {
            check("literal_near_mode_\(mode.rawValue)", input: "near", mode: mode,
                  expectedIDs: allNear, expectedKeywords: ["near"])
        }
        check("literal_phrase_near_east", input: "near east", mode: .phrase,
              expectedIDs: [3], expectedKeywords: ["near east"])
        check("literal_all_terms_near_east", input: "near east", mode: .contains,
              expectedIDs: [3,5,7,19,20], expectedKeywords: ["near","east"])
        check("literal_any_terms_near_east", input: "near east", mode: .or,
              expectedIDs: [1,2,3,4,5,6,7,8,9,15,16,19,20], expectedKeywords: ["near","east"])
        check("literal_terms_in_near_mode", input: "near east", mode: .near,
              expectedIDs: [3,5,7,19], expectedKeywords: ["near","east"], distance: 1)
        check("literal_trailing_near", input: "east near", mode: .phrase,
              expectedIDs: [5], expectedKeywords: ["east near"])
        check("literal_uppercase_near", input: "NEAR", mode: .contains,
              expectedIDs: allNear, expectedKeywords: ["NEAR"])
        check("literal_compatibility_near", input: "ＮＥＡＲ", mode: .contains,
              expectedIDs: allNear, expectedKeywords: ["NEAR"])
        check("original_explicit_function", input: "NEAR(alpha beta, 1)", mode: .contains,
              expectedIDs: [10,11], expectedKeywords: ["alpha","beta"])
        check("original_explicit_infix", input: "alpha NEAR/1 beta", mode: .contains,
              expectedIDs: [10,11], expectedKeywords: ["alpha","beta"])
        check("original_explicit_arabic_distance", input: "alpha NEAR/١ beta", mode: .contains,
              expectedIDs: [10,11], expectedKeywords: ["alpha","beta"])
        check("literal_near_inside_function", input: "NEAR(near east, 1)", mode: .contains,
              expectedIDs: [3,5,7,19], expectedKeywords: ["near","east"])
        check("literal_near_inside_infix", input: "near NEAR/1 east", mode: .contains,
              expectedIDs: [3,5,7,19], expectedKeywords: ["near","east"])
        check("original_hebrew_phrase", input: "שלום עולם", mode: .phrase,
              expectedIDs: [13], expectedKeywords: ["שלום עולם"])
        check("original_arabic_normalization", input: "كِتَاب عِلْم", mode: .contains,
              expectedIDs: [14], expectedKeywords: ["كتاب","علم"])
        check("original_plain_all_terms", input: "alpha beta", mode: .contains,
              expectedIDs: [10,11,12], expectedKeywords: ["alpha","beta"])
        check("original_near_prefix_word", input: "nearly", mode: .contains,
              expectedIDs: [21], expectedKeywords: ["nearly"])
        check("original_empty_query", input: " \n\t ", mode: .phrase,
              expectedIDs: [], expectedKeywords: [])
        let passed = results.filter { $0["status"] as? String == "PASS" }.count
        let report: [String: Any] = [
            "status": passed == results.count ? "PASS" : "FAIL",
            "suite": "fts-literal-near", "passed": passed, "failed": results.count - passed,
            "skipped": 0, "cases": results, "corpus_rows": corpus.count,
            "database_path": databasePath, "sqlite_version": String(cString: sqlite3_libversion()),
            "sqlite_source_id": String(cString: sqlite3_sourceid()),
            "sqlite_fts5_is_real": true, "production_database_opened": false,
            "native_app_ui_executed": false, "full_production_parser_and_stemmer": true,
            "declaration_projection": "Exact original LibrarySearchMode and removingHarakat declarations only"
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted,.sortedKeys])
        try data.write(to: owned.appendingPathComponent("RESULT.json"))
        print(String(data: data, encoding: .utf8)!)
        if passed != results.count { exit(1) }
    }
}
