import Foundation
import Observation
import Synchronization

// Synchronous legacy query ports. Gates order the ORIGINAL detached tasks;
// they implement no production navigation, request ownership or publisher.
final class LegacyReadGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var entered = false
    private var released = false
    private var completed = false
    private var waiter: CheckedContinuation<Void, Never>?
    let result: BookContent?
    init(_ result: BookContent?) { self.result = result }
    func read() -> BookContent? {
        condition.lock()
        entered = true
        let pending = waiter; waiter = nil
        condition.unlock()
        pending?.resume()
        condition.lock()
        while !released { condition.wait() }
        completed = true
        condition.unlock()
        return result
    }
    private func register(_ continuation: CheckedContinuation<Void, Never>) {
        condition.lock()
        let ready = entered
        if !ready { precondition(waiter == nil); waiter = continuation }
        condition.unlock()
        if ready { continuation.resume() }
    }
    func waitForEntry() async { await withCheckedContinuation { register($0) } }
    func release() { condition.lock(); released = true; condition.broadcast(); condition.unlock() }
    var pending: Bool { condition.lock(); defer { condition.unlock() }; return entered && !completed }
}
final class LegacyDatabasePort: @unchecked Sendable {}
final class BookConnection: @unchecked Sendable {
    struct State: Sendable {
        var queries: [String: [LegacyReadGate]] = [:]
        var allGates: [LegacyReadGate] = []
        var direct: BookContent?
        var next: BookContent?
        var previous: BookContent?
    }
    let state = Mutex(State())
    var db: LegacyDatabasePort? = LegacyDatabasePort()
    var currentArchiveId = 0
    func connect(archive: Int) throws { currentArchiveId = archive }
    func enqueue(part: Int, page: Int, gate: LegacyReadGate) {
        state.withLock { $0.queries["\(part):\(page)", default: []].append(gate); $0.allGates.append(gate) }
    }
    func getContent(bkid: String, part: Int, page: Int) -> BookContent? {
        let gate = state.withLock { s -> LegacyReadGate in
            let key = "\(part):\(page)"
            precondition(!(s.queries[key] ?? []).isEmpty, "Unconfigured original query")
            return s.queries[key]!.removeFirst()
        }
        return gate.read()
    }
    func getMinPagesInPart(bkid: String, part: Int) -> Int { 1 }
    func getTotalParts(bkid: String) -> Int { fatalError("Unqualified limits query") }
    func getPagesInPart(bkid: String, part: Int) -> Int { fatalError("Unqualified limits query") }
    func getContent(bkid: String, contentId: Int, quran: Bool = false) -> BookContent? { state.withLock { $0.direct } }
    func getFirstContent(bkid: String) -> BookContent? { fatalError("Unqualified initial DB row") }
    func getNextPage(from book: BooksData, contentId: Int) -> BookContent? { state.withLock { $0.next } }
    func getPrevPage(from book: BooksData, contentId: Int) -> BookContent? { state.withLock { $0.previous } }
}
@MainActor enum OtzariaBookConnectionAdapter { static var isEnabled = false }

