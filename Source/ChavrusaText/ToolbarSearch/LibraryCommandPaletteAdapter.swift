import CommandPalette
import MaayanotBackgroundCore
import OSLog
import SwiftUI

struct LibraryCommandPaletteAdapter: View {
    @Bindable var manager: iOSNavigationManager
    var isActive = true
    var drawsSurface = true
    let onDismiss: () -> Void
    @Environment(\.locale) private var locale

    /// The library screen keeps its own text, so typing here does not also
    /// filter the shelves behind the window. The reader shares the catalogue's.
    var sharesCatalogueQuery = true

    private static let booksSection = "ספרים"
    private static let passagesSection = "מקורות"
    fileprivate static let placeID = "passage:place"
    /// The library's books; nil until the list has been made.
    @State private var books: LibrarySearchBooks?
    /// The books of the typed text, kept while the rest of the window changes.
    @State private var matches = LibrarySearchMatches()
    @State private var localQuery = ""
    @State private var passages: [LibraryPassageMatch] = []
    /// The first exact place after launch takes a while to resolve.
    @State private var isResolvingPassage = false
    /// The text whose places could not be checked (offline or too slow).
    @State private var uncheckedQuery: String?
    /// The text whose lookup has ended, one way or another.
    @State private var resolvedQuery: String?
    /// What the place row draws of the lookup, with its own times.
    @State private var place = LibraryPlaceModel()
    /// Raised by "Try Again", which asks for the same text once more.
    @State private var attempt = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var query: String { sharesCatalogueQuery ? manager.libraryViewModel.searchQuery : localQuery }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var places: [String: LibrarySearchBookPlace] { books?.places ?? [:] }

    private var commands: [Command] {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // Before anything is typed the start page is shown, not a list.
        guard !typed.isEmpty else { return [] }
        return placeCommand(typed) + passages.filter { $0.query == typed }.dropFirst().map { passage in
            Command(passage.query, id: "passage:" + passage.locator.persistenceKey,
                    subtitle: [passage.name ?? passage.book.shownTitle, passage.opening].compactMap { $0 }.joined(separator: " · "),
                    section: Self.passagesSection, symbol: MaayanotIcon.passage.systemName) {
                passage.open(using: manager)
            }
        } + matchingBooks(typed)
    }

    /// The first row, for the whole of a lookup and its ending. One id keeps it one
    /// view, so the path fades into the place. It answers what was typed, so it
    /// carries that text and ranks first.
    private func placeCommand(_ typed: String) -> [Command] {
        guard !libraryLoading, LibraryPassageMatch.mayNamePassage(typed) else { return [] }
        let progress = place.progress
        // With no book either, the window says "not found" as a whole.
        if resolvedQuery == typed, progress.screen == .notFound, !matchingBooks(typed).contains(where: {
            CommandPaletteResults.match(typed, command: $0) != nil
        }) { return [] }
        // Until this text's own lookup ends, the row may still show the previous one's place.
        let match = progress.opensPlace ? passages.first { $0.query == typed } : nil
        return [Command(typed, id: Self.placeID, section: Self.passagesSection, symbol: MaayanotIcon.passage.systemName,
                        role: match != nil ? .run : progress.offersRetry ? .runInPlace : .status) {
            if let match { match.open(using: manager) } else { attempt += 1 }
        }]
    }

    /// Books containing the typed words. Scattered-letter matching is only a
    /// fallback for a misspelling, not noise under a good answer.
    private func matchingBooks(_ typed: String) -> [Command] {
        guard let books else { return [] }
        let exact = matches.containing(typed, in: books, command: bookCommand)
        // Not while a place is looked up: the guesses would vanish under the reader when it is found.
        let isLookingUp = !libraryLoading && LibraryPassageMatch.mayNamePassage(typed) && resolvedQuery != typed
        return exact.isEmpty && !isLookingUp && !passages.contains { $0.query == typed }
            ? matches.all(in: books, command: bookCommand) : exact
    }

    private func bookCommand(_ entry: LibrarySearchBooks.Entry) -> Command {
        let manager = manager, book = entry.book
        return Command(entry.title, id: entry.id, section: Self.booksSection, symbol: MaayanotIcon.book.systemName) {
            manager.openBook(book)
        }
    }

    /// Right after a first install the catalogue is still loading: nothing can match yet.
    private var libraryLoading: Bool { manager.libraryViewModel.state == .loading }

    /// Made ahead by the library screen, so it is usually here at once. When it is not,
    /// the window opens without waiting for it.
    private func loadBooks() async {
        let roots = manager.libraryViewModel.displayedCategories
        if let ready = LibrarySearchBookIndex.shared.ready(for: roots) { books = ready; return }
        books = nil
        let made = await LibrarySearchBookIndex.shared.books(in: roots)
        if !Task.isCancelled { books = made }
    }

