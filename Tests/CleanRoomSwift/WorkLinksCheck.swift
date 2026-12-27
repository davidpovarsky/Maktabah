#if os(Linux) && EDITION_SEARCH_CHECKS && EDITION_ARCHIVE_CHECKS
import Foundation

@main enum WorkLinksCheck {
    struct Input: Decodable {
        struct Blob: Decodable {
            let payload, signature: Data
            let pin: String
        }
        let bookPublicKey, bookPayload, bookSignature, publicKey: Data
        let catalogSHA256, reviewSHA256, sourceSHA256: String
        let cases: [[String]]
        let valid, changed, wrongDomain: Blob
    }

    static func reject(_ check: () async throws -> Void) async {
        do { try await check(); fatalError("unexpected acceptance") } catch {}
    }

    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
        let url = root.appendingPathComponent("work-links.json")
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf: root.appendingPathComponent("fixture.json")))
        let base = try SefariaEmbeddedTextAdapter.signedEditionReader(root: root, payload: input.bookPayload,
            signature: input.bookSignature, authority: .init(ed25519PublicKey: input.bookPublicKey,
                catalogSHA256: input.catalogSHA256, reviewSHA256: input.reviewSHA256, scope: "INTERNAL_ONLY"))
        func attach(_ blob: Input.Blob, source: String? = nil, catalog: String? = nil) throws -> SefariaEmbeddedTextAdapter {
            try base.withWorkLinks(root: root, authority: .init(ed25519PublicKey: input.publicKey,
                scope: "INTERNAL_ONLY", catalogSHA256: catalog ?? input.catalogSHA256,
                sourceSHA256: source ?? input.sourceSHA256, payloadSHA256: blob.pin, signature: blob.signature))
        }
        try input.changed.payload.write(to: url, options: .atomic)
        await reject { _ = try attach(input.valid) }
        await reject { _ = try attach(input.changed) }
        try input.valid.payload.write(to: url, options: .atomic)
        await reject { _ = try base.withWorkLinks(root: root, authority: nil) }
        await reject { _ = try attach(input.wrongDomain) }
        var altered = input.valid.signature
        altered[0] ^= 1
        await reject { _ = try attach(.init(payload: input.valid.payload, signature: altered, pin: input.valid.pin)) }
        await reject { _ = try attach(input.valid, source: input.catalogSHA256) }
        await reject { _ = try attach(input.valid, catalog: input.sourceSHA256) }
        let reader = try attach(input.valid)
        let entries = reader.mountedEditionStarts.map { $0.0 }
        precondition(input.cases.count == 20)
        for pair in input.cases {
            let entry = entries.first { $0.archiveSelection?.source.editionID == pair[0] }!
            let anchor = try reader.editionLocator(from: entry, reference: pair[2])
            let targets = try await reader.workLinkTargets(from: anchor)
            let links = try await reader.workLinks(from: anchor, targetEditionID: pair[1])
            precondition(links.count == 1 && links[0].sourceLocators == [anchor])
            let target = links[0].targetLocators[0]
            precondition(targets == [target.workKey] && target.position == .canonicalRef(pair[3]))
            precondition(target.archiveSelection?.source.editionID == pair[1])
            let opened = try await reader.section(at: target)
            let back = try await reader.section(at: links[0].sourceLocators[0])
            precondition(opened.segments.count == 1 && opened.segments[0].locator == target)
            precondition(back.segments.count == 1 && back.segments[0].locator == anchor)
            let reverse = try await reader.workLinkTargets(from: target)
            precondition(reverse.isEmpty)
            await reject { _ = try await reader.workLinks(from: anchor, targetEditionID: pair[0]) }
            await reject { _ = try await reader.workLinks(from: anchor, targetEditionID: "") }
        }
        let reopened = try attach(input.valid)
        let first = input.cases[0]
        let original = entries.first { $0.archiveSelection?.source.editionID == first[0] }!
        let anchor = try reopened.editionLocator(from: original, reference: first[2])
        let plain = TextLocator(backend: .sefariaEmbedded, workKey: anchor.workKey, position: anchor.position)
        await reject { _ = try await reopened.workLinks(from: plain, targetEditionID: first[1]) }
        let alternate = entries.first {
            $0.workKey == "sefaria:rashi-on-genesis" && $0.archiveSelection?.source.editionID != first[1]
        }!.archiveSelection!.source.editionID
        let other = try await reopened.workLinks(from: anchor, targetEditionID: alternate)
        precondition(other[0].targetLocators[0].archiveSelection?.source.editionID == alternate)
        let batch = EditionStudyRelationships(editions: reader, legacy: SefariaEmbeddedRelationshipsAdapter.shared)
        let links = try await reader.workLinks(from: anchor, targetEditionID: first[1]) + other
        let texts = try await batch.studyTexts(for: links)
        precondition(texts.count == 2)
        for link in links {
            let target = link.source.locator
            let destination = ReaderDestinationResolver.resolve(locator: target)
            precondition(destination.sectionLocator == target && destination.focusLocator == target)
            precondition(texts[link.id]?.map(\.locator) == [target])
            let opened = try await reader.section(at: target)
            precondition(LibraryStudyGraphMapper.targetSegments(in: opened, for: link).count == 1)
            for foreign in links where foreign.id != link.id {
                precondition(LibraryStudyGraphMapper.targetSegments(in: opened, for: foreign).isEmpty)
            }
        }
        let graph = LibraryStudyGraph(sectionLocator: anchor, links: links, unanchoredSources: [])
        let index = LibraryStudyPresentationIndex(graph: graph, sourceLocators: [anchor])
        precondition(index.coveringTarget(for: anchor, groups: [links[0].groupID]) == anchor.persistenceKey)
        var stale = links[0].source.locator
        stale = .init(backend: stale.backend, workKey: stale.workKey, position: .canonicalRef("wrong"),
                      archiveSelection: stale.archiveSelection)
        let invalid = LibraryStudyLink(id: "stale", sourceLocators: [anchor], targetLocators: [stale], source: links[0].source)
        await reject { _ = try await batch.studyTexts(for: [invalid]) }
        print("PASS batch, exact focus, covering row, edition isolation and stale reference")
        print("PASS 20 directed links, exact target/open/back, no inverse, wrong/missing target, tamper, scope pins, domain and signed tuple substitution")
    }
}
#endif