@main @MainActor struct ReaderLegacyJumpOwnershipControls {
    struct Check: Codable {
        let group: String; let name: String; let actual: Bool; let expected: Bool; let passed: Bool
    }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let outstandingLegacyReads: Int
        let originalTasksCreated: Int
        let originalTasksJoined: Int
        let registryQuiescent: Bool
        let defaultsEmptyAfterCleanup: Bool
        let qualification: String
    }
    enum SetupError: Error { case failed(String) }
    enum Jump: String, CaseIterable { case page, part }
    static var checks: [Check] = []
    static var setupErrors: [String] = []
    static var readers: [ReaderViewModel] = []
    static var connections: [BookConnection] = []
    static var allTasks: [Task<Void, Never>] = []
    static var joined = 0
    static func check(_ group: String, _ name: String, _ actual: Bool, expected: Bool = true) {
        checks.append(.init(group: group, name: name, actual: actual, expected: expected, passed: actual == expected))
    }
    static func content(_ id: Int) -> BookContent { .init(id: id, nash: "מקור \(id)", page: id, part: id / 10) }
    static func book(_ id: Int = 42, locator: TextLocator? = nil) -> BooksData {
        .init(id: id, book: "ספר בדיקה", archive: 0, muallif: 0, backendLocator: locator)
    }
    static func fresh() -> ReaderViewModel {
        BackendCoordinator.shared.activeBackendID = .sefaria
        BackendCoordinator.shared.generation += 1
        OtzariaBookConnectionAdapter.isEnabled = false
        let reader = ReaderViewModel(book: book())
        reader.updateContentState(with: content(10))
        reader.onContentChanged = { [weak reader] value in reader?.fixturePublications.append(value.id) }
        readers.append(reader); connections.append(reader.bookConnection)
        return reader
    }
    static func start(_ reader: ReaderViewModel, _ kind: Jump, target: Int, result: BookContent?) async throws -> (LegacyReadGate, Task<Void, Never>) {
        let gate = LegacyReadGate(result)
        let part = kind == .page ? (reader.currentPart ?? 1) : target
        let page = kind == .page ? target : 1
        reader.bookConnection.enqueue(part: part, page: page, gate: gate)
        let count = reader.originalNavigationTasks.count
        if kind == .page { reader.jumpToPage(target) } else { reader.jumpToPart(target) }
        guard reader.originalNavigationTasks.count == count + 1 else { throw SetupError.failed("Original detached Task not captured") }
        let task = reader.originalNavigationTasks.last!
        allTasks.append(task)
        await gate.waitForEntry()
        return (gate, task)
    }
    static func finish(_ held: (LegacyReadGate, Task<Void, Never>)) async {
        held.0.release(); await held.1.value; joined += 1
    }
    static func matches(_ reader: ReaderViewModel, _ id: Int) -> Bool {
        reader.currentContentId == id && reader.currentID == id && reader.currentPage == id
            && reader.currentPart == id / 10 && reader.contentText == content(id).nash
    }
    static func settledOwner(_ reader: ReaderViewModel) -> Bool {
        reader.contentLoadCoordinator.initialContentSourceObservation()?.pendingRequestID == nil
    }
    static func ordinary() async throws {
        for kind in Jump.allCases {
            let g = "ordinary-" + kind.rawValue
            let reader = fresh(); let held = try await start(reader, kind, target: 3, result: content(30))
            check(g, "old_content_while_query_pending", matches(reader, 10))
            await finish(held)
            check(g, "original_publication_complete", matches(reader, 30))
            check(g, "original_callback_once", reader.fixturePublications == [30])
            check(g, "original_request_settled", settledOwner(reader))
        }
    }
    static func inversion() async throws {
        for first in Jump.allCases { for second in Jump.allCases {
            let g = "inverted-" + first.rawValue + "-" + second.rawValue
            let reader = fresh()
            let older = try await start(reader, first, target: 3, result: content(30))
            let newer = try await start(reader, second, target: 4, result: content(40))
            await finish(newer)
            check(g, "newer_publishes_first", matches(reader, 40))
            check(g, "newer_callback_once", reader.fixturePublications == [40])
            await finish(older)
            check(g, "older_cannot_replace_content", matches(reader, 40))
            check(g, "older_cannot_emit_callback", reader.fixturePublications == [40])
            check(g, "owner_settled_after_both", settledOwner(reader))
        } }
        let reader = fresh(); let g = "same-page-inverted"
        let older = try await start(reader, .page, target: 3, result: content(30))
        let newer = try await start(reader, .page, target: 3, result: content(31))
        await finish(newer); await finish(older)
        check(g, "same_arguments_do_not_reauthorize_old", matches(reader, 31))
        check(g, "only_latest_callback", reader.fixturePublications == [31])
        check(g, "owner_settled", settledOwner(reader))
    }
    static func synchronousNavigation() async throws {
        for action in ["next", "previous", "identity"] {
            let g = "synchronous-" + action
            let reader = fresh(); let older = try await start(reader, .page, target: 3, result: content(30))
            reader.bookConnection.state.withLock { $0.next = content(40); $0.previous = content(40); $0.direct = content(40) }
            if action == "next" { reader.goToNextPage() }
            else if action == "previous" { reader.goToPrevPage() }
            else { reader.fetchContentById(40) }
            check(g, "original_sync_action_published", matches(reader, 40))
            await finish(older)
            check(g, "older_cannot_replace_sync_result", matches(reader, 40))
            check(g, "only_sync_callback", reader.fixturePublications == [40])
            check(g, "owner_settled", settledOwner(reader))
        }
    }
    static func nilAndInitialOwner() async throws {
        let reader = fresh(); let g = "latest-empty-query"
        let older = try await start(reader, .part, target: 3, result: content(30))
        let newer = try await start(reader, .page, target: 4, result: nil)
        await finish(newer)
        check(g, "empty_query_keeps_display", matches(reader, 10))
        check(g, "empty_query_settles_owner", settledOwner(reader))
        await finish(older)
        check(g, "older_cannot_replace_empty_latest", matches(reader, 10))
        check(g, "no_content_callback", reader.fixturePublications.isEmpty)
        check(g, "all_queries_settled", settledOwner(reader))

        let initial = fresh(); let old = try await start(initial, .page, target: 3, result: content(30))
        guard let request = initial.makeInitialContentRequest(initialContentId: 40) else { throw SetupError.failed("Original initial reservation") }
        await finish(old)
        check("initial-owner", "jump_cannot_publish_over_new_initial", matches(initial, 10))
        check("initial-owner", "new_initial_request_retained", request.isCurrent)
        check("initial-owner", "new_initial_still_pending", initial.contentLoadCoordinator.initialContentSourceObservation()?.pendingRequestID == request.id)
        check("initial-owner", "stale_jump_callback_absent", initial.fixturePublications.isEmpty)
        request.invalidate()
    }
    static func sourceGuards() async throws {
        for change in ["book", "book-cleared", "book-aba", "locator", "connection", "database", "archive", "backend", "generation", "adapter", "destination"] {
            let reader = fresh(); let g = "scope-" + change
            let originalBook = reader.currentBook!
            let held = try await start(reader, .page, target: 3, result: content(30))
            let locator = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1"))
            switch change {
            case "book": reader.currentBook = book(43)
            case "book-cleared": reader.currentBook = nil
            case "book-aba": reader.currentBook = book(43); reader.currentBook = originalBook
            case "locator": originalBook.backendLocator = locator
            case "connection": reader.bookConnectionMutex.withLock { $0 = BookConnection() }
            case "database": reader.bookConnection.db = LegacyDatabasePort()
            case "archive": reader.bookConnection.currentArchiveId = 8
            case "backend": BackendCoordinator.shared.activeBackendID = .sefariaEmbedded
            case "generation": BackendCoordinator.shared.generation += 1
            case "adapter": OtzariaBookConnectionAdapter.isEnabled = true
            case "destination": reader.currentDestination = LibraryReaderDestination(sectionLocator: locator, focusLocator: nil)
            default: fatalError()
            }
            let before = reader.contentText
            await finish(held)
            check(g, "stale_content_not_published", reader.contentText == before && reader.currentContentId != 30)
            check(g, "stale_callback_absent", reader.fixturePublications.isEmpty)
            check(g, "old_owner_no_longer_pending", settledOwner(reader))
        }
    }
    static func reentrantPublication() async throws {
        let reader = fresh(); let g = "reentrant-synchronous-publication"
        reader.bookConnection.state.withLock { $0.direct = content(40) }
        var fired = false
        reader.onPayloadChanged = { _ in
            if !fired { fired = true; reader.fetchContentById(40) }
        }
        let held = try await start(reader, .page, target: 3, result: content(30))
        await finish(held)
        check(g, "original_callback_reentered", fired)
        check(g, "newer_whole_display_retained", matches(reader, 40))
        check(g, "stale_tail_callback_stopped", reader.fixturePublications == [40])
        check(g, "original_owner_settled", settledOwner(reader))
    }
    static func entryAndQualifiedRetention() {
        for name in ["qualified", "no-book"] {
            let reader = fresh()
            let locator = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1"))
            reader.currentBook = name == "qualified" ? book(locator: locator) : nil
            reader.jumpToPart(3); reader.jumpToPage(3)
            check("entry-" + name, "no_legacy_task", reader.originalNavigationTasks.isEmpty)
            check("entry-" + name, "no_legacy_publication", reader.fixturePublications.isEmpty)
            let token = reader.contentLoadCoordinator.beginRequest(backend: locator.backend, workKey: locator.workKey, sectionLocator: locator)
            reader.updateContentState(with: content(50))
            check("retention-" + name, "unvalidated_publisher_preserves_qualified_owner", reader.contentLoadCoordinator.isTokenActive(token))
        }
    }
    static func main() async {
        let defaults = UserDefaults(suiteName: RegressionStorage.suite)!
        do {
            guard (defaults.persistentDomain(forName: RegressionStorage.suite) ?? [:]).isEmpty else { throw SetupError.failed("Disposable defaults not empty") }
            try await ordinary(); try await inversion(); try await synchronousNavigation()
            try await nilAndInitialOwner(); try await sourceGuards(); try await reentrantPublication()
            entryAndQualifiedRetention()
        } catch { setupErrors.append(String(describing: error)) }
        for connection in connections { for gate in connection.state.withLock({ $0.allGates }) { gate.release() } }
        for task in allTasks { await task.value }
        let pending = connections.reduce(0) { $0 + $1.state.withLock { $0.allGates }.filter(\.pending).count }
        LegacyIdentityRegistry.shared.flush()
        let quiet = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence().isQuiescent
        defaults.removePersistentDomain(forName: RegressionStorage.suite); defaults.synchronize()
        let empty = (defaults.persistentDomain(forName: RegressionStorage.suite) ?? [:]).isEmpty
        let result = Evidence(checks: checks, setupErrors: setupErrors, outstandingLegacyReads: pending,
            originalTasksCreated: allTasks.count, originalTasksJoined: joined,
            registryQuiescent: quiet, defaultsEmptyAfterCleanup: empty,
            qualification: "Original detached navigation Tasks, Reader publisher/content/request owner and source models; controlled synchronous DB query ports and remaining UI/provider carrier. No real SQL query, mounted iOS/App, corpus, SDK or release acceptance.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        } catch { print("Evidence write failed: \(error)"); exit(2) }
        print("CHECKS \(checks.filter(\.passed).count) PASS / \(checks.filter { !$0.passed }.count) FAIL; joined \(joined)/\(allTasks.count)")
        exit(checks.allSatisfy(\.passed) && setupErrors.isEmpty && pending == 0 && joined == allTasks.count && quiet && empty ? 0 : 1)
    }
}