    var body: some View {
        palette
            .onAppear { books = LibrarySearchBookIndex.shared.ready(for: manager.libraryViewModel.displayedCategories) }
            .task(id: manager.libraryViewModel.displayedCategories.map(ObjectIdentifier.init)) { await loadBooks() }
            // Asked again with the same text once the catalogue has loaded (first install).
            .task(id: libraryLoading) { if !libraryLoading { LibraryPlaceBookIndex.shared.prepare() } }
            .task(id: "\(query)|\(libraryLoading)|\(attempt)") {
                let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !libraryLoading, LibraryPassageMatch.mayNamePassage(typed) else {
                    passages = []; isResolvingPassage = false; uncheckedQuery = nil; resolvedQuery = nil; place.reset(); return
                }
                isResolvingPassage = true
                uncheckedQuery = nil
                resolvedQuery = nil
                place.begin(typed, reduceMotion: reduceMotion)
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                var outcome = await LibraryPassageMatch.find(typed)
                // Could not check: try twice more while the window stays open.
                for _ in 0..<2 where outcome.couldNotCheck && !Task.isCancelled {
                    uncheckedQuery = typed; resolvedQuery = typed; isResolvingPassage = false
                    place.finish(.couldNotCheck(retrying: true))
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    outcome = await LibraryPassageMatch.find(typed)
                }
                guard !Task.isCancelled else { return }
                let found = outcome.matches
                let answer = await found.first?.answer()
                guard !Task.isCancelled else { return }
                uncheckedQuery = outcome.couldNotCheck ? typed : nil
                if let answer { place.found(answer) } else {
                    place.finish(outcome.couldNotCheck ? .couldNotCheck(retrying: false) : .notFound)
                }
                passages = found
                resolvedQuery = typed
                isResolvingPassage = false
                for index in found.indices.prefix(3) {
                    guard let detail = await found[index].loadDetail(), !Task.isCancelled,
                          passages.indices.contains(index), passages[index].locator == found[index].locator else { continue }
                    passages[index].name = detail.name
                    passages[index].opening = detail.opening
                    if index == 0, let answer { place.update(answer.with(detail)) }
                }
            }
    }

    private var palette: some View {
        CommandPaletteView(
            commands: commands,
            placeholder: StudyWorkspaceText(locale: locale)("Book, chapter or verse…", "ספר, פרק או פסוק…"),
            initialQuery: query,
            autofocus: true,
            isActive: isActive,
            drawsSurface: drawsSurface,
            showsFooter: false,
            showsEscapeBadge: false,
            queryBinding: sharesCatalogueQuery ? Bindable(manager.libraryViewModel).searchQuery : $localQuery,
            displaySectionTitle: { title in
                if title == Self.booksSection {
                    return String(localized: "Books", locale: locale)
                }
                if title == Self.passagesSection {
                    return StudyWorkspaceText(locale: locale)("Exact Location", "מיקום מדויק")
                }
                if title.caseInsensitiveCompare("Recent") == .orderedSame {
                    return StudyWorkspaceText(locale: locale)("Recent", "אחרונים")
                }
                return title
            },
            emptyMessage: { text in
                if text.isEmpty { return "" }
                if libraryLoading || books == nil { return StudyWorkspaceText(locale: locale)("The library is loading…", "הספרייה נטענת…") }
                if uncheckedQuery == text.trimmingCharacters(in: .whitespacesAndNewlines) {
                    return StudyWorkspaceText(locale: locale)("Couldn't check right now", "לא הצלחנו לבדוק עכשיו")
                }
                return isResolvingPassage
                    ? StudyWorkspaceText(locale: locale)("Looking for the passage…", "מחפש את המקום…")
                    : StudyWorkspaceText(locale: locale)("No books or passages found", "לא נמצאו ספרים או מקורות")
            },
            style: CommandPaletteStyle(
                row: { item, isSelected in
                    item.command.id == Self.placeID
                        ? AnyView(LibraryPlaceRow(progress: place.progress)
                            .padding(.horizontal, 12)
                            .background(isSelected ? Color.primary.opacity(0.07) : .clear, in: .rect(cornerRadius: 18, style: .continuous)))
                        : AnyView(LibrarySearchRow(item: item, isSelected: isSelected, place: places[item.command.id]))
                },
                header: { AnyView(LibrarySearchHeader(title: $0)) },
                start: AnyView(LibrarySearchStart(places: places, choose: { text in
                    if sharesCatalogueQuery { manager.libraryViewModel.searchQuery = text } else { localQuery = text }
                }, open: { book in
                    onDismiss()
                    manager.openBook(book)
                })),
                searchIcon: AnyView(SearchLensIcon(isSearching: isResolvingPassage))),
            onDismiss: onDismiss
        )
        .themeAccentAndTint()
        .accessibilityIdentifier("reader-library-command-palette")
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: .init("ChavrusaCommandPaletteEscapeObservation"))) {
            LibraryCommandPaletteEscapeObservation.recordField($0)
        }
        .onAppear { LibraryCommandPaletteEscapeObservation.recordHost(.adapterAppeared) }
        .onDisappear { LibraryCommandPaletteEscapeObservation.recordHost(.adapterDisappeared) }
        #endif
    }
}

struct LibrarySearchBookPlace: Sendable {
    let path: [String]
    let palette: MaayanotCoverPalette
}

/// The search window's list of the library's books, in the order of their titles.
final class LibrarySearchBooks: Sendable {
    struct Entry: Sendable {
        let id: String
        let title: String
        /// Without quotation marks.
        let plainTitle: String
        let book: BooksData
    }
    let entries: [Entry]
    let places: [String: LibrarySearchBookPlace]

    /// A book as it stands in the tree, before the slow part.
    struct Source: Sendable {
        let book: BooksData
        let title: String
        let locator: TextLocator?
        let place: LibrarySearchBookPlace
    }

    init(_ sources: [Source]) {
        var places: [String: LibrarySearchBookPlace] = [:]
        var entries: [Entry] = []
        for source in sources.sorted(by: { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) {
            // The canonical locator, as in recent searches.
            let id = source.locator?.persistenceKey ?? "book:\(source.book.id)"
            guard places.updateValue(source.place, forKey: id) == nil else { continue }
            entries.append(.init(id: id, title: source.title, plainTitle: Self.withoutQuotes(source.title), book: source.book))
        }
        self.entries = entries
        self.places = places
    }

    /// Keyboards type ״ or ׳ where a title has " or ', and the reverse.
    static func withoutQuotes(_ text: String) -> String {
        text.filter { !"\"'\u{05F4}\u{05F3}“”„‘’".contains($0) }
    }
}

/// Sorting several thousand titles froze the window's opening, every time anew. The list
/// is made in the background and kept until the library shown is another one.
@MainActor
final class LibrarySearchBookIndex {
    static let shared = LibrarySearchBookIndex()

