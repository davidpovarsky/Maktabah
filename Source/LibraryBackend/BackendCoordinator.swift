#if canImport(Combine)
import Combine
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

extension Notification.Name {
    static let activeLibraryBackendDidChange = Notification.Name("activeLibraryBackendDidChange")
    static let libraryBackendDataDidReload = Notification.Name("libraryBackendDataDidReload")
    /// The catalogue of the active source is in memory, with its titles.
    static let libraryCatalogDidLoad = Notification.Name("libraryCatalogDidLoad")
    static let libraryBackendConfigurationRequested = Notification.Name("libraryBackendConfigurationRequested")
}

/// Strongly-typed immutable payload representing a validated, pre-staged backend transition.
struct PreparedBackendTransition: Sendable, Equatable {
    let transitionToken: UInt64
    let outgoingBackend: BackendID
    let incomingBackend: BackendID
    let outgoingSnapshotData: Data?
    let incomingSnapshotData: Data?
    let isCleanDestination: Bool
    let stagedTabs: [StagedTabSession]
    let targetActiveTabId: UUID?
    let targetModeRaw: String?
    let createdAt: Date

    struct StagedTabSession: Sendable, Equatable {
        let id: UUID
        let bookId: Int
        let bookTitle: String
        let backendLocator: String?
        let contentId: Int?
        let locator: TextLocator?
        let page: Int?
        let part: Int?
        let scrollPosition: CGPoint?
        let selectedRange: NSRange?
        let expandedNodeIDs: [Int]?
        let sidebarScrollPosition: CGPoint?
        let isSidebarCollapsed: Bool?
        let searchText: String?
        let searchModeRaw: Int?
        let nearDistance: Int?
        let highlightTerms: [String]?
        let studyLayout: LibraryStudyLayoutPreferences?
        let selectedTextVersion: LibraryTextVersionSelection?
        let selectedTOCStructure: ReaderTOCStructureSelection?
        let retainedBook: (any AnyObject & Sendable)?
        /// `retainedBook` is a stand-in unless this is `.found`.
        let bookStanding: SavedBookStanding

        init(
            id: UUID,
            bookId: Int,
            bookTitle: String,
            backendLocator: String?,
            contentId: Int? = nil,
            locator: TextLocator? = nil,
            page: Int? = nil,
            part: Int? = nil,
            scrollPosition: CGPoint? = nil,
            selectedRange: NSRange? = nil,
            expandedNodeIDs: [Int]? = nil,
            sidebarScrollPosition: CGPoint? = nil,
            isSidebarCollapsed: Bool? = nil,
            searchText: String? = nil,
            searchModeRaw: Int? = nil,
            nearDistance: Int? = nil,
            highlightTerms: [String]? = nil,
            studyLayout: LibraryStudyLayoutPreferences? = nil,
            selectedTextVersion: LibraryTextVersionSelection? = nil,
            selectedTOCStructure: ReaderTOCStructureSelection? = nil,
            retainedBook: (any AnyObject & Sendable)? = nil,
            bookStanding: SavedBookStanding = .found
        ) {
            self.id = id
            self.bookId = bookId
            self.bookTitle = bookTitle
            self.backendLocator = backendLocator
            self.contentId = contentId
            self.locator = locator
            self.page = page
            self.part = part
            self.scrollPosition = scrollPosition
            self.selectedRange = selectedRange
            self.expandedNodeIDs = expandedNodeIDs
            self.sidebarScrollPosition = sidebarScrollPosition
            self.isSidebarCollapsed = isSidebarCollapsed
            self.searchText = searchText
            self.searchModeRaw = searchModeRaw
            self.nearDistance = nearDistance
            self.highlightTerms = highlightTerms
            self.studyLayout = studyLayout
            self.selectedTextVersion = selectedTextVersion
            self.selectedTOCStructure = selectedTOCStructure
            self.retainedBook = retainedBook
            self.bookStanding = bookStanding
        }

        static func == (lhs: StagedTabSession, rhs: StagedTabSession) -> Bool {
            lhs.id == rhs.id &&
            lhs.bookId == rhs.bookId &&
            lhs.bookTitle == rhs.bookTitle &&
            lhs.backendLocator == rhs.backendLocator &&
            lhs.contentId == rhs.contentId &&
            lhs.locator == rhs.locator &&
            lhs.page == rhs.page &&
            lhs.part == rhs.part &&
            lhs.scrollPosition == rhs.scrollPosition &&
            lhs.selectedRange == rhs.selectedRange &&
            lhs.expandedNodeIDs == rhs.expandedNodeIDs &&
            lhs.sidebarScrollPosition == rhs.sidebarScrollPosition &&
            lhs.isSidebarCollapsed == rhs.isSidebarCollapsed &&
            lhs.searchText == rhs.searchText &&
            lhs.searchModeRaw == rhs.searchModeRaw &&
            lhs.nearDistance == rhs.nearDistance &&
            lhs.highlightTerms == rhs.highlightTerms &&
            lhs.studyLayout == rhs.studyLayout &&
            lhs.selectedTextVersion == rhs.selectedTextVersion &&
            lhs.selectedTOCStructure == rhs.selectedTOCStructure &&
            lhs.retainedBook === rhs.retainedBook &&
            lhs.bookStanding == rhs.bookStanding
        }
    }

