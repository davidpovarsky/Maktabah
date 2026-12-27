// Downstream-owned strict adapter over the original Sefaria-Mobile related API.
import Foundation
import OSLog
import OtzariaActionCore

final class SefariaEmbeddedRelationshipsAdapter: LibraryRelationshipsProviding, Sendable {
    static let shared = SefariaEmbeddedRelationshipsAdapter()
    private init() {}

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        let (body, keys) = try await related(locator)
        return try Self.decodeLinks(body, reference: locator.position.description, catalogWorkKeys: keys)
    }

    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        let (body, _) = try await related(locator)
        return try Self.decodeTopics(body)
    }

    private func related(_ locator: TextLocator) async throws -> (RelatedBody, Set<String>) {
        guard locator.backend == .sefariaEmbedded, !locator.workKey.isEmpty,
              case .canonicalRef(let ref) = locator.position,
              ref == locator.workKey || ref.hasPrefix(locator.workKey + " ") || ref.hasPrefix(locator.workKey + ", ") else {
            throw LibraryBackendError.invalidLocator
        }
        try Task.checkCancellation()
        let bridge = SefariaJSRPCBridge.shared
        if await bridge.isTransportReady {
            try await requireStableJSResources(epoch: await bridge.sessionEpoch)
        }
        try await SefariaRuntimeManager.shared.ensureReady()
        let epoch = await bridge.sessionEpoch
        guard await bridge.resourcesAreStable else { throw LibraryBackendError.staleRequest }
        try await requireStableJSResources(epoch: epoch)
        let params = String(decoding: try JSONEncoder().encode(["ref": ActionJSON.string(ref), "online": .bool(true)]), as: UTF8.self)
        // Genesis 1 alone is over 12 MB; slower networks need more than the usual time.
        let response = try await bridge.call(method: "relationships.links", paramsJson: params, generation: epoch,
                                             timeoutMs: 45_000)
        let body = try Self.decode(RelatedBody.self, from: response)
        // Fetch the actual current catalog in the same resource epoch. The
        // existing catalog adapter caches across epochs, so its cache cannot
        // establish this identity. Reuse the canonical strict decoder instead.
        let catalog = try Self.decodeResponse(await bridge.call(method: "catalog.toc", generation: epoch))
        let keys = try EmbeddedActionResponseProof.catalogWorkKeys(catalog)
        try await requireStableJSResources(epoch: epoch)
        try Task.checkCancellation()
        guard await bridge.sessionEpoch == epoch, await bridge.resourcesAreStable else {
            throw LibraryBackendError.staleRequest
        }
        guard keys.contains(locator.workKey) else { throw LibraryBackendError.invalidLocator }
        return (body, keys)
    }

    private func requireStableJSResources(epoch: UInt64) async throws {
        let nonce = UUID().uuidString
        let params = String(decoding: try JSONEncoder().encode(["nonce": nonce]), as: UTF8.self)
        let bridge = SefariaJSRPCBridge.shared
        let response = try await bridge.call(method: "runtime.actionContract", paramsJson: params,
            generation: epoch, timeoutMs: 2_000)
        guard EmbeddedActionResponseProof.matchesRuntimeResourceProof(try Self.decodeResponse(response), nonce: nonce),
              await bridge.sessionEpoch == epoch else { throw LibraryBackendError.staleRequest }
    }

    static func decodeResponse(_ response: SefariaRPCResponse) throws -> ActionJSON {
        try decode(ActionJSON.self, from: response)
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, from response: SefariaRPCResponse) throws -> Value {
        guard response.isSuccess else {
            throw response.error ?? LibraryBackendError.invalidResponse("Related RPC failed without an error payload")
        }
        guard let json = response.resultJson, json.utf8.count <= 33_554_432 else {
            throw LibraryBackendError.invalidResponse("Missing or oversized related payload")
        }
        do { return try JSONDecoder().decode(type, from: Data(json.utf8)) }
        catch { throw LibraryBackendError.invalidResponse("Malformed related payload") }
    }

    /// One row that cannot be used never costs the reader the others.
    fileprivate struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    fileprivate struct Row: Decodable {
        let link: SefariaRelationshipLinkDTO
        let sourceWorkKey: String?
        let backend: String?
        private enum CodingKeys: String, CodingKey { case sourceWorkKey, backend }

        init(from decoder: Decoder) throws {
            link = try SefariaRelationshipLinkDTO(from: decoder)
            let values = try decoder.container(keyedBy: CodingKeys.self)
            sourceWorkKey = try? values.decode(String.self, forKey: .sourceWorkKey)
            backend = try? values.decode(String.self, forKey: .backend)
        }
    }

    /// The engine answers with `{links, topics, …}`, or with the links alone.
    struct RelatedBody: Decodable {
        fileprivate let links: [Lossy<Row>]?
        fileprivate let topics: [Lossy<SefariaRelationshipTopicDTO>]?
        private enum CodingKeys: String, CodingKey { case links, topics }

        init(from decoder: Decoder) throws {
            if let rows = try? [Lossy<Row>](from: decoder) { links = rows; topics = nil; return }
            let values = try decoder.container(keyedBy: CodingKeys.self)
            links = try values.decodeIfPresent([Lossy<Row>].self, forKey: .links)
            topics = try values.decodeIfPresent([Lossy<SefariaRelationshipTopicDTO>].self, forKey: .topics)
        }
    }

    private static let logger = Logger(subsystem: "com.davidpovarsky.chavrusatext", category: "SefariaLinks")
    /// The first verses of Genesis have more than eleven thousand links.
    private static let maximumLinks = 10_000

    static func decodeLinks(_ body: RelatedBody, reference: String,
                            catalogWorkKeys: Set<String>) throws -> [LibraryRelatedSource] {
        guard var rows = body.links else {
            throw LibraryBackendError.invalidResponse("Related response has no links array")
        }
        let received = rows.count
        if received > maximumLinks {
            // Keep the commentaries; what is left out is the end of the references.
            func rank(_ row: Lossy<Row>) -> Int {
                switch row.value?.link.category { case "Commentary": 0; case "Targum": 1; default: 2 }
            }
            rows = Array((0...2).flatMap { wanted in rows.filter { rank($0) == wanted } }.prefix(maximumLinks))
        }
        // "Genesis 1:3" belongs to "Genesis 1", whose verses are the only useful anchors.
        let start = SefariaRef.rangeStart(reference)
        let section = SefariaRef.addressDepth(of: start) > 1
            ? start.lastIndex(of: ":").map { String(start[..<$0]) } ?? start : start
        var unknown: [String: Int] = [:]
        var result: [LibraryRelatedSource] = []
        result.reserveCapacity(rows.count)
        for (index, item) in rows.enumerated() {
            if index.isMultiple(of: 256) { try Task.checkCancellation() }
            guard let row = item.value, row.backend == nil || row.backend == BackendID.sefariaEmbedded.rawValue,
                  let source = row.link.sourceRef ?? row.link.ref, !source.isEmpty, source.count <= 1_000 else {
                unknown["malformed", default: 0] += 1
                continue
            }
            // A book that is newer than the bundled catalogue cannot be opened.
            guard let work = [row.sourceWorkKey, row.link.indexTitle].compactMap({ $0 }).first(where: {
                !$0.isEmpty && catalogWorkKeys.contains($0)
                    && (source == $0 || source.hasPrefix($0 + " ") || source.hasPrefix($0 + ", "))
            }) else {
                unknown[row.link.indexTitle ?? row.sourceWorkKey ?? source, default: 0] += 1
                continue
            }
            var anchors = row.link.anchorRefExpanded
            if anchors.count > 100 {
                // An essay on the whole book lists all its verses.
                anchors = anchors.filter { $0 == section || $0.hasPrefix(section + ":") }
            }
            if anchors.isEmpty { anchors = [row.link.anchorRef].compactMap { $0 } }
            let link = LibraryRelatedSource(
                locator: .init(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef(source)),
                displayRef: source, heRef: row.link.sourceHeRef ?? row.link.heRef,
                category: SefariaRef.linkCategory(row.link.category, type: row.link.type, book: work) ?? "Related",
                type: row.link.type ?? row.link.category ?? "Related",
                collectiveTitle: row.link.collectiveTitle?.en, heCollectiveTitle: row.link.collectiveTitle?.he,
                primaryText: row.link.he, translation: row.link.text,
                versionTitle: row.link.versionTitle, heVersionTitle: row.link.heVersionTitle,
                license: row.link.license, anchorRefs: anchors)
            result.append(MishnahEditionPolicy.applyingDefault(to: link))
        }
        if received > rows.count || !unknown.isEmpty {
            let skipped = unknown.sorted { $0.key < $1.key }.prefix(20).map { "\($0.key) ×\($0.value)" }.joined(separator: ", ")
            logger.notice("\(reference, privacy: .private): \(result.count) of \(received) links; skipped \(skipped, privacy: .public)")
        }
        return result
    }

    static func decodeTopics(_ body: RelatedBody) throws -> [LibraryRelatedTopic] {
        guard let rows = body.topics else {
            // A links-only response (a downloaded book) supplies no evidence of zero topics.
            throw LibraryBackendError.capabilityUnavailable
        }
        return SefariaRelationshipMapper.topics(rows.prefix(maximumLinks).compactMap(\.value))
    }
}