    /// The categories themselves are kept, so that a new one cannot take an old one's identity.
    private var made: (roots: [CategoryData], content: Int, books: LibrarySearchBooks)?
    private var making: (roots: [CategoryData], content: Int, task: Task<LibrarySearchBooks, Never>)?

    /// The list, if it has been made for these categories as they are now.
    func ready(for roots: [CategoryData]) -> LibrarySearchBooks? {
        guard let made, Self.same(made.roots, roots), made.content == Self.content(of: roots) else { return nil }
        return made.books
    }

    /// Starts the list early, so that the window finds it ready.
    func prepare(_ roots: [CategoryData]) {
        guard !roots.isEmpty else { return }
        Task { _ = await books(in: roots) }
    }

    func books(in roots: [CategoryData]) async -> LibrarySearchBooks {
        if let ready = ready(for: roots) { return ready }
        let content = Self.content(of: roots)
        if let making, Self.same(making.roots, roots), making.content == content { return await making.task.value }
        // The tree is read here, where it changes. A window that waits raises the priority.
        let sources = Self.sources(in: roots)
        let task = Task.detached(priority: .utility) { LibrarySearchBooks(sources) }
        making = (roots, content, task)
        let books = await task.value
        if let making, making.task == task {
            made = (roots, content, books)
            self.making = nil
        }
        return books
    }

    private static func same(_ one: [CategoryData], _ other: [CategoryData]) -> Bool {
        one.count == other.count && zip(one, other).allSatisfy { $0 === $1 }
    }

    /// Books are also added, removed, renamed and moved while the categories stay the same objects.
    private static func content(of roots: [CategoryData]) -> Int {
        var hasher = Hasher()
        func add(_ category: CategoryData) {
            hasher.combine(category.name)
            hasher.combine(category.children.count)
            for child in category.children {
                if let book = child as? BooksData {
                    hasher.combine(ObjectIdentifier(book))
                    hasher.combine(book.book)
                } else if let nested = child as? CategoryData {
                    add(nested)
                }
            }
        }
        for root in roots { add(root) }
        return hasher.finalize()
    }

    private static func sources(in roots: [CategoryData]) -> [LibrarySearchBooks.Source] {
        var sources: [LibrarySearchBooks.Source] = []
        func collect(_ category: CategoryData, path: [String], palette: MaayanotCoverPalette) {
            let place = LibrarySearchBookPlace(path: path + [category.name], palette: palette)
            for child in category.children {
                if let book = child as? BooksData {
                    sources.append(.init(book: book, title: book.book, locator: book.backendLocator, place: place))
                } else if let nested = child as? CategoryData {
                    collect(nested, path: place.path, palette: palette)
                }
            }
        }
        for root in roots { collect(root, path: [], palette: .forCategory(root.name)) }
        return sources
    }
}

/// The last answer for the typed text. The window is drawn many times for one text,
/// and each time went through all the titles again.
@MainActor
private final class LibrarySearchMatches {
    private var exact: (typed: String, books: LibrarySearchBooks, commands: [Command])?
    private var everything: (books: LibrarySearchBooks, commands: [Command])?

    func containing(_ typed: String, in books: LibrarySearchBooks,
                    command: @MainActor (LibrarySearchBooks.Entry) -> Command) -> [Command] {
        if let exact, exact.typed == typed, exact.books === books { return exact.commands }
        let words = LibrarySearchBooks.withoutQuotes(typed).split(whereSeparator: \.isWhitespace)
        // Only quotation marks were typed: every book, as before anything is typed.
        guard !words.isEmpty else { return all(in: books, command: command) }
        let commands = books.entries.filter { entry in
            words.allSatisfy { entry.plainTitle.localizedStandardContains($0) }
        }.map { command($0) }
        exact = (typed, books, commands)
        return commands
    }

