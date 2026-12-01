import Foundation

// Declared boundaries: the real resolver, SearchResultItem, SearchMode and
// original locator declarations are compiled unchanged. Only database access,
// clipboard dependencies and text transforms below are controlled substitutes.
enum LibrarySearchMode { case phrase, contains, or, near }

protocol CopyableResult {
    var bookTitle: String { get }
    var page: Int { get }
    var part: Int { get }
    var attributedText: NSAttributedString { get }
}

struct ControlledContent: Sendable { let nash: String }
struct ControlledBook: Sendable {
    let isMultiLanguage = false
    let isImported = false
}

actor HeldContentBoundary {
    private var body: String? = "initial"
    private var holdNext = false
    private var held: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?
    private(set) var fetchCount = 0
    private(set) var cancellationObserved: [Bool] = []

    func reset(_ value: String?) {
        precondition(held == nil && arrival == nil)
        body = value
        holdNext = false
        fetchCount = 0
        cancellationObserved = []
    }

    func setBody(_ value: String?) { body = value }
    func holdNextFetch() { holdNext = true }

    func fetch() async -> ControlledContent? {
        fetchCount += 1
        let captured = body
        if holdNext {
            holdNext = false
            await withCheckedContinuation { continuation in
                precondition(held == nil)
                held = continuation
                arrival?.resume()
                arrival = nil
            }
        }
        // Intentionally return even after cancellation. This exposes a stale
        // provider completion and records whether cancellation reached the child.
        cancellationObserved.append(Task.isCancelled)
        return captured.map(ControlledContent.init)
    }

    func waitUntilHeld() async {
        if held != nil { return }
        await withCheckedContinuation { arrival = $0 }
    }

    func releaseHeld() {
        let continuation = held
        held = nil
        continuation?.resume()
    }
}

final class LibraryDataManager: Sendable {
    static let shared = LibraryDataManager()
    let boundary = HeldContentBoundary()

    func fetchSingleContent(archive: String, table: String, rowId: Int) async -> ControlledContent? {
        await boundary.fetch()
    }

    func getBook(_ ids: [Int]) -> [ControlledBook] { [ControlledBook()] }
}

actor StartBarrier {
    private var waiting: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?
    func enter() async {
        await withCheckedContinuation { continuation in
            waiting = continuation
            arrival?.resume()
            arrival = nil
        }
    }
    func waitUntilEntered() async {
        if waiting != nil { return }
        await withCheckedContinuation { arrival = $0 }
    }
    func release() { waiting?.resume(); waiting = nil }
}

extension String {
    func cleaningLineBreaks() -> String { self }
    func stripSpanTags() -> String { self }
    func convertToArabicDigits(isMultilingual: Bool = false) -> String { self }
    func normalizeArabic() -> String { self }
    func snippetNear(keywords: [String], nearDistance: Int, contextLength: Int) -> String {
        "near[\(nearDistance)]:" + self + ":" + encodedTerms(keywords)
    }
    func snippetAround(keywords: [String], contextLength: Int) -> String {
        "around:" + self + ":" + encodedTerms(keywords)
    }
    func highlightedAttributedText(keywords: [String], nearDistance: Int? = nil) -> NSAttributedString {
        NSAttributedString(string: self)
    }
    private func encodedTerms(_ values: [String]) -> String {
        String(data: try! JSONSerialization.data(withJSONObject: values), encoding: .utf8)!
    }
}

extension NSAttributedString {
    func archivedData() -> Data { Data(string.utf8) }
    static func unarchiveSecure(from data: Data) -> NSAttributedString? {
        String(data: data, encoding: .utf8).map(NSAttributedString.init(string:))
    }
}
