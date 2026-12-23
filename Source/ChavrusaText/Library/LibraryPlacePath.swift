#if os(iOS)
import SwiftUI

// "The path to the place": what the library search shows while an exact place
// ("שמות כ") is looked up. The owner chose this design on 2026-12-23
// (docs/FORK_DECISIONS.md, "Library place lookup: the path to the place").
// This file holds the decisions as plain values; LibraryPlaceRow draws them.

/// A catalogue book as the path names it: its first shelves and its name.
struct LibraryPlaceBook: Equatable, Sendable {
    let workKey: String
    let title: String
    /// The category names from the top, all of them.
    var path: [String] = []

    /// Categories have different depths; the row has room for two.
    var shelves: [String] { Array(path.prefix(2)) }
    var palette: MaayanotCoverPalette { .forCategory(path.first ?? title) }

    /// The steps before the circle, fullest first; the row takes the first that
    /// fits. The book matters most, so every choice has its whole name, and only
    /// the last one, the name alone, may be cut.
    var stepChoices: [[String]] {
        let hidden = "…"
        // "משנה תורה" says nothing before "משנה תורה, הלכות תשובה", so it goes first.
        let telling = shelves.filter { !title.startsWithWords($0) }
        var choices = [shelves, telling]
        if telling.count > 1 { choices.append([telling[0], hidden]) }
        if !shelves.isEmpty { choices += [[hidden], []] }
        return choices.reduce(into: []) { result, names in
            if result.last != names + [title] { result.append(names + [title]) }
        }
    }
}

private extension String {
    /// Whether it begins with these words, and not only with their letters.
    func startsWithWords(_ words: String) -> Bool {
        guard !words.isEmpty, let start = range(of: words, options: [.anchored, .caseInsensitive]) else { return false }
        return self[start.upperBound...].first.map { !$0.isLetter && !$0.isNumber } ?? true
    }
}

/// A place that was found, as the finished row shows it.
struct LibraryPlaceAnswer: Equatable, Sendable {
    let id: String
    let book: LibraryPlaceBook
    var title: String
    /// False while the title is only the typed text.
    var isNamed = false
    /// The first words of the text, once they are available.
    var opening: String?

    /// What loaded after the place was found; what did not load changes nothing.
    func with(_ detail: (name: String?, opening: String?)) -> Self {
        var answer = self
        // Two ways to name one page ("דף ב׳ ע״א", "ב׳ א") must not swap under the reader.
        if !isNamed, let name = detail.name { answer.title = name; answer.isNamed = true }
        answer.opening = detail.opening ?? opening
        return answer
    }
}

/// The book a typed place starts with, from the loaded catalogue alone.
enum LibraryPlaceBookMatch {
    /// Titles in the library's normal form, each with the books that carry it.
    typealias Titles = [String: [LibraryPlaceBook]]

    static func titles(_ books: [LibraryPlaceBook]) -> Titles {
        var result: Titles = [:]
        for book in books {
            // A Sefaria work key is the catalogue's own English name of the book.
            for key in Set([key(book.title), key(book.workKey)]) where !key.isEmpty {
                if result[key]?.contains(where: { $0.workKey == book.workKey }) != true {
                    result[key, default: []].append(book)
                }
            }
        }
        return result
    }

    static func key(_ title: String) -> String {
        OtzariaRefKey.tokens(title, keepingLocatorWords: true).joined(separator: " ")
    }

    /// As in the lookup itself, the longest title the text starts with. Nil
    /// unless it is certain: one book of that name, followed by an address and
    /// nothing else. "שמות רבה ב" is not Exodus when Exodus Rabbah is missing.
    static func book(for text: String, in titles: Titles) -> LibraryPlaceBook? {
        let words = OtzariaRefKey.tokens(text, keepingLocatorWords: true)
        for count in stride(from: min(words.count, 12), to: 0, by: -1) {
            guard let books = titles[words.prefix(count).joined(separator: " ")] else { continue }
            let address = words.dropFirst(count)
            guard books.count == 1, !address.isEmpty,
                  address.dropLast().allSatisfy({ isAddress($0, isBeingTyped: false) }),
                  isAddress(address.last ?? "", isBeingTyped: true) else { return nil }
            return books[0]
        }
        return nil
    }