    func all(in books: LibrarySearchBooks, command: @MainActor (LibrarySearchBooks.Entry) -> Command) -> [Command] {
        if let everything, everything.books === books { return everything.commands }
        let commands = books.entries.map { command($0) }
        everything = (books, commands)
        return commands
    }
}

private struct LibrarySearchHeader: View {
    let title: String
    var body: some View {
        Text(title).font(.subheadline.bold()).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A book shows its small cover and shelf; an exact place shows its text.
private struct LibrarySearchRow: View {
    let item: CommandPaletteItem
    let isSelected: Bool
    let place: LibrarySearchBookPlace?

    private var isPassage: Bool { item.command.id.hasPrefix("passage:") }

    var body: some View {
        HStack(spacing: 14) {
            if isPassage {
                Image(icon: .passage).font(.title3.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Color.accentColor.gradient, in: .rect(cornerRadius: 13))
            } else {
                MaayanotBookCover(title: item.command.title, palette: place?.palette ?? .forCategory(item.command.title), isThumbnail: true)
                    .frame(width: 34, height: 48)
            }
            VStack(alignment: .leading, spacing: 3) {
                HighlightedText(text: item.command.title, highlights: isPassage ? [] : item.titleHighlights)
                    .font(isPassage ? .title3.bold() : .headline).foregroundStyle(.primary).lineLimit(1)
                if let detail = item.command.subtitle ?? place?.path.joined(separator: " › ") {
                    Text(detail).font(isPassage ? .callout : .subheadline).foregroundStyle(.secondary)
                        .lineLimit(isPassage ? 2 : 1)
                }
            }
            Spacer(minLength: 8)
            Image(icon: .forward).font(.footnote.bold()).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isPassage ? 12 : 8)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isPassage ? Color.accentColor.opacity(0.14) : (isSelected ? Color.primary.opacity(0.07) : .clear))
        }
        .contentShape(.rect(cornerRadius: 18))
    }
}

/// What the window offers before anything is typed.
private struct LibrarySearchStart: View {
    let places: [String: LibrarySearchBookPlace]
    let choose: (String) -> Void
    let open: (BooksData) -> Void
    @Environment(\.locale) private var locale
    private var history: HistoryViewModel { .shared }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var examples: [String] {
        // Otzaria's titles are Hebrew only.
        LibraryPresentationPolicy.prefersHebrew() || BackendCoordinator.shared.activeBackendID == .otzaria ? ["בראשית ג ה", "ברכות ב א", "משנה אבות א א", "תהלים קכא"]
            : ["Genesis 3:5", "Berakhot 2a", "Pirkei Avot 1:1", "Psalms 121"]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LibrarySearchHeader(title: text("Go straight to a place", "ישר למקום המדויק"))
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(examples, id: \.self) { example in
                            Button { choose(example) } label: {
                                Label(example, icon: .passage).font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14).frame(minHeight: 40)
                                    .background(Color.accentColor.opacity(0.14), in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .scrollIndicators(.hidden)
                if !history.historyBooks.isEmpty {
                    LibrarySearchHeader(title: text(.recentlyOpened))
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            ForEach(history.historyBooks.prefix(10)) { book in
                                Button { open(book) } label: {
                                    MaayanotBookCover(title: book.book, palette: palette(for: book)).frame(width: 96, height: 136)
                                }
                                .buttonStyle(MaayanotCoverPressStyle())
                                .accessibilityLabel(book.book)
                            }
                        }
                        .padding(.horizontal, 16).padding(.bottom, 14)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func palette(for book: BooksData) -> MaayanotCoverPalette {
        // History keeps the position read, while the catalogue lists the book.
        guard let locator = book.backendLocator else { return places["book:\(book.id)"]?.palette ?? .forCategory(book.book) }
        let root = TextLocator(backend: locator.backend, workKey: locator.workKey, position: .canonicalRef(locator.workKey))
        return (places[locator.persistenceKey] ?? places[root.persistenceKey])?.palette ?? .forCategory(book.book)
    }
}

/// One exact place in a book ("בראשית ג ה", "ברכות ב א") recognised by the
/// app's existing reference resolver; there is no second parser here.
@MainActor
struct LibraryPassageMatch: Sendable {
    let query: String
    let locator: TextLocator
    let book: BooksData
    /// The place's full name, by the app's reference formatting, once it is known.
    var name: String?
    /// The first words of its text, once they are available.
    var opening: String?

    /// A book's name alone is already covered by the book list.
    static func mayNamePassage(_ text: String) -> Bool {
        text.count >= 4 && text.count <= 120 && text.contains(where: \.isWhitespace)
    }

    /// What a lookup could tell: places, a real absence, or that it could not check.
    struct Outcome: Sendable {
        var matches: [LibraryPassageMatch] = []
        var couldNotCheck = false
    }

    /// How long the online resolver may take before the answer is "could not check".
    static let onlineLimit: Duration = .seconds(8)
    /// How long a lookup may take in all before the answer is "could not check".
    static let lookupLimit: Duration = .seconds(8)

    /// Sefaria's name service for a place, as a locator of the active Sefaria library.
    nonisolated(unsafe) static var nameLookup: @Sendable (String, BackendID) async -> (locators: [TextLocator], failed: Bool) = { text, backend in
        let remote = await MainActor.run { SefariaBackend.shared.remote }
        do {
            let locator = try await remote.normalizedLocator(for: text)
            return ([TextLocator(backend: backend, workKey: locator.workKey, position: locator.position)], false)
        } catch LibraryBackendError.invalidLocator {
            return ([], false)  // Sefaria says this is no place: a real absence.
        } catch {
            return ([], true)
        }
    }

    private static func nameLookup(_ text: String, as backend: BackendID) async -> (locators: [TextLocator], failed: Bool) {
        await nameLookup(text, backend)
    }

    /// The library's resolver, replaceable in tests.
    nonisolated(unsafe) static var resolverLookup: @Sendable (String, BackendID) async -> (locators: [TextLocator], failed: Bool) = { text, backend in
        await resolve(text, backend: backend)
    }
    /// How long the library on the device has before Sefaria's name service is asked too.
    nonisolated(unsafe) static var localGrace: Duration = .milliseconds(1500)

    /// The places for the typed text in a Sefaria library. The online library races its resolver with the name
    /// service. A library on the device answers first: the text goes out only if it has found nothing after
    /// `localGrace`, or has ended without a place. That keeps typed text on the device when it can answer, and the
    /// device's own reading ("Berakhot 2a") wins over the name service's ("Berakhot 2").
    static func places(for text: String, backend: BackendID) async -> (locators: [TextLocator], failed: Bool) {
        let resolver = resolverLookup, name = nameLookup
        guard backend == .sefariaEmbedded else {
            return await firstPlaces([{ await resolver(text, backend) }, { await name(text, backend) }],
                                     labels: ["resolver", "name service"], authority: 1, limit: lookupLimit)
        }
        let local = Task { await resolver(text, backend) }
        defer { local.cancel() }
        if let early = await withTimeLimit(localGrace, { await local.value }) {
            if !early.locators.isEmpty {
                Logger.app.notice("Passage lookup: device library found \(early.locators.count) places within the grace")
                return early
            }
            guard let online = await withTimeLimit(lookupLimit - localGrace, { await name(text, backend) }) else {
                return ([], true)
            }
            if !online.locators.isEmpty { Logger.app.notice("Passage lookup: name service found \(online.locators.count) places after the device library found none") }
            // Sefaria's plain "no such place" stands, also when the device could not check it.
            return online.locators.isEmpty ? ([], online.failed) : online
        }
        return await firstPlaces([{ await local.value }, { await name(text, backend) }],
                                 labels: ["device library", "name service"], authority: 1, limit: lookupLimit - localGrace)
    }

    /// Runs the lookups side by side. The first one that finds places answers at once; if none does, the answer
    /// comes when all have ended or the limit has passed, and "failed" says whether any could not check.
    /// `authority` is the lookup whose "no such place" ends it: the resolver beside the name service is often
    /// unavailable or slow, and that turned a chapter that does not exist into "could not check".
    static func firstPlaces(_ lookups: [@Sendable () async -> (locators: [TextLocator], failed: Bool)],
                            labels: [String] = [], authority: Int? = nil,
                            limit: Duration) async -> (locators: [TextLocator], failed: Bool) {
        let started = ContinuousClock.now
        let tasks = lookups.enumerated().map { index, lookup in
            Task {
                let value = await lookup()
                // Which source answered, after how long, with how many places; never the text or a reference.
                if !value.locators.isEmpty, index < labels.count {
                    let ms = (ContinuousClock.now - started).components.seconds * 1000
                        + (ContinuousClock.now - started).components.attoseconds / 1_000_000_000_000_000
                    Logger.app.notice("Passage lookup: \(labels[index], privacy: .public) found \(value.locators.count) places after \(ms) ms")
                }
                return value
            }
        }
        defer { tasks.forEach { $0.cancel() } }
        let gate = TimeLimitGate<(locators: [TextLocator], failed: Bool)>()
        let tally = PlaceTally(count: tasks.count)
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<(locators: [TextLocator], failed: Bool)?, Never>) in
                gate.arm(continuation)
                for (index, task) in tasks.enumerated() {
                    Task {
                        let value = await task.value
                        if !value.locators.isEmpty { gate.finish(value) }
                        else if index == authority, !value.failed { gate.finish(([], false)) }
                        else if let all = tally.add(failed: value.failed) { gate.finish(([], all)) }
                    }
                }
                Task { try? await Task.sleep(for: limit); gate.finish(nil) }
            }
        } onCancel: {
            gate.finish(nil)
        }
        if result == nil { Logger.app.notice("Passage lookup: no answer within the limit") }
        return result ?? ([], true)
    }