/* FIXED_INVENTORY
[
  "ordinary-page/old_content_while_query_pending",
  "ordinary-page/original_publication_complete",
  "ordinary-page/original_callback_once",
  "ordinary-page/original_request_settled",
  "ordinary-part/old_content_while_query_pending",
  "ordinary-part/original_publication_complete",
  "ordinary-part/original_callback_once",
  "ordinary-part/original_request_settled",
  "inverted-page-page/newer_publishes_first",
  "inverted-page-page/newer_callback_once",
  "inverted-page-page/older_cannot_replace_content",
  "inverted-page-page/older_cannot_emit_callback",
  "inverted-page-page/owner_settled_after_both",
  "inverted-page-part/newer_publishes_first",
  "inverted-page-part/newer_callback_once",
  "inverted-page-part/older_cannot_replace_content",
  "inverted-page-part/older_cannot_emit_callback",
  "inverted-page-part/owner_settled_after_both",
  "inverted-part-page/newer_publishes_first",
  "inverted-part-page/newer_callback_once",
  "inverted-part-page/older_cannot_replace_content",
  "inverted-part-page/older_cannot_emit_callback",
  "inverted-part-page/owner_settled_after_both",
  "inverted-part-part/newer_publishes_first",
  "inverted-part-part/newer_callback_once",
  "inverted-part-part/older_cannot_replace_content",
  "inverted-part-part/older_cannot_emit_callback",
  "inverted-part-part/owner_settled_after_both",
  "same-page-inverted/same_arguments_do_not_reauthorize_old",
  "same-page-inverted/only_latest_callback",
  "same-page-inverted/owner_settled",
  "synchronous-next/original_sync_action_published",
  "synchronous-next/older_cannot_replace_sync_result",
  "synchronous-next/only_sync_callback",
  "synchronous-next/owner_settled",
  "synchronous-previous/original_sync_action_published",
  "synchronous-previous/older_cannot_replace_sync_result",
  "synchronous-previous/only_sync_callback",
  "synchronous-previous/owner_settled",
  "synchronous-identity/original_sync_action_published",
  "synchronous-identity/older_cannot_replace_sync_result",
  "synchronous-identity/only_sync_callback",
  "synchronous-identity/owner_settled",
  "latest-empty-query/empty_query_keeps_display",
  "latest-empty-query/empty_query_settles_owner",
  "latest-empty-query/older_cannot_replace_empty_latest",
  "latest-empty-query/no_content_callback",
  "latest-empty-query/all_queries_settled",
  "initial-owner/jump_cannot_publish_over_new_initial",
  "initial-owner/new_initial_request_retained",
  "initial-owner/new_initial_still_pending",
  "initial-owner/stale_jump_callback_absent",
  "scope-book/stale_content_not_published",
  "scope-book/stale_callback_absent",
  "scope-book/old_owner_no_longer_pending",
  "scope-book-cleared/stale_content_not_published",
  "scope-book-cleared/stale_callback_absent",
  "scope-book-cleared/old_owner_no_longer_pending",
  "scope-book-aba/stale_content_not_published",
  "scope-book-aba/stale_callback_absent",
  "scope-book-aba/old_owner_no_longer_pending",
  "scope-locator/stale_content_not_published",
  "scope-locator/stale_callback_absent",
  "scope-locator/old_owner_no_longer_pending",
  "scope-connection/stale_content_not_published",
  "scope-connection/stale_callback_absent",
  "scope-connection/old_owner_no_longer_pending",
  "scope-database/stale_content_not_published",
  "scope-database/stale_callback_absent",
  "scope-database/old_owner_no_longer_pending",
  "scope-archive/stale_content_not_published",
  "scope-archive/stale_callback_absent",
  "scope-archive/old_owner_no_longer_pending",
  "scope-backend/stale_content_not_published",
  "scope-backend/stale_callback_absent",
  "scope-backend/old_owner_no_longer_pending",
  "scope-generation/stale_content_not_published",
  "scope-generation/stale_callback_absent",
  "scope-generation/old_owner_no_longer_pending",
  "scope-adapter/stale_content_not_published",
  "scope-adapter/stale_callback_absent",
  "scope-adapter/old_owner_no_longer_pending",
  "scope-destination/stale_content_not_published",
  "scope-destination/stale_callback_absent",
  "scope-destination/old_owner_no_longer_pending",
  "reentrant-synchronous-publication/original_callback_reentered",
  "reentrant-synchronous-publication/newer_whole_display_retained",
  "reentrant-synchronous-publication/stale_tail_callback_stopped",
  "reentrant-synchronous-publication/original_owner_settled",
  "entry-qualified/no_legacy_task",
  "entry-qualified/no_legacy_publication",
  "retention-qualified/unvalidated_publisher_preserves_qualified_owner",
  "entry-no-book/no_legacy_task",
  "entry-no-book/no_legacy_publication",
  "retention-no-book/unvalidated_publisher_preserves_qualified_owner"
]
END_FIXED_INVENTORY */
