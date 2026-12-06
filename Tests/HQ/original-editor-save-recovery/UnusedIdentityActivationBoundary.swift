import Foundation

// The retained LocalAnnotationEditorBoundary already doubles unrelated library
// identity lookups. Current whole MaktabahUserDataEnvironment also references
// activation methods; those are not part of this G4 fixture and must never run.
// Original Environment/Storage/FileLease/Repository/SQLite are compiled whole.
private enum UnusedIdentityActivationBoundaryError: Error { case notExecuted }

extension LegacyIdentityRegistry {
    func activateSharedStorage(at url: URL, mayMigrate: Bool) throws {
        throw UnusedIdentityActivationBoundaryError.notExecuted
    }
}

struct QualifiedLocatorStore: Sendable {
    static let shared = Self()
    func activateSharedStorage(at url: URL, mayMigrate: Bool) throws {
        throw UnusedIdentityActivationBoundaryError.notExecuted
    }
}