    static func find(_ text: String) async -> Outcome {
        let backend = BackendCoordinator.shared.activeBackendID
        if backend == .otzaria { return Outcome(matches: await findInOtzaria(text)) }
        // The library's resolver runs the whole catalogue through the action engine: on app 5 it took about 25 s
        // after a clean install, or reported the backend unavailable while the catalogue was still settling.
        // Sefaria's own name lookup answers the same question in well under a second. Both run side by side,
        // and the first place found wins; if neither finds one within the limit, the answer is "could not check".
        let (locators, failed) = await places(for: text, backend: backend)
        guard BackendCoordinator.shared.activeBackendID == backend else {
            Logger.app.notice("Passage lookup dropped: the library changed during the lookup")
            return Outcome()
        }
        let places = locators.filter { !LibraryReadingUnitPolicy.isWorkRoot($0) }
        let matches: [LibraryPassageMatch] = places.prefix(8).compactMap { locator in
            guard let book = MaayanotBackendAdapter.resolveBook(for: locator, in: LibraryCatalogStore.shared) else { return nil }
            return LibraryPassageMatch(query: text, locator: locator, book: book)
        }
        // Counts only: where a found place can be lost on its way to the list.
        Logger.app.notice("Passage lookup (\(backend.rawValue, privacy: .public)): \(locators.count) found, \(places.count) places, \(matches.count) shown, catalogue loaded \(LibraryCatalogStore.shared.isDataLoaded)")
        return Outcome(matches: matches, lookupFailed: failed)
    }

    /// The online lookup failed when it ran out of time (nil), or reported an
    /// error and found nothing.
    static func onlineLookupFailed(_ online: (locators: [TextLocator], failed: Bool)?) -> Bool {
        guard let online else { return true }
        return online.failed && online.locators.isEmpty
    }

