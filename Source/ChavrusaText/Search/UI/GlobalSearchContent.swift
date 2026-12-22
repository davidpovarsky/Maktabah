import SwiftUI

struct GlobalSearchContent<Results: View>: View {
    @Bindable var session: UnifiedSearchSessionController
    let viewModel: SearchViewModel
    let onSubmit: () -> Void
    @ViewBuilder let results: () -> Results
    @State private var showsPlaceholders = false
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        Group {
            if session.resultsAreDirty, session.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // A cleared field is a new start, not outdated results.
                GlobalSearchHistoryContent(session: session, viewModel: viewModel, onSubmit: onSubmit)
            } else if session.resultsAreDirty {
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
            } else if session.isSearching || (showsPlaceholders && !session.wasCancelled) {
                GlobalSearchLoadingContent(session: session, showsPlaceholders: showsPlaceholders)
                    .transition(.opacity)
            } else if session.wasCancelled {
                ContentUnavailableView {
                    Label(text("Search cancelled", "החיפוש בוטל"), systemImage: "stop.circle")
                } actions: {
                    Button(text("Search Again", "חפש מחדש"), action: onSubmit)
                        .accessibilityIdentifier("global-search-rerun")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("global-search-cancelled")
            } else if !session.results.isEmpty {
                VStack(spacing: 0) {
                    GlobalSearchResultsHeader(session: session)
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
            } else if session.hasSubmitted {
                GlobalSearchEmptyFeedback(session: session, onSubmit: onSubmit)
            } else {
                GlobalSearchHistoryContent(session: session, viewModel: viewModel, onSubmit: onSubmit)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appBackground)
        .onChange(of: session.requestConfiguration) { _, _ in session.configurationDidChange() }
        .task(id: session.isSearching) { await updatePlaceholders() }
    }

    /// Placeholders appear only for a search that takes a moment, and then stay
    /// long enough not to flash.
    private func updatePlaceholders() async {
        if session.isSearching {
            showsPlaceholders = false
            try? await Task.sleep(for: SearchPlaceholderTiming.delay)
            guard !Task.isCancelled, session.isSearching else { return }
            withAnimation(.easeOut(duration: 0.2)) { showsPlaceholders = true }
        } else if showsPlaceholders {
            if !session.wasCancelled { try? await Task.sleep(for: SearchPlaceholderTiming.minimum) }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { showsPlaceholders = false }
            if !session.results.isEmpty, !session.wasCancelled {
                AccessibilityNotification.Announcement(session.loadedResultsSummary).post()
            }
        }
    }
}

/// The results header and the shape of the coming cards.
private struct GlobalSearchLoadingContent: View {
    let session: UnifiedSearchSessionController
    let showsPlaceholders: Bool
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text("Search Results", "תוצאות חיפוש")).font(.headline)
                    Text(session.statusText)
                        .font(.caption).foregroundStyle(.secondary)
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
                SearchPlaceholderList().transition(.opacity)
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
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        Group {
            if let error = session.errorMessage {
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
            } else if session.packageMissing {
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