    /// A number, a Hebrew numeral as the app writes it, or a word like "פרק".
    /// The last word may be the beginning of such a word, so that typing
    /// "שמות פרק" does not lose the book on the way.
    private static func isAddress(_ word: String, isBeingTyped: Bool) -> Bool {
        if word.range(of: #"^\d{1,4}[ab]?$"#, options: .regularExpression) != nil { return true }
        if OtzariaRefKey.locatorWords.contains(where: { isBeingTyped ? $0.hasPrefix(word) : $0 == word }) { return true }
        // Any letters add up to a number ("רבה" is 207); only one spelling of it is a numeral.
        guard let number = EmbeddedHebrewReference.number(word), number < 1000 else { return false }
        return TalmudHebrewAddressFormatter.hebrewDafNumeral(from: number).filter { !"׳״".contains($0) } == word
    }
}

/// The loaded catalogue's titles in normal form, made once for each catalogue load.
@MainActor
final class LibraryPlaceBookIndex {
    static let shared = LibraryPlaceBookIndex()

    private struct Key: Equatable {
        let generation: UInt64?
        let roots: [ObjectIdentifier]
        let count: Int
    }
    private struct Index: Sendable {
        let titles: LibraryPlaceBookMatch.Titles
        let works: [String: LibraryPlaceBook]
    }
    private var entry: (key: Key, task: Task<Index, Never>)?

    /// Starts the index early, so that it is ready before a place is typed.
    func prepare() { _ = current() }

    func book(for text: String) async -> LibraryPlaceBook? {
        let titles = await current().value.titles
        return await Task.detached { LibraryPlaceBookMatch.book(for: text, in: titles) }.value
    }

    func book(workKey: String) async -> LibraryPlaceBook? { await current().value.works[workKey] }

    private func current() -> Task<Index, Never> {
        let store = LibraryCatalogStore.shared
        let roots = store.allRootCategories
        let key = Key(generation: store.loadedBackendGeneration, roots: roots.map(ObjectIdentifier.init),
                      count: store.booksById.count)
        if let entry, entry.key == key { return entry.task }
        // The tree is read here, where it changes; the normal form of several
        // thousand titles is slow enough to be made in the background.
        let books = Self.books(in: roots)
        let task = Task.detached(priority: .userInitiated) {
            Index(titles: LibraryPlaceBookMatch.titles(books),
                  works: Dictionary(books.map { ($0.workKey, $0) }, uniquingKeysWith: { first, _ in first }))
        }
        entry = (key, task)
        return task
    }

    static func books(in roots: [CategoryData]) -> [LibraryPlaceBook] {
        var books: [LibraryPlaceBook] = []
        func collect(_ category: CategoryData, path: [String]) {
            let path = path + [category.name]
            for child in category.children {
                if let book = child as? BooksData {
                    books.append(.init(workKey: workKey(of: book), title: book.book, path: path))
                } else if let nested = child as? CategoryData {
                    collect(nested, path: path)
                }
            }
        }
        roots.forEach { collect($0, path: []) }
        return books
    }

    static func workKey(of book: BooksData) -> String { book.backendLocator?.workKey ?? "book:\(book.id)" }
}

/// What the row shows, step by step. The times are those of the main search
/// (SearchPlaceholderTiming): 300 ms of nothing, then the path, and after 5 s
/// "still looking".
struct LibraryPlaceProgress: Equatable {
    enum Screen: Equatable {
        case nothing
        /// The path of a book that was recognised with certainty.
        case path(LibraryPlaceBook)
        /// No certain book: a plain placeholder, never a guess.
        case shimmer
        case place(LibraryPlaceAnswer)
        case notFound
        case couldNotCheck(retrying: Bool)
    }

    /// The filled line and circle are seen this long before the row replaces them.
    static let filledHold = Duration.milliseconds(140)
    static let crossfade = 0.22

    private(set) var screen: Screen = .nothing
    private(set) var isWaiting = false
    private(set) var isStillLooking = false
    /// The answer arrived: the last line and the circle are full.
    private(set) var isFilled = false
    /// When the path of `pathBook` began to be written.
    private(set) var pathStart = Date.distantPast
    private var pathBook: LibraryPlaceBook?
    private var book: LibraryPlaceBook?