    /// The operation's value, or nil when it takes longer than the limit or the caller is cancelled.
    /// Does not wait for an operation that ignores cancellation: a task group would wait for it at
    /// its end, so a resolver that never answered kept "looking" past every limit.
    static func withTimeLimit<T: Sendable>(_ limit: Duration,
                                           _ operation: @escaping @Sendable () async -> T) async -> T? {
        let work = Task { await operation() }
        let gate = TimeLimitGate<T>()
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
                gate.arm(continuation)
                if Task.isCancelled { gate.finish(nil) }
                Task { gate.finish(await work.value) }
                Task { try? await Task.sleep(for: limit); gate.finish(nil) }
            }
        } onCancel: {
            gate.finish(nil)
        }
        if result == nil { work.cancel() }
        return result
    }

    /// The local library has an index of its own references; the general
    /// resolver would load the whole catalogue for every typed letter.
    private static func findInOtzaria(_ text: String) async -> [LibraryPassageMatch] {
        let generation = BackendCoordinator.shared.generation
        let work = Task.detached(priority: .userInitiated) {
            try OtzariaMaayanotBridge.shared.passages(named: text)
        }
        let places = try? await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
        guard !Task.isCancelled, BackendCoordinator.shared.generation == generation else { return [] }
        return (places ?? []).compactMap { place in
            let locator = TextLocator(backend: .otzaria, workKey: "book:\(place.bookID)", position: .legacyLine(place.lineIndex))
            guard let book = MaayanotBackendAdapter.resolveBook(for: locator, in: LibraryCatalogStore.shared) else { return nil }
            return LibraryPassageMatch(query: text, locator: locator, book: book,
                                       name: place.heRef.isEmpty ? nil : place.heRef,
                                       opening: place.opening.isEmpty ? nil : place.opening)
        }
    }

    private static func resolve(_ text: String, backend: BackendID) async -> (locators: [TextLocator], failed: Bool) {
        let found: [BackgroundResolvedLocation]
        do { found = try await MaayanotBackgroundLibraryService.shared.resolveReference(text, backend: backend) }
        catch is CancellationError {
            Logger.app.notice("Passage lookup cancelled (\(backend.rawValue, privacy: .public))")
            return ([], false)
        }
        catch {
            Logger.app.error("Passage lookup failed (\(backend.rawValue, privacy: .public)): \(String(describing: type(of: error)), privacy: .public) \(String(describing: error), privacy: .private)")
            return ([], true)
        }
        return (found.compactMap { try? ActionAppIdentityBridge.appLocator($0.reference) }, false)
    }

    /// The place's own name and opening words, once they are available.
    func loadDetail() async -> (name: String?, opening: String?)? {
        // Already part of the match.
        guard locator.backend != .otzaria else { return nil }
        guard let section = try? await MaayanotBackgroundLibraryService.shared.text(at: locator, maximumSegments: 1) else { return nil }
        let opening = section.segments.first?.primaryText
            .replacingOccurrences(of: "<[^>]+>|&[a-z]+;", with: " ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).prefix(10).joined(separator: " ")
        return (Self.placeName(of: locator, in: section), opening?.isEmpty == false ? opening : nil)
    }

    /// A verse or paragraph by its own reference ("בראשית א׳:ה׳"): the section around it is named after the
    /// chapter, so its name alone hid the verse that was typed and that the row opens.
    static func placeName(of locator: TextLocator, in section: LibraryTextSection) -> String? {
        var displayRef = section.displayRef, heRef = section.heRef
        if section.locator != locator, case .canonicalRef(let ref) = locator.position {
            // A range has no segment of its own: the typed text stays its title.
            guard let segment = section.segments.first(where: { $0.locator == locator }) else { return nil }
            displayRef = ref
            heRef = segment.heRef
        }
        let name = LibraryPresentationPolicy.reference(displayRef: displayRef, heRef: heRef)
        return name.isEmpty ? nil : name
    }

    /// The finished row, with what is known at once. A whole chapter or page is
    /// named as the library's cards name it ("שמות כ׳"); anything finer keeps the
    /// typed text until its own name has loaded, because the card's label stops
    /// at the chapter.
    func answer() async -> LibraryPlaceAnswer {
        let workKey = LibraryPlaceBookIndex.workKey(of: book)
        let known = await LibraryPlaceBookIndex.shared.book(workKey: locator.workKey)
        let fullName = name ?? Self.chapterName(of: locator, title: known?.title ?? book.shownTitle)
        return LibraryPlaceAnswer(id: locator.persistenceKey,
                                  book: known ?? LibraryPlaceBook(workKey: workKey, title: book.shownTitle),
                                  title: fullName ?? query, isNamed: fullName != nil, opening: opening)
    }

    static func chapterName(of locator: TextLocator, title: String) -> String? {
        guard case .canonicalRef(let ref) = locator.position, ref.hasPrefix(locator.workKey + " "),
              !ref.dropFirst(locator.workKey.count).contains(where: { ":-–".contains($0) }),
              let place = MaayanotReadingPlace.label(for: locator) else { return nil }
        return title + " " + place
    }

    /// The reader resolves the registered place into its section and marks it,
    /// exactly as it does for a search result.
    func open(using manager: iOSNavigationManager) {
        guard let contentID = try? LegacyIdentityRegistry.shared.id(for: locator) else {
            manager.openBook(book)
            return
        }
        manager.openBook(book, initialContentId: contentID)
    }
}

extension LibraryPassageMatch.Outcome {
    /// Nothing found after a lookup that failed or ran out of time is "could not
    /// check"; nothing found after a lookup that answered is "not found".
    init(matches: [LibraryPassageMatch], lookupFailed: Bool) {
        self.init(matches: matches, couldNotCheck: matches.isEmpty && lookupFailed)
    }
}

#if DEBUG
/// Passive, bounded, disposable-fixture trace. Release has no observer or writer.
@MainActor
enum LibraryCommandPaletteEscapeObservation {
    enum HostStage: String {
        case adapterAppeared = "adapter.appeared"
        case adapterDisappeared = "adapter.disappeared"
        case readerOpenEnter = "reader.open.enter"
        case readerOpenReturned = "reader.open.returned"
        case readerCloseEnter = "reader.close.enter"
        case readerCloseReturned = "reader.close.returned"
        case readerStateChanged = "reader.state.changed"
        case viewerOpenEnter = "viewer.open.enter"
        case viewerOpenReturned = "viewer.open.returned"
        case viewerCloseEnter = "viewer.close.enter"
        case viewerCloseReturned = "viewer.close.returned"
        case viewerStateChanged = "viewer.state.changed"
    }

    private static let fieldStages: Set<String> = [
        "field.attached", "field.focus.before", "field.focus.after",
        "field.didBegin", "field.didEnd", "field.dismantle.before", "field.dismantle.after",
        "key.commands", "key.can.escape", "key.presses", "key.insert.escape", "key.command.escape",
        "dismiss.enter", "dismiss.admitted", "dismiss.resigned", "dismiss.returned"
    ]
    private static let fieldFlags = [
        "firstResponder", "windowAttached", "keyWindow", "sceneForeground", "hasCallback", "wantsFocus"
    ]
    private static let repeatedStages: Set<String> = [
        "key.commands", "key.can.escape", "field.focus.before", "field.focus.after"
    ]
    private static var lastRepeated: [String: String] = [:]
    private static var eventCount = 0