    init(
        transitionToken: UInt64,
        outgoingBackend: BackendID,
        incomingBackend: BackendID,
        outgoingSnapshotData: Data?,
        incomingSnapshotData: Data?,
        isCleanDestination: Bool,
        stagedTabs: [StagedTabSession],
        targetActiveTabId: UUID?,
        targetModeRaw: String? = nil,
        createdAt: Date = Date()
    ) {
        self.transitionToken = transitionToken
        self.outgoingBackend = outgoingBackend
        self.incomingBackend = incomingBackend
        self.outgoingSnapshotData = outgoingSnapshotData
        self.incomingSnapshotData = incomingSnapshotData
        self.isCleanDestination = isCleanDestination
        self.stagedTabs = stagedTabs
        self.targetActiveTabId = targetActiveTabId
        self.targetModeRaw = targetModeRaw
        self.createdAt = createdAt
    }
}

/// What a library can say about a book named in a saved session or study group.
enum SavedBookStanding: Equatable, Sendable {
    case found
    /// Nobody can tell yet: the index is loading, partial or unreadable, or the book is there under another number.
    case unconfirmed
    case missing

    /// The books a library lists, and whether that list is known to be whole.
    struct Index: Equatable, Sendable {
        let workKeys: Set<String>
        let isComplete: Bool
    }

    /// For a book that did not resolve. Only a whole index may call it missing: offline the index holds the
    /// downloaded books alone, and every other open book would be reported as gone.
    static func ofUnresolved(workKey: String?, index: Index?, isOnDevice: Bool = false) -> SavedBookStanding {
        guard let index, index.isComplete, !index.workKeys.isEmpty,
              let workKey, !workKey.isEmpty, !isOnDevice, !index.workKeys.contains(workKey) else { return .unconfirmed }
        return .missing
    }
}

enum BackendTransitionError: Error, Equatable, LocalizedError {
    case staleRequest
    case invalidTargetBackend(String)
    case capabilityUnavailable(BackendID)
    case outgoingPersistFailed(String)
    case missingTargetCatalog(BackendID)
    case unresolvableBook(bookId: Int, title: String, locator: String?)
    case foreignBackendLocator(locator: String, expectedBackend: BackendID)
    case corruptedSessionSnapshot(String)
    case transitionSuperseded

    var errorDescription: String? {
        switch self {
        case .staleRequest:
            return "The transition request is stale or was superseded."
        case .invalidTargetBackend(let id):
            return "Target backend '\(id)' is not a valid canonical backend."
        case .capabilityUnavailable(let id):
            return "Capability unavailable for backend '\(id.rawValue)'."
        case .outgoingPersistFailed(let msg):
            return "Failed to persist outgoing session: \(msg)"
        case .missingTargetCatalog(let id):
            return "Target catalog unavailable for backend '\(id.rawValue)'."
        case .unresolvableBook(let id, let title, let loc):
            return "Book id=\(id) title='\(title)' locator='\(loc ?? "nil")' cannot be resolved in target catalog."
        case .foreignBackendLocator(let loc, let exp):
            return "Locator '\(loc)' belongs to foreign backend; expected '\(exp.rawValue)'."
        case .corruptedSessionSnapshot(let msg):
            return "Corrupted session snapshot: \(msg)"
        case .transitionSuperseded:
            return "Transition was superseded by a newer request."
        }
    }
}

/// Lifecycle participant in the single-authority backend switch orchestration.
@MainActor
protocol BackendSwitchParticipant: AnyObject, Sendable {
    /// Phase 1 (Sync): Preflight validation and staging under CURRENT backend.
    /// Captures outgoing snapshot, validates target backend/locator/book against target catalog,
    /// and pre-stages incoming state in memory without destroying current tabs.
    /// Throws if any validation or snapshot operation fails.
    func prepareTransition(from currentBackend: BackendID, to targetBackend: BackendID, token: UInt64) throws -> PreparedBackendTransition?

    /// Phase 1 (Async): Async variant of prepareTransition for catalog loading / async preflight.
    func prepareTransitionAsync(from currentBackend: BackendID, to targetBackend: BackendID, token: UInt64) async throws -> PreparedBackendTransition?

    /// Phase 2: Non-throwing publication after coordinator state commits.
    /// Installs pre-staged incoming tabs and updates UI controls.
    func publishTransition(to targetBackend: BackendID, transition: PreparedBackendTransition?)

    /// Phase 3: Finalization after notifications are posted.
    func completeTransition(to targetBackend: BackendID)

    /// Abort: Discards staged state. Current tabs and UI remain intact.
    func abortTransition(from currentBackend: BackendID, to targetBackend: BackendID, error: Error)
}

