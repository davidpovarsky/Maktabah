import Foundation
import Combine
import Synchronization

// These declarations and owner methods are inserted verbatim from the pinned originals.
struct OtzariaSearchArtifactProgress: Equatable, Sendable {
    enum Stage: Equatable, Sendable { case downloading, verifying, extracting, installing, ready }
    let stage: Stage
    let completedBytes: Int64
    let totalBytes: Int64
}

enum OtzariaSearchArtifactError: LocalizedError, Equatable, Sendable {
    case unavailable
    case operationInProgress
    case malformedManifest(String)
    case incompatible(String)
    case missingPart(String)
    case invalidPartPath(String)
    case insufficientStorage(required: Int64, available: Int64)
    case downloadFailed(String)
    case sizeMismatch(asset: String, expected: Int64, actual: Int64)
    case digestMismatch(asset: String)
    case extractionFailed(String)
    case validationFailed(String)
    case activationFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return NSLocalizedString("חבילת חיפוש Otzaria תואמת אינה זמינה כעת.", comment: "")
        case .operationInProgress:
            return NSLocalizedString("התקנת אינדקס חיפוש כבר מתבצעת. המתן לסיומה או בטל אותה.", comment: "")
        case .malformedManifest:
            return NSLocalizedString("חבילת חיפוש Otzaria לא תקינה.", comment: "")
        case .incompatible:
            return NSLocalizedString("חבילת חיפוש Otzaria אינה תואמת לספרייה זו.", comment: "")
        case .missingPart(let name):
            return String(format: NSLocalizedString("חלק חסר בחבילת החיפוש: %@.", comment: ""), name)
        case .invalidPartPath(let path):
            return String(format: NSLocalizedString("חבילת החיפוש מכילה נתיב לא בטוח: %@.", comment: ""), path)
        case .insufficientStorage(let required, let available):
            return String(format: NSLocalizedString("אין מספיק מקום פנוי להתקנת אינדקס חיפוש — נדרש %@, זמין %@.", comment: ""), Self.format(required), Self.format(available))
        case .downloadFailed(let detail):
            return String(format: NSLocalizedString("הורדת חבילת החיפוש נכשלה: %@.", comment: ""), detail)
        case .sizeMismatch(let asset, _, _):
            return String(format: NSLocalizedString("גודל שגוי בחלק שהורד: %@.", comment: ""), asset)
        case .digestMismatch(let asset):
            return String(format: NSLocalizedString("אימות SHA-256 נכשל עבור: %@.", comment: ""), asset)
        case .extractionFailed(let detail):
            return String(format: NSLocalizedString("לא ניתן לחלץ את חבילת החיפוש: %@.", comment: ""), detail)
        case .validationFailed(let detail):
            return String(format: NSLocalizedString("אינדקס החיפוש שהותקן אינו תקין: %@.", comment: ""), detail)
        case .activationFailed(let detail):
            return String(format: NSLocalizedString("לא ניתן להפעיל את אינדקס החיפוש באופן בטוח: %@.", comment: ""), detail)
        case .cancelled:
            return NSLocalizedString("הורדת חבילת החיפוש בוטלה. ניתן לחדש מאוחר יותר.", comment: "")
        }
    }

    var failureReason: String? {
        switch self {
        case .malformedManifest(let detail): return detail
        case .incompatible(let detail): return detail
        case .downloadFailed(let detail): return detail
        case .extractionFailed(let detail): return detail
        case .validationFailed(let detail): return detail
        case .activationFailed(let detail): return detail
        default: return nil
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .unavailable, .incompatible:
            return NSLocalizedString("נסה לעדכן את האפליקציה לגרסה האחרונה.", comment: "")
        case .insufficientStorage:
            return NSLocalizedString("פנה מקום במכשיר ונסה שוב.", comment: "")
        case .downloadFailed, .sizeMismatch, .digestMismatch:
            return NSLocalizedString("בדוק את חיבור הרשת ונסה שוב.", comment: "")
        case .extractionFailed, .validationFailed, .activationFailed:
            return NSLocalizedString("נסה להוריד מחדש. אם הבעיה נמשכת, פנה לתמיכה.", comment: "")
        case .invalidPartPath:
            return NSLocalizedString("חבילה זו עלולה להיות פגומה. נסה להוריד מחדש.", comment: "")
        case .malformedManifest:
            return NSLocalizedString("חבילה זו אינה תקינה. נסה לעדכן את האפליקציה.", comment: "")
        case .cancelled, .missingPart, .operationInProgress:
            return nil
        }
    }

    private static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct OtzariaIndexFingerprint: Codable, Equatable, Sendable {
    let databasePath: String
    let fileSize: UInt64
    let modificationTime: TimeInterval
}

