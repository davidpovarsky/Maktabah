#if os(iOS)
import Observation
import SwiftUI
import TorahPDFKit

/// Kept by the open book, so that going back to the search shows the same results.
@MainActor @Observable
final class MaayanotPDFSearchModel {
    var query = ""
    private(set) var searched = ""
    private(set) var hits: [PDFSearchHit] = []
    private(set) var isSearching = false
    private(set) var failed = false
    private var task: Task<Void, Never>?

    func search(in session: PDFReadingSession) {
        task?.cancel()
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searched = words
        hits = []
        failed = false
        isSearching = !words.isEmpty
        guard !words.isEmpty else { return }
        task = Task { [weak self] in
            var found: [PDFSearchHit] = []
            var shownAt = ContinuousClock.now
            do {
                for try await hit in session.search(words) {
                    guard !Task.isCancelled else { return }
                    found.append(hit)
                    // A common word has thousands of hits; the list is not rebuilt for each one.
                    if found.count == 1 || shownAt.duration(to: .now) > .milliseconds(150) {
                        self?.hits = found
                        shownAt = .now
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.failed = true
            }
            guard !Task.isCancelled else { return }
            self?.hits = found
            self?.isSearching = false
        }
    }

    func stop() {
        task?.cancel()
        isSearching = false
    }
}

struct MaayanotPDFSearchView: View {
    let session: PDFReadingSession
    @Bindable var model: MaayanotPDFSearchModel
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var obstacle: (title: String, detail: String)? {
        if !session.capabilities.canSearchText {
            return (text("Search Is Not Available", "החיפוש אינו זמין"),
                    text("This file does not allow its text to be used.", "הקובץ הזה לא מתיר להשתמש בטקסט שלו."))
        }
        if session.hasReadableText == false {
            return (text("This Book Is Scanned", "הספר הזה סרוק"),
                    text("Its pages are pictures without text, so it can be read but not searched.",
                         "העמודים הם תמונות בלי טקסט, ולכן אפשר לקרוא אבל לא לחפש."))
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ThemeList {
                if !model.hits.isEmpty {
                    ForEach(model.hits) { hit in
                        Button { session.go(to: hit); dismiss() } label: { row(hit) }.buttonStyle(.plain)
                    }
                }
            }
            .overlay { outcome }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 6) {
                    BookSearchField(text: $model.query, prompt: text("Search in Book", "חיפוש בספר")) { model.search(in: session) }
                        .disabled(obstacle != nil)
                    if model.isSearching || !model.hits.isEmpty { status }
                }
                .padding(.horizontal).padding(.vertical, 8)
                .background(Color.appBackground)
            }
            .navigationTitle(text("Search in Book", "חיפוש בספר"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(text("Close", "סגירה"), icon: .close) { dismiss() }
                }
            }
        }
        .themeTint()
        .onDisappear { model.stop() }
    }

    private var status: some View {
        HStack(spacing: 8) {
            if model.isSearching { ProgressView().controlSize(.small) }
            Text(model.hits.count == 1 ? text("1 result", "תוצאה אחת") : text("\(model.hits.count) results", "\(model.hits.count) תוצאות"))
                .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            Spacer()
        }
    }

    @ViewBuilder
    private var outcome: some View {
        if let obstacle {
            ContentUnavailableView(obstacle.title, icon: .searchFailed, description: Text(obstacle.detail))
        } else if model.hits.isEmpty, !model.isSearching, !model.searched.isEmpty {
            if model.failed {
                ContentUnavailableView {
                    Label(text("Search Failed", "החיפוש נכשל"), icon: .searchFailed)
                } actions: {
                    Button(text("Try Again", "ניסיון נוסף"), icon: .retry) { model.search(in: session) }
                }
            } else {
                ContentUnavailableView(text("No Results", "לא נמצאו תוצאות"), icon: .search,
                                       description: Text(model.searched))
            }
        }
    }

    private func row(_ hit: PDFSearchHit) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(marked(hit)).lineLimit(3)
            Text(text.pdfPage(hit.pageLabel)).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func marked(_ hit: PDFSearchHit) -> AttributedString {
        var snippet = AttributedString(hit.snippet)
        if let range = Range(hit.matchRange, in: hit.snippet), let found = Range(range, in: snippet) {
            snippet[found].inlinePresentationIntent = .stronglyEmphasized
            snippet[found].foregroundColor = Color.accentColor
        }
        return snippet
    }
}
#endif