extension BackendSwitchParticipant {
    func prepareTransition(from currentBackend: BackendID, to targetBackend: BackendID, token: UInt64) throws -> PreparedBackendTransition? {
        nil
    }

    func prepareTransitionAsync(from currentBackend: BackendID, to targetBackend: BackendID, token: UInt64) async throws -> PreparedBackendTransition? {
        try prepareTransition(from: currentBackend, to: targetBackend, token: token)
    }

    func completeTransition(to targetBackend: BackendID) {}
    func abortTransition(from currentBackend: BackendID, to targetBackend: BackendID, error: Error) {}
}

/// Optional persistence boundary for hosts that keep per-backend tab files.
/// Neutral catalog/tool builds do not depend on the app's session adapter.
protocol BackendSnapshotStaging: Sendable {
    @MainActor func withSnapshotRollback(_ operation: () async throws -> Void) async throws
    @MainActor func withSynchronousSnapshotRollback(_ operation: () throws -> Void) throws
    func flushStagedSnapshots() throws
}

final class WeakSwitchParticipant: @unchecked Sendable {
    weak var value: (any BackendSwitchParticipant)?
    init(_ value: any BackendSwitchParticipant) {
        self.value = value
    }
}

@MainActor
final class BackendCoordinator {
    enum StartupResolution: Equatable {
        case chooseSource
        case configureOtzaria
        case ready(BackendID)
    }

    enum TransitionPhase: Equatable {
        case idle
        case preparing(from: BackendID, to: BackendID, token: UInt64)
        case failed(error: String)
    }

    static let shared = BackendCoordinator()
    nonisolated static let selectionDefaultsKey = "activeLibraryBackend.v1"

    #if canImport(Combine)
    @Published private(set) var activeBackendID: BackendID
    @Published private(set) var pendingBackendID: BackendID?
    @Published private(set) var generation: UInt64 = 0
    @Published private(set) var transitionPhase: TransitionPhase = .idle
    @Published private(set) var lastTransitionErrorMessage: String? = nil
    #else
    private(set) var activeBackendID: BackendID
    private(set) var pendingBackendID: BackendID?
    private(set) var generation: UInt64 = 0
    private(set) var transitionPhase: TransitionPhase = .idle
    private(set) var lastTransitionErrorMessage: String? = nil
    #endif

    var isTransitioning: Bool {
        if case .preparing = transitionPhase {
            return true
        }
        return false
    }

    private(set) var activeTransitionToken: UInt64 = 0
    private var switchParticipants: [WeakSwitchParticipant] = []

    struct ResourceWitness: Equatable, Sendable {
        let databaseGeneration: UInt64
        let searchRevision: UInt64
        let profileID: String
        let databasePath: String?
        let searchFingerprint: Data?
        let databaseSelectionRevision: UInt64?

        init(databaseGeneration: UInt64, searchRevision: UInt64, profileID: String,
             databasePath: String?, searchFingerprint: Data?, databaseSelectionRevision: UInt64? = nil) {
            self.databaseGeneration = databaseGeneration; self.searchRevision = searchRevision
            self.profileID = profileID; self.databasePath = databasePath
            self.searchFingerprint = searchFingerprint
            self.databaseSelectionRevision = databaseSelectionRevision
        }
    }

    private var resourceWitnesses: [BackendID: ResourceWitness] = [:]

    /// The canonical backend generation also invalidates captured work when
    /// resources change within the SAME selected backend. No selection, defaults,
    /// tabs or user data are changed by this observation.
    func observeResourceWitness(_ witness: ResourceWitness, for backend: BackendID) {
        guard backend == activeBackendID else { return }
        let previous = resourceWitnesses.updateValue(witness, forKey: backend)
        guard let previous, previous != witness else { return }
        inFlightCancellations.values.forEach { $0() }
        inFlightCancellations.removeAll()
        generation &+= 1
    }

    private var registrations: [BackendID: LibraryBackendRegistration] = [:]
    private var inFlightCancellations: [UUID: @Sendable () -> Void] = [:]
    private let defaults: UserDefaults
    private let sessionSnapshots: (any BackendSnapshotStaging)?
    private var activeSessionSnapshots: (any BackendSnapshotStaging)? {
        #if canImport(UIKit) && !MAKTABAH_EXTENSION
        sessionSnapshots ?? BackendNavigationAdapter.shared
        #else
        sessionSnapshots
        #endif
    }

    /// An explicit initial backend creates a service-local authority without
    /// reading launch overrides, persisting a selection, or publishing a switch.
    /// Foreground callers retain their original defaults-based behavior.
    init(defaults: UserDefaults = .standard, sessionSnapshots: (any BackendSnapshotStaging)? = nil,
         initialBackend: BackendID? = nil) {
        self.defaults = defaults
        self.sessionSnapshots = sessionSnapshots
        let args = ProcessInfo.processInfo.arguments
        let argBackend: BackendID? = {
            if initialBackend == nil, let idx = args.firstIndex(where: { $0 == "-smokeBackend" || $0 == "-preferredBackend" }),
               idx + 1 < args.count {
                return BackendID(rawValue: args[idx + 1])
            }
            return nil
        }()
        let committed = initialBackend ?? argBackend ?? defaults.string(forKey: Self.selectionDefaultsKey)
            .flatMap(BackendID.init(rawValue:))
        let initial = committed ?? .otzaria
        activeBackendID = initial
        pendingBackendID = nil
        if let argBackend {
            defaults.set(argBackend.rawValue, forKey: Self.selectionDefaultsKey)
        }
    }

