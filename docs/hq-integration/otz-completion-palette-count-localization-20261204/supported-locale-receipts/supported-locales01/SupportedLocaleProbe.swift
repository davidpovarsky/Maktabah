
import Foundation

@MainActor private struct CountProbe {
    let selection: CommandPaletteSelection
    func rendered() -> String { countLabel }
    private var countLabel: String {
        let count = Set(selection.rows.compactMap { $0.item?.command.id }).count
        return String(localized: "\(count) commands", comment: "Number of distinct commands shown in the command palette.")
    }
}

@main private enum SupportedLocaleChecks {
    @MainActor static func main() throws {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "--fixture-language"),
              args.indices.contains(flag + 1),
              ["ar", "id"].contains(args[flag + 1]) else { exit(2) }
        let language = args[flag + 1]
        let region = language == "ar" ? "ar_IL" : "id_ID"
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: region)
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        var checks: [[String: Any]] = []
        var numericOracle: [String: String] = [:]
        func check(_ name: String, actual: String, expected: String,
                   alternative: String? = nil) {
            checks.append(["name": name,
                           "passed": actual == expected || actual == alternative,
                           "actual": actual, "expected": expected])
        }
        check("bundle.preferred-language",
              actual: Bundle.main.preferredLocalizations.joined(separator: ","),
              expected: language)
        check("bundle.existing-delete-key",
              actual: NSLocalizedString("Delete", comment: "Existing catalog witness."),
              expected: language == "ar" ? "حذف" : "Hapus")
        let counts = [0, 1, 2, 3, 12, 100]
        for count in counts {
            guard let digits = formatter.string(from: NSNumber(value: count)) else {
                throw NSError(domain: "CountLocaleFixture", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Decimal oracle failed."])
            }
            numericOracle[String(count)] = digits
            let rows = (0..<count).map { index in
                CommandPaletteRow.command(CommandPaletteItem(
                    id: "row-\(index)",
                    command: Command("Unexecuted", id: "command-\(index)") {}))
            }
            let actual = CountProbe(selection: CommandPaletteSelection(rows: rows)).rendered()
            let words: String?
            let suffix: String
            if language == "id" {
                words = nil
                suffix = " perintah"
            } else {
                switch count {
                case 0: words = "لا أوامر"; suffix = ""
                case 1: words = "أمر واحد"; suffix = ""
                case 2: words = "أمران"; suffix = ""
                case 3: words = nil; suffix = " أوامر"
                case 12: words = nil; suffix = " أمرًا"
                case 100: words = nil; suffix = " أمر"
                default: preconditionFailure("Undeclared fixture")
                }
            }
            let expected = words ?? digits + suffix
            let isolated = words ?? "\u{2068}" + digits + "\u{2069}" + suffix
            check("count.\(count)", actual: actual, expected: expected, alternative: isolated)
        }
        let failures = checks.filter { ($0["passed"] as? Bool) != true }.count
        let result: [String: Any] = [
            "language": language, "requestedRegion": region,
            "actualLocaleIdentifier": Locale.current.identifier,
            "numberFormatterLocale": formatter.locale.identifier,
            "numeralOracle": numericOracle,
            "preferredLocalizations": Bundle.main.preferredLocalizations,
            "bundlePath": Bundle.main.bundlePath,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "",
            "checks": checks, "passed": checks.count - failures, "failed": failures,
            "boundary": "Original getter/models and actual compiled Bundle.main resources only. No UI/actions/engines.",
        ]
        print(String(decoding: try JSONSerialization.data(
            withJSONObject: result, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        exit(failures == 0 ? 0 : 1)
    }
}
