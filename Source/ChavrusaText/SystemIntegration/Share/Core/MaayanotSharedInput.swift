import Foundation

/// Content explicitly supplied by the host app. Never fetches or reads the host's UI.
struct MaayanotSharedInput: Sendable, Equatable {
    static let maximumTextBytes = 256 * 1024
    static let maximumAttachments = 8

    let text: String
    let title: String?
    let sourceURL: URL?

    var initialQuery: String {
        var candidate = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The reader shares a quotation, an empty line and "— its place". Nothing is found when the place is searched too.
        if let place = candidate.range(of: "\n\n— ", options: .backwards),
           !candidate[place.upperBound...].contains(where: \.isNewline) {
            candidate = String(candidate[..<place.lowerBound])
        }
        return candidate.isEmpty ? (title ?? "") : candidate
    }

    static func validated(text: String, title: String? = nil, url: URL? = nil) throws -> Self {
        guard text.utf8.count <= maximumTextBytes,
              (title?.utf8.count ?? 0) <= 4096 else {
            throw MaayanotShareInputError.tooLarge
        }
        let safeURL = url.flatMap { ["https", "http"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
        return Self(text: text, title: title, sourceURL: safeURL)
    }

    static func javascript(_ values: [String: Any]) throws -> Self? {
        guard let result = values[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any] else {
            return nil
        }
        let text = result["selection"] as? String ?? ""
        let title = result["title"] as? String
        let url = (result["url"] as? String).flatMap(URL.init(string:))
        return try validated(text: text, title: title, url: url)
    }
}

enum MaayanotShareInputError: Error {
    case unsupported
    case tooLarge
}

/// The system may call an item-provider completion after the extension was
/// cancelled. This token resumes once, cancels supported provider Progress,
/// and ignores late callbacks from Safari's legacy property-list interface.
final class MaayanotItemProviderToken<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?
    private var progress: Progress?
    private var finished = false
    private var pending: Result<Value, Error>?

    func install(_ continuation: CheckedContinuation<Value, Error>) {
        lock.lock()
        if let pending {
            lock.unlock()
            continuation.resume(with: pending)
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    func install(_ progress: Progress) {
        lock.lock()
        let cancel = finished
        if !cancel { self.progress = progress }
        lock.unlock()
        if cancel { progress.cancel() }
    }

    func finish(_ result: Result<Value, Error>) {
        complete(result, cancellingProgress: false)
    }

    func cancel() {
        complete(.failure(CancellationError()), cancellingProgress: true)
    }

    private func complete(_ result: Result<Value, Error>, cancellingProgress: Bool) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let continuation = self.continuation
        let progress = cancellingProgress ? self.progress : nil
        self.continuation = nil
        self.progress = nil
        if continuation == nil { pending = result }
        lock.unlock()
        // Capture the installed Progress in the same terminal transition.
        // A concurrent install either belongs to this cancellation or observes
        // finished and cancels itself. Provider callbacks run outside the lock.
        progress?.cancel()
        continuation?.resume(with: result)
    }
}
