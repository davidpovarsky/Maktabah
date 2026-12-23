import SwiftUI

struct GlobalSearchContent<Results: View>: View {
    @Bindable var session: UnifiedSearchSessionController
    let motion: GlobalSearchMotion
    let viewModel: SearchViewModel
    let onSubmit: () -> Void
    @ViewBuilder let results: () -> Results
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        let layers = session.searchLayers(motion.phase)
        // The placeholders are one view from the moment they are placed until
        // the answer covers them: a second copy would be empty while it is built.
        ZStack(alignment: .top) {
            if layers.placeholders {
                GlobalSearchLoadingContent(session: session, stillSearching: motion.stillSearching)
                    .accessibilityHidden(layers.front != nil && layers.frontIsVisible)
                    .transition(.identity)
            }
            if let front = layers.front {
                screen(front)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.appBackground)
                    .opacity(layers.frontIsVisible ? 1 : 0)
                    .allowsHitTesting(layers.frontIsVisible)
                    .accessibilityHidden(!layers.frontIsVisible)
                    .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appBackground)
        .onChange(of: session.requestConfiguration) { _, _ in session.configurationDidChange() }
        // A new submission restarts the timing; the old run's task is cancelled,
        // so its late steps never touch the new one.
        .task(id: SearchRun(isSearching: session.isSearching, revision: session.submissionRevision)) {
            let hadPlaceholders = motion.phase != .rest
            await motion.follow(isSearching: session.isSearching, isInterrupted: session.searchIsInterrupted,
                                reduceMotion: reduceMotion, held: session)
            guard !Task.isCancelled, hadPlaceholders, !session.isSearching, !session.searchIsInterrupted,
                  !session.results.isEmpty else { return }
            AccessibilityNotification.Announcement(session.loadedResultsSummary).post()
        }
    }

    @ViewBuilder
    private func screen(_ screen: SearchPlaceholderTiming.Kept) -> some View {
        switch screen {
        case .results, .outdatedResults:
            // Old results of other words stay to be read, but they no longer
            // open: a book opens at the words of the search it came from.
            resultsContent
                .opacity(screen == .outdatedResults ? 0.45 : 1)
                .disabled(screen == .outdatedResults)
        case .noResults, .error, .missingIndex: GlobalSearchEmptyFeedback(session: session, onSubmit: onSubmit, kept: screen)
        case .cancelled: cancelledNotice
        case .settingsChanged: settingsChangedNotice
        case .history: GlobalSearchHistoryContent(session: session, viewModel: viewModel, onSubmit: onSubmit)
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
}

/// The results header and the shape of the coming cards.
private struct GlobalSearchLoadingContent: View {
    let session: UnifiedSearchSessionController
    /// After 5 s the same line, at the same height, says it is still searching.
    let stillSearching: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        VStack(spacing: 0) {
            // As high as the results header, whose book filter comes beside
            // the title or under it, so the cards below do not move.
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text("Search Results", "תוצאות חיפוש")).font(.headline)
                    Text(stillSearching ? session.stillSearchingText : session.statusText)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .accessibilityHidden(true)
                .frame(maxWidth: .infinity, minHeight: filterBesideTitle ? 44 : nil, alignment: .leading)
                .overlay(alignment: .trailing) { stopButton }
                if !filterBesideTitle {
                    Capsule()
                        .fill(Color.primary.opacity(0.06))
                        .frame(height: 36)
                        .frame(minHeight: 44)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            SearchPlaceholderList()
        }
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text("Loading results", "טוען תוצאות"))
                .accessibilityIdentifier("global-search-loading")
        }
    }

    private var filterBesideTitle: Bool {
        GlobalSearchResultsHeader.filterBesideTitle(horizontalSizeClass, typeSize)
    }

    private var stopButton: some View {
        Button(text("Stop", "עצירה")) { session.cancelSearch() }
            .font(.subheadline)
            .foregroundStyle(SearchCardTint())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel(text("Stop Search", "עצור חיפוש"))
            .accessibilityIdentifier("global-search-cancel")
    }
}

private struct GlobalSearchEmptyFeedback: View {
    let session: UnifiedSearchSessionController
    let onSubmit: () -> Void
    /// Which of them: the answer's, or the one kept from before a new search.
    let kept: SearchPlaceholderTiming.Kept
    private var text: StudyWorkspaceText { .appLanguage }

    private var error: String? {
        if case .error(let message) = kept { message } else { nil }
    }

    private var packageMissing: Bool { kept == .missingIndex }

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