    var committedBackendID: BackendID? {
        defaults.string(forKey: Self.selectionDefaultsKey).flatMap(BackendID.init(rawValue:))
    }

    var activeCapabilities: BackendCapabilities {
        registrations[activeBackendID]?.capabilities ?? []
    }

    var capabilities: BackendCapabilities {
        activeCapabilities
    }

    var usesNativeMaayanotDataPath: Bool {
        registrations[activeBackendID]?.usesNativeMaayanotDataPath ?? true
    }

    var activeSourceDescription: String {
        registrations[activeBackendID]?.sourceDescription ?? activeBackendID.displayName
    }

    /// Keeps a same-backend resource replacement exclusive across windows.
    /// Existing selections, saved sessions and user annotations are untouched.
    /// Both boundaries invalidate asynchronous readers of the previous resource.
    func withExclusiveResourceUpdate<Result>(
        for backend: BackendID,
        operation: @MainActor () async throws -> Result
    ) async throws -> Result {
        guard backend == activeBackendID, !isTransitioning else {
            throw BackendTransitionError.transitionSuperseded
        }
        activeTransitionToken &+= 1
        let token = activeTransitionToken
        transitionPhase = .preparing(from: backend, to: backend, token: token)
        inFlightCancellations.values.forEach { $0() }
        inFlightCancellations.removeAll()
        generation &+= 1
        defer {
            inFlightCancellations.values.forEach { $0() }
            inFlightCancellations.removeAll()
            generation &+= 1
            resourceWitnesses.removeValue(forKey: backend)
            transitionPhase = .idle
        }
        return try await operation()
    }

    func register(_ registration: LibraryBackendRegistration) {
        registrations[registration.id] = registration
    }

    func beginConfiguration(of backendID: BackendID) {
        pendingBackendID = backendID
    }

    func cancelConfiguration() {
        pendingBackendID = nil
    }

    func resolveStartup(hasValidOtzariaInstallation: Bool) -> StartupResolution {
        switch committedBackendID {
        case .sefaria:
            return .ready(.sefaria)
        case .sefariaEmbedded:
            return .ready(.sefariaEmbedded)
        case .otzaria:
            return hasValidOtzariaInstallation ? .ready(.otzaria) : .configureOtzaria
        case nil:
            guard hasValidOtzariaInstallation else { return .chooseSource }
            commit(.otzaria)
            return .ready(.otzaria)
        }
    }

    func addSwitchParticipant(_ participant: any BackendSwitchParticipant) {
        switchParticipants.removeAll(where: { $0.value == nil })
        if !switchParticipants.contains(where: { $0.value === participant }) {
            switchParticipants.append(WeakSwitchParticipant(participant))
        }
    }

    func removeSwitchParticipant(_ participant: any BackendSwitchParticipant) {
        switchParticipants.removeAll(where: { $0.value === participant || $0.value == nil })
    }

    /// Two-phase fail-closed transition to targetBackend.
    /// Preflights and stages before modifying defaults, generation, activeBackendID, or posting notifications.
    @discardableResult
    func commit(_ backendID: BackendID) -> Bool {
        lastTransitionErrorMessage = nil
        do {
            try performTwoPhaseSwitch(to: backendID)
            lastTransitionErrorMessage = nil
            return true
        } catch {
            lastTransitionErrorMessage = error.localizedDescription
            return false
        }
    }

    /// Throwing variant for callers that require explicit error reporting.
    func commitChecked(_ backendID: BackendID) throws {
        try performTwoPhaseSwitch(to: backendID)
    }

    /// Async variants for preflight with catalog resolution or async loading.
    @discardableResult
    func commitAsync(_ backendID: BackendID) async -> Bool {
        lastTransitionErrorMessage = nil
        do {
            try await commitCheckedAsync(backendID)
            lastTransitionErrorMessage = nil
            return true
        } catch {
            lastTransitionErrorMessage = error.localizedDescription
            return false
        }
    }

