import SwiftUI

/// The timing of a running search, as in the owner-approved demo
/// (search-animation.html, 2026-12-22; docs/FORK_DECISIONS.md, "Search
/// animation"): the magnifier circles at once; old results stay for 300 ms;
/// then placeholders and "searching…"; after 5 s "still searching…"; results
/// fade in over the placeholders. Pure values, so the decisions are tested
/// (SearchLoadingTimingTests).
enum SearchPlaceholderTiming {
    /// A faster load shows no placeholder at all, and the old results stay.
    static let delay = Duration.milliseconds(300)
    /// One that did appear stays long enough not to flash.
    static let minimum = Duration.milliseconds(400)
    /// From here the header says the search is still running.
    static let stillSearching = Duration.seconds(5)
    /// The results fade in over the placeholders, all cards together.
    static let resultsFade = 0.25
    /// A layer is in place this long before anything over it fades.
    static let placing = Duration.milliseconds(34)
    /// How long the magnifier still circles while the results fade in, so that
    /// its glide ends when they are fully shown.
    static let lensRest = Duration.milliseconds(50)
    /// One round of the magnifier, and its glide back to rest.
    static let lensRound = 1.2
    static let lensReturn = 0.22

    enum Stage: Equatable {
        /// Nothing changes yet; old results stay.
        case quiet
        /// Placeholders and "searching…".
        case placeholders
        /// Placeholders and "still searching…".
        case stillSearching
    }

    static func stage(after elapsed: Duration) -> Stage {
        elapsed < delay ? .quiet : elapsed < stillSearching ? .placeholders : .stillSearching
    }

    /// How an answer replaces what is shown.
    enum Reveal: Equatable {
        /// At once: no placeholder was shown, or Reduce Motion is on.
        case replace(after: Duration)
        /// One fade over the placeholders, which stay solid underneath.
        case fade(after: Duration, seconds: Double)

        var wait: Duration {
            switch self {
            case .replace(let wait), .fade(let wait, _): wait
            }
        }
    }

    /// `placeholdersShownFor` is nil when no placeholder appeared. A shown
    /// placeholder still waits out its minimum, with or without motion.
    static func reveal(placeholdersShownFor shown: Duration?, reduceMotion: Bool) -> Reveal {
        guard let shown else { return .replace(after: .zero) }
        let wait = max(.zero, minimum - shown)
        return reduceMotion ? .replace(after: wait) : .fade(after: wait, seconds: resultsFade)
    }

    /// The magnifier moves only while a search runs, and never under Reduce Motion.
    static func lensMoves(isSearching: Bool, reduceMotion: Bool) -> Bool {
        isSearching && !reduceMotion
    }

    /// Where the magnifier is, `seconds` into a search: a small circle it
    /// travels without turning, like a lens over a page, starting from and
    /// coming back to its place; 3 pt each way sideways, 4 pt up.
    static func lensOffset(at seconds: Double) -> (x: Double, y: Double) {
        let angle = seconds / lensRound * 2 * Double.pi
        return (-3 * sin(angle), -2 * (1 - cos(angle)))
    }

    /// What was on screen when a search was submitted. It stays, unchanged,
    /// until the placeholders or the answer arrive: a quick answer then never
    /// flashes another screen in between.
    enum Kept: Equatable {
        case results, noResults, error(String), missingIndex, cancelled, settingsChanged, history
        /// Results of the words before the last edit, dimmed; every other
        /// setting is still the one they were found with.
        case outdatedResults
    }

    /// The same order of screens as the search content view.
    static func screenAtSubmit(isDirty: Bool, onlyWordsChanged: Bool, hasSubmitted: Bool, wasCancelled: Bool,
                               resultCount: Int, errorMessage: String?, packageMissing: Bool) -> Kept {
        // Results of other books, another engine or other options would not
        // match what the controls above them now say.
        if isDirty { return onlyWordsChanged && resultCount > 0 ? .outdatedResults : .settingsChanged }
        if wasCancelled { return .cancelled }
        if resultCount > 0 { return .results }
        guard hasSubmitted else { return .history }
        if let errorMessage { return .error(errorMessage) }
        return packageMissing ? .missingIndex : .noResults
    }

