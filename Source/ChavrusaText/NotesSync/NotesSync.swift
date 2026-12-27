#if os(iOS)
import Combine
import Foundation
import Observation
import OSLog
import Security

/// The sync of the notes with Maayanot on Linux, as the app sees it. What to send is in NotesSyncEngine.
///
/// The notes use one channel at a time: iCloud, or the iTorah account. With both, a note deleted in one
/// would return from the other.
@MainActor
@Observable
final class NotesSync {
    static let shared = NotesSync()

    /// Where the service is. Without an address the settings show nothing of it.
    nonisolated static let serverURL: URL? = {
        // The checks run a Release build in the simulator. A device never takes an address from outside.
        #if targetEnvironment(simulator)
        if let test = ProcessInfo.processInfo.environment["MAAYANOT_SYNC_SERVER"] { return URL(string: test) }
        #endif
        return URL(string: "https://api.itorah.pp.ua")
    }()

    enum Status: Equatable {
        case idle
        case waiting(code: String)
        case syncing
        case synced(Date)
        case offline
        case failed
        case refused
        case signedOut
    }

    private(set) var status = Status.idle
    /// The page where the learner approves the connection.
    var approvalPage: ApprovalPage?

    struct ApprovalPage: Identifiable {
        let url: URL
        var id: URL { url }
    }

    var isAvailable: Bool { server != nil }
    /// From the moment that the learner turns it on.
    private(set) var isOn: Bool

    private let server: URL?
    private let account: NotesSyncAccount?
    private let transport: NotesSyncTransport
    private var connecting: Task<Void, Never>?
    private var running: Task<Void, Never>?
    /// From the moment that it is turned off, until its last sync has stopped and iCloud has the notes again.
    private var leaving: Task<Void, Never>?
    private var needsAnotherRun = false
    private var delayed: Task<Void, Never>?
    private var changes: AnyCancellable?

