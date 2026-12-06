// This fixture extends the unchanged refresh boundary fixture in the same
// compiler file. It does not replace or modify any original product controller.
extension ZayitSearchArtifactService {
    func failInstall(_ request: Request, _ error: any Error) throws {
        guard let continuation = installWaiters.removeValue(forKey: request.id) else {
            throw RefreshFixtureError(description: "No held installation to fail")
        }
        installProgress.removeValue(forKey: request.id)
        continuation.resume(throwing: error)
    }
}

struct InstallFixtureFailure: LocalizedError, Sendable {
    var errorDescription: String? { "Fixture transport failure" }
}

// The original progress callback creates a native Task. Task.init copies task
// locals in the installed Swift interface. This token is released only after
// that task has completed, including the path that discards stale publication.
// No sleeps, product hook, or mirrored source predicate acknowledges completion.
final class ProgressTaskLifetime: Sendable {
    let completion: AsyncStream<String>.Continuation
    init(_ completion: AsyncStream<String>.Continuation) { self.completion = completion }
    deinit {
        completion.yield("progress task retired")
        completion.finish()
    }
}

enum ProgressTaskScope {
    @TaskLocal static var lifetime: ProgressTaskLifetime?
}

func emitAndDrainProgress(_ request: ZayitSearchArtifactService.Request,
                          _ state: ZayitSearchPackageState) async throws {
    let retired = AsyncStream<String>.makeStream()
    try await ProgressTaskScope.$lifetime.withValue(ProgressTaskLifetime(retired.continuation)) {
        try await ZayitSearchArtifactService.shared.emitProgress(request, state)
    }
    _ = try await nextValue(retired.stream, label: "native inherited progress task retirement")
}