enum OtzariaSearchIndexStatus: Equatable, Sendable {
    case unavailable
    case notBuilt
    case checkingPackage
    case packageAvailable(downloadBytes: Int64, requiredBytes: Int64, availableBytes: Int64)
    case updateAvailable(downloadBytes: Int64, artifactIdentity: String)
    case repairRequired(String)
    case incompatible(String)
    case downloadingPackage(completedBytes: Int64, totalBytes: Int64)
    case installingPackage(completedBytes: Int64, totalBytes: Int64)
    case packageUnavailable(String)
    case ready(documentCount: UInt64)
    case rebuildRequired(String)
    case building(processedBooks: Int, totalBooks: Int, processedLines: Int)
    case paused(processedBooks: Int, totalBooks: Int)
    case finalizing
    case failed(String)

    var label: String {
        switch self {
        case .unavailable: return "לא נבחר מסד אוצריא"
        case .notBuilt: return "האינדקס עדיין לא נבנה"
        case .checkingPackage: return "בודק זמינות חבילת חיפוש…"
        case .packageAvailable(let download, let required, let available):
            return "חבילת חיפוש זמינה · הורדה \(Self.bytes(download)) · נדרש \(Self.bytes(required)) · פנוי \(Self.bytes(available))"
        case .updateAvailable(let download, _):
            return "קיים עדכון לאינדקס · הורדה \(Self.bytes(download))"
        case .repairRequired(let reason): return "נדרש תיקון לאינדקס: \(reason)"
        case .incompatible(let reason): return "האינדקס אינו תואם: \(reason)"
        case .downloadingPackage(let completed, let total):
            return "מוריד חבילת חיפוש \(Self.bytes(completed))/\(Self.bytes(total))"
        case .installingPackage(let completed, let total):
            return "מתקין חבילת חיפוש \(Self.bytes(completed))/\(Self.bytes(total))"
        case .packageUnavailable(let reason): return "חבילת חיפוש תואמת אינה זמינה: \(reason)"
        case .ready(let count): return "האינדקס מוכן (\(count) מסמכים)"
        case .rebuildRequired(let reason): return "נדרשת בנייה מחדש: \(reason)"
        case .building(let books, let total, let lines): return "מאנדקס \(books)/\(total) ספרים · \(lines) שורות"
        case .paused(let books, let total): return "האינדוקס הופסק — ניתן להמשיך מ־\(books)/\(total)"
        case .finalizing: return "מסיים ומאמת את האינדקס…"
        case .failed(let message): return "שגיאת אינדוקס: \(message)"
        }
    }

    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}

enum OtzariaSearchError: Error, LocalizedError {
    case databaseNotSelected
    case engineNotAvailable
    case engineInitializationFailed(code: String, message: String)
    case invalidEngineResponse(String)
    case indexingCancelled
    case insufficientStorage(requiredBytes: UInt64, availableBytes: UInt64)

    var errorDescription: String? {
        switch self {
        case .databaseNotSelected: return "לא נבחר seforim.db של אוצריא."
        case .engineNotAvailable: return "מנוע החיפוש של אוצריא אינו זמין בסביבה זו."
        case .engineInitializationFailed(let code, let message):
            return "אתחול מנוע החיפוש של אוצריא נכשל (\(code)): \(message)"
        case .invalidEngineResponse(let message): return message
        case .insufficientStorage(let required, let available):
            return "Insufficient storage for the Otzaria index build (required \(required) bytes, available \(available) bytes)."
        case .indexingCancelled: return "האינדוקס בוטל; האינדקס החלקי נמחק."
        }
    }
}

struct OtzariaSearchIndexProgress: Equatable, Sendable {
    let processedBooks: Int
    let totalBooks: Int
    let processedLines: Int
}

final class FixtureBookmarkObservation: @unchecked Sendable {
    private let value = Mutex<UUID?>(nil)
    func observedSelectionRevision() -> UUID? { value.withLock { $0 } }
}

