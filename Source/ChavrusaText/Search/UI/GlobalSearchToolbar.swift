import SwiftUI

struct GlobalSearchToolbar: ToolbarContent {
    let session: UnifiedSearchSessionController
    let canSaveResults: Bool
    let onSaveResults: () -> Void
    let onSavedResults: () -> Void
    @State private var showsHelp = false
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(action: onSavedResults) { Label(text(.savedResults), systemImage: "bookmark") }
                .accessibilityIdentifier("global-search-saved")
            Menu {
                if canSaveResults && !session.resultsAreDirty && !session.isSearching {
                    Button(text("Save Results", "שמור תוצאות"), systemImage: "square.and.arrow.down", action: onSaveResults)
                        .accessibilityIdentifier("global-search-save")
                }
                Button(text(.savedResults), systemImage: "bookmark", action: onSavedResults)
                if !session.isSefaria {
                    Button(text(.searchData), systemImage: "internaldrive") { session.showsSearchDataSheet = true }
                        .accessibilityIdentifier("global-search-data")
                }
                Button(text("Help", "עזרה"), systemImage: "questionmark.circle") { showsHelp = true }
                Button(text("Clear Query and Results", "אפס שאילתה ותוצאות"), systemImage: "xmark.circle") {
                    session.clearResults()
                    session.query = ""
                }
                .accessibilityIdentifier("global-search-reset")
            } label: { Label(text("More Options", "אפשרויות נוספות"), systemImage: "ellipsis") }
            .accessibilityIdentifier("global-search-more")
            .sheet(isPresented: $showsHelp) { SearchHelpView(isSefaria: session.isSefaria) }
        }
    }
}
