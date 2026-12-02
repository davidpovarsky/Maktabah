// Declared outer-publication seam, not a replacement action implementation.
// Every call delegates to the retained, source-hash-verified original actor.
// Faults run only after the original inner action has completed and returned,
// making the consumer's independent outer witness observable.
import Foundation
import OtzariaActionCore
import MaktabahBackgroundCore

@MainActor final class BackgroundActionSession {
    private let original: MaktabahBackgroundCore.BackgroundActionSession
    static let readActions = MaktabahBackgroundCore.BackgroundActionSession.readActions
    init(backend: ActionBackendID, executor: ActionExecutor) {
        original = .init(backend: backend, executor: executor)
    }
    func execute(action: String, arguments: ActionObject = [:]) async throws -> ActionResult {
        try await original.execute(action: action, arguments: arguments)
    }
    func resolveWorks(query: String? = nil, reference: ActionWorkRef? = nil) async throws -> [BackgroundResolvedWork] {
        let result = try await original.resolveWorks(query: query, reference: reference)
        try ReadingSourceFixture.afterResolvedWorks?()
        return result
    }
    func resolveReference(_ text: String) async throws -> [BackgroundResolvedLocation] {
        try await original.resolveReference(text)
    }
    func section(at locator: ActionTextRef, maximumSegments: Int = 32) async throws -> ActionSourceTextSection {
        let result = try await original.section(at: locator, maximumSegments: maximumSegments)
        try ReadingSourceFixture.afterActionSection?()
        return result
    }
    func tableOfContents(for work: ActionWorkRef, limit: Int = 100) async throws -> BackgroundPage<ActionSourceSectionEntry> {
        try await original.tableOfContents(for: work, limit: limit)
    }
    func search(_ query: ActionSearchQuery) async throws -> ActionSearchPage {
        try await original.search(query)
    }
    func related(to locator: ActionTextRef, limit: Int = 25) async throws -> BackgroundPage<ActionRelatedSource> {
        try await original.related(to: locator, limit: limit)
    }
}