final class OtzariaDatabaseAccessController: @unchecked Sendable {
    static let shared = OtzariaDatabaseAccessController()
    enum Source: Equatable, Sendable {
        case externalBookmark
        case managedInternal
    }
    struct SelectionObservation: Equatable, Sendable {
        let url: URL?
        let source: Source?
        let revision: UInt64
        var sharedSelectionRevision: UUID? = nil
    }
    private let selectionLock = NSLock()
    private var selectedURL: URL?
    private var selectedSource: Source?
    private var selectionRevision: UInt64 = 0
    private var selectedBookmarkRevision: UUID?
    private let bookmarkStore = FixtureBookmarkObservation()
    var currentURL: URL? { selectionObservation().url }
    var source: Source? { selectionObservation().source }
    func selectionObservation() -> SelectionObservation {
        let sharedRevision = bookmarkStore.observedSelectionRevision()
        selectionLock.lock(); defer { selectionLock.unlock() }
        let isCurrent = selectedBookmarkRevision == sharedRevision
        return .init(url: isCurrent ? selectedURL : nil, source: isCurrent ? selectedSource : nil,
                     revision: selectionRevision, sharedSelectionRevision: sharedRevision)
    }
    private func publishSelection(url: URL?, source: Source?) {
        let sharedRevision = bookmarkStore.observedSelectionRevision()
        selectionLock.lock(); defer { selectionLock.unlock() }
        selectedBookmarkRevision = sharedRevision
        selectedURL = url
        selectedSource = source
        selectionRevision &+= 1
    }
    // Boundary: the real picker/restore validates files and persists bookmarks
    // before this original publication. This fixture never claims that admission.
    func fixtureSelect(_ url: URL?, source: Source? = .managedInternal) {
        publishSelection(url: url, source: url == nil ? nil : source)
    }
}

final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let accessController = OtzariaDatabaseAccessController.shared
    var databasePath: String? { accessController.currentURL?.path }
    var databaseURL: URL? { accessController.currentURL }
}

enum OtzariaDataProfileRegistry {
    static let productionID = "production"
    // The production registry is process-fixed; no mutable-profile case is invented.
    static var activeProfileID: String { productionID }
}

final class OtzariaSearchIndexManager: @unchecked Sendable {
    static let shared = OtzariaSearchIndexManager()
    func currentFingerprint(databasePath: String) throws -> OtzariaIndexFingerprint {
        let url = URL(fileURLWithPath: databasePath)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return OtzariaIndexFingerprint(
            databasePath: databasePath,
            fileSize: UInt64(values.fileSize ?? 0),
            modificationTime: values.contentModificationDate?.timeIntervalSince1970 ?? 0
        )
    }
}

final class OtzariaTantivySearchRepository: @unchecked Sendable {
    static let shared = OtzariaTantivySearchRepository()
    private let observations = Mutex<[String]>([])
    // Boundary only: record the original invalidation call without creating an engine.
    func invalidate(databasePath: String) { observations.withLock { $0.append(databasePath) } }
    func fixtureReset() { observations.withLock { $0.removeAll() } }
    func fixturePaths() -> [String] { observations.withLock { $0 } }
}

