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
                        Picker(text("Word matching", "התאמת מילים"), selection: $session.sefariaMatchMode) {
                            Text(text("Exact", "מדויק")).tag(LibrarySearchMatchMode.exact)
                            Text(text("Hebrew grammatical forms", "צורות דקדוקיות בעברית")).tag(LibrarySearchMatchMode.hebrewLemmatized)
                        }
                        .accessibilityIdentifier("global-search-sefaria-match")
                        Stepper(text("Word distance: \(session.sefariaWordDistance)", "מרחק מילים: \(session.sefariaWordDistance)"), value: $session.sefariaWordDistance, in: 0...50)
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
                scopePicker(text("Search range", "טווח חיובי"), selection: $session.otzariaScope)
                    .accessibilityIdentifier("global-search-positive-scope")
                if session.otzariaScope == .wordDistance {
                    Stepper(text("Word distance: \(session.otzariaDistance)", "מרחק מילים: \(session.otzariaDistance)"), value: $session.otzariaDistance, in: 0...50)
                        .accessibilityIdentifier("global-search-distance")
                }
                Picker(text("Word matching", "התאמת מילים"), selection: $session.otzariaWordMatchMode) {
                    ForEach(OtzariaWordMatchMode.allCases) { mode in Text(mode.label).tag(mode) }
                }
                .accessibilityIdentifier("global-search-word-match")
                if session.otzariaWordMatchMode == .atLeast {
                    Stepper(text("Words to match: \(session.otzariaWordMatchCount)", "מילים להתאמה: \(session.otzariaWordMatchCount)"), value: $session.otzariaWordMatchCount, in: 1...50)
                        .accessibilityIdentifier("global-search-word-count")
                }
            }
            Section(text("Words to exclude", "מילים להחרגה")) {
                TextField(text("Words to exclude", "מילים להחרגה"), text: $session.otzariaNegativeQuery)
                    .accessibilityIdentifier("global-search-negative-query")
                if !session.otzariaNegativeQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    scopePicker(text("Exclusion range", "טווח שלילה"), selection: $session.otzariaNegativeScope)
                        .accessibilityIdentifier("global-search-negative-scope")
                    if session.otzariaNegativeScope == .wordDistance {
                        Stepper(text("Exclusion distance: \(session.otzariaNegativeDistance)", "מרחק שלילה: \(session.otzariaNegativeDistance)"), value: $session.otzariaNegativeDistance, in: 0...50)
                            .accessibilityIdentifier("global-search-negative-distance")
                    }
                }
            }
            Section(text("Language options", "אפשרויות לשוניות")) {
                Toggle(text("Prefixes", "קידומות"), isOn: $session.otzariaEnablesPrefixes)
                Toggle(text("Suffixes", "סיומות"), isOn: $session.otzariaEnablesSuffixes)
                Toggle(text("Full and defective spelling", "כתיב מלא וחסר"), isOn: $session.otzariaEnablesSpellingVariants)
                Toggle(text("Aramaic", "ארמית"), isOn: $session.otzariaEnablesAramaic)
                Toggle(text("Ignore quotation marks and abbreviations", "התעלמות מגרשיים וראשי תיבות"), isOn: $session.otzariaIgnoresQuotes)
            }
            Section(text("Vowels and cantillation", "ניקוד וטעמים")) {
                Toggle(text("Match vowels", "התאמת ניקוד"), isOn: $session.otzariaMatchNikud)
                Toggle(text("Match cantillation", "התאמת טעמים"), isOn: $session.otzariaMatchTaamim)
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
                Picker(text("Grouping", "קיבוץ"), selection: $session.otzariaGrouping) {
                    Text(text("No grouping", "ללא קיבוץ")).tag(Optional<OtzariaResultGrouping>.none)
                    Text(text("Same section", "אותו סעיף")).tag(Optional(OtzariaResultGrouping.sameSection))
                    Text(text("Identical text", "טקסט זהה")).tag(Optional(OtzariaResultGrouping.identicalText))
                }
                .accessibilityIdentifier("global-search-grouping")
            }
        }
    }

    private func scopePicker(_ title: String, selection: Binding<OtzariaSearchScope>) -> some View {
        Picker(title, selection: selection) {
            Text(text("Word distance", "מרחק מילים")).tag(OtzariaSearchScope.wordDistance)
            Text(text("Same paragraph", "אותה פסקה")).tag(OtzariaSearchScope.sameParagraph)
            Text(text("Same section", "אותו סעיף")).tag(OtzariaSearchScope.sameSection)
        }
    }
}

private struct GlobalSearchZayitMatchPicker: View {
    let session: UnifiedSearchSessionController
    @ObservedObject var model: ZayitSearchViewModel
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        Picker(text("Word matching", "התאמת מילים"), selection: Binding(
            get: { model.matchMode },
            set: { model.matchMode = $0; session.configurationDidChange() }
        )) {
            ForEach(ZayitSearchMatchMode.allCases) { mode in
                Text(mode == .exact ? text("Exact", "מדויק") : text("Flexible – within 5 words", "גמיש — מרחק 5 מילים")).tag(mode)
            }
        }
        .accessibilityIdentifier("global-search-zayit-match")
    }
}
