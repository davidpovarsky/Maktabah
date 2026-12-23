import SwiftUI

/// Moves the main search from the old screen to the answer in the order the
/// owner approved (search-animation.html; docs/FORK_DECISIONS.md, "Search
/// animation"). The old screen, the placeholders and the answer are layers,
/// and one always covers the area:
///
///     rest -> placing -> leaving -> waiting -> arriving -> covering -> settling -> rest
///
/// Each new layer is put in place just before anything over it fades, because
/// a List that is only being built draws nothing yet.
@MainActor @Observable
final class GlobalSearchMotion {
    enum Phase: Equatable {
        /// No placeholders: the old screen of a search's first 300 ms, or an answer.
        case rest
        /// The placeholders are in place under the old screen, still solid.
        case placing
        /// The old screen fades out over the placeholders.
        case leaving
        /// Placeholders only.
        case waiting
        /// The answer is in place over the placeholders, not visible yet.
        case arriving
        /// The answer fades in over the placeholders; the magnifier still moves.
        case covering
        /// The same fade, while the magnifier glides back to its place.
        case settling
    }

    private(set) var phase = Phase.rest
    /// After 5 s the header says the search is still running.
    private(set) var stillSearching = false
    @ObservationIgnored private var placeholdersShownAt: ContinuousClock.Instant?

    /// Follows one state of one search. The caller cancels it when a newer
    /// search or its answer comes, and a cancelled run changes nothing more.
    func follow(isSearching: Bool, isInterrupted: Bool, reduceMotion: Bool, held: any SearchHeldScreen) async {
        if isInterrupted {
            // Stopped, or its words or settings changed: its screen shows at once.
            settle(held)
        } else if isSearching {
            await wait(reduceMotion: reduceMotion, held: held)
        } else {
            await reveal(reduceMotion: reduceMotion, held: held)
        }
    }

    private func wait(reduceMotion: Bool, held: any SearchHeldScreen) async {
        let start = ContinuousClock.now
        stillSearching = false
        switch phase {
        // Its answer was not visible yet: the placeholders simply go on.
        case .arriving: phase = .waiting
        // The answer that was fading in is the new search's old screen.
        case .covering, .settling: phase = .rest
        default: break
        }
        if phase == .rest {
            guard await pause(until: start + SearchPlaceholderTiming.delay) else { return }
            held.keepUntilReleased()
            phase = .placing
            placeholdersShownAt = .now
        }
        if phase == .placing {
            guard await pause(for: SearchPlaceholderTiming.placing) else { return }
            leave(reduceMotion: reduceMotion, held: held)
        }
        if phase == .leaving {
            guard await finishLeaving(held) else { return }
        }
        guard await pause(until: start + SearchPlaceholderTiming.stillSearching) else { return }
        stillSearching = true
    }

    private func reveal(reduceMotion: Bool, held: any SearchHeldScreen) async {
        switch phase {
        case .rest, .covering, .settling:
            // A quick answer has already replaced the old screen.
            settle(held)
            return
        case .placing: leave(reduceMotion: reduceMotion, held: held)
        default: break
        }
        if phase == .leaving {
            guard await finishLeaving(held) else { return }
        }
        let shownFor = placeholdersShownAt.map { ContinuousClock.now - $0 }
        let reveal = SearchPlaceholderTiming.reveal(placeholdersShownFor: shownFor, reduceMotion: reduceMotion)
        guard await pause(for: reveal.wait) else { return }
        phase = .arriving
        // Building the first results can take longer than the fade itself; the
        // fade starts only after them, so none of it is lost.
        guard await pause(for: SearchPlaceholderTiming.placing) else { return }
        if case .fade(_, let seconds) = reveal {
            withAnimation(.easeOut(duration: seconds)) { phase = .covering }
            guard await pause(for: SearchPlaceholderTiming.lensRest) else { return }
            phase = .settling
            guard await pause(for: .seconds(seconds) - SearchPlaceholderTiming.lensRest) else { return }
        }
        settle(held)
    }

    private func leave(reduceMotion: Bool, held: any SearchHeldScreen) {
        if reduceMotion {
            phase = .waiting
            held.releaseHeldResults()
        } else {
            withAnimation(.easeOut(duration: SearchPlaceholderTiming.resultsFade)) { phase = .leaving }
        }
    }

    /// Also from the middle of the fade, when the answer comes during it.
    private func finishLeaving(_ held: any SearchHeldScreen) async -> Bool {
        let end = (placeholdersShownAt ?? .now) + SearchPlaceholderTiming.placing + .seconds(SearchPlaceholderTiming.resultsFade)
        guard await pause(until: end) else { return false }
        // The layer goes first: released before it, the old screen would turn
        // into another one for its last frames (the history, seen in app 6).
        phase = .waiting
        held.releaseHeldResults()
        return true
    }

    private func settle(_ held: any SearchHeldScreen) {
        phase = .rest
        stillSearching = false
        placeholdersShownAt = nil
        held.releaseHeldResults()
    }

    private func pause(for duration: Duration) async -> Bool {
        try? await Task.sleep(for: duration)
        return !Task.isCancelled
    }

    private func pause(until instant: ContinuousClock.Instant) async -> Bool {
        try? await Task.sleep(until: instant, clock: .continuous)
        return !Task.isCancelled
    }
}

/// The owner of the screen kept from before a search.
@MainActor
protocol SearchHeldScreen: AnyObject {
    /// An answer no longer releases it: it is still fading out.
    func keepUntilReleased()
    func releaseHeldResults()
}

/// What the search area shows. Pure, so the order of screens is tested
/// (SearchLoadingTimingTests): there is always a visible front or the
/// placeholders, and never a screen that was neither there before the search
/// nor its answer.
struct SearchLayers: Equatable {
    typealias Kept = SearchPlaceholderTiming.Kept

    /// The old screen or the answer, over the placeholders.
    var front: Kept?
    var frontIsVisible = true
    var placeholders = false
    /// The magnifier circles until the answer is there to be seen.
    var lensMoves = false

    /// `held` is the screen kept from before the running search, `current` the
    /// screen of the session as it is now.
    init(phase: GlobalSearchMotion.Phase, isSearching: Bool, isInterrupted: Bool, held: Kept?, current: Kept) {
        if isInterrupted {
            front = current
            return
        }
        lensMoves = isSearching
        switch phase {
        case .rest:
            guard isSearching else { front = current; return }
            // Nothing is kept when a search only prepares its book: its results stay.
            front = held ?? (current == .results ? .results : nil)
            placeholders = front == nil
        case .placing, .leaving:
            front = held
            frontIsVisible = phase == .placing
            placeholders = true
            lensMoves = true
        case .waiting:
            placeholders = true
            lensMoves = true
        case .arriving:
            placeholders = true
            lensMoves = true
            // A newer search has started: its placeholders are already here.
            guard !isSearching else { return }
            front = current
            frontIsVisible = false
        case .covering, .settling:
            front = isSearching ? held : current
            placeholders = true
            lensMoves = isSearching || phase == .covering
        }
    }
}
