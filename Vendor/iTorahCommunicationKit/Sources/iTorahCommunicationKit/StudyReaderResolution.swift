import Foundation

/// Owns only one adapter-initiated reader lookup. Capability RPC lookups and the
/// original Room, canonical refresh and reader lifetimes remain with their owners.
@MainActor
final class StudyReaderResolution {
    private var generation = UUID()
    private var work: Task<StudyContentResolution, Error>?

    deinit { work?.cancel() }

    func cancel() {
        generation = UUID()
        work?.cancel()
        work = nil
    }

    func perform(_ anchor: StudyShareAnchor, using resolver: StudyContentAvailabilityResolver,
                 validate: @MainActor () throws -> Bool,
                 deliver: @MainActor (StudyContentResolution) async -> Void) async throws {
        cancel()
        let id = generation
        let lookup = Task { try await resolver.resolve(anchor) }
        work = lookup
        defer { if generation == id { work = nil } }
        let resolution: StudyContentResolution
        do {
            resolution = try await withTaskCancellationHandler {
                try await lookup.value
            } onCancel: {
                lookup.cancel()
            }
        } catch is CancellationError where generation != id {
            // Unfollow, private reading or replacement stopped this reader work.
            // Parent/session cancellation still propagates to its existing owner.
            try Task.checkCancellation()
            return
        }
        try Task.checkCancellation()
        guard generation == id, try validate() else { return }
        await deliver(resolution)
    }
}