    private init() {
        let session = URLSession(configuration: .ephemeral)
        transport = { request in
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        server = Self.serverURL
        account = server.map { [transport] in NotesSyncAccount(server: $0, secrets: NotesSyncKeychain(), transport: transport) }
        isOn = AppConfig.syncsNotesWithITorah
    }

    // MARK: When

    func start() {
        guard isAvailable, changes == nil else { return }
        // The store sends on the writer's thread: a CloudKit worker, or this sync. A closure written here
        // belongs to the main actor and stops the app on any other thread, so these are @Sendable.
        let changed = AnnotationStore.shared.events.map { @Sendable _ in }
        // Notes that wait for a library are tried again when one opens or is replaced.
        let library = Publishers.Merge(NotificationCenter.default.publisher(for: .libraryCatalogDidLoad),
                                       NotificationCenter.default.publisher(for: .otzariaManagedLibraryDidUpdate)).map { @Sendable _ in }
        // What was written on the computer, while the app stays open here.
        let fromTimeToTime = Timer.publish(every: 300, on: .main, in: .common).autoconnect().map { @Sendable _ in }
        changes = Publishers.Merge3(changed, library, fromTimeToTime)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.syncSoon() } }
        sync()
    }

    /// A little after the last change, so a note isn't sent at every color that is tried.
    private func syncSoon() {
        // What comes from the server is an event too.
        guard isOn, running == nil else { needsAnotherRun = running != nil; return }
        delayed?.cancel()
        delayed = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            self?.sync()
        }
    }

    func sync() {
        guard AppConfig.syncsNotesWithITorah, isOn, connecting == nil, let server, let account,
              !MaayanotUserDataEnvironment.isSuspended else { return }
        guard running == nil else { needsAnotherRun = true; return }
        needsAnotherRun = false
        status = .syncing
        let client = NotesSyncClient(server: server, account: account, transport: transport)
        running = Task { [weak self] in
            let result = await Self.run(client)
            guard let self else { return }
            running = nil
            // It was turned off, or another account was connected, while it ran.
            guard let result, isOn, !Task.isCancelled else { return }
            status = result
            if needsAnotherRun, case .synced = result { needsAnotherRun = false; await syncIfWaiting() }
        }
    }

    private func syncIfWaiting() async {
        let isWaiting = await Task.detached {
            let store = NotesSyncAppStore()
            return (try? !store.queue(.upload).isEmpty || !store.queue(.delete).isEmpty) ?? false
        }.value
        if isWaiting { syncSoon() }
    }

    private nonisolated static func run(_ client: NotesSyncClient) async -> Status? {
        let connection = NotesSyncSavedState.connection
        let engine = NotesSyncEngine(server: client, store: NotesSyncAppStore(),
                                     resolver: AnnotationBookResolver(library: .current)) { state in
            if NotesSyncSavedState.connection == connection { NotesSyncSavedState.state = state }
        }
        do {
            try await engine.run(NotesSyncSavedState.state, library: NotesSyncLibrary.key())
            return NotesSyncSavedState.connection == connection ? .synced(.now) : nil
        } catch {
            guard NotesSyncSavedState.connection == connection else { return nil }
            Logger.sync.error("NotesSync: \(String(describing: error), privacy: .public)")
            return status(for: error)
        }
    }

    private nonisolated static func status(for error: any Error) -> Status {
        switch error {
        case NotesSyncError.signedOut: .signedOut
        case NotesSyncError.notesUnavailable, is CancellationError: .idle
        case is URLError: .offline
        case let NotesSyncError.server(code, _) where code == "access_denied" || code == "expired_token": .refused
        default: .failed
        }
    }

    // MARK: On and off

    func turnOn() {
        guard let account, connecting == nil else { return }
        isOn = true
        status = .syncing
        connecting = Task { [weak self] in
            // The end of the last connection signs out, and must not end this one.
            await self?.leaving?.value
            var failure: (any Error)?
            do {
                try Task.checkCancellation()
                let request = try await account.start(name: MaayanotName.appName.text)
                try Task.checkCancellation()
                self?.status = .waiting(code: request.code)
                self?.approvalPage = ApprovalPage(url: request.address)
                try await account.finish(request)
                // It was approved at the moment that it was turned off.
                if Task.isCancelled { await account.signOut() }
                try Task.checkCancellation()
            } catch { failure = error }
            guard let self, !Task.isCancelled else { return }
            connecting = nil
            approvalPage = nil
            if let failure {
                isOn = false
                status = Self.status(for: failure)
                return
            }
            await running?.value
            NotesSyncSavedState.begin()
            AppConfig.syncsNotesWithITorah = true
            sync()
        }
    }

    /// The notes stay here, and return to iCloud if it is used.
    func turnOff() {
        connecting?.cancel()
        connecting = nil
        delayed?.cancel()
        approvalPage = nil
        isOn = false
        status = .idle
        guard AppConfig.syncsNotesWithITorah, leaving == nil else { return }
        running?.cancel()
        leaving = Task { [running, account] in
            // An answer that is on its way changes nothing anymore, and what is being written is finished first.
            // Until then iCloud stays out, or both would write the same notes.
            await running?.value
            let deleted = Array(NotesSyncSavedState.state.deleted)
            AppConfig.syncsNotesWithITorah = false
            NotesSyncSavedState.begin()
            await Task.detached {
                await account?.signOut()
                guard AppConfig.useICloud else { return }
                // iCloud didn't hear of what was done meanwhile. The deletions go first, or their notes would return.
                try? NotesSyncAppStore().queueEverything()
                CloudKitSyncManager.shared.delete(ckRecordIds: deleted, target: .annotation) { _ in
                    CloudKitSyncManager.shared.retryAllPendingOperations()
                    CloudKitSyncManager.shared.resetChangeToken()
                }
            }.value
            leaving = nil
        }
    }
}

/// Which connection it is, and how far it got.
enum NotesSyncSavedState {
    private static let stateKey = "notes_sync_state"
    private static let connectionKey = "notes_sync_connection"

    static var connection: String { UserDefaults.standard.string(forKey: connectionKey) ?? "" }

    static var state: NotesSyncState {
        get {
            UserDefaults.standard.data(forKey: stateKey)
                .flatMap { try? JSONDecoder().decode(NotesSyncState.self, from: $0) } ?? NotesSyncState()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: stateKey) }
    }

    static func begin() {
        UserDefaults.standard.set(UUID().uuidString, forKey: connectionKey)
        UserDefaults.standard.removeObject(forKey: stateKey)
    }
}

/// The notes of the app. Every function fails when they are closed, so an empty answer is never taken for "no notes".
final class NotesSyncAppStore: NotesSyncStore {
    private let repository: AnnotationRepository
    private let store: AnnotationStore

    init(store: AnnotationStore = .shared) {
        self.store = store
        repository = store.repository
    }

