import Foundation
import OtzariaActionCore
import TorahLibraryKit

/// App-owned adaptation to the existing source resolver, not a second catalog
/// or resolver. The real registered provider must prove the requested source.
struct MaktabahStudyLinkResolution: Sendable {
    let request: MaktabahStudyLinkRequest
    let query: ActionResolveReferenceQuery
    private let expectedLine: Int64?
    let otzariaBookID: Int?

    init(request: MaktabahStudyLinkRequest) throws {
        let original = request.original
        let locator = original.locator
        guard original.action == .open else { throw MaktabahStudyLinkFailure.unsupportedAction }
        // "default" is the original legacy unversioned-source contract. It is
        // never interpreted as a native profile ID or a provider epoch.
        guard MaktabahStudyLinkRequest.sameBytes(original.generation, "default"),
              MaktabahStudyLinkRequest.sameBytes(locator.corpusGeneration, original.generation) else {
            throw MaktabahStudyLinkFailure.unsupportedGeneration
        }
        guard locator.versionID == nil else { throw MaktabahStudyLinkFailure.unsupportedVersion }
        guard locator.editionID == nil else { throw MaktabahStudyLinkFailure.unsupportedEdition }

        if MaktabahStudyLinkRequest.sameBytes(locator.providerID, "otzaria") {
            guard MaktabahStudyLinkRequest.sameBytes(locator.corpusID, "canonical") else {
                throw MaktabahStudyLinkFailure.unsupportedCorpus
            }
            guard locator.positionKind == .line,
                  let line = Int64(locator.positionValue), line >= 0, Int(exactly: line) != nil,
                  MaktabahStudyLinkRequest.sameBytes(locator.positionValue, String(line)),
                  locator.workKey.hasPrefix("book:"),
                  let book = Int64(locator.workKey.dropFirst(5)), book > 0, Int(exactly: book) != nil,
                  MaktabahStudyLinkRequest.sameBytes(locator.workKey, "book:\(book)") else {
                throw MaktabahStudyLinkFailure.unsupportedPosition
            }
            // Retain the producer's complete source identity. The live app
            // proves its original unique book row before mapping to the actual
            // catalog key and asking the original provider to prove the line.
            query = .init(backend: .otzaria,
                workRef: .init(backend: .otzaria, workKey: locator.workKey), section: locator.positionValue)
            expectedLine = line
            otzariaBookID = Int(book)
        } else if MaktabahStudyLinkRequest.sameBytes(locator.providerID, "sefaria") {
            guard MaktabahStudyLinkRequest.sameBytes(locator.corpusID, "sefaria_canonical") else {
                throw MaktabahStudyLinkFailure.unsupportedCorpus
            }
            // Hanlin's original Sefaria provider uses its full canonical ref as
            // the work identity. Only the original receiving provider may map
            // it to its catalog work; the optional display title is never used.
            guard locator.positionKind == .canonicalRef,
                  !locator.positionValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  locator.positionValue.count <= 1_000,
                  MaktabahStudyLinkRequest.sameBytes(locator.workKey, locator.positionValue) else {
                throw MaktabahStudyLinkFailure.unsupportedPosition
            }
            query = .init(backend: .sefaria, text: locator.positionValue)
            expectedLine = nil
            otzariaBookID = nil
        } else {
            throw MaktabahStudyLinkFailure.unsupportedProvider
        }
        self.request = request
    }

    /// The actual original source row maps the legacy producer ID to the
    /// receiving catalog's existing key. Core still validates that real source.
    func resolveOtzaria(using original: any ActionResolverDataPort,
                        identity: MaktabahOtzariaWorkIdentity,
                        invocation: ActionPortInvocation) async throws -> ActionTextRef {
        guard query.backend == .otzaria, invocation.snapshot.backend == .otzaria,
              let expectedLine, let otzariaBookID, identity.bookID == otzariaBookID,
              MaktabahStudyLinkRequest.sameBytes(identity.requestedWorkKey, request.original.locator.workKey),
              MaktabahStudyLinkRequest.sameBytes(identity.legacyWorkKey, request.original.locator.workKey) else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        try Task.checkCancellation()
        let requested = ActionTextRef(backend: .otzaria, workKey: identity.canonicalWorkKey,
                                      position: .legacyLine(expectedLine))
        let validated = try await original.validate(requested, invocation: invocation)
        try Task.checkCancellation()
        guard validated.backend == .otzaria,
              MaktabahStudyLinkRequest.sameBytes(validated.workKey, identity.canonicalWorkKey),
              validated.catalogRevision == nil, validated.dataRevision == nil,
              case .legacyLine(let line) = validated.position, line == expectedLine else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        return validated
    }

    func resolve(using original: any ActionResolverDataPort,
                 invocation: ActionPortInvocation) async throws -> ActionTextRef {
        guard invocation.snapshot.backend == query.backend else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        try Task.checkCancellation()
        let result = try await original.referenceCandidates(query, invocation: invocation)
        try Task.checkCancellation()
        return try requireExactReference(result)
    }

    /// Recheck the concrete source returned by the original resolver. Swift's
    /// canonical-equivalent String equality must not fold opaque source IDs.
    func requireExactReference(_ result: ActionResolution<ActionTextRef>) throws -> ActionTextRef {
        let reference: ActionTextRef
        switch result {
        case .unique(let value): reference = value
        case .ambiguous: throw MaktabahStudyLinkFailure.ambiguousSource
        case .notFound: throw MaktabahStudyLinkFailure.sourceNotFound
        }
        guard reference.backend == query.backend,
              reference.catalogRevision == nil, reference.dataRevision == nil else {
            throw MaktabahStudyLinkFailure.sourceChanged
        }
        if let expectedLine {
            guard MaktabahStudyLinkRequest.sameBytes(reference.workKey, request.original.locator.workKey),
                  case .legacyLine(let actualLine) = reference.position, actualLine == expectedLine else {
                throw MaktabahStudyLinkFailure.sourceChanged
            }
        } else {
            guard !reference.workKey.isEmpty,
                  case .canonicalRef(let actualReference) = reference.position,
                  MaktabahStudyLinkRequest.sameBytes(actualReference, request.original.locator.positionValue) else {
                throw MaktabahStudyLinkFailure.sourceChanged
            }
        }
        return reference
    }
}
