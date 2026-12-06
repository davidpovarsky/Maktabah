import Foundation
import Combine

@main struct PageSourceControls {
    struct Check: Codable { let message: String; let passed: Bool }
    struct Case: Codable { let id: String; let passed: Bool; let checks: [Check] }
    @MainActor static var checks: [Check] = []
    @MainActor static var cases: [Case] = []
    @MainActor static var model: OtzariaTextSearchViewModel!
    @MainActor static let repository = OtzariaTantivySearchRepository.shared

    @MainActor static func check(_ value: @autoclosure () -> Bool, _ message: String) {
        checks.append(.init(message: message, passed: value()))
    }
    static func hit(_ id: Int) -> OtzariaEngineSearchResult {
        .init(title: "ספר שְׁמוֹת", reference: "עמוד \(id)", text: "תּוֹרָה \(id)",
              id: UInt64(id), segment: 7, isPdf: false, filePath: "otzaria-book:7",
              mergedCount: 2, merged: [.init(title: "מפרש", reference: "א \(id)", id: UInt64(id + 100),
                                           segment: 8, isPdf: false, filePath: "otzaria-book:8")])
    }
    static func page(_ ids: [Int], total: UInt32 = 30, truncated: Bool = false) -> OtzariaSearchPage {
        .init(totalCount: total, groupCount: 7, truncated: truncated, results: ids.map(hit))
    }
    @MainActor static func setup(_ id: String) {
        repository.reset(id + "-A")
        OtzariaDataProfileRegistry.activeProfileID = "fixture-profile"
        OtzariaMaktabahBridge.shared.databasePath = FixtureEnvironment.root.appendingPathComponent("owned-fixture.sqlite").path
        BackendCoordinator.shared.generation += 1
        model = OtzariaTextSearchViewModel()
        model.status = .ready(documentCount: 300)
    }
    @MainActor static func search(_ query: String, ids: [Int] = [1,2,3], total: UInt32 = 30) async {
        repository.set(query: query, offset: 0, reply: .page(page(ids, total: total)))
        model.query = query
        model.search()
        let task = model.fixtureCurrentTask
        await task?.value
    }
    @MainActor static func first(_ id: String, ids: [Int] = [1,2,3]) async {
        setup(id)
        await search(id, ids: ids)
        check(model.results.count == Set(ids).count && model.hasMore, "first page is accepted before the continuation")
        check(model.originalPageLedger.snapshot.lastCommitted?.attempt.replacing == true,
              "actual original ledger records first-page acceptance")
    }
    @MainActor static func next() async {
        model.loadNextPage()
        let task = model.fixturePaginationTask
        await task?.value
    }
    @MainActor static func retired(_ message: String) {
        check(model.results.isEmpty && model.searchRecords.isEmpty, message + ": old rows are cleared")
        check(model.enginePage == nil && model.fixtureConsumedCount == 0, message + ": no mixed page or cursor survives")
        check(!model.hasMore && !model.isLoadingMore && !model.isSearching, message + ": original loading flags retire")
        check(model.status == .unavailable, message + ": original unavailable readiness is observable")
        let ledger = model.originalPageLedger.snapshot
        check(ledger.active == nil && ledger.lastCommitted == nil && ledger.lastTerminal == nil,
              message + ": mismatch is not an accepted empty page")
    }
    @MainActor static func drain() async {
        let first = model?.fixtureCurrentTask
        let next = model?.fixturePaginationTask
        await first?.value
        await next?.value
    }
    @MainActor static func run(_ id: String, _ body: @MainActor () async throws -> Void) async {
        checks = []
        do { try await body() }
        catch { check(false, "unexpected fixture error: \(error)") }
        await drain()
        check(repository.activeQueries == 0 && repository.allGatesClosed, "all exact tasks/gates are drained")
        cases.append(.init(id: id, passed: checks.allSatisfy(\.passed), checks: checks))
    }
    @MainActor static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<5000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw FixtureFailure.gateTimeout
    }
    @MainActor static func changedBeforePage(_ id: String, change: @MainActor () -> Void) async {
        await first(id)
        repository.set(query: id, offset: 3, reply: .page(page([4,5])))
        let calls = repository.requests.count
        change()
        await next()
        check(repository.requests.count == calls, "retired source must be rejected before a new repository query")
        retired(id)
    }
    @MainActor static func failedPage(_ id: String) async {
        repository.set(query: id, offset: 3, reply: .failure(.page))
        await next()
        check(model.errorMessage == "fixture page error" && model.results.count == 3,
              "original same-source error retains accepted rows")
        check(model.hasMore && model.fixtureConsumedCount == 3 && !model.isLoadingMore,
              "failed page preserves original consumed offset and retry availability")
        if case .failed = model.originalPageLedger.snapshot.lastTerminal {
            check(true, "original ledger records the failed attempt")
        } else { check(false, "original ledger records the failed attempt") }
    }

    @MainActor static func main() async throws {
        try FileManager.default.createDirectory(at: FixtureEnvironment.root.appendingPathComponent("index"), withIntermediateDirectories: true)
        await run("same_source_continuation") {
            let id = "same_source_continuation"
            await first(id)
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            await next()
            check(model.results.map(\.id) == [1,2,3,4,5].map { hit($0).stableHitID }, "same-source pages preserve original stable IDs")
            check(model.searchRecords.map(\.metadata) == [1,2,3,4,5].map(hit), "original per-hit metadata stays attached")
            let commit = model.originalPageLedger.snapshot.lastCommitted
            check(commit?.attempt.request.offset == 3 && commit?.consumedAfter == 5 && commit?.rawCount == 2,
                  "original ledger and consumed cursor advance from the raw page")
            check(model.totalCount == 30 && model.groupCount == 7 && model.errorMessage == nil && model.hasMore,
                  "original page header, readiness and continuation remain intact")
        }
        await run("consumed_offset_survives_dedup") {
            let id = "consumed_offset_survives_dedup"
            await first(id, ids: [1,1,2])
            repository.set(query: id, offset: 3, reply: .page(page([2,3], total: 5)))
            await next()
            check(repository.requests.map { $0.request.offset } == [0,3], "raw consumed count, not displayed rows, selects the next offset")
            check(model.results.map(\.id) == [1,2,3].map { hit($0).stableHitID } && model.fixtureConsumedCount == 5,
                  "deduplication keeps stable rows without rewinding raw consumption")
            check(!model.hasMore && model.originalPageLedger.snapshot.lastCommitted?.mappedCount == 2,
                  "terminal original page retains its raw/mapped counts")
        }
        await run("fingerprint_replaced_between_pages") {
            await changedBeforePage("fingerprint_replaced_between_pages") {
                repository.replace(Data("different-index-bytes".utf8), advance: 0)
            }
        }
        await run("revision_changed_same_bytes") {
            await changedBeforePage("revision_changed_same_bytes") {
                repository.invalidate(databasePath: OtzariaMaktabahBridge.shared.databasePath!)
            }
        }
        await run("a_b_a_original_revision") {
            await changedBeforePage("a_b_a_original_revision") {
                let original = repository.witness
                repository.replace(Data("temporary-B".utf8))
                repository.replace(original.fingerprint)
                check(repository.witness.fingerprint == original.fingerprint && repository.witness.revision > original.revision,
                      "ABA has equal final bytes and a different original repository revision")
            }
        }
        await run("unavailable_witness_before_page") {
            await changedBeforePage("unavailable_witness_before_page") { repository.replace(nil, advance: 0) }
        }
        await run("third_page_keeps_initial_source") {
            let id = "third_page_keeps_initial_source"
            await first(id)
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            await next()
            check(model.fixtureConsumedCount == 5 && model.results.count == 5, "second page accepted against the same first source")
            let calls = repository.requests.count
            repository.replace(Data("third-page-new-source".utf8))
            repository.set(query: id, offset: 5, reply: .page(page([6,7])))
            await next()
            check(repository.requests.count == calls, "a later page never refreshes the original accepted source pin")
            retired(id)
        }
        await run("same_source_failure_then_retry") {
            let id = "same_source_failure_then_retry"
            await first(id)
            await failedPage(id)
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            model.loadNextPage()
            check(model.errorMessage == nil, "retry clears original visible page error immediately")
            await model.fixturePaginationTask?.value
            check(repository.requests.map { $0.request.offset } == [0,3,3], "same-source retry uses the exact original consumed offset")
            check(model.results.count == 5 && model.errorMessage == nil && model.hasMore, "same-source retry still publishes its original page")
        }
        for id in ["failure_then_source_replaced", "failure_then_aba"] {
            await run(id) {
                await first(id)
                await failedPage(id)
                let calls = repository.requests.count
                let original = repository.witness
                repository.replace(Data("changed-after-error".utf8))
                if id == "failure_then_aba" { repository.replace(original.fingerprint) }
                repository.set(query: id, offset: 3, reply: .page(page([4,5])))
                await next()
                check(repository.requests.count == calls, "retry never rebinds a source after an unsuccessful page")
                retired(id)
            }
        }
        for id in ["replacement_during_query", "revision_during_query"] {
            await run(id) {
                await first(id)
                let gate = FixtureGate()
                defer { gate.release() }
                repository.set(query: id, offset: 3, reply: .held(page([4,5]), gate))
                model.loadNextPage()
                let pending = model.fixturePaginationTask
                await gate.waitUntilEntered()
                if id == "revision_during_query" {
                    repository.invalidate(databasePath: OtzariaMaktabahBridge.shared.databasePath!)
                } else { repository.replace(Data("replaced-inside-query".utf8), advance: 0) }
                gate.release(); await pending?.value
                check(repository.requests.count == 2, "the controlled query actually began before replacement")
                retired(id)
            }
        }
        await run("replacement_during_mapping") {
            let id = "replacement_during_mapping"
            await first(id)
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            let gate = repository.holdNextMapping()
            defer { gate.release() }
            model.loadNextPage(); let pending = model.fixturePaginationTask
            await gate.waitUntilEntered()
            repository.replace(Data("replaced-during-metadata-mapping".utf8))
            gate.release(); await pending?.value
            retired(id)
        }
        await run("source_changes_after_witness_read") {
            let id = "source_changes_after_witness_read"
            await first(id)
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            let gate = repository.holdNextObservation()
            defer { gate.release() }
            model.loadNextPage(); let pending = model.fixturePaginationTask
            await gate.waitUntilEntered()
            repository.replace(Data("changed-after-prequery-observation".utf8))
            gate.release(); await pending?.value
            check(repository.requests.count == 2, "source changed after the captured admission read, so final publication must reject")
            retired(id)
        }
        await run("old_page_cannot_clear_replacement_search") {
            let id = "old_page_cannot_clear_replacement_search"
            await first(id)
            let gate = FixtureGate(); defer { gate.release() }
            repository.set(query: id, offset: 3, reply: .held(page([4,5]), gate))
            model.loadNextPage(); let old = model.fixturePaginationTask
            await gate.waitUntilEntered()
            repository.replace(Data("new-search-source".utf8))
            await search("replacement-search", ids: [71,72])
            gate.release(); await old?.value
            check(model.results.map(\.id) == [71,72].map { hit($0).stableHitID } && model.errorMessage == nil,
                  "cancelled old success cannot clear a newer accepted source")
            repository.set(query: "replacement-search", offset: 2, reply: .page(page([73])))
            await next()
            check(model.results.count == 3 && repository.requests.last?.request.offset == 2,
                  "replacement search owns its own accepted source and continuation cursor")
        }
        await run("old_rejection_cannot_clear_new_search") {
            let id = "old_rejection_cannot_clear_new_search"
            await first(id)
            repository.replace(Data("source-B".utf8))
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            let gate = repository.holdNextObservation(); defer { gate.release() }
            model.loadNextPage(); let old = model.fixturePaginationTask
            await gate.waitUntilEntered()
            repository.replace(Data("source-C".utf8))
            await search("replacement-after-rejection", ids: [81,82])
            gate.release(); await old?.value
            check(model.results.map(\.id) == [81,82].map { hit($0).stableHitID },
                  "old pre-query rejection does not clear a newer generation")
            check(model.query == "replacement-after-rejection" && model.hasMore && model.errorMessage == nil,
                  "newer search retains its actual visible state")
        }
        await run("new_search_rebinds_new_source") {
            let id = "new_search_rebinds_new_source"
            await first(id)
            repository.replace(Data("fresh-source-B".utf8))
            await search("new-explicit-search", ids: [11,12])
            repository.set(query: "new-explicit-search", offset: 2, reply: .page(page([13])))
            await next()
            check(model.results.map(\.id) == [11,12,13].map { hit($0).stableHitID },
                  "explicit new search can establish a new first-page source")
            check(repository.requests.suffix(2).map { $0.request.offset } == [0,2],
                  "a new source starts at zero and owns its own offset")
        }
        await run("clear_removes_previous_source_pin") {
            let id = "clear_removes_previous_source_pin"
            await first(id)
            model.clear()
            let calls = repository.requests.count
            await next()
            check(repository.requests.count == calls && model.results.isEmpty, "clear permits no continuation of the retired source")
            repository.replace(Data("after-clear".utf8))
            await search("after-clear-query", ids: [21])
            repository.set(query: "after-clear-query", offset: 1, reply: .page(page([22])))
            await next()
            check(model.results.map(\.id) == [21,22].map { hit($0).stableHitID }, "new accepted page after clear replaces the old source pin")
        }
        await run("first_page_conversion_failure_never_binds") {
            let id = "first_page_conversion_failure_never_binds"
            setup(id); repository.dropNextMappedItem()
            await search(id)
            check(model.errorMessage == "Search result metadata count mismatch" && model.results.isEmpty && !model.hasMore,
                  "original conversion-count failure prevents first-page acceptance")
            let calls = repository.requests.count
            await next()
            check(repository.requests.count == calls, "failed first-page storage grants no continuation")
            repository.replace(Data("replacement-after-store-failure".utf8))
            await search("after-store-failure", ids: [31,32])
            repository.set(query: "after-store-failure", offset: 2, reply: .page(page([33])))
            await next()
            check(model.results.count == 3, "only a later successful first-page store binds the next source")
        }
        await run("first_page_unavailable_source_never_binds") {
            let id = "first_page_unavailable_source_never_binds"
            setup(id); repository.replace(nil)
            await search(id)
            retired(id)
            let calls = repository.requests.count
            await next()
            check(repository.requests.count == calls, "nil original fingerprint never grants pagination")
        }
        await run("first_page_replaced_before_acceptance") {
            let id = "first_page_replaced_before_acceptance"
            setup(id)
            let gate = FixtureGate(); defer { gate.release() }
            repository.set(query: id, offset: 0, reply: .held(page([1,2,3]), gate))
            model.query = id; model.search(); let first = model.fixtureCurrentTask
            await gate.waitUntilEntered()
            repository.replace(Data("first-page-replaced".utf8))
            gate.release(); await first?.value
            retired(id)
            let calls = repository.requests.count
            await next()
            check(repository.requests.count == calls, "rejected first page cannot authorize continuation")
        }
        await run("selection_and_backend_revoke_pending_page") {
            for selector in ["path", "profile", "backend"] {
                let id = "selection-\(selector)"
                await first(id)
                let gate = FixtureGate(); defer { gate.release() }
                repository.set(query: id, offset: 3, reply: .held(page([4,5]), gate))
                model.loadNextPage(); let pending = model.fixturePaginationTask
                await gate.waitUntilEntered()
                switch selector {
                case "path": OtzariaMaktabahBridge.shared.databasePath = FixtureEnvironment.root.appendingPathComponent("other-owned.sqlite").path
                case "profile": OtzariaDataProfileRegistry.activeProfileID = "other-profile"
                default: BackendCoordinator.shared.generation += 1
                }
                gate.release(); await pending?.value
                retired(selector)
            }
        }
        await run("readiness_refresh_retires_continuation") {
            let id = "readiness_refresh_retires_continuation"
            await first(id)
            let before = repository.witness
            let lexicalBefore = await OtzariaMagicDictionaryManager.shared.completedRefreshes
            model.refreshStatus()
            try await wait { model.status == .ready(documentCount: 300) && repository.witness.revision > before.revision }
            var lexicalAfter = await OtzariaMagicDictionaryManager.shared.completedRefreshes
            for _ in 0..<5000 where lexicalAfter == lexicalBefore {
                try await Task.sleep(for: .milliseconds(1))
                lexicalAfter = await OtzariaMagicDictionaryManager.shared.completedRefreshes
            }
            check(lexicalAfter > lexicalBefore && repository.witness.fingerprint == before.fingerprint,
                  "actual original refresh path invalidates the repository revision without changing final bytes")
            let calls = repository.requests.count
            repository.set(query: id, offset: 3, reply: .page(page([4,5])))
            await next()
            check(repository.requests.count == calls, "a readiness refresh cannot silently rebind a continuation")
            retired(id)
        }
        await run("original_query_configuration_is_retained") {
            let id = "original_query_configuration_is_retained"
            setup(id)
            model.selectedBookIds = [3,7]; model.negativeQuery = "לֹא"; model.matchNikud = true
            model.scope = .sameSection; model.wordMatchMode = .atLeast; model.wordMatchCount = 2
            model.searchOptions = ["מילה": ["prefix": true]]
            await search("תּוֹרָה", ids: [1,2,3])
            let original = model.originalPageLedger.snapshot.lastCommitted?.attempt.request.configuration
            model.query = "שינוי שטרם הורץ"; model.negativeQuery = ""; model.selectedBookIds = [99]
            repository.set(query: "תּוֹרָה", offset: 3, reply: .page(page([4])))
            await next()
            check(repository.requests.last?.request.query == "תּוֹרָה" && repository.requests.last?.request.bookIds == [3,7],
                  "continuation retains the original submitted query and book scope")
            check(repository.requests.last?.request.negativeQuery == "לֹא" && repository.requests.last?.request.matchNikud == true,
                  "original Hebrew options survive source binding")
            check(original != nil && model.originalPageLedger.snapshot.lastCommitted?.attempt.request.configuration == original,
                  "configuration ledger bytes remain original while only the consumed offset advances")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let report = try encoder.encode(cases)
        FileHandle.standardOutput.write(report)
        FileHandle.standardOutput.write(Data("\n".utf8))
    }
}
