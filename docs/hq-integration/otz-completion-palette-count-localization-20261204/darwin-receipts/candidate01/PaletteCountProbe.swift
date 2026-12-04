
import Foundation

/// Explicit value wrapper; no SwiftUI lifecycle, action, recents or focus is executed.
@MainActor private struct CountProbe {
    let selection: CommandPaletteSelection
    func rendered() -> String { countLabel }

    private var countLabel: String {
        let count = Set(selection.rows.compactMap { $0.item?.command.id }).count
        return String(localized: "\(count) commands", comment: "Number of distinct commands shown in the command palette.")
    }
}

@main private enum CountChecks {
    @MainActor static func main() throws {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "--fixture-language"),
              args.indices.contains(flag + 1),
              ["en", "he"].contains(args[flag + 1]) else { exit(2) }
        let language = args[flag + 1]
        var checks: [[String: Any]] = []
        func check(_ name: String, _ condition: Bool, actual: String, expected: String) {
            checks.append(["name": name, "passed": condition,
                           "actual": actual, "expected": expected])
        }

        let preferred = Bundle.main.preferredLocalizations
        check("bundle.preferred-language", preferred.first == language,
              actual: preferred.joined(separator: ","), expected: language)
        let witness = NSLocalizedString("Command palette", comment: "Existing production resource witness.")
        let expectedWitness = language == "he" ? "לוח הפקודות" : "Command palette"
        check("bundle.existing-catalog-key", witness == expectedWitness,
              actual: witness, expected: expectedWitness)

        func row(_ id: String, occurrence: Int) -> CommandPaletteRow {
            .command(CommandPaletteItem(id: "row-\(occurrence)",
                command: Command("Unexecuted command", id: id) {}))
        }
        func rows(_ ids: [String], header: Bool = false) -> [CommandPaletteRow] {
            let commands = ids.enumerated().map { row($0.element, occurrence: $0.offset) }
            return header ? [.header(id: "header", title: "Section")] + commands : commands
        }
        let fixtures: [(String, [CommandPaletteRow], Int)] = [
            ("empty", [], 0),
            ("headers-only", [.header(id: "h1", title: "One"), .header(id: "h2", title: "Two")], 0),
            ("one", rows(["A"]), 1),
            ("two", rows(["A", "B"]), 2),
            ("many", rows((0..<12).map { "command-\($0)" }), 12),
            ("duplicate-one", rows(["A", "A", "A"], header: true), 1),
            ("duplicate-two", rows(["A", "B", "A", "B"], header: true), 2),
            ("unicode-and-headers", rows(["ספר", "מקור", "תרגום", "ספר"], header: true), 3),
        ]
        for (name, rows, expectedCount) in fixtures {
            let probe = CountProbe(selection: CommandPaletteSelection(rows: rows))
            let actual = probe.rendered()
            let plain: String
            let isolated: String
            if language == "he", expectedCount == 1 {
                plain = "פקודה אחת"
                isolated = plain
            } else if language == "he", expectedCount == 2 {
                plain = "שתי פקודות"
                isolated = plain
            } else {
                let suffix = language == "he" ? " פקודות" :
                    (expectedCount == 1 ? " command" : " commands")
                plain = String(expectedCount) + suffix
                // Foundation may isolate an interpolated argument for bidi.
                // Accept only the complete numeric span in this exact position.
                isolated = "\u{2068}" + String(expectedCount) + "\u{2069}" + suffix
            }
            check("count." + name, actual == plain || actual == isolated,
                  actual: actual, expected: plain)
        }

        let failed = checks.filter { ($0["passed"] as? Bool) != true }.count
        let result: [String: Any] = [
            "language": language,
            "bundlePath": Bundle.main.bundlePath,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "",
            "preferredLocalizations": preferred,
            "availableLocalizations": Bundle.main.localizations,
            "passed": checks.count - failed, "failed": failed, "checks": checks,
            "boundary": "Original getter + original selection/command values + real Bundle.main catalog. No mounted UI/actions/recents.",
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
