import SwiftUI

struct GlobalSearchAdvancedOptionsContent: View {
    @Bindable var session: UnifiedSearchSessionController
    @Environment(\.dismiss) private var dismiss
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        NavigationStack {
            ThemeForm {
                if session.supportsSefariaOptions, session.scope == .advanced {
                    Section(text("Word matching and range", "התאמת מילים וטווח")) {
                        Picker(text("Word matching", "התאמת מילים"), icon: .matchMode, selection: $session.sefariaMatchMode) {
                            Label(text("Exact", "מדויק"), icon: .exactPhrase).tag(LibrarySearchMatchMode.exact)
                            Label(text("Hebrew grammatical forms", "צורות דקדוקיות בעברית"), icon: .wordForms).tag(LibrarySearchMatchMode.hebrewLemmatized)
                        }
                        .accessibilityIdentifier("global-search-sefaria-match")
                        Stepper(value: $session.sefariaWordDistance, in: 0...50) {
                            Label(text("Word distance: \(session.sefariaWordDistance)", "מרחק מילים: \(session.sefariaWordDistance)"), icon: .wordDistance)
                        }
                            .accessibilityIdentifier("global-search-sefaria-distance")
                    }
                } else if !session.isSefaria, session.scope == .advanced {
                    otzariaOptions
                } else if !session.isSefaria, session.scope == .zayit {
                    Section(text(.zayit)) {
                        GlobalSearchZayitMatchPicker(session: session, model: session.zayitSession.model)
                        Text(text("The search uses the \(text(.zayit)) index and the selected books. The language options of \(text(.otzaria)) do not apply here.",
                                  "החיפוש משתמש באינדקס \(text(.zayit)) ובספרים שנבחרו. אין כאן אפשרויות לשוניות של \(text(.otzaria))."))
                    }
                } else {
                    Section {
                        Text(session.isSefaria && !session.supportsSefariaOptions
                             ? text("This \(text(.sefaria)) source supports only exact text search, sorted by relevance.",
                                    "מקור \(text(.sefaria)) זה תומך בחיפוש טקסט מדויק ובמיון לפי רלוונטיות בלבד.")
                             : text("This mode has no advanced settings. For word matching and range, choose the \(text(.searchAdvanced)) mode.",
                                    "במצב זה אין הגדרות מתקדמות. לאפשרויות התאמת מילים וטווח בחרו במצב \(text(.searchAdvanced))."))
                    }
                }
                if let validation = session.optionsValidationMessage {
                    Section { Text(validation).foregroundStyle(.red) }
                        .accessibilityIdentifier("global-search-options-validation")
                }
            }
            .accessibilityIdentifier("global-search-options-content")
            .navigationTitle(text("Search options", "אפשרויות חיפוש"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Done", "סיום")) { dismiss() }
                        .accessibilityIdentifier("global-search-options-done")
                }
            }
        }
    }

    private var otzariaOptions: some View {
        Group {
            Section(text("Word matching and range", "התאמת מילים וטווח")) {
                scopePicker(text("Search range", "טווח חיובי"), icon: .searchScope, selection: $session.otzariaScope)
                    .accessibilityIdentifier("global-search-positive-scope")
                if session.otzariaScope == .wordDistance {
                    Stepper(value: $session.otzariaDistance, in: 0...50) {
                        Label(text("Word distance: \(session.otzariaDistance)", "מרחק מילים: \(session.otzariaDistance)"), icon: .wordDistance)
                    }
                        .accessibilityIdentifier("global-search-distance")
                }
                Picker(text("Word matching", "התאמת מילים"), icon: .matchMode, selection: $session.otzariaWordMatchMode) {
                    ForEach(OtzariaWordMatchMode.allCases) { mode in Label(mode.label, icon: mode.icon).tag(mode) }
                }
                .accessibilityIdentifier("global-search-word-match")
                if session.otzariaWordMatchMode == .atLeast {
                    Stepper(value: $session.otzariaWordMatchCount, in: 1...50) {
                        Label(text("Words to match: \(session.otzariaWordMatchCount)", "מילים להתאמה: \(session.otzariaWordMatchCount)"), icon: .wordCount)
                    }
                        .accessibilityIdentifier("global-search-word-count")
                }
            }
            Section(text("Words to exclude", "מילים להחרגה")) {
                TextField(text("Words to exclude", "מילים להחרגה"), text: $session.otzariaNegativeQuery)
                    .accessibilityIdentifier("global-search-negative-query")
                if !session.otzariaNegativeQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    scopePicker(text("Exclusion range", "טווח שלילה"), icon: .excludeWords, selection: $session.otzariaNegativeScope)
                        .accessibilityIdentifier("global-search-negative-scope")
                    if session.otzariaNegativeScope == .wordDistance {
                        Stepper(value: $session.otzariaNegativeDistance, in: 0...50) {
                            Label(text("Exclusion distance: \(session.otzariaNegativeDistance)", "מרחק שלילה: \(session.otzariaNegativeDistance)"), icon: .wordDistance)
                        }
                            .accessibilityIdentifier("global-search-negative-distance")
                    }
                }
            }
            Section(text("Language options", "אפשרויות לשוניות")) {
                Toggle(text("Prefixes", "קידומות"), icon: .prefixes, isOn: $session.otzariaEnablesPrefixes)
                Toggle(text("Suffixes", "סיומות"), icon: .suffixes, isOn: $session.otzariaEnablesSuffixes)
                Toggle(text("Full and defective spelling", "כתיב מלא וחסר"), icon: .spellingVariants, isOn: $session.otzariaEnablesSpellingVariants)
                Toggle(text("Aramaic", "ארמית"), icon: .aramaic, isOn: $session.otzariaEnablesAramaic)
                Toggle(text("Ignore quotation marks and abbreviations", "התעלמות מגרשיים וראשי תיבות"), icon: .quotationMarks, isOn: $session.otzariaIgnoresQuotes)
            }
            Section(text("Vowels and cantillation", "ניקוד וטעמים")) {
                Toggle(text("Match vowels", "התאמת ניקוד"), icon: .vowels, isOn: $session.otzariaMatchNikud)
                Toggle(text("Match cantillation", "התאמת טעמים"), icon: .cantillation, isOn: $session.otzariaMatchTaamim)
            }
            Section {
                TextField(text("Custom gaps", "מרווחים מותאמים"), text: $session.otzariaCustomSpacingText)
                    .accessibilityIdentifier("global-search-spacing")
                TextField(text("Alternative words", "מילים חלופיות"), text: $session.otzariaAlternativeWordsText)
                    .accessibilityIdentifier("global-search-alternatives")
            } header: { Text(text("Special expressions", "ביטויים מיוחדים")) } footer: {
                Text(text("Separate the gaps between words with commas. Separate alternatives for one word with commas, and the groups of each word position with semicolons. Empty places are kept.", "מרווחים בין מילים מופרדים בפסיק. חלופות לאותה מילה מופרדות בפסיק, וקבוצות לפי מיקום המילה בנקודה־פסיק. מקומות ריקים נשמרים."))
            }
            Section(text("Result grouping", "קיבוץ תוצאות")) {
                Picker(text("Grouping", "קיבוץ"), icon: .groupBy, selection: $session.otzariaGrouping) {
                    Label(text("No grouping", "ללא קיבוץ"), icon: .noChoice).tag(Optional<OtzariaResultGrouping>.none)
                    Label(text("Same section", "אותו סעיף"), icon: .sameSection).tag(Optional(OtzariaResultGrouping.sameSection))
                    Label(text("Identical text", "טקסט זהה"), icon: .identicalText).tag(Optional(OtzariaResultGrouping.identicalText))
                }
                .accessibilityIdentifier("global-search-grouping")
            }
        }
    }

    private func scopePicker(_ title: String, icon: MaayanotIcon, selection: Binding<OtzariaSearchScope>) -> some View {
        Picker(title, icon: icon, selection: selection) {
            Label(text("Word distance", "מרחק מילים"), icon: .wordDistance).tag(OtzariaSearchScope.wordDistance)
            Label(text("Same paragraph", "אותה פסקה"), icon: .sameParagraph).tag(OtzariaSearchScope.sameParagraph)
            Label(text("Same section", "אותו סעיף"), icon: .sameSection).tag(OtzariaSearchScope.sameSection)
        }
    }
}

