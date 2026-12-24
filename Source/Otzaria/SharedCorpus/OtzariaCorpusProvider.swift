import Foundation
import TorahInspectorCore

public extension OtzariaCorpusReader {
    /// The same concrete read/relationship mapping is shared by Notebook and
    /// Anytype/Pinkha. Registration performs no I/O and creates no search engine.
    nonisolated func providerRegistration(
        attribution: TorahSourceAttribution,
        displayName: String = "אוצריא"
    ) -> TorahProviderRegistration {
        TorahProviderRegistration(
            descriptor: .init(
                id: OtzariaCorpusIdentity.providerID,
                displayName: displayName,
                connectivity: .local,
                capabilities: Self.libraryCapabilities.union([.text, .links, .commentaries]),
                attribution: attribution,
                corpusID: OtzariaCorpusIdentity.corpusID
            ),
            read: { [weak self] request in
                guard let self else { throw TorahProviderError.unavailable(OtzariaCorpusIdentity.providerID) }
                return try await self.providerRead(request)
            },
            links: { [weak self] source in
                guard let self else { throw TorahProviderError.unavailable(OtzariaCorpusIdentity.providerID) }
                return try await self.providerLinks(source)
            },
            library: libraryAdapters
        )
    }

    private func providerRead(_ request: TorahReadRequest) async throws -> TorahResolvedText {
        let read = try await providerRows(request)
        let document = TorahTextDocument(
            providerID: OtzariaCorpusIdentity.providerID,
            requestedRef: request.reference,
            canonicalRef: read.source.canonicalRef,
            hebrewRef: read.lines.first?.heRef,
            sectionRef: read.source.canonicalRef,
            hebrewSectionRef: read.lines.first?.heRef,
            segments: read.lines.enumerated().map { ordinal, line in
                TorahTextSegment(
                    canonicalRef: OtzariaCorpusIdentity.lineReference(bookID: read.book.id, lineIndex: line.lineIndex),
                    hebrewRef: line.heRef, text: line.text, ordinal: ordinal + 1
                )
            },
            // Preserve the original Otzaria mapper's display convention. The
            // canonical edition above is independent of this display metadata.
            version: .init(language: "he", versionTitle: read.book.metadata.title,
                           license: read.attribution.first?.license),
            rawProviderPayload: try OtzariaCorpusProvenance(read: read).encodedPayload()
        )
        return .init(source: read.source, document: document)
    }

    private func providerRows(_ request: TorahReadRequest) async throws -> OtzariaCorpusRead {
        // This original reader returns only existing base rows. It has no
        // missing-segment substitution path, so disabling fill preserves the
        // same projection. Keep the original language admission unchanged.
        guard request.textRequest.language == TorahTextRequest().language else {
            throw TorahProviderError.capabilityUnavailable(OtzariaCorpusIdentity.providerID)
        }
        let address = try OtzariaCorpusAddress(reference: request.reference)
        if let expected = request.expectedSource {
            try expected.validate()
            guard expected.providerID.utf8.elementsEqual(OtzariaCorpusIdentity.providerID.utf8),
                  expected.editionID.utf8.elementsEqual(OtzariaCorpusEdition.baseLineContent.rawValue.utf8),
                  expected.canonicalRef.utf8.elementsEqual(request.reference.utf8) else {
                throw TorahProviderError.staleSource
            }
        }
        let catalog = try await catalog()
        let candidates = catalog.books.filter { $0.id == address.bookID }
        guard candidates.count == 1, let book = candidates.first else {
            throw TorahProviderError.invalidRequest("The original corpus has no unambiguous book at this address.")
        }
        if let expected = request.expectedSource {
            guard expected.stableBookID.utf8.elementsEqual(book.stableBookID.utf8),
                  expected.profileID?.utf8.elementsEqual(book.generation.profileID.utf8) == true,
                  expected.generationID?.utf8.elementsEqual(book.generation.id.utf8) == true else {
                throw TorahProviderError.staleSource
            }
        }
        let value = try await read(
            book, startingAtLineIndex: address.startLine, endingAtLineIndex: address.endLine,
            limit: address.endLine - address.startLine + 1
        )
        guard request.expectedSource == nil || request.expectedSource == value.source else {
            throw TorahProviderError.staleSource
        }
        return value
    }

    private func providerLinks(_ source: TorahSourceReference) async throws -> [TorahLinkedSource] {
        // Legacy TorahLinkedSource cannot echo generation. Re-resolve the exact
        // incoming identity and fence every original link query with its token.
        let read = try await providerRows(.init(source: source))
        var result: [TorahLinkedSource] = []
        var seen = Set<Data>()
        for line in read.lines {
            try Task.checkCancellation()
            let page = try await links(read.book, lineIndex: line.lineIndex)
            for linked in page.sources {
                let category = linked.linkedCategoryPath.joined(separator: " / ")
                let classification = OtzariaRelationshipClassifier.classify(
                    category: category, type: linked.connectionType
                )
                let value = TorahLinkedSource(
                    sourceRef: OtzariaCorpusIdentity.lineReference(bookID: linked.linkedBookId,
                                                                  lineIndex: linked.linkedLineIndex),
                    sourceHebrewRef: linked.heRef,
                    category: classification.displayCategory,
                    type: classification.displayType,
                    workTitle: linked.bookTitle,
                    hebrewText: linked.text,
                    license: page.attribution.first?.license,
                    canonicalBookID: OtzariaCorpusIdentity.stableBookID(
                        bookID: linked.linkedBookId, filePath: linked.bookPath
                    ),
                    anchorRefs: [OtzariaCorpusIdentity.lineReference(bookID: read.book.id, lineIndex: line.lineIndex)],
                    relationshipKind: classification.relationshipKind,
                    semanticCategory: classification.semanticCategory
                )
                if seen.insert(Data(value.id.utf8)).inserted { result.append(value) }
                guard result.count <= 2_000 else {
                    throw TorahProviderError.invalidRequest("Read a smaller source range for relationships.")
                }
            }
        }
        // Reject generation/edition changes across a range's separate legacy
        // relationship calls before returning their non-provenance output.
        _ = try await providerRows(.init(source: source))
        try Task.checkCancellation()
        return result
    }
}