    func commitCheckedAsync(_ backendID: BackendID,
                            beforeCommit: () throws -> Void = {},
                            publish: () -> Void = {}) async throws {
        guard !isTransitioning else { throw BackendTransitionError.transitionSuperseded }
        let expectedGeneration = generation
        let expectedBackend = activeBackendID
        func commit() async throws {
            guard generation == expectedGeneration, activeBackendID == expectedBackend else {
                throw BackendTransitionError.transitionSuperseded
            }
            if let snapshots = activeSessionSnapshots {
                try await snapshots.withSnapshotRollback {
                    try await performTwoPhaseSwitchAsync(to: backendID, beforeCommit: beforeCommit, publish: publish)
                }
            } else {
                try await performTwoPhaseSwitchAsync(to: backendID, beforeCommit: beforeCommit, publish: publish)
            }
        }
        #if canImport(UIKit) && !MAKTABAH_EXTENSION
        let resolver = ChavrusaTextTargetBackendBookResolver.shared
        if backendID != .otzaria, !resolver.hasPreparedCatalog(for: backendID) {
            try await resolver.withTargetCatalog(in: backendID) { try await commit() }
            return
        }
        #endif
        try await commit()
    }

    /// Commits an already prepared original workspace selection without an
    /// actor suspension between Core authorization and the original effect.
    /// This cannot select another backend or enter participant preparation.
    func commitPreparedSameBackend(_ backendID: BackendID, expectedGeneration: UInt64,
                                   validate: () throws -> Void,
                                   beforeCommit: () throws -> Void,
                                   publish: () -> Void,
                                   willClearPending: () -> Void,
                                   didClearPending: () -> Void) throws {
        func validateCurrentSource() throws {
            try Task.checkCancellation()
            guard !isTransitioning, pendingBackendID == nil, activeBackendID == backendID,
                  committedBackendID == backendID, generation == expectedGeneration else {
                throw BackendTransitionError.transitionSuperseded
            }
            try validate()
        }
        try validateCurrentSource()
        func commit() throws {
            try performCommittedBackendPublication(beforeCommit: {
                // The original flush can invoke synchronous source callbacks.
                // Revalidate before the first persistent workspace mutation.
                try validateCurrentSource()
                try beforeCommit()
            }, publish: publish, willClearPending: willClearPending, didClearPending: didClearPending)
        }
        if let snapshots = activeSessionSnapshots {
            try snapshots.withSynchronousSnapshotRollback(commit)
        } else {
            try commit()
        }
    }

    /// The original same-backend terminal operation, shared by both checked
    /// callers. Its rollback owner must enclose this whole synchronous body.
    private func performCommittedBackendPublication(beforeCommit: () throws -> Void,
                                                    publish: () -> Void,
                                                    willClearPending: () -> Void = {},
                                                    didClearPending: () -> Void = {}) throws {
        try Task.checkCancellation()
        try activeSessionSnapshots?.flushStagedSnapshots()
        try beforeCommit()
        publish()
        willClearPending()
        pendingBackendID = nil
        didClearPending()
    }

    /// Compatibility entry point for callers whose selection is immediately usable.
    func select(_ backendID: BackendID) {
        commit(backendID)
    }

    private func commitSelection(from currentBackend: BackendID, to targetBackend: BackendID) {
        pendingBackendID = nil
        defaults.set(targetBackend.rawValue, forKey: Self.selectionDefaultsKey)
        inFlightCancellations.values.forEach { $0() }
        inFlightCancellations.removeAll()
        // Capture retiring work before publication. A blanket cleanup can cancel the new library's first RPC.
        if currentBackend != targetBackend {
            registrations[currentBackend]?.invalidateTransientState()
            registrations[targetBackend]?.willActivate()
        }
        generation &+= 1
        activeBackendID = targetBackend
        transitionPhase = .idle
    }

    private func performTwoPhaseSwitch(to targetBackend: BackendID) throws {
        guard !isTransitioning else {
            throw BackendTransitionError.transitionSuperseded
        }
        let wasCommitted = committedBackendID == targetBackend
        guard !wasCommitted || targetBackend != activeBackendID else {
            pendingBackendID = nil
            return
        }

        // Validate target backend canonicality
        guard targetBackend == .otzaria || targetBackend == .sefaria || targetBackend == .sefariaEmbedded else {
            throw BackendTransitionError.invalidTargetBackend(targetBackend.rawValue)
        }

        // Validate registration if backends are registered
        if !registrations.isEmpty && registrations[targetBackend] == nil {
            throw BackendTransitionError.capabilityUnavailable(targetBackend)
        }

        let currentBackend = activeBackendID
        activeTransitionToken &+= 1
        let thisToken = activeTransitionToken
        transitionPhase = .preparing(from: currentBackend, to: targetBackend, token: thisToken)

        // Clean up dead participants
        switchParticipants.removeAll(where: { $0.value == nil })
        let activeParticipants = switchParticipants.compactMap { $0.value }

        // PHASE 1: PREPARE (Preflight and stage while currentBackend is STILL ACTIVE)
        var preparedTransitions: [ObjectIdentifier: PreparedBackendTransition?] = [:]
        do {
            for participant in activeParticipants {
                let transition = try participant.prepareTransition(from: currentBackend, to: targetBackend, token: thisToken)
                preparedTransitions[ObjectIdentifier(participant)] = transition
            }
        } catch {
            for participant in activeParticipants {
                participant.abortTransition(from: currentBackend, to: targetBackend, error: error)
            }
            transitionPhase = .failed(error: error.localizedDescription)
            // FAIL-CLOSED: defaults, activeBackendID, generation, cancellations remain UNTOUCHED!
            throw error
        }

        // Check if transition was superseded while preparing
        guard thisToken == activeTransitionToken else {
            let staleError = BackendTransitionError.transitionSuperseded
            for participant in activeParticipants {
                participant.abortTransition(from: currentBackend, to: targetBackend, error: staleError)
            }
            transitionPhase = .failed(error: staleError.localizedDescription)
            throw staleError
        }

        // PHASE 2: ATOMIC COORDINATOR COMMIT
        commitSelection(from: currentBackend, to: targetBackend)

        // PHASE 3: NON-THROWING PARTICIPANT PUBLICATION (New activeBackendID is active)
        for participant in activeParticipants {
            let transition = preparedTransitions[ObjectIdentifier(participant)] ?? nil
            participant.publishTransition(to: targetBackend, transition: transition)
        }

        // PHASE 4: POST NOTIFICATION (Exactly once, after state & UI publication agree)
        NotificationCenter.default.post(name: .activeLibraryBackendDidChange, object: targetBackend)

        // PHASE 5: COMPLETE
        for participant in activeParticipants {
            participant.completeTransition(to: targetBackend)
        }
    }