    private static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["OTZARIA_DATA_PROFILE"] == "miniTest10"
            && OtzariaDataProfileRegistry.activeProfileID == "miniTest10"
            && ProcessInfo.processInfo.arguments.contains("-CommandPaletteEscapeTraceEnabled")
            && UserDefaults.standard.bool(forKey: "CommandPaletteEscapeTraceEnabled")
            && UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace")
                .flatMap(UUID.init(uuidString:)) != nil
    }

    static func recordField(_ notification: Notification) {
        guard isEnabled, let values = notification.userInfo,
              let stage = values["stage"] as? String, fieldStages.contains(stage),
              Set(values.keys.compactMap { $0 as? String }).count == values.count,
              Set(values.keys.compactMap { $0 as? String })
                .isSubset(of: Set(fieldFlags + ["stage", "accepted", "escapeKeyCode"])) else { return }
        var flags: [String: Bool] = [:]
        for name in fieldFlags {
            guard let value = values[name] as? Bool else { return }
            flags[name] = value
        }
        if values["accepted"] != nil {
            guard let accepted = values["accepted"] as? Bool else { return }
            flags["accepted"] = accepted
        }
        var code: Int?
        if values["escapeKeyCode"] != nil {
            guard let observed = values["escapeKeyCode"] as? Int, observed == 41,
                  stage == "key.insert.escape" || stage == "key.command.escape"
                    || (stage == "key.presses" && flags["accepted"] == true) else { return }
            code = observed
        }
        record(stage: stage, flags: flags, escapeKeyCode: code)
    }

    static func recordHost(_ stage: HostStage, presented: Bool? = nil, focus: Bool? = nil) {
        guard isEnabled else { return }
        var flags: [String: Bool] = [:]
        if let presented { flags["presented"] = presented }
        if let focus { flags["quickFieldFocused"] = focus }
        record(stage: stage.rawValue, flags: flags)
    }

    private static func record(stage: String, flags: [String: Bool], escapeKeyCode: Int? = nil) {
        let flagsText = flags.keys.sorted().map { "\($0)=\(flags[$0] == true ? 1 : 0)" }.joined(separator: " ")
        let suffix = flagsText + (escapeKeyCode.map { " escapeKeyCode=\($0)" } ?? "")
        if repeatedStages.contains(stage) {
            guard lastRepeated[stage] != suffix else { return }
            lastRepeated[stage] = suffix
        }
        // Bound diagnostics independently of keyboard/UI correctness. A capped
        // trace is incomplete evidence; it never changes a branch or acceptance.
        guard eventCount < 256 else {
            if eventCount == 256 {
                OtzariaFileLogger.shared.log("[NativePaletteEscape] pid=\(ProcessInfo.processInfo.processIdentifier) stage=trace.limit")
                eventCount += 1
            }
            return
        }
        eventCount += 1
        OtzariaFileLogger.shared.log(
            "[NativePaletteEscape] pid=\(ProcessInfo.processInfo.processIdentifier) seq=\(eventCount) stage=\(stage) \(suffix)")
    }
}
#endif

/// The owner's compactSearchField, with only library-domain text/icon/binding substituted.
struct SafariLibrarySearchField: View {
    @Binding var query: String
    var quickAddressFocused: FocusState<Bool>.Binding
    let onExpand: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Image(icon: .library)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search Library", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused(quickAddressFocused)
                // A native toolbar's TextField consumes its ancestor's tap.
                // Observe the same tap without replacing the original field
                // or changing the supplied source's appearance/focus behavior.
                .simultaneousGesture(TapGesture().onEnded { _ in onExpand() })
                .submitLabel(.search)
                .onSubmit(onExpand)
                .accessibilityLabel(Text("Search Library"))
                .accessibilityIdentifier("reader-library-search-field")
            Image(icon: .search)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .onTapGesture(perform: onExpand)
        .modifier(SafariGlass(radius: 26))
    }
}


/// The original field-to-window morph. The field stays an ordinary toolbar
/// button; its frame is read once, when it is tapped. Nothing here measures or
/// redraws while the window is closed: following a toolbar item continuously
/// fed layout back into itself and stalled launch.
struct ReaderLibrarySearchMorph: View {
    let manager: iOSNavigationManager
    let sidebar: ReaderSidebarPageCoordinator
    var sharesCatalogueQuery = true

    var body: some View {
        if sidebar.librarySearchIsPresented {
            LibrarySearchWindow(manager: manager, search: sidebar, sharesCatalogueQuery: sharesCatalogueQuery)
        }
    }
}

private struct LibrarySearchWindow: View {
    let manager: iOSNavigationManager
    let search: ReaderSidebarPageCoordinator
    let sharesCatalogueQuery: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var contentLayoutDirection
    @State private var isGrown = false
    @State private var isClosing = false
    @State private var motionOffset: CGSize = .zero
    @State private var motionStretch = CGSize(width: 1, height: 1)

