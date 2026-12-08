import Foundation

// Explicit compilation ports for the original caller and navigation completion.
// No Sefaria installer, URLSession, SwiftUI view, catalog, or persistent store is
// substituted as product code. The source-bound methods are emitted separately.
struct CallerBookLocator: Sendable { let workKey: String }
struct BooksData: Sendable { let backendLocator: CallerBookLocator? }

@MainActor
final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var provider: (any OfflineWorkProviding)?
    func offlineWorkProvider() -> (any OfflineWorkProviding)? { provider }
}

@MainActor
final class LibraryOfflineAvailabilityController {
    static let shared = LibraryOfflineAvailabilityController()
    private(set) var refreshCount = 0
    func refresh() async { refreshCount += 1 }
}

// These two generated resource-symbol ports use the original Library.xcstrings
// keys. Localization generation/rendering is outside this caller-level control.
extension LocalizedStringResource {
    enum Library {
        static var downloadBook: LocalizedStringResource { "Download Book" }
        static var beginDownloading: LocalizedStringResource { "beginDownloading" }
    }
}

enum CallerOutcome: String, CaseIterable, Sendable {
    case providerURLCancellation = "provider-url-cancellation"
    case callerURLCancellation = "caller-url-cancellation"
    case bridgedURLCancellation = "bridged-url-cancellation"
    case structuredCancellation = "structured-cancellation"
    case offlineError = "offline-error"
    case foreignDomainSameCode = "foreign-domain-same-code"
    case corruptLibrary = "corrupt-library"
    case success = "success"
    case successAfterCallerCancellation = "success-after-caller-cancellation"
    case errorAfterCallerCancellation = "error-after-caller-cancellation"

    var cancelsCaller: Bool {
        switch self {
        case .callerURLCancellation, .successAfterCallerCancellation,
             .errorAfterCallerCancellation: true
        default: false
        }
    }
    var completesSuccessfully: Bool {
        self == .success || self == .successAfterCallerCancellation
    }
    var expectedMessage: String? {
        switch self {
        case .offlineError, .errorAfterCallerCancellation:
            URLError(.notConnectedToInternet).localizedDescription
        case .foreignDomainSameCode:
            NSError(domain: "HQ.ForeignProvider", code: NSURLErrorCancelled,
                userInfo: [NSLocalizedDescriptionKey: "Foreign failure with code -999"]).localizedDescription
        case .corruptLibrary:
            LibraryBackendError.corruptData("HQ damaged archive").localizedDescription
        default: nil
        }
    }
}

actor ControlledWorkProvider: OfflineWorkProviding {
    let outcome: CallerOutcome
    private var entered = false
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    private(set) var workKeys: Set<String> = []
    private(set) var installCount = 0
    private(set) var callerWasCancelledAtReturn = false
    init(_ outcome: CallerOutcome) { self.outcome = outcome }
    func installedWorkKeys() async -> Set<String> { [] }
    func remove(workKeys: Set<String>) async throws { preconditionFailure("Unexpected removal") }
    func cancelWorkInstall() async { preconditionFailure("Explicit provider cancellation routing is not this control") }
    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiter = $0 }
    }
    func release() {
        precondition(releaseWaiter != nil)
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
    func install(workKeys: Set<String>, progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws {
        installCount += 1
        self.workKeys = workKeys
        progress(OfflineInstallProgress(phase: .downloading, packageID: nil,
            completedBytes: 1, totalBytes: 2))
        // This suspension holds the original caller Task, without translating an
        // error or automatically cancelling the selected outcome.
        await withCheckedContinuation { continuation in
            releaseWaiter = continuation
            entered = true
            enteredWaiter?.resume()
            enteredWaiter = nil
        }
        callerWasCancelledAtReturn = Task.isCancelled
        switch outcome {
        case .providerURLCancellation, .callerURLCancellation:
            throw URLError(.cancelled)
        case .bridgedURLCancellation:
            throw NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled,
                userInfo: [NSLocalizedDescriptionKey: "Cancelled URL request"])
        case .structuredCancellation:
            throw CancellationError()
        case .offlineError, .errorAfterCallerCancellation:
            throw URLError(.notConnectedToInternet)
        case .foreignDomainSameCode:
            throw NSError(domain: "HQ.ForeignProvider", code: NSURLErrorCancelled,
                userInfo: [NSLocalizedDescriptionKey: "Foreign failure with code -999"])
        case .corruptLibrary:
            throw LibraryBackendError.corruptData("HQ damaged archive")
        case .success, .successAfterCallerCancellation:
            return
        }
    }
}
