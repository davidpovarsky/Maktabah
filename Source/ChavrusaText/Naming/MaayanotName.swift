import Foundation

/// Every product, feature and screen name the app shows, in one place.
///
/// To rename something, change its value in `Names.xcstrings` (one entry per
/// name, all languages together). Code and other string tables never repeat a
/// name: they insert it from here.
///
/// - Views and code: `MaayanotName.addOns.text`
/// - Inside a sentence: `String(localized: "Save before opening \(MaayanotName.addOns.text)?")`
/// - Beside Hebrew/English pairs: `StudyWorkspaceText(locale: locale)(.studyProfiles)`
/// - App Intents and other places that require a literal:
///   `LocalizedStringResource("name.addOns", table: "Names")`
///
/// To rename the assistant, change the values of `name.hanlin` in that table and
/// nothing else. No App Intent title, Siri phrase or Info.plist text holds its
/// name; `AssistantNameGuardTests` fails if a string table repeats it.
/// The SDK's screens get the name from `MaayanotHanlinNames`.
enum MaayanotName: String, CaseIterable, Sendable {
    // MARK: App and assistant

    /// The app itself, in running text.
    case appName
    /// The AI assistant. The case keeps the original project's name, as its
    /// identifiers and saved data do; what people see is only the table's value.
    case hanlin
    /// The assistant's chat about the open source.
    case studyChat

    // MARK: Tabs and main screens

    case library
    case search
    case annotations
    case history
    case narrators
    case settings
    case savedResults
    /// The screen that installs and repairs the search indexes.
    case searchData
    case tableOfContents
    /// The study panel beside the text (the Inspector).
    case studyTools

    // MARK: Library sources (see `BackendID.maayanotName`)

    case otzaria
    case sefaria
    /// The older online Sefaria source.
    case sefariaLegacy
    /// The Zayit search index, which is also a search mode.
    case zayit

    // MARK: Search modes

    case searchExact
    case searchAdvanced
    case searchFuzzy
    // The four modes of the search inside an open book.
    case bookSearchPhrase
    case bookSearchAllWords
    case bookSearchAnyWord
    case bookSearchNear
    /// Moves a search from the open book to the Search tab.
    case searchEverywhere

    // MARK: Study layouts (see `LibraryStudyLayoutMode.title`)

    /// The menu that holds the layouts below.
    case studyLayout
    case layoutBook
    case layoutParallel
    case layoutCommentariesBelow
    case layoutPage

    // MARK: Study workspace

    case studyProfile
    case studyProfiles
    case tabGroups
    /// The shared study meeting.
    case chavruta

    // MARK: Shelves and shortcuts

    case recentlyOpened
    case allTabs
    case allBooks
    case filterByBooks
    /// The shortcut that searches every book.
    case searchAllBooks

    // MARK: Add-ons

    case addOns
    case addOn
    /// The separate companion app that runs the add-ons. This is the name on its
    /// Home Screen icon: change it only when that app itself is renamed.
    case addOnsApp

    var key: String { "name." + rawValue }

    /// The name in the app's language.
    var text: String { Self.value(for: key) ?? key }

    /// A one-line explanation, for the names that have one. `%@` in it stands
    /// for the name itself.
    var summary: String? {
        Self.value(for: "summary." + rawValue)?.replacingOccurrences(of: "%@", with: text)
    }

    /// Where the table is read from. Only a test replaces it, to show that a new
    /// value reaches the screens.
    @TaskLocal static var strings: Bundle = .main

    // MARK: A chosen language

    /// For labels that are Hebrew or English only, in step with
    /// `StudyWorkspaceText` and `LibraryPresentationPolicy.prefersHebrew()`.
    func text(hebrew: Bool) -> String {
        Self.value(for: key, language: hebrew ? "he" : "en") ?? text
    }

    /// Hebrew for a Hebrew locale, otherwise English.
    func text(locale: Locale) -> String {
        text(hebrew: locale.language.languageCode?.identifier == "he")
    }

    /// For text that is written in Hebrew in every app language.
    var hebrew: String { text(hebrew: true) }
    /// For text that is written in English in every app language.
    var english: String { text(hebrew: false) }

    /// The app's language first, then English where a translation is missing.
    private static func value(for key: String) -> String? {
        value(for: key, in: strings) ?? value(for: key, language: "en")
    }

    private static func value(for key: String, language: String) -> String? {
        strings.path(forResource: language, ofType: "lproj")
            .flatMap(Bundle.init(path:))
            .flatMap { value(for: key, in: $0) }
    }

    private static func value(for key: String, in bundle: Bundle) -> String? {
        let value = bundle.localizedString(forKey: key, value: key, table: "Names")
        return value == key ? nil : value
    }
}

extension BackendID {
    /// The library source's name. App code uses this; `displayName` and
    /// `englishDisplayName` stay for the extensions, which have no Names table.
    var maayanotName: MaayanotName {
        switch self {
        case .otzaria: .otzaria
        case .sefaria: .sefariaLegacy
        case .sefariaEmbedded: .sefaria
        }
    }
}