    private var morphAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.86)
    }

    var body: some View {
        GeometryReader { geometry in
            let container = geometry.frame(in: .global)
            // Without a field, the window grows from the top centre.
            let field = search.librarySearchOrigin?.offsetBy(dx: -container.minX, dy: -container.minY)
                ?? CGRect(x: geometry.size.width / 2 - 90, y: 48, width: 180, height: 44)
            let width = min(CGFloat(640), max(0, geometry.size.width - 24))
            let height = min(CGFloat(600), max(0, geometry.size.height - 48))
            // The keyboard shortens this area, so the window stays in the
            // middle of what is actually visible.
            let target = CGRect(x: (geometry.size.width - width) / 2, y: max(24, (geometry.size.height - height) / 2),
                                width: width, height: height)
            let frame = isGrown ? target : field
            ZStack(alignment: .topLeading) {
                Color.black.opacity(isGrown ? 0.16 : 0)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                shell(field: field, target: target)
                    .environment(\.layoutDirection, contentLayoutDirection)
                    .scaleEffect(x: motionStretch.width, y: motionStretch.height, anchor: .top)
                    .position(x: frame.midX + motionOffset.width, y: frame.midY + motionOffset.height)
            }
        }
        // Window coordinates have a physical left origin.
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea(.container, edges: .top)
        .onAppear { withAnimation(morphAnimation) { isGrown = true } }
        .onDisappear { search.dismissLibrarySearch() }
    }

    private func close() {
        guard !isClosing else { return }
        isClosing = true
        withAnimation(morphAnimation, completionCriteria: .logicallyComplete) {
            isGrown = false
            motionOffset = .zero
            motionStretch = CGSize(width: 1, height: 1)
        } completion: {
            search.dismissLibrarySearch()
        }
    }

    private func shell(field: CGRect, target: CGRect) -> some View {
        let radius = isGrown ? CGFloat(28) : field.height / 2
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                LibrarySearchMotionHandle(offset: $motionOffset, stretch: $motionStretch)
                    .frame(height: 16)
                LibraryCommandPaletteAdapter(manager: manager, isActive: isGrown && !isClosing, drawsSurface: false,
                                             onDismiss: close, sharesCatalogueQuery: sharesCatalogueQuery)
                    .frame(height: max(0, target.height - 16), alignment: .top)
            }
            .frame(width: target.width, height: target.height, alignment: .topLeading)
            .opacity(isGrown ? 1 : 0)
            .accessibilityHidden(!isGrown)

            LibrarySearchFieldLabel(width: field.width)
                .frame(width: field.width, height: field.height)
                .opacity(isGrown ? 0 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(width: isGrown ? target.width : field.width, height: isGrown ? target.height : field.height, alignment: .topLeading)
        // Covers behind the glass must not compete with the results.
        .background { Color.appBackground.opacity(isGrown ? 0.72 : 0).clipShape(shape) }
        .modifier(SafariGlass(radius: radius))
        .clipShape(shape)
    }
}

/// How wide the library's search field may be beside the bar's buttons. A centred field that is wider than
/// its room is not shortened by the system: it is drawn under the buttons (2026-12-27).
/// A narrow window has no such field: its search is below the title, as on iPhone.
enum LibrarySearchFieldRoom {
    static let magnifierOnly: CGFloat = 44
    static let narrowestWithText: CGFloat = 130
    /// The window's own controls and one button (Settings, or the sidebar's), measured on the owner's screenshot.
    static let leadingSide: CGFloat = 132
    /// The "…" menu with its margins, and each button beside it, from the same picture.
    static let menu: CGFloat = 74
    static let button: CGFloat = 59

    static func width(window: CGFloat, buttonsBesideMenu: Int) -> CGFloat {
        let centred = min(440, max(narrowestWithText, window - 360))
        let room = window - leadingSide - menu - button * CGFloat(buttonsBesideMenu)
        return room < narrowestWithText ? magnifierOnly : min(centred, room)
    }
}

private struct LibrarySearchFieldLabel: View {
    let width: CGFloat

    var body: some View {
        if width < LibrarySearchFieldRoom.narrowestWithText {
            Image(icon: .search).font(.system(size: 18)).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 10) {
                if width >= 200 {
                    Image(icon: .library).foregroundStyle(.secondary)
                }
                Text("Search Library")
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                Image(icon: .search).font(.system(size: 18)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
        }
    }
}

/// The library screen's field, drawn by the toolbar like any other button.
struct LibrarySearchToolbarField: View {
    let search: ReaderSidebarPageCoordinator
    let width: CGFloat
    @State private var place = LibrarySearchFieldPlace()

    var body: some View {
        Button { search.presentLibrarySearch(from: place.windowFrame) } label: {
            LibrarySearchFieldLabel(width: width)
                .frame(width: width, height: 44)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .modifier(SafariGlass(radius: 22, isInteractive: true))
        .background { LibrarySearchFieldProbe(place: place).accessibilityHidden(true) }
        .opacity(search.librarySearchIsPresented ? 0 : 1)
        .accessibilityLabel(Text("Search Library"))
        .accessibilityIdentifier("library-search-field")
    }
}

/// Knows where the field is when asked, and reports nothing by itself.
@MainActor
private final class LibrarySearchFieldPlace {
    weak var view: UIView?
    var windowFrame: CGRect? {
        guard let view, view.window != nil, view.bounds.width > 0 else { return nil }
        return view.convert(view.bounds, to: nil)
    }
}

private struct LibrarySearchFieldProbe: UIViewRepresentable {
    let place: LibrarySearchFieldPlace

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        place.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { place.view = view }
}

/// Resumes a waiting caller once, with the first of: the answer, the time limit, or cancellation.
private final class TimeLimitGate<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?
    private var finished = false

    func arm(_ continuation: CheckedContinuation<T?, Never>) {
        lock.lock(); defer { lock.unlock() }
        if finished { continuation.resume(returning: nil) } else { self.continuation = continuation }
    }

    func finish(_ value: T?) {
        lock.lock(); defer { lock.unlock() }
        guard !finished else { return }
        finished = true
        continuation?.resume(returning: value)
        continuation = nil
    }
}

/// Counts lookups that ended without a place; the last one reports whether any failed.
private final class PlaceTally: @unchecked Sendable {
    private let lock = NSLock()
    private var remaining: Int
    private var anyFailed = false
    init(count: Int) { remaining = count }
    func add(failed: Bool) -> Bool? {
        lock.lock(); defer { lock.unlock() }
        anyFailed = anyFailed || failed
        remaining -= 1
        return remaining == 0 ? anyFailed : nil
    }
}