actor OtzariaSearchArtifactService {
    static let shared = OtzariaSearchArtifactService()
    typealias ProgressHandler = @Sendable (OtzariaSearchArtifactProgress) -> Void
    private var installTask: Task<UInt64, Error>?
    private var isRemovingIndex = false
    func install(
        databasePath: String,
        progress: @escaping ProgressHandler
    ) async throws -> UInt64 {
        guard installTask == nil, !isRemovingIndex else { throw OtzariaSearchArtifactError.operationInProgress }
        try Task.checkCancellation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let fingerprint = try OtzariaSearchIndexManager.shared.currentFingerprint(databasePath: databasePath)
        let validateContext: @Sendable () throws -> Void = {
            try Task.checkCancellation()
            guard profile == OtzariaDataProfileRegistry.activeProfileID,
                  try OtzariaSearchIndexManager.shared.currentFingerprint(databasePath: databasePath) == fingerprint else {
                throw OtzariaSearchArtifactError.incompatible("active database/profile changed during installation")
            }
        }
        let task = Task {
            try await self.performInstall(databasePath: databasePath,
                validateContext: validateContext, progress: progress)
        }
        installTask = task
        defer { installTask = nil }
        return try await withTaskCancellationHandler(
            operation: { try await task.value },
            onCancel: { task.cancel() }
        )
    }
    func cancel() async {
        installTask?.cancel()
    }

    enum Outcome: Sendable {
        case success(UInt64)
        case failure(OtzariaSearchArtifactError)
    }
    struct Plan: Sendable {
        let hold: Bool
        let outcome: Outcome
        init(hold: Bool = false, outcome: Outcome = .success(42)) {
            self.hold = hold; self.outcome = outcome
        }
    }
    struct Facts: Codable, Sendable {
        let ownerActive: Bool
        let calls: Int
        let held: Bool
        let paths: [String]
        let cancellationObserved: Bool
    }
    private var plans: [Plan] = []
    private var calls = 0
    private var entered: Set<Int> = []
    private var enteredWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
    private var callbacks: [Int: ProgressHandler] = [:]
    private var paths: [String] = []
    private var cancellationObserved = false

    func fixturePrepare(_ next: [Plan]) {
        precondition(installTask == nil && pending.isEmpty, "Prior original service owner is not closed")
        plans = next; calls = 0; entered = []; enteredWaiters = [:]
        callbacks = [:]; paths = []; cancellationObserved = false
    }
    func fixtureEntered(_ index: Int = 0) async {
        if entered.contains(index) { return }
        await withCheckedContinuation { enteredWaiters[index, default: []].append($0) }
    }
    func fixtureRelease(_ index: Int = 0) {
        guard let continuation = pending.removeValue(forKey: index) else {
            preconditionFailure("No owned performInstall boundary to release")
        }
        continuation.resume()
    }
    func fixtureEmit(_ value: OtzariaSearchArtifactProgress, index: Int = 0) {
        guard let callback = callbacks[index] else { preconditionFailure("No original callback was acquired") }
        callback(value)
    }
    func fixtureFacts() -> Facts {
        .init(ownerActive: installTask != nil, calls: calls, held: !pending.isEmpty,
              paths: paths, cancellationObserved: cancellationObserved)
    }

    // Declared boundary for download/extraction/activation. The complete original
    // public install owner, cancellation handler, fingerprint and task/defer run.
    // Success represents a completed original physical operation; no file is
    // claimed installed by this test, and only tiny owned fingerprint files exist.
    private func performInstall(databasePath: String,
                                validateContext: @escaping @Sendable () throws -> Void,
                                progress: @escaping ProgressHandler) async throws -> UInt64 {
        try validateContext()
        let index = calls; calls += 1
        precondition(index < plans.count, "Unexpected physical-operation boundary")
        let plan = plans[index]
        paths.append(databasePath)
        callbacks[index] = progress
        if plan.hold {
            await withCheckedContinuation { continuation in
                pending[index] = continuation
                entered.insert(index)
                for waiter in enteredWaiters.removeValue(forKey: index) ?? [] { waiter.resume() }
            }
        } else {
            entered.insert(index)
            for waiter in enteredWaiters.removeValue(forKey: index) ?? [] { waiter.resume() }
        }
        cancellationObserved = Task.isCancelled
        try validateContext()
        switch plan.outcome {
        case .success(let count): return count
        case .failure(let error): throw error
        }
    }
}

@MainActor final class FixturePageLedger {
    private(set) var invalidations: [UInt64] = []
    func invalidate(generation: UInt64) { invalidations.append(generation) }
}

@MainActor
final class OtzariaTextSearchViewModel: ObservableObject, @unchecked Sendable {
    @Published var isIndexing = false
    @Published var isInstallingArtifact = false
    @Published var status: OtzariaSearchIndexStatus = .unavailable
    @Published var errorMessage: String?
    @Published var indexStatusDetail: String?
    private let repository = OtzariaTantivySearchRepository.shared
    private let artifactService = OtzariaSearchArtifactService.shared
    private let indexingService = OtzariaSearchIndexingService.shared
    private var currentTask: Task<Void, Never>?
    private var searchGeneration: Int = 0
    private var statusGeneration = 0
    private var indexTask: Task<Bool, Never>?
    private var indexOperationID: UUID?
    let originalPageLedger = FixturePageLedger()
    var isReady: Bool {
        if case .ready = status { return true }
        return false
    }
    func invalidateSourceReadiness() {
        originalPageLedger.invalidate(generation: UInt64(searchGeneration))
        statusGeneration += 1
        status = .unavailable
        indexStatusDetail = nil
    }
    private struct IndexOperation: Sendable {
        let id: UUID
        let statusGeneration: Int
        let searchGeneration: Int
        let selection: OtzariaDatabaseAccessController.SelectionObservation
        let profileID: String
        let databasePath: String

