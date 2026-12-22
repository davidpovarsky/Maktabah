import SwiftUI

/// Credits for our search port and the problem report. Our headings and explanations
/// follow the app's language; names and licence titles stay in their original form.
struct ZayitSearchAttributionView: View {
    var body: some View {
        ThemeForm {
            ThemeSection(CreditsText.string("credits.searchHeading")) {
                Text(verbatim: CreditsText.format("credits.searchBody", MaayanotName.zayit.text,
                                                  "kdroidFilter/SeforimLibrary"))
            }
            DiagnosticsKitLicenseSection()
        }
        .navigationTitle(Text(.Setting.credits))
    }
}

/// The Credits table. Arguments are names, inserted unchanged.
enum CreditsText {
    static func string(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: nil, table: "Credits")
    }

    static func format(_ key: String, _ arguments: String...) -> String {
        String(format: string(key), arguments: arguments)
    }
}