    /// A run belongs to one submission: a late answer of an older one changes
    /// nothing in the newer run.
    static func isCurrent(run: Int, latest: Int) -> Bool { run == latest }
}

/// One light band that sweeps over the bars of a card in reading direction.
struct SearchPlaceholderShimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    TimelineView(.animation(paused: !isVisible || scenePhase != .active)) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 1.4) / 1.4
                        GeometryReader { proxy in
                            LinearGradient(colors: [.clear, .white.opacity(colorScheme == .dark ? 0.16 : 0.55), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .offset(x: proxy.size.width * (phase * 2 - 1))
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
                    .mask { content }
                    .allowsHitTesting(false)
                }
            }
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
    }
}

/// A bar as wide as a part of its line and as high as real text of `font`.
struct SearchPlaceholderBar: View {
    let width: CGFloat
    var font: Font = .body

    var body: some View {
        Text(verbatim: " ")
            .font(font)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.12))
                        .frame(width: proxy.size.width * width, height: proxy.size.height * 0.6)
                        .frame(maxHeight: .infinity)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Text lines that are still loading, inside a card that is already shown.
struct SearchPlaceholderLines: View {
    let widths: [CGFloat]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(widths.indices, id: \.self) { SearchPlaceholderBar(width: widths[$0]) }
        }
        .modifier(SearchPlaceholderShimmer())
    }
}

/// The shape of one book with one result, with the same fonts and spacing as
/// the real card, so replacing it barely moves the list.
struct SearchPlaceholderCard: View {
    let title: CGFloat
    let lines: [CGFloat]

    /// Five cards of a new search, as many as fill the first screen. A found
    /// line that takes one or two lines across an iPad takes two or three on a
    /// narrow screen (measured in app 6), so the cards that follow barely move.
    static func firstPage(isWide: Bool) -> [Self] {
        isWide ? [
            .init(title: 0.14, lines: [0.58]), .init(title: 0.28, lines: [0.72]),
            .init(title: 0.24, lines: [0.96, 0.62]), .init(title: 0.40, lines: [0.48]),
            .init(title: 0.38, lines: [0.95, 0.55]),
        ] : [
            .init(title: 0.14, lines: [0.96, 0.58]), .init(title: 0.28, lines: [0.92, 0.72]),
            .init(title: 0.24, lines: [0.96, 0.90, 0.62]), .init(title: 0.40, lines: [0.97, 0.48]),
            .init(title: 0.38, lines: [0.95, 0.88, 0.55]),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchPlaceholderBar(width: title, font: .headline)
                .padding(.top, 14)
                .padding(.bottom, 2)
            SearchPlaceholderBar(width: 0.18, font: .subheadline)
                .frame(minHeight: 44)
                .padding(.top, 2)
                .padding(.bottom, -6)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(lines.indices, id: \.self) { SearchPlaceholderBar(width: lines[$0]) }
            }
            .padding(.top, 6)
        }
        .modifier(SearchPlaceholderShimmer())
        .padding(.horizontal, 16)
        .padding(.bottom, 13)
        .accessibilityHidden(true)
    }
}

/// The first page of a new search while it loads.
struct SearchPlaceholderList: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let cards = SearchPlaceholderCard.firstPage(isWide: horizontalSizeClass == .regular)
        List {
            ForEach(cards.indices, id: \.self) { index in
                Section {
                    Group {
                        cards[index]
                        // The folded row under a found line, as in a real card
                        // (SearchResultPlacePart.below: its buttons and margins).
                        // The List gives it some height even folded, and the
                        // same row here gets the same.
                        SearchCardGrowingRow(shown: false) { Color.clear.frame(height: 14 + 44 + 13) }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.appCellBackground)
                    .listRowSeparator(.hidden)
                }
            }
        }
        .searchCardList()
        .scrollDisabled(true)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The grouped list both real results and their placeholders use.
    func searchCardList() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(12)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .contentMargins(.top, 4, for: .scrollContent)
            // A folded place's rows above and below its found line have no
            // height (SearchResultPlacePart).
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
    }
}
