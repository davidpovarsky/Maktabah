#if os(iOS)
import Foundation
import OtzariaActionCore

/// Reads the original selected Otzaria source. It neither opens a new database
/// nor creates a catalog, and never treats a title or a URL as identity proof.
@MainActor
enum MaktabahOtzariaStudySource {
    private struct Capture {
        let identity: MaktabahOtzariaWorkIdentity
        let requireCurrent: @MainActor () throws -> Void
    }

    static func resolve(_ source: MaktabahStudyLinkResolution,
                        using original: any ActionResolverDataPort,
                        invocation: ActionPortInvocation) async throws -> ActionTextRef {
        guard let bookID = source.otzariaBookID, let work = source.query.workRef else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        let captured = try capture(workKey: work.workKey, expectedBookID: bookID, invocation: invocation)
        let reference = try await source.resolveOtzaria(using: original,
            identity: captured.identity, invocation: invocation)
        try captured.requireCurrent()
        return reference
    }

    /// Wired only into the original live app facade. The default/unconfigured
    /// facade keeps its original behavior and no Core SDK policy is replaced.
    static func project(_ section: LibraryTextSection, requested: TextLocator,
                        invocation: ActionPortInvocation) throws -> LibraryTextSection {
        guard requested.backend == .otzaria else { throw MaktabahStudyLinkFailure.sourceChanged }
        let captured = try capture(workKey: requested.workKey, expectedBookID: 0, invocation: invocation)
        func project(_ locator: TextLocator) throws -> TextLocator {
            let reference = try ActionAppIdentityBridge.actionRef(locator)
            let projected = try captured.identity.project(reference, to: requested.workKey)
            return try ActionAppIdentityBridge.appLocator(projected)
        }
        // Copy the original payload verbatim. Only each proven same-row locator
        // is represented using the existing requested catalog identity.
        let projected = LibraryTextSection(locator: try project(section.locator),
            displayRef: section.displayRef, heRef: section.heRef,
            segments: try section.segments.map {
                .init(locator: try project($0.locator), heRef: $0.heRef,
                      primaryText: $0.primaryText, translation: $0.translation)
            }, previous: try section.previous.map(project), next: try section.next.map(project),
            versions: section.versions, links: section.links, origin: section.origin)
        try captured.requireCurrent()
        return projected
    }

    private static func capture(workKey: String, expectedBookID: Int,
                                invocation: ActionPortInvocation) throws -> Capture {
        let bridge = OtzariaMaktabahBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        guard invocation.snapshot.backend == .otzaria,
              let generation = bridge.tryGenerationSnapshot(), let path = bridge.databasePath,
              selection.url?.path.utf8.elementsEqual(path.utf8) == true else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        let requireContext: @MainActor () throws -> Void = {
            try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: .otzaria)
            guard selection == access.selectionObservation(),
                  generation == bridge.tryGenerationSnapshot(),
                  bridge.databasePath?.utf8.elementsEqual(path.utf8) == true,
                  OtzariaDataProfileRegistry.activeProfileID.utf8.elementsEqual(profile.utf8) else {
                throw MaktabahStudyLinkFailure.sourceChanged
            }
        }
        try requireContext()
        guard let book = try bridge.resolveBook(stableKey: workKey, expectedBookId: expectedBookID),
              expectedBookID == 0 || book.id == expectedBookID,
              let locator = book.backendLocator, locator.backend == .otzaria else {
            throw MaktabahStudyLinkFailure.sourceNotFound
        }
        let identity = try MaktabahOtzariaWorkIdentity(requestedWorkKey: workKey,
            resolvedBookID: book.id, resolvedWorkKey: locator.workKey)
        try requireContext()
        let requireCurrent: @MainActor () throws -> Void = {
            try requireContext()
            guard let current = try bridge.resolveBook(stableKey: workKey, expectedBookId: identity.bookID),
                  current.id == identity.bookID, let currentLocator = current.backendLocator,
                  currentLocator.backend == .otzaria,
                  currentLocator.workKey.utf8.elementsEqual(identity.canonicalWorkKey.utf8) else {
                throw MaktabahStudyLinkFailure.sourceChanged
            }
            try requireContext()
        }
        try requireCurrent()
        return .init(identity: identity, requireCurrent: requireCurrent)
    }
}
#endif