    private func pending() throws -> SyncPendingStore {
        guard !MaayanotUserDataEnvironment.isSuspended, repository.db != nil, let pending = repository.syncPendingStore else {
            throw NotesSyncError.notesUnavailable
        }
        return pending
    }

    func annotations(ids: [String]) throws -> [Annotation] {
        guard !ids.isEmpty else { return [] }
        _ = try pending()
        let ids = Set(ids)
        let notes = try repository.loadAllAnnotations().filter { $0.ckRecordId.map(ids.contains) ?? false }
        _ = try pending()
        return notes
    }

    func queue(_ operation: NotesSyncOperation) throws -> [String: Int64] {
        try pending().pendingTimes(operation: operation.rawValue)
    }

    func queueEverything() throws {
        let pending = try pending()
        _ = try repository.backfillCloudKitFieldsIfNeeded()
        let names = try repository.loadAllAnnotations().compactMap(\.ckRecordId)
        try repository.transaction {
            for name in names { try pending.addPendingSync(ckRecordId: name, operation: NotesSyncOperation.upload.rawValue) }
        }
    }

    func removeFromQueue(_ ids: [String], _ operation: NotesSyncOperation) throws {
        try pending().removePendingSync(ckRecordIds: ids, operation: operation.rawValue)
    }

    func apply(saves: [Annotation], deletes: [String]) throws {
        _ = try pending()
        guard store.applyCloudKitChanges(annotationsToSave: saves, recordIdsToDelete: deletes) else {
            throw NotesSyncError.notesUnavailable
        }
    }
}

struct NotesSyncKeychain: NotesSyncSecretStore {
    var service = "notes-sync"

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: (Bundle.main.bundleIdentifier ?? "") + ".\(service)",
         kSecAttrAccount: "iTorah"]
    }

    func load() -> Data? {
        var item: CFTypeRef?
        let request = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    func save(_ data: Data?) throws {
        SecItemDelete(query as CFDictionary)
        guard let data else { return }
        let item = query.merging([kSecValueData: data,
                                  kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

// MARK: - The library file

enum NotesSyncLibrary {
    /// Tells one build of the library from another. Nil when none is open.
    static func key() -> String? {
        try? OtzariaMaayanotBridge.shared.withDatabase { db in
            try db.fetch(query: "SELECT (SELECT COUNT(*) FROM book), (SELECT MAX(id) FROM line)") {
                "\($0.int64(at: 0))-\($0.int64(at: 1))"
            }.first
        } ?? ""
    }
}

extension AnnotationBookResolver.Library {
    typealias Access = @Sendable ((SQLiteDatabase) throws -> Void) throws -> Void

    /// Straight from the file of the library: the catalogue on screen may be of Sefaria.
    static let current = Self { work in try OtzariaMaayanotBridge.shared.withDatabase(work) }

    init(_ access: @escaping Access) {
        self.init(
            title: { id in
                Self.read(access) { db in
                    try db.fetch(query: "SELECT title FROM book WHERE id = ?", parameters: [id]) { $0.string(at: 0) ?? "" }
                }.first
            },
            books: { title in
                Self.read(access) { db in
                    try db.fetch(query: "SELECT id FROM book WHERE title = ? ORDER BY id", parameters: [title]) { $0.int(at: 0) }
                }
            },
            line: { Self.lines(access, "l.bookId = ? AND l.lineIndex = ?", [$0, $1]).first?.text },
            lines: { Self.lines(access, "l.bookId = ?", [$0]) }
        )
    }

    private static func read<Row>(_ access: @escaping Access, _ work: (SQLiteDatabase) throws -> [Row]) -> [Row] {
        var rows: [Row] = []
        try? access { rows = try work($0) }
        return rows
    }

    private static func lines(_ access: @escaping Access, _ condition: String, _ parameters: [Any]) -> [(index: Int, text: String)] {
        read(access) { db in
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)
            let content = OtzariaLineContentCompatibility.projection(capabilities: capabilities)
            return try db.fetch(query: """
                SELECT l.id, l.lineIndex, \(content.expression) FROM line l \(content.join)
                WHERE \(condition) ORDER BY l.lineIndex
                """, parameters: parameters) { row in
                    (index: row.int(at: 1), text: try decoder.decode(row: row, at: 2).otsariaPlainText)
                }
        }
    }
}
#endif
