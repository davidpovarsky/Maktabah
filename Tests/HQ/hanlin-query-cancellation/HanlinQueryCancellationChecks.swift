import Foundation

@main
struct HanlinQueryCancellationChecks {
    struct Observation: Sendable {
        let error: String?
        let ids: [String]
    }
    struct Row: Codable { let name: String; let passed: Bool; let error: String?; let ids: [String]; let loads: Int; let lists: Int }

    static func check(_ name: String, cancelled: Bool = false,
                      load: QueryStorageAction = .normal, available: QueryStorageAction = .normal,
                      error: String? = nil, ids: [String] = [], loads: Int = 0, lists: Int = 0,
                      action: @escaping @Sendable () async throws -> [MaktabahHanlinConnectionEntity]) async -> Row {
        QueryStorageFixture.shared.reset(load: load, available: available)
        let task = Task {
            if cancelled { withUnsafeCurrentTask { $0?.cancel() } }
            do { return Observation(error: nil, ids: try await action().map(\.id)) }
            catch is CancellationError { return Observation(error: "CancellationError", ids: []) }
            catch let failure as MaayanotHanlinFailure { return Observation(error: failure.rawValue, ids: []) }
            catch { return Observation(error: "other", ids: []) }
        }
        let actual = await task.value
        let calls = QueryStorageFixture.shared.calls
        return Row(name: name, passed: actual.error == error && actual.ids == ids && calls.load == loads && calls.available == lists,
                   error: actual.error, ids: actual.ids, loads: calls.load, lists: calls.available)
    }

    static func main() async throws {
        var rows: [Row] = []
        rows.append(await check("cancelled_empty_identifiers", cancelled: true, error: "CancellationError") {
            try await MaayanotHanlinConnectionQuery().entities(for: [])
        })
        rows.append(await check("cancelled_identifiers_do_not_load", cancelled: true, error: "CancellationError") {
            try await MaayanotHanlinConnectionQuery().entities(for: ["a"])
        })
        rows.append(await check("cancelled_suggestions_do_not_list", cancelled: true, error: "CancellationError") {
            try await MaayanotHanlinConnectionQuery().suggestedEntities()
        })
        rows.append(await check("cancelled_matching_do_not_list", cancelled: true, error: "CancellationError") {
            try await MaayanotHanlinConnectionQuery().entities(matching: "alpha")
        })
        rows.append(await check("cancelled_empty_matching", cancelled: true, error: "CancellationError") {
            try await MaayanotHanlinConnectionQuery().entities(matching: "")
        })
        rows.append(await check("cancellation_during_final_load", load: .cancel, error: "CancellationError", loads: 1) {
            try await MaayanotHanlinConnectionQuery().entities(for: ["a"])
        })
        rows.append(await check("cancellation_during_list", available: .cancel, error: "CancellationError", lists: 1) {
            try await MaayanotHanlinConnectionQuery().suggestedEntities()
        })
        rows.append(await check("load_cancellation_is_not_unavailable", load: .throwCancellation, error: "CancellationError", loads: 1) {
            try await MaayanotHanlinConnectionQuery().entities(for: ["a"])
        })
        rows.append(await check("list_cancellation_is_not_unavailable", available: .throwCancellation, error: "CancellationError", lists: 1) {
            try await MaayanotHanlinConnectionQuery().suggestedEntities()
        })
        rows.append(await check("storage_failure_keeps_redacted_error", load: .unavailable, error: "unavailable", loads: 1) {
            try await MaayanotHanlinConnectionQuery().entities(for: ["a"])
        })
        rows.append(await check("requested_identity_order", ids: ["b", "a"], loads: 2) {
            try await MaayanotHanlinConnectionQuery().entities(for: ["b", "a"])
        })
        rows.append(await check("suggestion_identity_order", ids: ["a", "b"], lists: 1) {
            try await MaayanotHanlinConnectionQuery().suggestedEntities()
        })
        rows.append(await check("model_search_preserved", ids: ["a"], lists: 1) {
            try await MaayanotHanlinConnectionQuery().entities(matching: "beta")
        })
        rows.append(await check("duplicate_identifiers_refused", error: "invalidScope") {
            try await MaayanotHanlinConnectionQuery().entities(for: ["a", "a"])
        })
        rows.append(await check("query_byte_limit_preserved", error: "invalidScope") {
            try await MaayanotHanlinConnectionQuery().entities(matching: String(repeating: "א", count: 257))
        })
        rows.append(await check("empty_identifiers_remain_empty") {
            try await MaayanotHanlinConnectionQuery().entities(for: [])
        })
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        print(String(decoding: try encoder.encode(rows), as: UTF8.self))
        let failures = rows.filter { !$0.passed }
        print("RESULT \(rows.count - failures.count) PASS / \(failures.count) FAIL")
        if !failures.isEmpty { exit(1) }
    }
}
