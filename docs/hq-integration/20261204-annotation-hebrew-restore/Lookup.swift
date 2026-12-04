import Foundation

@main
struct AnnotationHebrewLookup {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 5,
              let before = Bundle(path: args[1]),
              let after = Bundle(path: args[2]),
              let hebrewPath = after.path(forResource: "he", ofType: "lproj"),
              let hebrew = Bundle(path: hebrewPath)
        else { throw NSError(domain: "AnnotationHebrewLookup", code: 1) }

        let expected = try JSONDecoder().decode(
            [String: String].self, from: Data(contentsOf: URL(fileURLWithPath: args[3]))
        )
        var rows: [[String: String]] = []
        var mismatches: [String] = []
        var baselineMatches = 0
        for key in expected.keys.sorted() {
            let actual = hebrew.localizedString(forKey: key, value: nil, table: "Annotation")
            let prior = before.localizedString(forKey: key, value: nil, table: "Annotation")
            rows.append(["key": key, "expected": expected[key]!, "actual": actual, "baseline": prior])
            if actual != expected[key] { mismatches.append(key) }
            if prior == expected[key] { baselineMatches += 1 }
        }

        let importFormat = hebrew.localizedString(
            forKey: "annotationsImportedSuccess", value: nil, table: "Annotation"
        )
        let mergeFormat = hebrew.localizedString(
            forKey: "mergeTagsMessage", value: nil, table: "Annotation"
        )
        let importValue = String(format: importFormat, locale: Locale(identifier: "he"),
                                 arguments: [Int64(7)])
        let mergeValue = String(format: mergeFormat, locale: Locale(identifier: "he"),
                                arguments: ["חדש", "ישן"])
        // Foundation isolates locale-formatted object substitutions with FSI/PDI.
        let formatChecks = [
            importValue == "7 הערות יובאו בהצלחה",
            mergeValue == "התגית '\u{2068}חדש\u{2069}' כבר קיימת. כל ההערות מהתגית '\u{2068}ישן\u{2069}' ימוזגו לתגית '\u{2068}חדש\u{2069}'."
        ]
        let beforeHebrewMissing = before.path(forResource: "he", ofType: "lproj") == nil
        let passed = expected.count == 37 && mismatches.isEmpty && baselineMatches == 0
            && beforeHebrewMissing && formatChecks.allSatisfy { $0 }
        let result: [String: Any] = [
            "passed": passed, "expectedHebrewEntries": expected.count,
            "verifiedHebrewEntries": expected.count - mismatches.count,
            "baselineHebrewMatches": baselineMatches,
            "baselineHebrewBundleMissing": beforeHebrewMissing,
            "candidateLocalizations": after.localizations.sorted(),
            "baselineLocalizations": before.localizations.sorted(),
            "formatChecks": formatChecks, "formattedImport": importValue,
            "formattedMerge": mergeValue, "mismatches": mismatches, "rows": rows,
            "qualification": "Actual Foundation Bundle localizedString and String formatting over actual compiled catalogs; explicit Hebrew resource bundle, no application locale selection, UI, storage, import or SDK execution."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: args[4]), options: .atomic)
        print("Annotation Hebrew resource lookup: \(expected.count - mismatches.count)/\(expected.count), formats \(formatChecks)")
        if !passed { exit(1) }
    }
}