    private func performTwoPhaseSwitchAsync(to targetBackend: BackendID,
                                          beforeCommit: () throws -> Void = {},
                                          publish: () -> Void = {}) async throws {
        guard !isTransitioning else {
            throw BackendTransitionError.transitionSuperseded
        }
        let wasCommitted = committedBackendID == targetBackend
        guard !wasCommitted || targetBackend != activeBackendID else {
            try performCommittedBackendPublication(beforeCommit: beforeCommit, publish: publish)
            return
        }

        // Validate target backend canonicality
        guard targetBackend == .otzaria || targetBackend == .sefaria || targetBackend == .sefariaEmbedded else {
            throw BackendTransitionError.invalidTargetBackend(targetBackend.rawValue)
        }

        // Validate registration if backends are registered
        if !registrations.isEmpty && registrations[targetBackend] == nil {
            throw BackendTransitionError.capabilityUnavailable(targetBackend)
        }

        let currentBackend = activeBackendID
        activeTransitionToken &+= 1
        let thisToken = activeTransitionToken
        transitionPhase = .preparing(from: currentBackend, to: targetBackend, token: thisToken)

        // Clean up dead participants
        switchParticipants.removeAll(where: { $0.value == nil })
        let activeParticipants = switchParticipants.compactMap { $0.value }

        // PHASE 1: ASYNC PREPARE (Preflight and stage while currentBackend is STILL ACTIVE)
        var preparedTransitions: [ObjectIdentifier: PreparedBackendTransition?] = [:]
        do {
            for participant in activeParticipants {
                let transition = try await participant.prepareTransitionAsync(from: currentBackend, to: targetBackend, token: thisToken)
                preparedTransitions[ObjectIdentifier(participant)] = transition
            }
            try Task.checkCancellation()
            guard thisToken == activeTransitionToken else { throw BackendTransitionError.transitionSuperseded }
            // Last throwing step. Persistent group selection must succeed before
            // backend/defaults/session publication; failures abort all participants.
            try activeSessionSnapshots?.flushStagedSnapshots()
            try beforeCommit()
        } catch {
            for participant in activeParticipants {
                participant.abortTransition(from: currentBackend, to: targetBackend, error: error)
            }
            transitionPhase = .failed(error: error.localizedDescription)
            // FAIL-CLOSED: defaults, activeBackendID, generation, cancellations remain UNTOUCHED!
            throw error
        }

        // Check if transition was superseded while preparing
        guard thisToken == activeTransitionToken else {
            let staleError = BackendTransitionError.transitionSuperseded
            for participant in activeParticipants {
                participant.abortTransition(from: currentBackend, to: targetBackend, error: staleError)
            }
            transitionPhase = .failed(error: staleError.localizedDescription)
            throw staleError
        }

        // PHASE 2: ATOMIC COORDINATOR COMMIT
        commitSelection(from: currentBackend, to: targetBackend)

        // PHASE 3: NON-THROWING PARTICIPANT PUBLICATION (New activeBackendID is active)
        for participant in activeParticipants {
            let transition = preparedTransitions[ObjectIdentifier(participant)] ?? nil
            participant.publishTransition(to: targetBackend, transition: transition)
        }

        publish()

        // PHASE 4: POST NOTIFICATION (Exactly once, after state & UI publication agree)
        NotificationCenter.default.post(name: .activeLibraryBackendDidChange, object: targetBackend)

        // PHASE 5: COMPLETE
        for participant in activeParticipants {
            participant.completeTransition(to: targetBackend)
        }
    }