private struct GlobalSearchZayitMatchPicker: View {
    let session: UnifiedSearchSessionController
    @ObservedObject var model: ZayitSearchViewModel
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        Picker(text("Word matching", "התאמת מילים"), icon: .matchMode, selection: Binding(
            get: { model.matchMode },
            set: { model.matchMode = $0; session.configurationDidChange() }
        )) {
            ForEach(ZayitSearchMatchMode.allCases) { mode in
                Label(mode == .exact ? text("Exact", "מדויק") : text("Flexible – within 5 words", "גמיש — מרחק 5 מילים"),
                      icon: mode == .exact ? .exactPhrase : .wordDistance)
                    .tag(mode)
            }
        }
        .accessibilityIdentifier("global-search-zayit-match")
    }
}

// One icon for an option on every search screen.
extension UnifiedSearchScope {
    var icon: MaayanotIcon {
        switch self {
        case .exact: .exactPhrase
        case .advanced: .searchOptions
        case .fuzzy: .fuzzySearch
        case .zayit: .zayitSearch
        }
    }
}

extension OtzariaSearchOrder {
    var icon: MaayanotIcon {
        switch self {
        case .catalogue: .catalogueOrder
        case .relevance: .relevance
        }
    }
}

extension OtzariaWordMatchMode {
    var icon: MaayanotIcon {
        switch self {
        case .all: .allWords
        case .anyWord: .anyWord
        case .mostWords: .mostWords
        case .atLeast: .wordCount
        }
    }
}