    /// A text was typed. What is on screen stays: an answer within 300 ms
    /// simply replaces it, and a path already written is not written again.
    mutating func begin() {
        isWaiting = true
        isStillLooking = false
        isFilled = false
    }

    /// The catalogue was asked for the typed book, before or after the 300 ms.
    mutating func recognised(_ book: LibraryPlaceBook?, at now: Date) {
        self.book = book
        guard isWaiting else { return }
        switch screen {
        case .path, .shimmer: showWaiting(at: now)
        default: break
        }
    }

    mutating func waited(_ elapsed: Duration, at now: Date) {
        guard isWaiting else { return }
        let stage = SearchPlaceholderTiming.stage(after: elapsed)
        guard stage != .quiet else { return }
        isStillLooking = stage == .stillSearching
        showWaiting(at: now)
    }

    private mutating func showWaiting(at now: Date) {
        guard let book else { screen = .shimmer; pathBook = nil; return }
        if pathBook?.workKey != book.workKey { pathStart = now }
        pathBook = book
        screen = .path(book)
    }

    /// Fills the path for an answer in the book it names. False when there is
    /// no such path, so the row may show the answer at once.
    mutating func fill(for answer: LibraryPlaceAnswer) -> Bool {
        guard isWaiting, case let .path(book) = screen, book.workKey == answer.book.workKey else { return false }
        isWaiting = false
        isFilled = true
        return true
    }

    mutating func finish(_ ending: Screen) {
        isWaiting = false
        isFilled = false
        if case let .place(answer) = ending, answer.book.workKey != pathBook?.workKey {
            // The finished row already shows the whole path of this book.
            pathBook = answer.book
            pathStart = .distantPast
        }
        screen = ending
    }

    /// Only a finished place opens a book: while a newer text is looked up,
    /// the older row is still seen but is no longer the answer.
    var opensPlace: Bool {
        if case .place = screen { return !isWaiting }
        return false
    }

    var offersRetry: Bool {
        if case .couldNotCheck = screen { return !isWaiting }
        return false
    }
}

/// The movement of the path `elapsed` seconds after it began, as in the
/// approved demo. Values only, so a redraw or a new letter never restarts it.
struct LibraryPlacePathMotion {
    let elapsed: Double
    /// How many names are written, the book included.
    let steps: Int

    static let stepInterval = 0.22, stepDuration = 0.28, stepShift = 8.0
    static let lineDelay = 0.1, lineDuration = 0.3
    static let round = 1.2

    /// Without motion everything is written and nothing moves.
    static func still(steps: Int) -> Self { .init(elapsed: .infinity, steps: steps) }

    private func progress(from start: Double, _ duration: Double) -> Double {
        elapsed.isFinite ? UnitCurve.easeOut.value(at: min(1, max(0, (elapsed - start) / duration))) : 1
    }

    /// How far a name has appeared, 0 to 1.
    func step(_ index: Int) -> Double { progress(from: Double(index) * Self.stepInterval, Self.stepDuration) }

    /// How much of the line after a name is drawn, 0 to 1.
    func line(_ index: Int) -> Double {
        progress(from: Double(index) * Self.stepInterval + Self.lineDelay, Self.lineDuration)
    }

    /// The light on the last line, in line lengths: -1 before it, 0 over it, 1 past it.
    var light: Double {
        // 0.75 s for the demo's three names: shorter paths start sooner.
        let start = Double(steps - 1) * Self.stepInterval + 0.31
        guard elapsed.isFinite, elapsed >= start else { return -1 }
        let phase = (elapsed - start).truncatingRemainder(dividingBy: Self.round) / Self.round
        return phase < 0.55 ? UnitCurve.easeInOut.value(at: phase / 0.55) - 1
            : UnitCurve.easeInOut.value(at: (phase - 0.55) / 0.45)
    }

    /// The soft ring the circle sends out; nil before the first one.
    var ring: (scale: Double, opacity: Double)? {
        let start = Double(steps - 1) * Self.stepInterval + 0.91
        guard elapsed.isFinite, elapsed >= start else { return nil }
        let phase = (elapsed - start).truncatingRemainder(dividingBy: Self.round) / Self.round
        let part = UnitCurve.easeOut.value(at: min(1, phase / 0.7))
        return (1 + 1.3 * part, 0.8 * (1 - part))
    }
}
#endif