        func matchesSource() -> Bool {
            selection == OtzariaDatabaseAccessController.shared.selectionObservation()
                && profileID == OtzariaDataProfileRegistry.activeProfileID
                && databasePath == OtzariaMaktabahBridge.shared.databasePath
        }
    }

    private func beginIndexOperation(path: String) -> IndexOperation {
        let operation = IndexOperation(
            id: UUID(), statusGeneration: statusGeneration,
            searchGeneration: searchGeneration,
            selection: OtzariaDatabaseAccessController.shared.selectionObservation(),
            profileID: OtzariaDataProfileRegistry.activeProfileID, databasePath: path
        )
        indexOperationID = operation.id
        return operation
    }

    private func acceptsIndexPublication(_ operation: IndexOperation) -> Bool {
        indexOperationID == operation.id
            && statusGeneration == operation.statusGeneration
            && searchGeneration == operation.searchGeneration
            && operation.matchesSource()
    }

    private func finishIndexOperation(_ operation: IndexOperation) {
        // A superseded owner cannot clear the replacement's task or busy flags.
        guard indexOperationID == operation.id else { return }
        indexOperationID = nil
        indexTask = nil
        isInstallingArtifact = false
        isIndexing = false
        // Source invalidation revokes publication, but the same owner must still
        // release its flags even when the status generation has advanced.
        if statusGeneration == operation.statusGeneration && !operation.matchesSource() {
            invalidateSourceReadiness()
            errorMessage = nil
        }
    }

    func rebuildIndex() {
        statusGeneration += 1
        if OtzariaDatabaseAccessController.shared.source == .managedInternal {
            installPrebuiltIndex()
            return
        }
        OtzariaIndexFileLogger.clearLog()
        currentTask?.cancel()
        indexTask?.cancel()
        guard let path = OtzariaMaktabahBridge.shared.databasePath else {
            status = .unavailable
            return
        }

        let operation = beginIndexOperation(path: path)
        isInstallingArtifact = false
        isIndexing = true
        status = .building(processedBooks: 0, totalBooks: 0, processedLines: 0)
        errorMessage = nil
        indexStatusDetail = nil

        indexTask = Task { [indexingService] in
            defer { self.finishIndexOperation(operation) }
            do {
                let count = try await indexingService.rebuildIndex(databasePath: path) { progress in
                    Task { @MainActor in
                        guard self.acceptsIndexPublication(operation),
                              self.indexTask?.isCancelled == false else { return }
                        self.status = progress.totalBooks > 0 && progress.processedBooks >= progress.totalBooks
                            ? .finalizing
                            : .building(
                                processedBooks: progress.processedBooks,
                                totalBooks: progress.totalBooks,
                                processedLines: progress.processedLines
                            )
                    }
                }
                try Task.checkCancellation()
                guard self.acceptsIndexPublication(operation) else { return false }
                self.status = .ready(documentCount: count)
                self.indexStatusDetail = self.buildInfoDetail()
                return true
            } catch is CancellationError {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.finishPaused(path: path)
            } catch OtzariaSearchError.indexingCancelled {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.finishPaused(path: path)
            } catch {
                guard self.acceptsIndexPublication(operation) else { return false }
                OtzariaIndexFileLogger.logError("indexing failed", error: error)
                self.errorMessage = error.localizedDescription
                self.status = .failed(error.localizedDescription)
            }
            return false
        }
    }

    func cancelIndexing() {
        indexTask?.cancel()
        if isInstallingArtifact { return }
        indexStatusDetail = "עוצר לאחר rollback לנקודת ה־checkpoint המחויבת האחרונה…"
    }

