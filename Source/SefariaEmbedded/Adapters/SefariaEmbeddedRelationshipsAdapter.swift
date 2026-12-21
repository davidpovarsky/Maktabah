// Downstream-owned strict adapter over the original Sefaria-Mobile related API.
import Foundation
import OtzariaActionCore

final class SefariaEmbeddedRelationshipsAdapter: LibraryRelationshipsProviding, Sendable {
    static let shared = SefariaEmbeddedRelationshipsAdapter()
    private let network = SefariaNetworkState()
    private init() {
        Task { [network] in await network.start() }
    }

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        let (body, keys) = try await related(locator)
        return try Self.decodeLinks(body, catalogWorkKeys: keys)
    }

    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        #if targetEnvironment(simulator) && !MAKTABAH_EXTENSION
        let env = ProcessInfo.processInfo.environment
        if let pin = env["MAKTABAH_INTERNAL_TOPIC_SHA256"] {
            guard let catalog = env["MAKTABAH_INTERNAL_CATALOG_SHA256"], catalog.count == 64,
                  locator.backend == .sefariaEmbedded, !locator.workKey.isEmpty,
                  case .canonicalRef(let ref) = locator.position, !ref.contains("\0"),
                  ref.hasPrefix(locator.workKey + " ") || ref.hasPrefix(locator.workKey + ", "),
                  let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                throw LibraryBackendError.invalidLocator
            }
            let bridge = SefariaJSRPCBridge.shared
            try await SefariaRuntimeManager.shared.ensureReady()
            let epoch = await bridge.sessionEpoch
            try await requireStableJSResources(epoch: epoch)
            let source = try Self.decodeResponse(await bridge.call(method: "text.source",
                paramsJson: String(decoding: try JSONEncoder().encode(["ref": ref, "catalogSHA256": catalog]), as: UTF8.self),
                generation: epoch))
            guard source.object?["catalogSHA256"]?.string == catalog,
                  source.object?["title"]?.string == locator.workKey,
                  source.object?["editionId"]?.string?.isEmpty == false else {
                throw LibraryBackendError.capabilityUnavailable
            }
            let section = try await SefariaEmbeddedTextAdapter.shared.section(at: locator)
            guard section.origin == .offline, section.segments.contains(where: {
                $0.locator == locator && !$0.primaryText.isEmpty
            }) else { throw LibraryBackendError.capabilityUnavailable }
            let file = documents.resolvingSymlinksInPath().appendingPathComponent("MaktabahInternal/resources.sqlite")
            let result = try await Task.detached(priority: .userInitiated) {
                try EmbeddedTopicSample.lookup(file, pin: pin, reference: ref)
            }.value
            try await requireStableJSResources(epoch: epoch)
            try Task.checkCancellation()
            return result
        }
        #endif
        let (body, _) = try await related(locator)
        return try Self.decodeTopics(body)
    }

    private func related(_ locator: TextLocator) async throws -> (ActionJSON, Set<String>) {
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
        let offline = await network.isOffline()
        let params = String(decoding: try JSONEncoder().encode(["ref": ActionJSON.string(ref), "online": .bool(!offline)]), as: UTF8.self)
        let response = try await bridge.call(method: "relationships.links", paramsJson: params, generation: epoch)
        let body = try Self.decodeResponse(response)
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
        guard response.isSuccess else {
            throw response.error ?? LibraryBackendError.invalidResponse("Related RPC failed without an error payload")
        }
        guard let json = response.resultJson, json.utf8.count <= 16_777_216 else {
            throw LibraryBackendError.invalidResponse("Missing or oversized related payload")
        }
        do { return try JSONDecoder().decode(ActionJSON.self, from: Data(json.utf8)) }
        catch { throw LibraryBackendError.invalidResponse("Malformed related payload") }
    }

    static func decodeLinks(_ body: ActionJSON, catalogWorkKeys: Set<String>) throws -> [LibraryRelatedSource] {
        let rows: [ActionJSON]
        if let array = body.array { rows = array }
        else if let array = body.object?["links"]?.array { rows = array }
        else { throw LibraryBackendError.invalidResponse("Related response has no links array") }
        guard rows.count <= 10_000 else { throw LibraryBackendError.invalidResponse("Too many related sources") }
        return try rows.map { row in
            try Task.checkCancellation()
            guard let value = row.object else { throw LibraryBackendError.invalidResponse("Malformed related source") }
            let source = try optionalString(value, "sourceRef") ?? optionalString(value, "ref")
            guard let source, !source.isEmpty, source.count <= 1_000,
                  let work = try optionalString(value, "sourceWorkKey"), !work.isEmpty,
                  catalogWorkKeys.contains(work),
                  source == work || source.hasPrefix(work + " ") || source.hasPrefix(work + ", ") else {
                throw LibraryBackendError.invalidResponse("Related source has no proven catalog work identity")
            }
            if let backend = try optionalString(value, "backend"), backend != BackendID.sefariaEmbedded.rawValue {
                throw LibraryBackendError.invalidResponse("Foreign related-source backend")
            }
            let category = try optionalString(value, "category") ?? "Related"
            let type = try optionalString(value, "type") ?? category
            let collective = value["collectiveTitle"]
            let title: String?, heTitle: String?
            if let object = collective?.object {
                title = try optionalString(object, "en"); heTitle = try optionalString(object, "he")
            } else {
                title = try optionalString(value, "collectiveTitle"); heTitle = nil
            }
            let anchor = try optionalString(value, "anchorRef")
            let expandedAnchors: [String]
            if let expanded = value["anchorRefExpanded"], expanded != .null {
                if let array = expanded.array {
                    guard array.count <= 10_000 else { throw LibraryBackendError.invalidResponse("Too many expanded anchors") }
                    expandedAnchors = try array.map { item in
                        guard let ref = item.string, !ref.isEmpty, ref.utf8.count <= 4_096 else {
                            throw LibraryBackendError.invalidResponse("Malformed expanded anchor")
                        }
                        return ref
                    }
                } else if let ref = expanded.string, !ref.isEmpty, ref.utf8.count <= 4_096 {
                    expandedAnchors = [ref]
                } else { throw LibraryBackendError.invalidResponse("Malformed expanded anchors") }
            } else { expandedAnchors = [] }
            return try LibraryRelatedSource(
                locator: .init(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef(source)),
                displayRef: source,
                heRef: optionalString(value, "sourceHeRef") ?? optionalString(value, "heRef"),
                category: category, type: type, collectiveTitle: title, heCollectiveTitle: heTitle,
                primaryText: optionalString(value, "he"), translation: optionalString(value, "text"),
                versionTitle: optionalString(value, "versionTitle"), heVersionTitle: optionalString(value, "heVersionTitle"),
                license: optionalString(value, "license"),
                anchorRefs: expandedAnchors.isEmpty ? (anchor.map { [$0] } ?? []) : expandedAnchors)
        }
    }

    static func decodeTopics(_ body: ActionJSON) throws -> [LibraryRelatedTopic] {
        guard let rows = body.object?["topics"]?.array else {
            // A links-only response supplies no evidence of zero topics.
            throw LibraryBackendError.capabilityUnavailable
        }
        guard rows.count <= 10_000 else { throw LibraryBackendError.invalidResponse("Too many related topics") }
        return try rows.map { row in
            guard let value = row.object,
                  let slug = try optionalString(value, "topic") ?? optionalString(value, "slug"),
                  !slug.isEmpty else { throw LibraryBackendError.invalidResponse("Malformed related topic") }
            return try .init(slug: slug, titleHe: optionalString(value, "he"),
                titleEn: optionalString(value, "title") ?? optionalString(value, "en"))
        }
    }

    private static func optionalString(_ value: ActionObject, _ key: String) throws -> String? {
        guard let item = value[key], item != .null else { return nil }
        guard let text = item.string, text.utf8.count <= 1_048_576 else {
            throw LibraryBackendError.invalidResponse("Invalid related string field: " + key)
        }
        return text
    }
}

