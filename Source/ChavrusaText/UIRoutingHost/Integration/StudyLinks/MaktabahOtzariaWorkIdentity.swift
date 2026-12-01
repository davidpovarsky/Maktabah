import Foundation
import OtzariaActionCore

/// A checked projection of ONE row returned by the original unique resolver.
/// This is not Codable, a catalog, a persisted alias map or an access grant.
/// Its caller must retain the original database/profile lifetime independently.
struct MaktabahOtzariaWorkIdentity: Sendable {
    let requestedWorkKey: String
    let canonicalWorkKey: String
    let legacyWorkKey: String
    let bookID: Int

    init(requestedWorkKey: String, resolvedBookID: Int, resolvedWorkKey: String) throws {
        guard resolvedBookID > 0, !resolvedWorkKey.isEmpty,
              resolvedWorkKey.count <= 512, resolvedWorkKey.utf8.count <= 4_096,
              !resolvedWorkKey.utf8.contains(0) else { throw MaktabahStudyLinkFailure.sourceNotFound }
        let legacy = "book:\(resolvedBookID)"
        guard Self.same(requestedWorkKey, resolvedWorkKey) || Self.same(requestedWorkKey, legacy) else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        self.requestedWorkKey = requestedWorkKey
        canonicalWorkKey = resolvedWorkKey
        legacyWorkKey = legacy
        bookID = resolvedBookID
    }

    func project(_ locator: ActionTextRef, to workKey: String) throws -> ActionTextRef {
        guard locator.backend == .otzaria,
              belongs(locator.workKey), belongs(workKey),
              case .legacyLine(let line) = locator.position, line >= 0 else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        return .init(backend: .otzaria, workKey: workKey, position: locator.position,
                     catalogRevision: locator.catalogRevision, dataRevision: locator.dataRevision)
    }

    private func belongs(_ key: String) -> Bool {
        Self.same(key, canonicalWorkKey) || Self.same(key, legacyWorkKey)
    }

    private static func same(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }
}
