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
            Button(action: onSavedResults) { Label(text(.savedResults), icon: .bookmark) }
                .accessibilityIdentifier("global-search-saved")
            Menu {
                if canSaveResults && !session.resultsAreDirty && !session.isSearching {
                    Button(text("Save Results", "שמור תוצאות"), icon: .save, action: onSaveResults)
                        .accessibilityIdentifier("global-search-save")
                }
                Button(text(.savedResults), icon: .bookmark, action: onSavedResults)
                if !session.isSefaria {
                    Button(text(.searchData), icon: .searchData) { session.showsSearchDataSheet = true }
                        .accessibilityIdentifier("global-search-data")
                }
                Button(text("Help", "עזרה"), icon: .help) { showsHelp = true }
                Button(text("Clear Query and Results", "אפס שאילתה ותוצאות"), icon: .cancel) {
                    session.clearResults()
                    session.query = ""
                }
                .accessibilityIdentifier("global-search-reset")
            } label: { Label(text("More Options", "אפשרויות נוספות"), icon: .more) }
            .accessibilityIdentifier("global-search-more")
            .sheet(isPresented: $showsHelp) { SearchHelpView(isSefaria: session.isSefaria) }
        }
    }
}
