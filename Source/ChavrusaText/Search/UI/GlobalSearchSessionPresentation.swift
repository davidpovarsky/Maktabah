import Foundation

extension StudyWorkspaceText {
    /// The app's own language, also where there is no view environment to ask.
    static var appLanguage: Self {
        .init(locale: Locale(identifier: LibraryPresentationPolicy.prefersHebrew() ? "he" : "en"))
    }
}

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

    var filteredResults: [SearchResultItem] {
        let filter = Self.bookFilterText(resultKitabFilter.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !filter.isEmpty else { return results }
        return results.filter { Self.bookFilterText($0.bookTitle).range(of: filter, options: .caseInsensitive) != nil }
    }

    /// Book names compare without quote marks: "רש״י" and "רשי" are the same name.
    private static func bookFilterText(_ value: String) -> String {
        value.normalizeArabic(false).filter { !"\"'\u{05F4}\u{05F3}\u{201C}\u{201D}`".contains($0) }
    }

    var loadedResultsSummary: String {
        if !resultKitabFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text("\(filteredResults.count) of \(results.count) loaded results · filtered by book name only",
                        "\(filteredResults.count) מתוך \(results.count) תוצאות שנטענו · סינון לפי שם הספר בלבד")
        }
        // Engine aggregate totals describe documents/groups, not necessarily displayed occurrences.
        // Legacy/Embedded precision is not carried through SearchViewModel. Never invent an exact total.
        var summary = text("\(results.count) loaded results", "\(results.count) תוצאות שנטענו")
            + (hasMore ? text(" · more results available", " · תוצאות נוספות זמינות") : "")
        if isSefaria {
            summary += text(" · the total number is not verified", " · המספר הכולל אינו מאומת")
        } else if scope == .zayit {
            summary += text(" · engine report: \(zayitSession.model.totalHits) documents", " · דיווח מנוע: \(zayitSession.model.totalHits) מסמכים")
        } else if let page = otzaria.enginePage {
            summary += text(" · engine report before mapping/grouping: \(page.totalCount)", " · דיווח מנוע לפני מיפוי/קיבוץ: \(page.totalCount)")
        }
        return summary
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
