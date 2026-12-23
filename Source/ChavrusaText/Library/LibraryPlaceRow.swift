#if os(iOS)
import Accessibility
import SwiftUI

/// Runs the times of LibraryPlaceProgress for one search screen. It only shows
/// the lookup; the lookup itself, its limits and retries stay with the screen.
@MainActor @Observable
final class LibraryPlaceModel {
    private(set) var progress = LibraryPlaceProgress()
    @ObservationIgnored private var waiting: [Task<Void, Never>] = []
    @ObservationIgnored private var reveal: Task<Void, Never>?
    /// Its first words may arrive while the filled path is still shown.
    @ObservationIgnored private var answer: LibraryPlaceAnswer?
    @ObservationIgnored private var reduceMotion = false

    func begin(_ text: String, reduceMotion: Bool) {
        stop()
        self.reduceMotion = reduceMotion
        progress.begin()
        let clock = ContinuousClock()
        let start = clock.now
        waiting = [
            Task { [weak self] in
                let book = await LibraryPlaceBookIndex.shared.book(for: text)
                guard !Task.isCancelled else { return }
                self?.change { $0.recognised(book, at: .now) }
            },
            Task { [weak self] in
                for elapsed in [SearchPlaceholderTiming.delay, SearchPlaceholderTiming.stillSearching] {
                    try? await Task.sleep(until: start + elapsed, clock: clock)
                    guard !Task.isCancelled else { return }
                    self?.change { $0.waited(elapsed, at: .now) }
                }
            },
        ]
    }

    func found(_ found: LibraryPlaceAnswer) {
        stop()
        answer = found
        var filled = progress
        guard filled.fill(for: found), !reduceMotion else { finish(.place(found)); return }
        progress = filled
        reveal = Task { [weak self] in
            try? await Task.sleep(for: LibraryPlaceProgress.filledHold)
            guard !Task.isCancelled, let self, let answer = self.answer else { return }
            self.finish(.place(answer))
        }
    }

    /// The place's name and first words, when they arrive after the place.
    func update(_ updated: LibraryPlaceAnswer) {
        guard answer?.id == updated.id else { return }
        answer = updated
        if case .place = progress.screen, !progress.isWaiting { change { $0.finish(.place(updated)) } }
    }

    func finish(_ screen: LibraryPlaceProgress.Screen) {
        stop()
        // An answer that nothing was shown for is simply there.
        if progress.screen == .nothing { progress.finish(screen) } else { change { $0.finish(screen) } }
    }

    func reset() {
        stop()
        answer = nil
        if progress != LibraryPlaceProgress() { progress = LibraryPlaceProgress() }
    }

    private func stop() {
        waiting.forEach { $0.cancel() }
        waiting = []
        reveal?.cancel()
        reveal = nil
    }

    private func change(_ edit: (inout LibraryPlaceProgress) -> Void) {
        var next = progress
        edit(&next)
        guard next != progress else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: LibraryPlaceProgress.crossfade)) { progress = next }
    }
}

/// The exact place in the library search, on iPhone and iPad: the path while it
/// is looked up, then the place, "not found" or "could not check". Its height
/// is the same in all of them, so the books below never move.
struct LibraryPlaceRow: View {
    let progress: LibraryPlaceProgress
    @AppStorage("useDefaultTheme") private var useDefaultTheme = false

    private static let coverSize = CGSize(width: 40, height: 54)

    var body: some View {
        lines(Text(verbatim: " "), Text(verbatim: " "), Text(verbatim: " "))
            .hidden()
            .frame(maxWidth: .infinity, minHeight: Self.coverSize.height)
            .overlay { content }
            // The approved design's row: 76 points around the 54-point cover.
            .padding(.vertical, 11)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
            .accessibilityHidden(progress.screen == .nothing)
            .onChange(of: spokenEvent) { _, event in
                // Typing keeps the focus in the field, so the row says it itself:
                // once when it starts to look, and once for the answer.
                if event != .nothing { AccessibilityNotification.Announcement(spokenString).post() }
            }
    }