#if targetEnvironment(simulator) && !MAKTABAH_EXTENSION
import SQLite3
import CryptoKit

// Only the simulator fixture may open this independently pinned, private sample.
enum EmbeddedTopicSample {
    struct Address: Decodable {
        let format: Int
        let work: String
        let nodes: [String]
        let numbers: [String]
    }

    static func lookup(_ url: URL, pin: String, reference: String) throws -> [LibraryRelatedTopic] {
        let error = LibraryBackendError.capabilityUnavailable
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
              info.isRegularFile == true, let size = info.fileSize, size > 0, size <= 100_000_000,
              pin.count == 64, let space = reference.lastIndex(of: " ") else { throw error }
        let prefix = String(reference[...space])
        let numbers = reference[reference.index(after: space)...].components(separatedBy: ":")
        guard !prefix.isEmpty, let last = numbers.last, let point = Int(last), point > 0,
              String(point) == last else { throw error }
        let data = try Data(contentsOf: url)
        guard data.count == size, SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == pin else {
            throw error
        }

        // Query exactly the authenticated bytes, never an adjacent journal or a replacement inode.
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: directory) }
        let copy = directory.appendingPathComponent("topics.sqlite")
        try data.write(to: copy, options: .withoutOverwriting)
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(copy.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw error }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = """
            SELECT DISTINCT c.ref, c.start, c.end, r.id, r.titles
            FROM citation c JOIN resource r ON r.id=c.resource_id
            WHERE r.kind='topic' AND r.id LIKE 'topic:%'
            AND (c.ref=?1 OR (instr(c.ref,?2)=1 AND instr(c.ref,'-')>0))
            AND (SELECT value FROM meta WHERE key='format')='canonical-1'
            AND (SELECT value FROM meta WHERE key='scope')='internal-review-only'
            ORDER BY r.id, c.ref
            """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_bind_text(stmt, 1, reference, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK,
              sqlite3_bind_text(stmt, 2, prefix, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK else { throw error }
        func field(_ index: Int32) throws -> String {
            guard let value = sqlite3_column_text(stmt, index) else { throw error }
            return String(cString: value)
        }
        var result = [LibraryRelatedTopic]()
        var seen = Set<String>()
        let decoder = JSONDecoder()
        while true {
            let status = sqlite3_step(stmt)
            if status == SQLITE_DONE { break }
            guard status == SQLITE_ROW else { throw error }
            let source = try field(0)
            let a = try decoder.decode(Address.self, from: Data(field(1).utf8))
            let b = try decoder.decode(Address.self, from: Data(field(2).utf8))
            guard a.format == 1, b.format == 1, a.work == b.work, a.nodes == b.nodes,
                  a.numbers.dropLast() == numbers.dropLast(), b.numbers.dropLast() == numbers.dropLast(),
                  let lo = Int(a.numbers.last ?? ""), let hi = Int(b.numbers.last ?? ""),
                  lo <= point, point <= hi else { continue }
            // Exact addresses and explicit ranges wholly inside this named section.
            let base = prefix + a.numbers.joined(separator: ":")
            guard (source == reference && lo == hi) ||
                  source == base + "-" + String(hi) || source == base + "-" + b.numbers.joined(separator: ":") else { continue }
            let slug = String(try field(3).dropFirst(6))
            let titles = try decoder.decode([String:String].self, from: Data(field(4).utf8))
            if !slug.isEmpty, seen.insert(slug).inserted, titles["he"] != nil || titles["en"] != nil {
                result.append(.init(slug: slug, titleHe: titles["he"], titleEn: titles["en"]))
            }
        }
        guard !result.isEmpty else { throw error }
        return result
    }
}
#endif
