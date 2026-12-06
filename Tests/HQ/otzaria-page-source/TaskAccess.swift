

// Test-only same-file accessors. No production body or access level is rewritten.
extension OtzariaTextSearchViewModel {
    var fixtureCurrentTask: Task<Void, Never>? { currentTask }
    var fixturePaginationTask: Task<Void, Never>? { paginationTask }
    var fixtureConsumedCount: Int { resultStore.consumedCount }
}
