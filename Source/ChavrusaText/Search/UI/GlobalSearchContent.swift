import SwiftUI

struct GlobalSearchContent<Results: View>: View {
    @Bindable var session: UnifiedSearchSessionController
    let viewModel: SearchViewModel
    let onSubmit: () -> Void
    @ViewBuilder let results: () -> Results
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsPlaceholders = false
    @State private var placeholdersShownAt: ContinuousClock.Instant?
    @State private var stillSearching = false
    /// The placeholders stay solid under the results while these fade in.
    @State private var placeholdersUnderResults = false
    @State private var resultsOpacity = 1.0
    private var text: StudyWorkspaceText { .appLanguage }

    /// A search in its first 300 ms changes nothing on screen.
    private var isQuiet: Bool { session.isSearching && !showsPlaceholders }

    var body: some View {
        Group {
            if session.resultsAreDirty, session.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // A cleared field is a new start, not outdated results.
                GlobalSearchHistoryContent(session: session, viewModel: viewModel, onSubmit: onSubmit)
            } else if session.resultsAreDirty {
                settingsChangedNotice
            } else if isQuiet {
                // For 300 ms whatever was on screen at submit stays unchanged.
                keptScreen(session.heldScreen ?? .history)
            } else if session.isSearching || (showsPlaceholders && !session.wasCancelled) {
                GlobalSearchLoadingContent(session: session, showsPlaceholders: showsPlaceholders, stillSearching: stillSearching)
            } else if session.wasCancelled {
                cancelledNotice
            } else if !session.results.isEmpty {
                ZStack(alignment: .top) {
                    // Solid under the cards until they have faded in.
                    if placeholdersUnderResults {
                        GlobalSearchLoadingContent(session: session, showsPlaceholders: true, stillSearching: stillSearching)
                            .accessibilityHidden(true)
                    }
                    resultsContent.opacity(resultsOpacity)
                }
            } else if session.hasSubmitted {
                GlobalSearchEmptyFeedback(session: session, onSubmit: onSubmit)
            } else {
                GlobalSearchHistoryContent(session: session, viewModel: viewModel, onSubmit: onSubmit)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appBackground)
        .onChange(of: session.requestConfiguration) { _, _ in session.configurationDidChange() }
        // A new submission restarts the timing; the old run's task is cancelled,
        // so its late steps never touch the new one.
        .task(id: SearchRun(isSearching: session.isSearching, revision: session.submissionRevision)) {
            await updatePlaceholders()
        }
    }

    @ViewBuilder
    private func keptScreen(_ kept: SearchPlaceholderTiming.Kept) -> some View {
        switch kept {
        case .results where session.heldResults != nil: resultsContent
        case .noResults, .error, .missingIndex: GlobalSearchEmptyFeedback(session: session, onSubmit: onSubmit, kept: kept)
        case .cancelled: cancelledNotice
        case .settingsChanged: settingsChangedNotice
        default: GlobalSearchHistoryContent(session: session, viewModel: viewModel, onSubmit: onSubmit)
        }
    }