    private func installPrebuiltIndex() {
        statusGeneration += 1
        currentTask?.cancel()
        indexTask?.cancel()
        guard let path = OtzariaMaktabahBridge.shared.databasePath else {
            status = .unavailable
            return
        }
        let operation = beginIndexOperation(path: path)
        isInstallingArtifact = true
        isIndexing = true
        errorMessage = nil
        indexTask = Task { [artifactService, repository] in
            defer { self.finishIndexOperation(operation) }
            do {
                let count = try await artifactService.install(databasePath: path) { progress in
                    Task { @MainActor in
                        guard self.acceptsIndexPublication(operation),
                              self.indexTask?.isCancelled == false else { return }
                        switch progress.stage {
                        case .downloading, .verifying:
                            self.status = .downloadingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .extracting, .installing:
                            self.status = .installingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .ready:
                            break
                        }
                    }
                }
                repository.invalidate(databasePath: path)
                try Task.checkCancellation()
                guard self.acceptsIndexPublication(operation) else { return false }
                self.status = .ready(documentCount: count)
                self.indexStatusDetail = self.buildInfoDetail()
                return true
            } catch {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.errorMessage = error.localizedDescription
                self.status = .failed(error.localizedDescription)
                return false
            }
        }
    }

    private func finishPaused(path: String) {
        errorMessage = OtzariaSearchError.indexingCancelled.localizedDescription
        setPausedStatus(path: path)
    }

    private func setPausedStatus(path: String) {
        let manager = OtzariaSearchIndexManager.shared
        if let checkpoint = manager.checkpoint(indexURL: manager.buildingIndexURL(for: path)) {
            status = .paused(processedBooks: checkpoint.committedBooks, totalBooks: max(checkpoint.totalBooks, 1))
        } else {
            status = .notBuilt
        }
        indexStatusDetail = "הבנייה החלקית לא נמחקה. ניתן להמשיך מן ה־checkpoint האחרון."
    }

    @discardableResult
    func installManagedArtifactAndWait() async -> Bool {
        guard !isInstallingArtifact, !isIndexing else { return false }
        statusGeneration += 1
        guard !isReady else { return true }
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard let path = OtzariaMaktabahBridge.shared.databasePath,
              path == selection.url?.path else {
            status = .unavailable
            return false
        }
        let operation = beginIndexOperation(path: path)
        isInstallingArtifact = true
        isIndexing = true
        errorMessage = nil
        let cancelledBeforeStart = Task.isCancelled
        let task = Task { [artifactService, repository] in
            defer { self.finishIndexOperation(operation) }
            do {
                if cancelledBeforeStart { throw CancellationError() }
                let count = try await artifactService.install(databasePath: path) { progress in
                    Task { @MainActor in
                        guard self.acceptsIndexPublication(operation),
                              self.indexTask?.isCancelled == false else { return }
                        switch progress.stage {
                        case .downloading, .verifying:
                            self.status = .downloadingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .extracting, .installing:
                            self.status = .installingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .ready: break
                        }
                    }
                }
                repository.invalidate(databasePath: path)
                try Task.checkCancellation()
                guard self.acceptsIndexPublication(operation) else { return false }
                self.status = .ready(documentCount: count)
                self.indexStatusDetail = self.buildInfoDetail()
                return true
            } catch {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.errorMessage = error.localizedDescription
                self.status = .failed(error.localizedDescription)
                return false
            }
        }
        indexTask = task
        return await withTaskCancellationHandler(
            operation: { await task.value },
            onCancel: { task.cancel() }
        )
    }

    // Original buildInfoDetail reaches the native engine. This declared
    // presentation boundary is not included in this owner/publication acceptance.
    private func buildInfoDetail() -> String? { "owned-build-info-boundary" }

    struct Snapshot: Equatable {
        let status: OtzariaSearchIndexStatus
        let isIndexing: Bool
        let isInstalling: Bool
        let error: String?
        let detail: String?
        let generation: Int
        var json: [String: Any] {
            ["status": String(reflecting: status), "isIndexing": isIndexing,
             "isInstalling": isInstalling, "error": error.map { $0 as Any } ?? NSNull(),
             "detail": detail.map { $0 as Any } ?? NSNull(), "generation": generation]
        }
    }
    func fixtureSnapshot() -> Snapshot {
        .init(status: status, isIndexing: isIndexing, isInstalling: isInstallingArtifact,
              error: errorMessage, detail: indexStatusDetail, generation: statusGeneration)
    }
}


import Foundation
import Combine
import Synchronization