    func catalog(for backend: BackendID, forceRefresh: Bool = false) async throws -> [LibraryCatalogNode] {
        guard let provider = registrations[backend]?.catalog else {
            throw BackendTransitionError.missingTargetCatalog(backend)
        }
        let nodes = try await provider.catalog(forceRefresh: forceRefresh)
        try Task.checkCancellation()
        return nodes
    }

    /// The catalogue together with its mark of completeness, which `catalog(for:)` drops. A provider without
    /// a mark of its own answers with its whole list or throws.
    func catalogSnapshot(for backend: BackendID) async throws -> LibraryCatalogSnapshot {
        guard let provider = registrations[backend]?.catalog as? any LibraryCatalogSnapshotProviding else {
            return .init(nodes: try await catalog(for: backend), origin: .sourceCatalog)
        }
        let snapshot = try await provider.catalogSnapshot(forceRefresh: false)
        try Task.checkCancellation()
        return snapshot
    }

    func catalog(forceRefresh: Bool = false) async throws -> [LibraryCatalogNode] {
        guard let provider = registrations[activeBackendID]?.catalog else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.catalog(forceRefresh: forceRefresh) }
    }

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        guard locator.backend == activeBackendID else { throw LibraryBackendError.staleRequest }
        guard let provider = registrations[activeBackendID]?.text else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.section(at: locator) }
    }

    func section(
        at locator: TextLocator, version: LibraryTextVersionSelection
    ) async throws -> LibraryTextSection {
        guard locator.backend == activeBackendID else { throw LibraryBackendError.staleRequest }
        guard let provider = registrations[activeBackendID]?.text as? any LibraryVersionedTextProviding else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.section(at: locator, version: version) }
    }

    func normalize(_ input: String) async throws -> TextLocator {
        guard let provider = registrations[activeBackendID]?.navigation else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.normalizedLocator(for: input) }
    }

    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        guard work.locator.backend == activeBackendID,
              let provider = registrations[activeBackendID]?.navigation else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.tableOfContents(for: work) }
    }

    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        guard work.locator.backend == activeBackendID,
              let provider = registrations[activeBackendID]?.navigation else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.navigationStructures(for: work) }
    }

    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        guard let provider = registrations[activeBackendID]?.navigation else {
            return []
        }
        return try await perform { try await provider.navigationItems(for: work) }
    }

    func firstReadingUnit(for work: LibraryWork) async throws -> TextLocator {
        guard let provider = registrations[activeBackendID]?.navigation else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.firstReadingUnit(for: work) }
    }

    func workMetadata(for workKey: String) async throws -> LibraryWorkMetadata? {
        guard let provider = registrations[activeBackendID]?.workMetadata else {
            return nil
        }
        return try await perform { try await provider.workMetadata(for: workKey) }
    }

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        guard let provider = registrations[activeBackendID]?.search else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.search(request) }
    }

    #if os(iOS)
    /// This is the already registered original Otzaria mapper. The supplied
    /// prepared query is used only by the caller holding its live Core scope.
    func searchPreparedOtzaria(
        _ request: LibrarySearchRequest,
        pageSearch: @escaping @Sendable (String, OtzariaSearchRequest) async throws -> OtzariaSearchPage
    ) async throws -> LibrarySearchPage {
        guard activeBackendID == .otzaria,
              let provider = registrations[activeBackendID]?.search as? OtzariaGenericBackendAdapter else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.search(request, pageSearch: pageSearch) }
    }
    #endif

    func authors() async throws -> [LibraryAuthor] {
        guard let provider = registrations[activeBackendID]?.authors else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.authors() }
    }

    func versions(for workKey: String) async throws -> [TextVersionMetadata] {
        guard let provider = registrations[activeBackendID]?.metadata else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.versions(for: workKey) }
    }

    func related(to locator: TextLocator) async throws -> [TextLocator] {
        guard locator.backend == activeBackendID,
              let provider = registrations[activeBackendID]?.metadata else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.related(to: locator) }
    }

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        guard locator.backend == activeBackendID,
              let provider = registrations[activeBackendID]?.relationships else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.links(for: locator) }
    }

    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        guard locator.backend == activeBackendID,
              let provider = registrations[activeBackendID]?.relationships else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform { try await provider.topics(for: locator) }
    }

    /// The same registered engines serve all study layouts. Batch-aware
    /// providers retain database ranges; other providers use their real refs.
    func studyGraph(for section: LibraryTextSection) async throws -> LibraryStudyGraph {
        guard section.locator.backend == activeBackendID,
              let provider = registrations[activeBackendID]?.relationships else {
            throw LibraryBackendError.capabilityUnavailable
        }
        return try await perform {
            try Task.checkCancellation()
            if let batch = provider as? any LibraryStudyRelationshipsProviding {
                return try await batch.studyGraph(for: section)
            }
            let sources = try await provider.links(for: section.locator)
            try Task.checkCancellation()
            return LibraryStudyGraphMapper.graph(for: section, sources: sources)
        }
    }

    func studyText(for link: LibraryStudyLink, version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment] {
        guard link.source.locator.backend == activeBackendID,
              let registration = registrations[activeBackendID],
              let text = registration.text else { throw LibraryBackendError.capabilityUnavailable }
        return try await perform {
            try Task.checkCancellation()
            if let precise = registration.relationships as? any LibraryStudyTextProviding {
                return try await precise.studyText(for: link, version: version)
            }
            let section: LibraryTextSection
            if let version {
                guard let provider = text as? any LibraryVersionedTextProviding else {
                    throw LibraryBackendError.capabilityUnavailable
                }
                section = try await provider.section(at: link.source.locator, version: version)
            } else {
                section = try await text.section(at: link.source.locator)
            }
            try Task.checkCancellation()
            return LibraryStudyGraphMapper.targetSegments(in: section, for: link)
        }
    }

    /// Texts of one batch, by link. A link without an entry was not answered by
    /// this read; an empty entry means that the source has no text for it.
    func studyTexts(for batch: LibraryStudyTextBatch) async throws -> [String: [LibraryTextSegment]] {
        guard let first = batch.links.first else { return [:] }
        guard batch.links.allSatisfy({ $0.source.locator.backend == activeBackendID }),
              let registration = registrations[activeBackendID],
              let text = registration.text else { throw LibraryBackendError.capabilityUnavailable }
        return try await perform {
            try Task.checkCancellation()
            if let precise = registration.relationships as? any LibraryStudyTextProviding {
                return try await precise.studyTexts(for: batch.links)
            }
            let section = try await text.section(at: batch.scope ?? first.source.locator)
            try Task.checkCancellation()
            let texts = LibraryStudyGraphMapper.texts(in: section, for: batch.links)
            // Only the whole passage proves that a comment has no text.
            return section.locator == batch.scope ? texts : texts.filter { !$0.value.isEmpty }
        }
    }

    func offlineProvider() -> (any OfflineLibraryProviding)? {
        registrations[activeBackendID]?.offline
    }

    func offlineWorkProvider() -> (any OfflineWorkProviding)? {
        registrations[activeBackendID]?.offlineWorks
    }

    private func validate(_ requestGeneration: UInt64) throws {
        try Task.checkCancellation()
        guard requestGeneration == generation else { throw LibraryBackendError.staleRequest }
    }

    private func perform<T: Sendable>(
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let requestGeneration = generation
        let id = UUID()
        let task = Task<T, Error> { try await operation() }
        inFlightCancellations[id] = { task.cancel() }
        defer { inFlightCancellations.removeValue(forKey: id) }
        let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        try validate(requestGeneration)
        return result
    }
}

