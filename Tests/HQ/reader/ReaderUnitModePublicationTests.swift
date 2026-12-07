import Foundation
import Observation
import Synchronization

// Explicit fixture ports only. The original request owner, content loader,
// publisher, identity registry, unit values and mapper compile unchanged.
enum UnitLegacyPort {
    struct State: Sendable { var calls: [String] = []; var result: BookContent? }
    static let state = Mutex(State())
    static func reset(result: BookContent? = nil) { state.withLock { $0 = State(result: result) } }
    static func read(bookID: String, contentID: Int) -> BookContent? {
        state.withLock { $0.calls.append(bookID + ":" + String(contentID)); return $0.result }
    }
    static var calls: [String] { state.withLock { $0.calls } }
}
@MainActor enum OtzariaBackendActivation { static var isActive = true }
@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    var currentReadingUnitMode: OtzariaUnitMode = .line
    func getAvailableReadingUnitModes(bookId: Int) -> [OtzariaUnitLevelOption] { [] }
}
@MainActor final class OtzariaFileLogger {
    static let shared = OtzariaFileLogger()
    var messages: [String] = []
    func log(_ value: String) { messages.append(value) }
}

@MainActor final class UnitProvider {
    static let shared = UnitProvider()
    struct Held {
        let locator: TextLocator
        let mode: OtzariaUnitMode
        let section: LibraryTextSection
        let continuation: CheckedContinuation<LibraryTextSection, Error>
    }
    var sequence = 0
    var hold = false
    var held: [Int: Held] = [:]
    var failNext = false
    var forcedUnitStart: Int?
    var foreignBook = false
    var returned: [String] = []
    func reset() {
        precondition(held.isEmpty)
        hold = false; failNext = false; forcedUnitStart = nil; foreignBook = false
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        guard locator.backend == .otzaria, case .legacyLine(let requested) = locator.position,
              locator.workKey.hasPrefix("book:"), let bookID = Int(locator.workKey.dropFirst(5)) else {
            throw LibraryBackendError.invalidLocator
        }
        let mode = OtzariaMaktabahBridge.shared.currentReadingUnitMode
        if failNext { failNext = false; throw LibraryBackendError.unavailableOffline }
        let start: Int
        let count: Int
        switch mode {
        case .line: start = requested; count = 1
        case .paragraph: start = requested / 10 * 10; count = 10
        case .chapter: start = requested / 100 * 100; count = 100
        }
        let actualStart = forcedUnitStart ?? start
        let actualBook = foreignBook ? bookID + 1 : bookID
        let anchors = (actualStart..<(actualStart + count)).map { index in
            OtzariaLineAnchor(id: index, bookId: actualBook, lineIndex: index,
                heRef: "מקור \(index)", text: "\(mode.rawValue) מקור \(index)", range: NSRange(location: 0, length: 1))
        }
        let unit = OtzariaReadingUnit(id: "fixture-\(actualBook)-\(actualStart)-\(mode.rawValue)",
            bookId: actualBook, mode: mode, tocEntryId: nil, title: "יחידת בדיקה", level: nil,
            startLineIndex: actualStart, endLineIndex: actualStart + count - 1,
            sourceLineIndices: anchors.map(\.lineIndex), lineAnchors: anchors,
            html: "", plainText: anchors.map(\.text).joined(separator: "\n"), heRef: nil)
        let section = OtzariaInspectorDocumentMapper.section(from: unit,
            previousStartLineIndex: nil, nextStartLineIndex: nil)
        sequence += 1
        if hold {
            let id = sequence
            return try await withCheckedThrowingContinuation { continuation in
                held[id] = .init(locator: locator, mode: mode, section: section, continuation: continuation)
            }
        }
        returned.append(section.locator.persistenceKey + "/" + mode.rawValue)
        return section
    }
    func release(_ id: Int) {
        let request = held.removeValue(forKey: id)!
        returned.append(request.section.locator.persistenceKey + "/" + request.mode.rawValue)
        request.continuation.resume(returning: request.section)
    }
}

