import Foundation

extension StudyWorkspaceText {
    /// The app's own language, also where there is no view environment to ask.
    static var appLanguage: Self {
        .init(locale: Locale(identifier: LibraryPresentationPolicy.prefersHebrew() ? "he" : "en"))
    }
}

extension UnifiedSearchSessionController: SearchHeldScreen {}

extension UnifiedSearchSessionController {
    private var text: StudyWorkspaceText { .appLanguage }
    /// Both Sefaria sources honour every option (see SefariaEmbeddedSearchAdapter).
    var supportsSefariaOptions: Bool {
        BackendCoordinator.shared.activeCapabilities.contains(.search)
            && BackendCoordinator.shared.activeBackendID != .otzaria
    }

    /// Continues a search that began inside one book, across the whole library.
    func adopt(query: String, mode: SearchMode, distance: Int) {
        clearResults()
        self.query = query
        selectedBookIds = []
        searchViewModel?.setSelectedBooks([])
        scope = mode == .phrase || !availableScopes.contains(.advanced) ? .exact : .advanced
        let gap = mode == .near ? max(1, distance) : 0
        sefariaWordDistance = gap
        sefariaMatchMode = .hebrewLemmatized
        otzariaDistance = gap
        otzariaWordMatchMode = mode == .or ? .anyWord : .all
        runSearch()
    }

    var supportsResultSorting: Bool {
        BackendCoordinator.shared.activeCapabilities.contains(.search)
            && (supportsSefariaOptions || (!isSefaria && scope != .zayit))
    }

    /// Array equality avoids delimiter ambiguities in user-supplied expressions.
    /// Presentation-only resultKitabFilter and tree filterText are deliberately excluded.
    var requestConfiguration: [String] {
        var values = [query.trimmingCharacters(in: .whitespacesAndNewlines), scope.rawValue,
                      BackendCoordinator.shared.activeBackendID.rawValue,
                      String(describing: BackendCoordinator.shared.generation),
                      selectedBookIds.sorted().map(String.init).joined(separator: ",")]
        if isSefaria {
            if supportsSefariaOptions {
                values += [scope == .exact ? LibrarySearchMatchMode.exact.rawValue : sefariaMatchMode.rawValue,
                           String(scope == .exact ? 0 : sefariaWordDistance), sefariaSortOrder.rawValue,
                           String(sefariaReverseSort)]
            }
        } else if scope == .zayit {
            values += [zayitSession.model.matchMode.rawValue]
        } else {
            values += [otzariaOrder.rawValue]
            if scope == .advanced {
                values += [otzariaNegativeQuery, otzariaScope.rawValue, otzariaNegativeScope.rawValue,
                           otzariaWordMatchMode.rawValue, String(otzariaWordMatchCount),
                           otzariaGrouping?.rawValue ?? "", String(otzariaDistance), String(otzariaNegativeDistance),
                           String(otzariaMatchNikud), String(otzariaMatchTaamim), String(otzariaEnablesPrefixes),
                           String(otzariaEnablesSuffixes), String(otzariaEnablesSpellingVariants),
                           String(otzariaEnablesAramaic), String(otzariaIgnoresQuotes),
                           otzariaCustomSpacingText, otzariaAlternativeWordsText]
            }
        }
        return values
    }

    var resultsAreDirty: Bool {
        hasSubmitted && (configurationInvalidated || submittedConfiguration != requestConfiguration)
    }

    /// The words in the field are no longer those that were searched.
    var wordsChanged: Bool {
        submittedConfiguration?.first != requestConfiguration.first
    }

    /// The advanced options or the book filter are open: more choices may follow.
    var isChoosingSettings: Bool { showsAdvancedOptions || showsBookFilterSheet }

    /// The books, engine and options are still those of the shown results.
    var onlyWordsChanged: Bool {
        guard let submittedConfiguration else { return false }
        return submittedConfiguration.dropFirst() == requestConfiguration.dropFirst()
    }

    /// The screen of the session as it is now, without a running search.
    var currentScreen: SearchPlaceholderTiming.Kept {
        // A cleared field is a new start, not outdated results.
        if resultsAreDirty, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .history }
        return SearchPlaceholderTiming.screenAtSubmit(
            isDirty: resultsAreDirty, wordsChanged: wordsChanged || stoppedUnanswered, hasSubmitted: hasSubmitted,
            wasCancelled: wasCancelled, resultCount: results.count, errorMessage: errorMessage,
            packageMissing: packageMissing)
    }

    /// Stopped, or changed after it was submitted: there is no answer to wait for.
    var searchIsInterrupted: Bool { wasCancelled || resultsAreDirty }

    func searchLayers(_ phase: GlobalSearchMotion.Phase) -> SearchLayers {
        SearchLayers(phase: phase, isSearching: isSearching, isInterrupted: searchIsInterrupted,
                     held: heldScreen, current: currentScreen)
    }

    /// The words the shown results were found with.
    var resultsQuery: String {
        if heldResults != nil { return heldResultsQuery ?? query }
        return resultsAreDirty ? submittedConfiguration?.first ?? query : query
    }

    var filteredResults: [SearchResultItem] {
        let filter = Self.bookFilterText(resultKitabFilter.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !filter.isEmpty else { return results }
        return results.filter { Self.bookFilterText($0.bookTitle).range(of: filter, options: .caseInsensitive) != nil }
    }

    /// Book names compare without quote marks: "רש״י" and "רשי" are the same name.
    private static func bookFilterText(_ value: String) -> String {
        value.normalizeArabic(false).filter { !"\"'\u{05F4}\u{05F3}\u{201C}\u{201D}`".contains($0) }
    }

    /// A short count of the loaded results; the engines' own totals are not
    /// shown, since they count documents or groups rather than these rows.
    var loadedResultsSummary: String {
        let loaded = results.count
        if !resultKitabFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text("\(filteredResults.count) of \(loaded) results", "\(filteredResults.count) מתוך \(loaded) תוצאות")
        }
        let count = loaded == 1 ? text("1 result", "1 תוצאה") : text("\(loaded) results", "\(loaded) תוצאות")
        return hasMore ? count + text(", and more", ", ויש עוד") : count
    }

    var optionsValidationMessage: String? {
        guard !isSefaria, scope == .advanced else { return nil }
        guard otzariaDistance >= 0, otzariaNegativeDistance >= 0, otzariaWordMatchCount > 0 else {
            return text("Enter a distance that is not negative and a positive number of words.", "יש להזין מרחק שאינו שלילי ומספר מילים חיובי.")
        }
        // Empty positions are meaningful. Validate without rewriting or dropping them.
        for value in otzariaCustomSpacingText.split(separator: ",", omittingEmptySubsequences: false) {
            let token = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty && (Int(token) == nil || (Int(token) ?? -1) < 0) {
                return text("A custom gap must be a whole number that is not negative; separate the positions with commas.", "מרווח מותאם חייב להיות מספר שלם שאינו שלילי; הפרידו בין המיקומים בפסיק.")
            }
        }
        return nil
    }
}