#if canImport(Combine)
extension BackendCoordinator: ObservableObject {}
#endif

extension BackendCoordinator {
    func credits(for workKey: String) async throws -> [LibraryTextCredit] {
        if activeBackendID == .otzaria {
            let metadata = try await workMetadata(for: workKey)
            let source = metadata?.factualFields.first { $0.key == "source" }?.value
            var credits: [LibraryTextCredit] = [.otzaria(sourceName: source)]
            if let title = metadata?.title, let key = MishnahEditionPolicy.otzariaWork(title),
               let bundled = MishnahEditionPolicy.metadata(for: key) {
                credits.insert(bundled.credit, at: 0)
            }
            return credits
        }
        let bundled = MishnahEditionPolicy.metadata(for: workKey)?.credit
        var result: [LibraryTextCredit]
        do { result = try await versions(for: workKey).map(\.credit) }
        catch LibraryBackendError.unavailableOffline {
            guard let bundled else { throw LibraryBackendError.unavailableOffline }
            return [bundled]
        }
        if let bundled, !result.contains(where: { $0.title == bundled.title && $0.language == bundled.language }) {
            result.insert(bundled, at: 0)
        }
        return result.isEmpty ? [.init(role: .source, publisher: "Sefaria")] : result
    }

    func credits(for section: LibraryTextSection, mode: LibraryReaderTextMode = .both) async throws -> [LibraryTextCredit] {
        guard section.locator.backend == activeBackendID else { throw LibraryBackendError.staleRequest }
        guard activeBackendID == .otzaria else { return section.credits(mode: mode) }
        let metadata = try await workMetadata(for: section.locator.workKey)
        let source = metadata?.factualFields.first { $0.key == "source" }?.value
        return section.credits(mode: mode, otzaria: .otzaria(sourceName: source))
    }

    #if (os(iOS) || os(macOS)) && !MAKTABAH_EXTENSION
    func credits(on reader: ReaderViewModel) async throws -> [LibraryTextCredit] {
        guard let page = reader.displayedCreditPage else { return [] }
        if page.section.locator.backend == .sefaria, let model = reader.backendRenderModel {
            guard activeBackendID == .sefaria else { throw LibraryBackendError.staleRequest }
            return page.section.credits(mode: page.mode, rendered: model)
        }
        let result = try await credits(for: page.section, mode: page.mode)
        guard let current = reader.displayedCreditPage, current.section == page.section,
              current.mode == page.mode else { throw LibraryBackendError.staleRequest }
        return result
    }
    #endif
}