@main @MainActor struct ReaderUnitModePublicationControls {
    struct Check: Codable {
        let group: String; let name: String; let actual: Bool; let expected: Bool; let passed: Bool
    }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let pendingProviderCallbacks: Int
        let registryQuiescent: Bool
        let defaultsEmptyAfterCleanup: Bool
        let providerReturns: [String]
        let qualification: String
    }
    enum SetupError: Error { case failed(String) }
    static var checks: [Check] = []
    static var setupErrors: [String] = []
    static let modes: [OtzariaUnitMode] = [.line, .paragraph, .chapter]
    static func check(_ group: String, _ name: String, _ actual: Bool, expected: Bool = true) {
        checks.append(.init(group: group, name: name, actual: actual, expected: expected, passed: actual == expected))
    }
    static func wait(_ label: String, _ value: () -> Bool) async throws {
        for _ in 0..<1500 {
            if value() { return }
            try await Task.sleep(for: .milliseconds(2))
        }
        throw SetupError.failed(label)
    }
    static func target(_ line: Int, bookID: Int = 701) -> TextLocator {
        .init(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(line))
    }
    static func fresh(_ mode: OtzariaUnitMode = .line, legacy: Bool = false) -> ReaderViewModel {
        UnitProvider.shared.reset(); UnitLegacyPort.reset()
        OtzariaBackendActivation.isActive = true
        OtzariaMaktabahBridge.shared.currentReadingUnitMode = mode
        let backend = BackendCoordinator.shared
        backend.activeBackendID = .otzaria; backend.generation += 1
        backend.configuration[BackendCoordinator.key(target(0))] = .init(structures: [], navigation: [], fallback: [])
        let book = BooksData(id: 701, book: "ספר בדיקה", archive: 0, muallif: 0,
                             backendLocator: legacy ? nil : target(0))
        return ReaderViewModel(book: book)
    }
    static func load(_ reader: ReaderViewModel, line: Int = 100) async throws {
        reader.loadBackendContent(ReaderDestinationResolver.resolve(locator: target(line)).destination)
        await reader.backendLoadTask?.value
        try await wait("Original reader/TOC complete") { reader.backendLoadTask == nil && !reader.tocViewModel.isLoading }
        guard reader.state == .loaded else { throw SetupError.failed("Original loader did not load") }
    }
    static func settle(_ reader: ReaderViewModel) async throws {
        await reader.backendLoadTask?.value
        try await wait("Original action/TOC complete") { reader.backendLoadTask == nil && !reader.tocViewModel.isLoading }
    }
    static func modePair(_ from: OtzariaUnitMode, _ to: OtzariaUnitMode) async throws {
        let g = "mode-\(from.rawValue)-\(to.rawValue)"
        let reader = fresh(from); try await load(reader)
        let before = reader.contentLoadCoordinator.currentRequestToken()
        let destination = reader.currentDestination
        let text = reader.contentText
        check(g, "initial_valid", reader.hasCurrentBackendContent)
        check(g, "initial_identity_is_surrogate", reader.currentContentId < 0)
        reader.setOtzariaUnitMode(to)
        try await settle(reader)
        check(g, "legacy_port_unused", UnitLegacyPort.calls.isEmpty)
        check(g, "original_request_replaced", before != reader.contentLoadCoordinator.currentRequestToken())
        check(g, "destination_preserved", reader.currentDestination == destination)
        check(g, "source_content_refreshed", reader.contentText != text && reader.contentText.contains(to.rawValue))
        check(g, "publication_current", reader.hasCurrentBackendContent)
        check(g, "mode_recorded", reader.otzariaUnitMode == to)
        check(g, "no_pending_original_task", reader.backendLoadTask == nil)
    }
    static func fallbackIdentity() async throws {
        let g = "registered-identity-fallback"
        let reader = fresh(); try await load(reader)
        let identity = reader.currentContentId
        let prior = reader.contentLoadCoordinator.currentRequestToken()
        reader.currentDestination = nil
        reader.setOtzariaUnitMode(.paragraph)
        try await settle(reader)
        check(g, "original_registry_retained", LegacyIdentityRegistry.shared.locator(for: identity) == target(100))
        check(g, "legacy_port_unused", UnitLegacyPort.calls.isEmpty)
        check(g, "qualified_destination_restored", reader.currentDestination?.sectionLocator == target(100))
        check(g, "original_request_replaced", prior != reader.contentLoadCoordinator.currentRequestToken())
        check(g, "source_content_refreshed", reader.contentText.contains("paragraph"))
        check(g, "publication_current", reader.hasCurrentBackendContent)
    }
    static func pendingDestination() async throws {
        let g = "pending-destination"
        let reader = fresh(); try await load(reader)
        let provider = UnitProvider.shared
        provider.hold = true
        reader.loadBackendContent(ReaderDestinationResolver.resolve(locator: target(200)).destination)
        let oldTask = reader.backendLoadTask
        try await wait("First actual provider callback held") { provider.held.count == 1 }
        let oldID = provider.held.keys.first!
        let oldToken = reader.contentLoadCoordinator.currentRequestToken()
        reader.setOtzariaUnitMode(.chapter)
        // Baseline starts no second request; do not turn its product failure
        // into a fixture timeout. The action's task identity is authoritative.
        if reader.backendLoadTask != nil && reader.contentLoadCoordinator.currentRequestToken() != oldToken {
            try await wait("Replacement actual provider callback held") { provider.held.count == 2 }
        }
        let replacementID = provider.held.keys.filter { $0 != oldID }.first
        check(g, "original_request_replaced", reader.contentLoadCoordinator.currentRequestToken() != oldToken)
        check(g, "new_request_keeps_pending_destination", replacementID.map { provider.held[$0]?.locator == target(200) } == true)
        check(g, "new_request_uses_selected_mode", replacementID.map { provider.held[$0]?.mode == .chapter } == true)
        check(g, "legacy_port_unused", UnitLegacyPort.calls.isEmpty)
        if let replacementID { provider.release(replacementID); await reader.backendLoadTask?.value }
        let accepted = reader.contentText
        provider.release(oldID); await oldTask?.value
        try await settle(reader)
        check(g, "late_old_result_does_not_replace_new", replacementID != nil && reader.contentText == accepted)
        check(g, "destination_remains_latest", reader.currentDestination?.sectionLocator == target(200))
        check(g, "publication_current", reader.hasCurrentBackendContent)
        check(g, "chapter_content_published", reader.contentText.contains("chapter"))
        check(g, "provider_callbacks_drained", provider.held.isEmpty)
    }
    static func guards() async throws {
        for condition in ["inactive", "missing-book", "foreign-book"] {
            let reader = fresh()
            if condition == "inactive" { OtzariaBackendActivation.isActive = false }
            if condition == "missing-book" { reader.currentBook = nil }
            if condition == "foreign-book" {
                let foreign = BooksData(id: 702, book: "אחר", archive: 0, muallif: 0,
                    backendLocator: .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1")))
                reader.currentBook = foreign
            }
            let calls = BackendCoordinator.shared.sectionRequests.count
            reader.setOtzariaUnitMode(.chapter)
            check(condition, "mode_unchanged", reader.otzariaUnitMode == .line)
            check(condition, "legacy_port_unused", UnitLegacyPort.calls.isEmpty)
            check(condition, "no_backend_request", BackendCoordinator.shared.sectionRequests.count == calls)
        }
        let legacy = fresh(legacy: true)
        legacy.currentContentId = 123
        UnitLegacyPort.reset(result: .init(id: 120, nash: "מקור מקומי", page: 120, part: 1))
        legacy.setOtzariaUnitMode(.paragraph)
        check("legacy", "raw_anchor_preserved", UnitLegacyPort.calls == ["701:123"])
        check("legacy", "original_publication_used", legacy.currentContentId == 120 && legacy.contentText == "מקור מקומי")
        check("legacy", "mode_recorded", legacy.otzariaUnitMode == .paragraph)
        check("legacy", "no_backend_request_owner_created", legacy.contentLoadCoordinator.currentRequestToken() == nil)
    }
    static func normalizedPublication() async throws {
        for mode in [OtzariaUnitMode.paragraph, .chapter] {
            let g = "normalized-\(mode.rawValue)"
            let reader = fresh(mode); try await load(reader, line: 101)
            let token = reader.contentLoadCoordinator.currentRequestToken()
            check(g, "request_keeps_exact_source_anchor", token?.sectionLocator == target(101))
            check(g, "original_mapper_returns_containing_unit", reader.backendSection?.locator == target(100))
            check(g, "original_mapper_contains_requested_line", reader.backendSection?.segments.contains { $0.locator == target(101) } == true)
            check(g, "publication_current", reader.hasCurrentBackendContent)
            reader.contentLoadCoordinator.invalidate()
            check(g, "retired_owner_rejected", !reader.hasCurrentBackendContent)
        }
        let outside = fresh(.paragraph); UnitProvider.shared.forcedUnitStart = 500
        try await load(outside, line: 101)
        check("publication-refusals", "unit_missing_requested_line_rejected", !outside.hasCurrentBackendContent)
        let foreign = fresh(.paragraph); UnitProvider.shared.foreignBook = true
        try await load(foreign, line: 101)
        check("publication-refusals", "other_work_rejected", !foreign.hasCurrentBackendContent)
        let changed = fresh(); try await load(changed)
        changed.contentText += " changed"
        check("publication-refusals", "different_display_text_rejected", !changed.hasCurrentBackendContent)
    }
    static func main() async {
        var registryQuiescent = false
        var defaultsEmpty = false
        let defaults = UserDefaults(suiteName: RegressionStorage.suite)!
        do {
            guard (defaults.persistentDomain(forName: RegressionStorage.suite) ?? [:]).isEmpty else {
                throw SetupError.failed("Disposable registry suite must start empty")
            }
            for from in modes { for to in modes where from != to { try await modePair(from, to) } }
            try await fallbackIdentity()
            try await pendingDestination()
            try await guards()
            try await normalizedPublication()
        } catch { setupErrors.append(String(describing: error)) }
        // Release only this fixture's admitted callback continuations on failure.
        for id in UnitProvider.shared.held.keys.sorted() { UnitProvider.shared.release(id) }
        LegacyIdentityRegistry.shared.flush()
        registryQuiescent = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence().isQuiescent
        defaults.removePersistentDomain(forName: RegressionStorage.suite); defaults.synchronize()
        defaultsEmpty = (defaults.persistentDomain(forName: RegressionStorage.suite) ?? [:]).isEmpty
        let result = Evidence(checks: checks, setupErrors: setupErrors,
            pendingProviderCallbacks: UnitProvider.shared.held.count,
            registryQuiescent: registryQuiescent, defaultsEmptyAfterCleanup: defaultsEmpty,
            providerReturns: UnitProvider.shared.returned,
            qualification: "Original Reader action/content/request/identity/mapper component with explicit transport/UI/bridge ports. No real corpus, rendered iOS, SDK, release or Study22 acceptance.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        } catch { print("Unable to persist evidence: \(error)"); exit(2) }
        let good = checks.allSatisfy(\.passed) && setupErrors.isEmpty && registryQuiescent && defaultsEmpty
            && UnitProvider.shared.held.isEmpty
        print("CHECKS \(checks.filter(\.passed).count) PASS / \(checks.filter { !$0.passed }.count) FAIL; setupErrors=\(setupErrors.count)")
        exit(good ? 0 : 1)
    }
}

/* FIXED_INVENTORY
[
  "mode-line-paragraph/initial_valid",
  "mode-line-paragraph/initial_identity_is_surrogate",
  "mode-line-paragraph/legacy_port_unused",
  "mode-line-paragraph/original_request_replaced",
  "mode-line-paragraph/destination_preserved",
  "mode-line-paragraph/source_content_refreshed",
  "mode-line-paragraph/publication_current",
  "mode-line-paragraph/mode_recorded",
  "mode-line-paragraph/no_pending_original_task",
  "mode-line-chapter/initial_valid",
  "mode-line-chapter/initial_identity_is_surrogate",
  "mode-line-chapter/legacy_port_unused",
  "mode-line-chapter/original_request_replaced",
  "mode-line-chapter/destination_preserved",
  "mode-line-chapter/source_content_refreshed",
  "mode-line-chapter/publication_current",
  "mode-line-chapter/mode_recorded",
  "mode-line-chapter/no_pending_original_task",
  "mode-paragraph-line/initial_valid",
  "mode-paragraph-line/initial_identity_is_surrogate",
  "mode-paragraph-line/legacy_port_unused",
  "mode-paragraph-line/original_request_replaced",
  "mode-paragraph-line/destination_preserved",
  "mode-paragraph-line/source_content_refreshed",
  "mode-paragraph-line/publication_current",
  "mode-paragraph-line/mode_recorded",
  "mode-paragraph-line/no_pending_original_task",
  "mode-paragraph-chapter/initial_valid",
  "mode-paragraph-chapter/initial_identity_is_surrogate",
  "mode-paragraph-chapter/legacy_port_unused",
  "mode-paragraph-chapter/original_request_replaced",
  "mode-paragraph-chapter/destination_preserved",
  "mode-paragraph-chapter/source_content_refreshed",
  "mode-paragraph-chapter/publication_current",
  "mode-paragraph-chapter/mode_recorded",
  "mode-paragraph-chapter/no_pending_original_task",
  "mode-chapter-line/initial_valid",
  "mode-chapter-line/initial_identity_is_surrogate",
  "mode-chapter-line/legacy_port_unused",
  "mode-chapter-line/original_request_replaced",
  "mode-chapter-line/destination_preserved",
  "mode-chapter-line/source_content_refreshed",
  "mode-chapter-line/publication_current",
  "mode-chapter-line/mode_recorded",
  "mode-chapter-line/no_pending_original_task",
  "mode-chapter-paragraph/initial_valid",
  "mode-chapter-paragraph/initial_identity_is_surrogate",
  "mode-chapter-paragraph/legacy_port_unused",
  "mode-chapter-paragraph/original_request_replaced",
  "mode-chapter-paragraph/destination_preserved",
  "mode-chapter-paragraph/source_content_refreshed",
  "mode-chapter-paragraph/publication_current",
  "mode-chapter-paragraph/mode_recorded",
  "mode-chapter-paragraph/no_pending_original_task",
  "registered-identity-fallback/original_registry_retained",
  "registered-identity-fallback/legacy_port_unused",
  "registered-identity-fallback/qualified_destination_restored",
  "registered-identity-fallback/original_request_replaced",
  "registered-identity-fallback/source_content_refreshed",
  "registered-identity-fallback/publication_current",
  "pending-destination/original_request_replaced",
  "pending-destination/new_request_keeps_pending_destination",
  "pending-destination/new_request_uses_selected_mode",
  "pending-destination/legacy_port_unused",
  "pending-destination/late_old_result_does_not_replace_new",
  "pending-destination/destination_remains_latest",
  "pending-destination/publication_current",
  "pending-destination/chapter_content_published",
  "pending-destination/provider_callbacks_drained",
  "inactive/mode_unchanged",
  "inactive/legacy_port_unused",
  "inactive/no_backend_request",
  "missing-book/mode_unchanged",
  "missing-book/legacy_port_unused",
  "missing-book/no_backend_request",
  "foreign-book/mode_unchanged",
  "foreign-book/legacy_port_unused",
  "foreign-book/no_backend_request",
  "legacy/raw_anchor_preserved",
  "legacy/original_publication_used",
  "legacy/mode_recorded",
  "legacy/no_backend_request_owner_created",
  "normalized-paragraph/request_keeps_exact_source_anchor",
  "normalized-paragraph/original_mapper_returns_containing_unit",
  "normalized-paragraph/original_mapper_contains_requested_line",
  "normalized-paragraph/publication_current",
  "normalized-paragraph/retired_owner_rejected",
  "normalized-chapter/request_keeps_exact_source_anchor",
  "normalized-chapter/original_mapper_returns_containing_unit",
  "normalized-chapter/original_mapper_contains_requested_line",
  "normalized-chapter/publication_current",
  "normalized-chapter/retired_owner_rejected",
  "publication-refusals/unit_missing_requested_line_rejected",
  "publication-refusals/other_work_rejected",
  "publication-refusals/different_display_text_rejected"
]
END_FIXED_INVENTORY */
