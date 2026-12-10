import Foundation
import SwiftUI
import AppKit
import Observation
import Combine

// Explicit component boundaries. No application, SQLite, corpus, session or
// backend transition implementation is substituted into the product.
@MainActor enum ChavrusaTextReaderUI { static let isEnabled = true }
@MainActor struct UIDevice {
    enum Idiom { case pad }
    static let current = UIDevice()
    let userInterfaceIdiom = Idiom.pad
}
struct TextLocator: Sendable {
    enum Position: Sendable { case legacyLine(Int) }
    let position: Position
}
struct LabelBook: Sendable { let id: Int; let book: String }
struct LabelReaderState { var selectedRange: NSRange? }
struct LabelLineAnchor { let heRef: String }
@MainActor final class BackendCoordinator: ObservableObject {
    enum FixturePhase { case idle, preparing }
    static let shared = BackendCoordinator()
    @Published private(set) var generation: UInt64 = 0
    @Published private(set) var transitionPhase: FixturePhase = .idle
    var isTransitioning: Bool { transitionPhase != .idle }
    private(set) var phaseTrace: [String] = []
    func advanceFixtureGeneration() { generation += 1 }
    // Match the original withExclusiveResourceUpdate notification order only.
    // This port does not implement, replace or accept the backend transaction.
    func beginFixtureResourceUpdate() {
        transitionPhase = .preparing
        generation &+= 1
        phaseTrace.append("preparing:\(generation)")
    }
    func finishFixtureResourceUpdate() {
        generation &+= 1
        transitionPhase = .idle
        phaseTrace.append("idle:\(generation)")
    }
}
@MainActor @Observable final class ReaderViewModel {
    let fixtureID: String
    var currentBook: LabelBook?
    var currentContentId: Int
    var isOtzariaReaderEnabled = true
    var readerState = LabelReaderState()
    var otzariaSelectedLineAnchor: LabelLineAnchor?
    var fetchSelectedRange: (() -> NSRange?)?
    init(_ id: String, book: LabelBook, line: Int) {
        fixtureID = id
        currentBook = book
        currentContentId = line
    }
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    enum Mode { case paragraph }
    struct Descriptor { let tocEntryId: Int }
    struct Entry { let entryId: Int; let parentId: Int?; let bab: String }
    static let shared = OtzariaMaktabahBridge()
    private let lock = NSLock()
    private var titles: [Int: String] = [:]
    private var callCount = 0
    private var blockedBook: Int?
    private var blocker: DispatchSemaphore?
    private var waiting = false
    private var completedBlocked = false
    func setTitle(_ value: String, book: Int) {
        lock.lock(); defer { lock.unlock() }
        titles[book] = value
    }
    func blockNextRead(book: Int) {
        lock.lock(); defer { lock.unlock() }
        blockedBook = book
        blocker = DispatchSemaphore(value: 0)
        waiting = false
        completedBlocked = false
    }
    func releaseBlockedRead() {
        lock.lock(); let semaphore = blocker; lock.unlock()
        semaphore?.signal()
    }
    func observation() -> (calls: Int, waiting: Bool, completed: Bool) {
        lock.lock(); defer { lock.unlock() }
        return (callCount, waiting, completedBlocked)
    }
    func getReadingUnitDescriptor(bookId: Int, containingLineIndex: Int, mode: Mode) -> Descriptor? {
        lock.lock(); callCount += 1; lock.unlock()
        return Descriptor(tocEntryId: 1)
    }
    func getTOCEntries(for book: LabelBook) -> [Entry] {
        lock.lock()
        let title = titles[book.id] ?? "פרק חסר"
        let pause = blockedBook == book.id ? blocker : nil
        if pause != nil { blockedBook = nil; waiting = true }
        lock.unlock()
        if let pause {
            _ = pause.wait(timeout: .now() + 5)
            lock.lock(); waiting = false; completedBlocked = true; lock.unlock()
        }
        return [Entry(entryId: 1, parentId: nil, bab: title)]
    }
}
struct LabelSnapshot: Codable {
    let key: String
    let title: String
    let resolvedKey: String?
}
@MainActor enum LabelProbeSink {
    static var latest: [String: LabelSnapshot] = [:]
    static var traces: [String: [LabelSnapshot]] = [:]
}
@MainActor struct LabelPassiveProbe: NSViewRepresentable {
    let fixtureID: String
    let snapshot: LabelSnapshot
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ nsView: NSView, context: Context) {
        // Only immutable values arrive here; never changes product state.
        LabelProbeSink.latest[fixtureID] = snapshot
        LabelProbeSink.traces[fixtureID, default: []].append(snapshot)
    }
}