// Explicit boundary: no SQLite, Rust indexer, package transport or native UI is
// exercised by this file. The generated VM declarations and artifact service
// ownership wrapper are complete verbatim product excerpts.
actor OtzariaSearchIndexingService {
    static let shared = OtzariaSearchIndexingService()
    struct Plan: Sendable {
        let failure: Bool
        init(failure: Bool = false) { self.failure = failure }
    }
    struct Facts: Sendable {
        let active: Bool
        let calls: Int
        let held: Bool
        let cancellationObserved: Bool
    }
    private var active = false
    private var plans: [Plan] = []
    private var calls = 0
    private var entered: Set<Int> = []
    private var enteredWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
    private var callbacks: [Int: @Sendable (OtzariaSearchIndexProgress) -> Void] = [:]
    private var cancellationObserved = false

    func fixturePrepare(_ values: [Plan]) {
        precondition(!active && pending.isEmpty)
        plans = values; calls = 0; entered = []; enteredWaiters = [:]
        callbacks = [:]; cancellationObserved = false
    }
    func fixtureEntered(_ index: Int = 0) async {
        if entered.contains(index) { return }
        await withCheckedContinuation { enteredWaiters[index, default: []].append($0) }
    }
    func fixtureRelease(_ index: Int = 0) {
        guard let value = pending.removeValue(forKey: index) else {
            preconditionFailure("No owned index boundary to release")
        }
        value.resume()
    }
    func fixtureEmit(_ progress: OtzariaSearchIndexProgress, index: Int = 0) {
        guard let callback = callbacks[index] else { preconditionFailure("No original callback") }
        callback(progress)
    }
    func fixtureFacts() -> Facts {
        .init(active: active, calls: calls, held: !pending.isEmpty,
              cancellationObserved: cancellationObserved)
    }
    func rebuildIndex(databasePath: String,
                      progress: @escaping @Sendable (OtzariaSearchIndexProgress) -> Void) async throws -> UInt64 {
        guard !active else {
            throw OtzariaSearchError.invalidEngineResponse("An Otzaria index build is already running")
        }
        active = true
        defer { active = false }
        let index = calls; calls += 1
        precondition(index < plans.count, "Unexpected index boundary dispatch")
        let plan = plans[index]
        callbacks[index] = progress
        await withCheckedContinuation { continuation in
            pending[index] = continuation
            entered.insert(index)
            for waiter in enteredWaiters.removeValue(forKey: index) ?? [] { waiter.resume() }
        }
        cancellationObserved = Task.isCancelled
        try Task.checkCancellation()
        if plan.failure {
            throw OtzariaSearchError.invalidEngineResponse("owned-index-boundary-error")
        }
        return 73
    }
}

enum OtzariaIndexFileLogger {
    static func clearLog() {}
    static func logError(_ message: String, error: Error) {}
}

struct FixtureIndexCheckpoint {
    let committedBooks: Int
    let totalBooks: Int
}
extension OtzariaSearchIndexManager {
    // Explicit checkpoint presentation boundary, not disk/checkpoint acceptance.
    func buildingIndexURL(for path: String) -> URL {
        URL(fileURLWithPath: path).appendingPathExtension("owned-building")
    }
    func checkpoint(indexURL: URL) -> FixtureIndexCheckpoint? {
        .init(committedBooks: 2, totalBooks: 5)
    }
}

actor FixtureSearchLatch {
    private var pending: CheckedContinuation<Void, Never>?
    private var entering: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        await withCheckedContinuation { continuation in
            pending = continuation
            for waiter in entering { waiter.resume() }
            entering = []
        }
    }
    func entered() async {
        if pending != nil { return }
        await withCheckedContinuation { entering.append($0) }
    }
    func release() {
        precondition(pending != nil)
        pending?.resume()
        pending = nil
    }
}

// Appended in the same generated file as the verbatim VM. These observers
// capture original owned task handles; they do not replace product terminals.
extension OtzariaTextSearchViewModel {
    func fixtureIndexCompletion() -> Task<Void, Never>? {
        guard let task = indexTask else { return nil }
        return Task { _ = await task.value }
    }
    func fixtureSearchHandoff(_ task: Task<Void, Never>) {
        // Boundary for the real search() generation/slot handoff. This test does
        // not claim to run an engine query, result mapping or pagination.
        searchGeneration += 1
        currentTask = task
    }
    func fixtureHasSearchTask() -> Bool { currentTask != nil }
}