    /// The three lines of the finished row; empty ones give every state its height.
    private func lines(_ title: Text, _ path: Text, _ opening: Text) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            title.font(.headline)
            path.font(.footnote).foregroundStyle(.secondary)
            opening.font(.footnote).foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    @ViewBuilder private var content: some View {
        switch progress.screen {
        case .nothing:
            Color.clear
        case .path, .shimmer, .place:
            HStack(spacing: 14) {
                ZStack {
                    if let book = coverBook {
                        MaayanotBookCover(title: book.title, palette: book.palette, isThumbnail: true)
                            // The cover stays while its path becomes the row; another book's fades over it.
                            .id(book.workKey)
                            .transition(.opacity)
                    } else {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.12))
                            .modifier(SearchPlaceholderShimmer())
                            .transition(.opacity)
                    }
                }
                .frame(width: Self.coverSize.width, height: Self.coverSize.height)
                ZStack(alignment: .leading) { details }
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tertiary)
                    .opacity(showsPlace ? 1 : 0)
            }
            .transition(.opacity)
        case .notFound:
            message(symbol: "magnifyingglass", Text(.Library.placeNotFound), detail: nil, retry: false)
                .transition(.opacity)
        case let .couldNotCheck(retrying):
            message(symbol: "exclamationmark.circle", Text(.Library.placeNotChecked),
                    detail: retrying ? Text(.Library.placeTryingAgain) : nil, retry: true)
                .transition(.opacity)
        }
    }

    @ViewBuilder private var details: some View {
        switch progress.screen {
        case let .path(book):
            VStack(alignment: .leading, spacing: 3) {
                // One line at its ideal width: a name is cut only when no choice fits.
                ViewThatFits(in: .horizontal) {
                    ForEach(book.stepChoices, id: \.self) { steps in
                        LibraryPlacePathView(steps: steps, start: progress.pathStart, isFilled: progress.isFilled)
                    }
                }
                    .id(book.workKey)
                Text(progress.isStillLooking ? .Library.placeStillLooking : .Library.placeLooking)
                    .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            .transition(.opacity)
        case .shimmer:
            VStack(alignment: .leading, spacing: 5) {
                SearchPlaceholderBar(width: 0.62, font: .headline)
                SearchPlaceholderBar(width: 0.38, font: .footnote)
            }
            .modifier(SearchPlaceholderShimmer())
            .transition(.opacity)
        case let .place(answer):
            lines(Text(verbatim: answer.title), Text(verbatim: Self.path(of: answer.book)), Text(verbatim: answer.opening ?? " "))
                .id(answer.id)
                .transition(.opacity)
        default:
            EmptyView()
        }
    }

    private func message(symbol: String, _ title: Text, detail: Text?, retry: Bool) -> some View {
        // The largest text sizes put the button under the message; both fit in the row's height.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    title.fixedSize()
                    detail?.font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if retry { retryLabel.fixedSize() }
            }
            VStack(alignment: .leading, spacing: 1) {
                title.minimumScaleFactor(0.5)
                if retry { retryLabel.minimumScaleFactor(0.5) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .lineLimit(1)
    }

    /// The whole row is the button, on iPad through the palette's own row.
    private var retryLabel: some View {
        Text(.Library.placeRetry).fontWeight(.medium)
            .foregroundStyle(useDefaultTheme ? AnyShapeStyle(.tint) : AnyShapeStyle(Self.retryColor))
    }

    /// The tint is too pale for small text on the paper: the same hue, moved to
    /// the contrast the library cards use.
    private static let retryColor = Color(uiColor: UIColor { traits in
        let paper = MaayanotCoverPalette.rgb(UIColor.appBackground.resolvedColor(with: traits))
        let hue = MaayanotCoverPalette.rgb(UIColor.iosTint.resolvedColor(with: traits))
        let color = MaayanotCoverPalette.readable(hue, on: [paper], dark: traits.userInterfaceStyle == .dark)
        return UIColor(red: color[0], green: color[1], blue: color[2], alpha: 1)
    })

    private static func path(of book: LibraryPlaceBook) -> String { book.shelves.joined(separator: " › ") }

    private var coverBook: LibraryPlaceBook? {
        switch progress.screen {
        case let .path(book): book
        case let .place(answer): answer.book
        default: nil
        }
    }

    private var showsPlace: Bool { progress.opensPlace }

    // MARK: VoiceOver

    enum Spoken: Equatable { case nothing, looking, place(String), notFound, couldNotCheck }

    /// One label while it looks, whatever is drawn; then the result.
    static func spoken(_ progress: LibraryPlaceProgress) -> Spoken {
        switch progress.screen {
        case .nothing: .nothing
        case .path, .shimmer: .looking
        case let .place(answer): progress.isWaiting ? .looking : .place(answer.id)
        case .notFound: progress.isWaiting ? .looking : .notFound
        case .couldNotCheck: progress.isWaiting ? .looking : .couldNotCheck
        }
    }

    private var spokenEvent: Spoken { Self.spoken(progress) }
    private var spokenLabel: Text { Text(verbatim: spokenString) }

    private var spokenString: String {
        switch spokenEvent {
        case .nothing: return ""
        case .looking: return String(localized: .Library.placeLookingSpoken)
        case .place:
            guard case let .place(answer) = progress.screen else { return "" }
            return [answer.title, answer.book.shelves.joined(separator: ", "), answer.opening ?? ""]
                .filter { !$0.isEmpty }.joined(separator: ", ")
        case .notFound: return String(localized: .Library.placeNotFound)
        case .couldNotCheck:
            return [String(localized: .Library.placeNotChecked), String(localized: .Library.placeRetry)].joined(separator: ", ")
        }
    }
}

/// תנ״ך — תורה — שמות — ○, written in reading direction. Every value follows
/// from the time since `start`, so a new letter or a redraw never restarts it.
struct LibraryPlacePathView: View {
    let steps: [String]
    let start: Date
    let isFilled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if reduceMotion || isFilled {
            LibraryPlacePathDrawing(steps: steps, motion: .still(steps: steps.count), isFilled: isFilled)
        } else {
            TimelineView(.animation(paused: scenePhase == .background)) { context in
                LibraryPlacePathDrawing(steps: steps, motion: .init(elapsed: context.date.timeIntervalSince(start), steps: steps.count),
                                        isFilled: false)
            }
        }
    }
}