    private var settingsChangedNotice: some View {
        ContentUnavailableView {
            Label(text("The search settings changed", "הגדרות החיפוש השתנו"), systemImage: "arrow.clockwise")
        } description: {
            Text(text("The previous results are out of date. Search again to use the chosen query, books and settings.", "התוצאות הקודמות אינן מעודכנות. הפעילו חיפוש מחדש כדי להשתמש בשאילתה, בספרים ובהגדרות שנבחרו."))
        } actions: {
            Button(text("Search Again", "חפש מחדש"), action: onSubmit)
                .disabled(session.optionsValidationMessage != nil || session.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("global-search-rerun")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("global-search-dirty")
    }

    private var cancelledNotice: some View {
        ContentUnavailableView {
            Label(text("Search cancelled", "החיפוש בוטל"), systemImage: "stop.circle")
        } actions: {
            Button(text("Search Again", "חפש מחדש"), action: onSubmit)
                .accessibilityIdentifier("global-search-rerun")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("global-search-cancelled")
    }

    private struct SearchRun: Equatable {
        let isSearching: Bool
        let revision: Int
    }

    /// The results header and list, or the results held from before.
    @ViewBuilder
    private var resultsContent: some View {
        VStack(spacing: 0) {
            GlobalSearchResultsHeader(session: session, heldSummary: session.heldResultsSummary)
            if !session.resultKitabFilter.isEmpty && session.filteredResults.isEmpty {
                ContentUnavailableView {
                    Label(text("No loaded result is from a book by that name", "אין בתוצאות שנטענו ספר בשם הזה"),
                          systemImage: "line.3.horizontal.decrease")
                } description: {
                    Text(text("The search itself found results; only the book filter hides them. Try another name or load more results.",
                              "החיפוש עצמו מצא תוצאות; רק הסינון לפי ספר מסתיר אותן. נסו שם אחר או טענו תוצאות נוספות."))
                } actions: {
                    Button(text("Clear Filter", "ניקוי הסינון")) { session.resultKitabFilter = "" }
                        .accessibilityIdentifier("global-search-filter-clear")
                }
                .accessibilityIdentifier("global-search-filter-empty")
            }
            // The original list always remains mounted, including its Load More row at zero matches.
            results()
            if session.isLoadingMore {
                Button(text("Stop Loading", "עצור טעינה")) { session.cancelSearch() }
                    .accessibilityIdentifier("global-search-cancel")
            }
            GlobalSearchPagingFeedback(session: session)
        }
    }

    /// Placeholders appear only for a search that takes a moment, and then stay
    /// long enough not to flash; after 5 s the header says it is still
    /// searching; the results fade in over them (SearchPlaceholderTiming).
    private func updatePlaceholders() async {
        let clock = ContinuousClock()
        if session.isSearching {
            let start = clock.now
            stillSearching = false
            if !showsPlaceholders {
                try? await Task.sleep(for: SearchPlaceholderTiming.delay)
                guard !Task.isCancelled, session.isSearching else { return }
                // Over held results the placeholders come at once, else they fade in.
                let overResults = session.heldResults != nil
                session.releaseHeldResults()
                withAnimation(overResults || reduceMotion ? nil : .easeOut(duration: SearchPlaceholderTiming.resultsFade)) {
                    showsPlaceholders = true
                }
                placeholdersShownAt = clock.now
            }
            try? await Task.sleep(until: start + SearchPlaceholderTiming.stillSearching, clock: clock)
            guard !Task.isCancelled, session.isSearching else { return }
            stillSearching = true
        } else if showsPlaceholders {
            let shownFor = placeholdersShownAt.map { clock.now - $0 }
            if session.wasCancelled {
                // Stopped: the placeholders go at once.
                showsPlaceholders = false
                stillSearching = false
                return
            }
            switch SearchPlaceholderTiming.reveal(placeholdersShownFor: shownFor, reduceMotion: reduceMotion) {
            case .replace(let wait):
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled else { return }
                showsPlaceholders = false
            case .fade(let wait, let seconds):
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled else { return }
                if session.results.isEmpty {
                    showsPlaceholders = false
                } else {
                    placeholdersUnderResults = true
                    resultsOpacity = 0
                    showsPlaceholders = false
                    withAnimation(.easeOut(duration: seconds)) { resultsOpacity = 1 }
                    try? await Task.sleep(for: .seconds(seconds))
                    placeholdersUnderResults = false
                    resultsOpacity = 1
                }
            }
            stillSearching = false
            if !session.results.isEmpty {
                AccessibilityNotification.Announcement(session.loadedResultsSummary).post()
            }
        }
    }
}

/// The results header and the shape of the coming cards.
private struct GlobalSearchLoadingContent: View {
    let session: UnifiedSearchSessionController
    let showsPlaceholders: Bool
    /// After 5 s the same line, at the same height, says it is still searching.
    let stillSearching: Bool
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text("Search Results", "תוצאות חיפוש")).font(.headline)
                    Text(stillSearching ? session.stillSearchingText : session.statusText)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .accessibilityHidden(true)
                Spacer(minLength: 8)
                Button(text("Stop", "עצירה")) { session.cancelSearch() }
                    .font(.subheadline)
                    .foregroundStyle(SearchCardTint())
                    .frame(minHeight: 44)
                    .accessibilityLabel(text("Stop Search", "עצור חיפוש"))
                    .accessibilityIdentifier("global-search-cancel")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            if showsPlaceholders {
                SearchPlaceholderList()
            } else {
                Spacer(minLength: 0)
            }
        }
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text("Loading results", "טוען תוצאות"))
                .accessibilityIdentifier("global-search-loading")
        }
    }
}

private struct GlobalSearchEmptyFeedback: View {
    let session: UnifiedSearchSessionController
    let onSubmit: () -> Void
    /// Set while a new search keeps this screen from before it.
    var kept: SearchPlaceholderTiming.Kept? = nil
    private var text: StudyWorkspaceText { .appLanguage }

    private var error: String? {
        if let kept { if case .error(let message) = kept { return message } else { return nil } }
        return session.errorMessage
    }

    private var packageMissing: Bool { kept.map { $0 == .missingIndex } ?? session.packageMissing }

    var body: some View {
        Group {
            if let error {
                ContentUnavailableView {
                    Label(text("The search failed", "החיפוש נכשל"), systemImage: "exclamationmark.magnifyingglass")
                } description: { Text(error) } actions: {
                    Button(text("Try Again", "נסה שוב"), action: onSubmit).accessibilityIdentifier("global-search-retry")
                    if !session.isSefaria {
                        Button(text(.searchData)) { session.showsSearchDataSheet = true }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("global-search-error")
            } else if packageMissing {
                ContentUnavailableView {
                    Label(text("The search data is not ready", "נתוני החיפוש אינם מוכנים"), systemImage: "externaldrive.badge.exclamationmark")
                } description: { Text(session.statusText) } actions: {
                    Button(text(.searchData)) { session.showsSearchDataSheet = true }
                        .accessibilityIdentifier("global-search-index-status")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("global-search-missing-index")
            } else {
                ContentUnavailableView(text("No results found", "לא נמצאו תוצאות"), systemImage: "magnifyingglass",
                                       description: Text(text("Try other search words or other books.", "נסו לשנות את מילות החיפוש או את הספרים שנבחרו.")))
                    .accessibilityIdentifier("global-search-empty")
            }
        }
    }
}

private struct GlobalSearchPagingFeedback: View {
    let session: UnifiedSearchSessionController
    private var text: StudyWorkspaceText { .appLanguage }
    var body: some View {
        if session.hasMore, !session.isLoadingMore, let message = session.errorMessage {
            VStack {
                Text(message).font(.footnote).foregroundStyle(.secondary)
                Button(text("Try Loading Again", "נסה לטעון שוב")) { session.loadNextPage() }
                    .accessibilityIdentifier("global-search-page-retry")
            }
            .padding()
            .accessibilityIdentifier("global-search-page-error")
        }
    }
}