struct LibraryPlacePathDrawing: View {
    let steps: [String]
    let motion: LibraryPlacePathMotion
    let isFilled: Bool
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        HStack(spacing: 6) {
            ForEach(steps.indices, id: \.self) { index in
                let shown = motion.step(index)
                Text(verbatim: steps[index])
                    .lineLimit(1)
                    .opacity(shown)
                    // From the reading side: SwiftUI mirrors this offset for Hebrew by itself.
                    .offset(x: (shown - 1) * LibraryPlacePathMotion.stepShift)
                line(index)
                    .frame(minWidth: 14, maxWidth: 44)
                    // Names get the width first; a line keeps at least its 14 points.
                    .layoutPriority(-1)
            }
            circle
        }
        .font(.subheadline)
    }

    private func line(_ index: Int) -> some View {
        let isLast = index == steps.count - 1
        let place = isLast && !isFilled ? motion.light : motion.line(index) - 1
        return GeometryReader { proxy in
            Capsule().fill(Color.primary.opacity(0.13))
                .overlay { Rectangle().fill(.tint).offset(x: place * proxy.size.width) }
                .clipShape(.capsule)
        }
        .frame(height: 2)
        // Drawn from left to right and mirrored as a whole for Hebrew.
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
    }

    private var circle: some View {
        Circle().strokeBorder(.tint, lineWidth: 2)
            .background { if isFilled { Circle().fill(.tint) } }
            .overlay {
                if let ring = motion.ring, !isFilled {
                    Circle().strokeBorder(.tint, lineWidth: 2).scaleEffect(ring.scale).opacity(ring.opacity)
                }
            }
            .frame(width: 13, height: 13)
            // Room for the ring, which would otherwise touch the last line.
            .padding(.trailing, 9)
    }
}
#endif
