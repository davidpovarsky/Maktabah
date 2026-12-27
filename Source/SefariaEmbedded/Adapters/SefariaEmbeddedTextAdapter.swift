//
//  SefariaEmbeddedTextAdapter.swift
//  Maktabah
//
//  Downstream-owned adapter providing full reading units, structured segments,
//  and version metadata directly from Sefaria-Mobile's offlineOnline.loadText().
//

import Foundation
#if !os(Linux) || EDITION_SEARCH_CHECKS
import SQLite3
#endif

/// The embedded reader refuses more than 16 reads at once, and restoring many
/// open tabs asks for more. The rest wait here for their turn.
private actor SefariaEmbeddedReadQueue {
    static let shared = SefariaEmbeddedReadQueue()
    private var free = 8
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func enter() async {
        if free > 0 { free -= 1; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func leave() {
        if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() }
    }
}

final class SefariaEmbeddedTextAdapter: LibraryTextProviding, LibraryMetadataProviding, Sendable {
    static let shared = SefariaEmbeddedTextAdapter()

    private let editionArchive: SefariaEditionArchive?
    private let graph: SefariaEditionArchive.Relationships?
    private struct WorkPoint: Codable, Sendable {
        let sourceWork, sourceRef, targetWork, targetRef, kind, direction: String
        let providerLine: Int
        let providerRowSHA256: String
    }

    private struct WorkLinks: Codable, Sendable {
        let schema, catalogSHA256, sourceSHA256, scope, proof: String
        let rows: [WorkPoint]
    }

    private let workPoints: [WorkPoint]?
    var relationshipAttribution: String? { graph?.attribution }

    private init(archive: SefariaEditionArchive? = nil, graph: SefariaEditionArchive.Relationships? = nil,
                 workPoints: [WorkPoint]? = nil) {
        self.workPoints = workPoints
        editionArchive = archive
        self.graph = graph
    }

    #if !os(Linux) || (EDITION_ARCHIVE_CHECKS && canImport(CEditionFixture))
    /// Host-provided trust is independent of the selected directory. This factory
    /// mounts a reader only. A semantic pairing requires its own manifest check.
    struct EditionAuthority: Sendable {
        let ed25519PublicKey: Data
        let catalogSHA256, reviewSHA256, scope: String
    }

    static func signedEditionReader(root: URL, payload: Data, signature: Data,
                                    authority: EditionAuthority) throws -> SefariaEmbeddedTextAdapter {
        let claims = ["schema": "internal-edition-archive-v1", "rules": "exact-work-edition-ref-v1",
                      "scope": authority.scope, "catalogSHA256": authority.catalogSHA256,
                      "reviewSHA256": authority.reviewSHA256]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard authority.scope == "INTERNAL_ONLY", authority.ed25519PublicKey.count == 32,
              signature.count == 64, payload.count <= 4096, try encoder.encode(claims) == payload
        else { throw LibraryBackendError.invalidLocator }
        let message = Data("Maktabah internal edition archive admission v1\0".utf8) + payload
        #if os(Linux)
        let valid = editionFixtureVerify(Array(authority.ed25519PublicKey), Array(signature),
                                         Array(message), message.count) == 1
        #else
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: authority.ed25519PublicKey)
        let valid = key.isValidSignature(signature, for: message)
        #endif
        guard valid else { throw LibraryBackendError.invalidLocator }
        return try .init(archive: SefariaEditionArchive(root: root, catalogSHA256: authority.catalogSHA256,
                                                       reviewSHA256: authority.reviewSHA256))
    }

    #if !os(Linux) || EDITION_SEARCH_CHECKS
    struct WorkLinkAuthority: Sendable {
        let ed25519PublicKey: Data
        let scope, catalogSHA256, sourceSHA256, payloadSHA256: String
        let signature: Data
    }

    /// A detached host admission authorizes only the pinned internal QA points. This
    /// companion neither expands nor replaces the edition-specific span graph.
    func withWorkLinks(root: URL, authority: WorkLinkAuthority?) throws -> SefariaEmbeddedTextAdapter {
        guard let archive = editionArchive, archive.root.path == root.path, workPoints == nil
        else { throw LibraryBackendError.invalidLocator }
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.lowercased().hasPrefix("work-links") }
        guard names == (authority == nil ? [] : ["work-links.json"])
        else { throw LibraryBackendError.invalidLocator }
        guard let authority else { return self }
        guard authority.scope == "INTERNAL_ONLY", authority.catalogSHA256 == archive.catalogSHA256,
              authority.sourceSHA256 == "abdac02c9fe25e9a4d7a77931337578b170f331204cc10cb2103769c01022169",
              authority.ed25519PublicKey.count == 32, authority.signature.count == 64
        else { throw LibraryBackendError.invalidLocator }
        let payload = try SefariaEditionArchive.read(root, workLinks: true, limit: 8192, pin: authority.payloadSHA256)
        let message = Data("maayanot.work-links.v1\0".utf8) + payload
        #if os(Linux)
        let valid = editionFixtureVerify(Array(authority.ed25519PublicKey), Array(authority.signature),
                                         Array(message), message.count) == 1
        #else
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: authority.ed25519PublicKey)
        let valid = key.isValidSignature(authority.signature, for: message)
        #endif
        guard valid else { throw LibraryBackendError.invalidLocator }
        let links = try SefariaEditionArchive.decode(WorkLinks.self, payload)
        // This hash fixes all 20 directed tuples, including raw citation pairs,
        // kind and provider CSV line numbers. Do not broaden on signer trust.
        guard links.schema == "maayanot.work-links.v1", links.scope == authority.scope,
              links.catalogSHA256 == archive.catalogSHA256, links.sourceSHA256 == authority.sourceSHA256,
              links.proof == "qa:asana:1221680959570255:receipt:19e93abc877ac457c540193b61b6febbbcf0fdd28719b206047a737bfef83636",
              links.rows.count == 20,
              try SefariaEditionArchive.digest(SefariaEditionArchive.canonical(links.rows)) ==
                "57dc3d63a95e1cfe549e89bda01107d4c5729ba3ff3de6245c1129d523eb9c29"
        else { throw LibraryBackendError.invalidLocator }
        let works = archive.workIDs
        guard links.rows.allSatisfy({ works.contains($0.sourceWork) && works.contains($0.targetWork) })
        else { throw LibraryBackendError.invalidLocator }
        return .init(archive: archive, graph: graph, workPoints: links.rows)
    }

    /// Cheap visibility hint only. A menu action still requires a verified source and target.
    func hasWorkLinkCandidate(_ anchor: TextLocator) -> Bool {
        guard let selection = anchor.archiveSelection, anchor.backend == .sefariaEmbedded,
              selection.source.catalogSHA256 == editionArchive?.catalogSHA256,
              case .canonicalRef(let ref) = anchor.position else { return false }
        return workPoints?.contains {
            $0.sourceWork.utf8.elementsEqual(anchor.workKey.utf8) && $0.sourceRef.utf8.elementsEqual(ref.utf8)
        } == true
    }

    private func matchingPoints(_ anchor: TextLocator) async throws -> [WorkPoint] {
        guard let workPoints else { throw LibraryBackendError.capabilityUnavailable }
        guard anchor.archiveSelection != nil, case .canonicalRef(let ref) = anchor.position
        else { throw LibraryBackendError.invalidLocator }
        _ = try await section(at: anchor)
        return workPoints.filter {
            $0.sourceWork.utf8.elementsEqual(anchor.workKey.utf8) && $0.sourceRef.utf8.elementsEqual(ref.utf8)
        }
    }

    func workLinkTargets(from anchor: TextLocator) async throws -> [String] {
        try await matchingPoints(anchor).map(\.targetWork)
    }

    /// Preserve the active source for back navigation. Rebind only inside the
    /// explicitly chosen edition, never to the first edition or a child address.
    func workLinks(from anchor: TextLocator, targetEditionID: String) async throws -> [LibraryStudyLink] {
        let rows = try await matchingPoints(anchor)
        guard let archive = editionArchive, !targetEditionID.isEmpty,
              let entry = archive.start(for: targetEditionID)?.0 else { throw LibraryBackendError.invalidLocator }
        let selected = rows.filter { $0.targetWork.utf8.elementsEqual(entry.workKey.utf8) }
        guard !selected.isEmpty else { throw LibraryBackendError.invalidLocator }
        return try selected.map { row in
            let target = try archive.locator(from: entry, reference: row.targetRef, exactOnly: true)
            let source = LibraryRelatedSource(locator: target, displayRef: row.targetRef, heRef: nil,
                category: "Commentary", type: row.kind, collectiveTitle: target.archiveSelection?.source.title,
                heCollectiveTitle: nil, primaryText: nil, translation: nil,
                versionTitle: target.archiveSelection?.versionTitle, heVersionTitle: nil, license: nil,
                anchorRefs: [row.sourceRef])
            return LibraryStudyLink(id: "work-links.v1|\(row.providerLine)|\(anchor.persistenceKey)|\(target.persistenceKey)",
                                    sourceLocators: [anchor], targetLocators: [target], source: source)
        }
    }

    /// External trust for a separately issued provider graph. The graph cannot
    /// admit a reader or replace the catalog already mounted by the host.
    struct GraphAuthority: Sendable {
        let ed25519PublicKey: Data
        let catalogSHA256, graphSHA256, sourceSHA256: String
    }

    func withSignedRelationships(signature: Data, authority: GraphAuthority) throws -> SefariaEmbeddedTextAdapter {
        try attachingGraph(signature: signature, authority: authority, indexed: false)
    }

    func withSignedRelationshipIndex(signature: Data, authority: GraphAuthority) throws -> SefariaEmbeddedTextAdapter {
        try attachingGraph(signature: signature, authority: authority, indexed: true)
    }

    private func attachingGraph(signature: Data, authority: GraphAuthority, indexed: Bool) throws -> SefariaEmbeddedTextAdapter {
        guard let archive = editionArchive, archive.catalogSHA256 == authority.catalogSHA256,
              authority.ed25519PublicKey.count == 32, signature.count == 64,
              authority.sourceSHA256.utf8.count == 64,
              authority.sourceSHA256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { throw LibraryBackendError.invalidLocator }
        guard authority.graphSHA256.utf8.count == 64 else { throw LibraryBackendError.invalidLocator }
        let bytes = indexed ? Data(authority.graphSHA256.utf8) : try archive.graphBytes(pin: authority.graphSHA256)
        let domain = indexed ? "Maktabah internal edition graph sqlite v1\0" : "Maktabah internal edition graph v1\0"
        let message = Data(domain.utf8) + bytes
        #if os(Linux)
        let valid = editionFixtureVerify(Array(authority.ed25519PublicKey), Array(signature),
                                         Array(message), message.count) == 1
        #else
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: authority.ed25519PublicKey)
        let valid = key.isValidSignature(signature, for: message)
        #endif
        guard valid else { throw LibraryBackendError.invalidLocator }
        let graph = try indexed
            ? archive.indexedGraph(pin: authority.graphSHA256, source: authority.sourceSHA256)
            : archive.resolveGraph(bytes, source: authority.sourceSHA256)
        return .init(archive: archive, graph: graph, workPoints: workPoints)
    }
    #endif
    #endif

    #if os(Linux) && EDITION_ARCHIVE_CHECKS
    static func reviewedFixture(root: URL, catalogSHA256: String, reviewSHA256: String) throws -> SefariaEmbeddedTextAdapter {
        try .init(archive: SefariaEditionArchive(root: root, catalogSHA256: catalogSHA256, reviewSHA256: reviewSHA256))
    }
    #endif

    func section(at locator: TextLocator, editionID: String?, through end: String? = nil) async throws -> LibraryTextSection {
        #if !os(Linux) || EDITION_SEARCH_CHECKS
        if let selection = locator.archiveSelection {
            guard end == nil, editionID.map({ $0.utf8.elementsEqual(selection.source.editionID.utf8) }) ?? true
            else { throw LibraryBackendError.invalidLocator }
            return try await section(at: locator)
        }
        #endif
        guard let editionArchive else {
            guard editionID == nil, end == nil else { throw LibraryBackendError.invalidLocator }
            return try await section(at: locator)
        }
        return try editionArchive.section(at: locator, editionID: editionID, end: end)
    }

    // MARK: - LibraryTextProviding

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        #if !os(Linux) || EDITION_SEARCH_CHECKS
        if let selection = locator.archiveSelection {
            guard case .canonicalRef(let ref) = locator.position else { throw LibraryBackendError.invalidLocator }
            let hit = LibrarySearchHit(archiveSource: selection.source, locator: locator, displayRef: ref,
                                       heRef: nil, snippet: "", score: nil,
                                       versionTitle: selection.versionTitle, language: selection.language)
            return try await section(for: hit)
        }
        #endif
        if let editionArchive { return try editionArchive.section(at: locator, editionID: nil, end: nil) }
        try await SefariaRuntimeManager.shared.ensureReady()

        let canonicalRef: String
        switch locator.position {
        case .canonicalRef(let ref):
            canonicalRef = ref
        default:
            canonicalRef = locator.workKey
        }

        let params: [String: Any] = [
            "ref": canonicalRef,
            "context": true,
            "fallbackOnDefaultVersions": true,
        ]

        let paramsData = try JSONSerialization.data(withJSONObject: params)
        let paramsJson = String(data: paramsData, encoding: .utf8)

        await SefariaEmbeddedReadQueue.shared.enter()
        let response: SefariaRPCResponse
        do {
            try Task.checkCancellation()
            response = try await SefariaJSRPCBridge.shared.call(
                method: "text.load",
                paramsJson: paramsJson,
                timeoutMs: 15000
            )
        } catch {
            await SefariaEmbeddedReadQueue.shared.leave()
            throw error
        }
        await SefariaEmbeddedReadQueue.shared.leave()

        guard response.isSuccess,
              let resultJson = response.resultJson,
              let data = resultJson.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw response.error ?? LibraryBackendError.invalidResponse("Sefaria loadText returned invalid payload")
        }

        let textContent = (json["textContent"] as? [String: Any]) ?? json
        let sources = try Self.sectionVersions(json, textContent: textContent, workKey: locator.workKey)
        let sectionRef = (textContent["sectionRef"] as? String) ?? canonicalRef
        let heSectionRef = textContent["heSectionRef"] as? String

        // Segments from textContent.content: [{ segmentNumber, he, text }]
        let rawContent = (textContent["content"] as? [[String: Any]]) ?? []
        var segments: [LibraryTextSegment] = []
        let singleRef = rawContent.count == 1 ? textContent["ref"] as? String : nil

        for (idx, segDict) in rawContent.enumerated() {
            let segNum = (segDict["segmentNumber"] as? String) ?? "\(idx + 1)"
            let heText = (segDict["he"] as? String) ?? ""
            let enText = (segDict["text"] as? String)
            let segRef = (segDict["ref"] as? String) ?? singleRef.flatMap { $0 != sectionRef ? $0 : nil } ?? SefariaRef.childRef(of: sectionRef, address: segNum)
            let heRef = (segDict["heRef"] as? String) ?? heSectionRef.map { section in Int(segNum).map { SefariaRef.hebrewSegmentRef(section: section, number: $0) } ?? "\(section):\(segNum)" }

            let segLocator = TextLocator(
                backend: .sefariaEmbedded,
                workKey: locator.workKey,
                position: .canonicalRef(segRef)
            )

            segments.append(LibraryTextSegment(
                locator: segLocator,
                heRef: heRef,
                primaryText: heText,
                translation: enText
            ))
        }

        // If content array was missing, check legacy he/text string arrays
        if segments.isEmpty {
            let heArray = (textContent["he"] as? [String]) ?? []
            let enArray = (textContent["text"] as? [String]) ?? []
            let count = max(heArray.count, enArray.count)

            for i in 0..<count {
                let he = i < heArray.count ? heArray[i] : ""
                let en = i < enArray.count ? enArray[i] : nil
                let segLocator = TextLocator(
                    backend: .sefariaEmbedded,
                    workKey: locator.workKey,
                    position: .canonicalRef(SefariaRef.segmentRef(sectionRef: sectionRef, offset: i + 1))
                )
                segments.append(LibraryTextSegment(
                    locator: segLocator,
                    heRef: nil,
                    primaryText: he,
                    translation: en
                ))
            }
        }

        let prevRef = textContent["prev"] as? String
        let nextRef = textContent["next"] as? String

        let previousLocator = prevRef.map {
            TextLocator(backend: .sefariaEmbedded, workKey: locator.workKey, position: .canonicalRef($0))
        }
        let nextLocator = nextRef.map {
            TextLocator(backend: .sefariaEmbedded, workKey: locator.workKey, position: .canonicalRef($0))
        }

        let rawLinks = (json["links"] as? [[String: Any]]) ?? []
        let links: [LibraryTextLink] = rawLinks.compactMap { (linkDict: [String: Any]) -> LibraryTextLink? in
            guard let sourceRef = (linkDict["sourceRef"] as? String) ?? (linkDict["ref"] as? String) else { return nil }
            return LibraryTextLink(
                ref: sourceRef,
                heRef: linkDict["heRef"] as? String,
                category: linkDict["category"] as? String,
                type: linkDict["type"] as? String,
                anchorRef: linkDict["anchorRef"] as? String,
                sourceRef: sourceRef
            )
        }

        let rawOrigin = (json["origin"] as? String) ?? (textContent["origin"] as? String)
        let isOffline = (json["isOffline"] as? Bool) ?? (textContent["isOffline"] as? Bool) ?? false
        let origin: LibraryTextSection.Origin
        if let rawOrigin = rawOrigin, let parsed = LibraryTextSection.Origin(rawValue: rawOrigin) {
            origin = parsed
        } else {
            origin = isOffline ? .offline : .remote
        }

        guard !segments.isEmpty else {
            throw LibraryBackendError.invalidResponse("No readable text segments found for ref '\(canonicalRef)'")
        }

        let sectionLocator = TextLocator(
            backend: .sefariaEmbedded,
            workKey: locator.workKey,
            position: .canonicalRef(sectionRef)
        )

        return LibraryTextSection(
            locator: sectionLocator,
            displayRef: sectionRef,
            heRef: heSectionRef,
            segments: segments,
            previous: previousLocator,
            next: nextLocator,
            versions: sources,
            links: links,
            origin: origin
        )
    }

    // MARK: - LibraryMetadataProviding

    func versions(for workKey: String) async throws -> [TextVersionMetadata] {
        if let editionArchive { return editionArchive.versions(for: workKey) }
        try await SefariaRuntimeManager.shared.ensureReady()
        let params = ["ref": workKey]
        let paramsData = try JSONSerialization.data(withJSONObject: params)
        let paramsJson = String(data: paramsData, encoding: .utf8)

        let response = try await SefariaJSRPCBridge.shared.call(
            method: "text.versions",
            paramsJson: paramsJson
        )

        guard response.isSuccess,
              let resultJson = response.resultJson,
              let data = resultJson.data(using: .utf8),
              let versionsArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        return Self.metadata(versionsArray)
    }

    static func sectionVersions(_ body: [String: Any], textContent: [String: Any],
                                workKey: String) throws -> [TextVersionMetadata] {
        let rows = textContent["versions"] as? [[String: Any]] ?? []
        if let source = body["sourceInfo"] as? [String: Any], source["catalogSHA256"] != nil {
            guard rows.count == 1, let row = rows.first,
                  source["title"] as? String == workKey,
                  let edition = source["editionId"] as? String, !edition.isEmpty,
                  row["editionId"] as? String == edition,
                  let version = source["versionTitle"] as? String, !version.isEmpty,
                  row["versionTitle"] as? String == version,
                  let license = source["license"] as? String, !license.isEmpty,
                  row["license"] as? String == license,
                  let digest = source["sha256"] as? String, digest.utf8.count == 64,
                  row["sha256"] as? String == digest,
                  let generation = source["catalogSHA256"] as? String, generation.utf8.count == 64,
                  row["catalogSHA256"] as? String == generation else {
                throw LibraryBackendError.corruptData("Mismatched offline section edition")
            }
            return metadata([source])
        }
        return metadata(rows)
    }

    private static func metadata(_ versionsArray: [[String: Any]]) -> [TextVersionMetadata] {
        versionsArray.compactMap { (dict: [String: Any]) -> TextVersionMetadata? in
            guard let title = dict["versionTitle"] as? String else { return nil }
            let lang = (dict["language"] as? String) ?? "he"
            return TextVersionMetadata(
                title: title,
                language: lang,
                actualLanguage: dict["actualLanguage"] as? String,
                sourceURL: (dict["versionSource"] as? String).flatMap { URL(string: $0) },
                license: dict["license"] as? String,
                notes: dict["versionNotes"] as? String,
                isPrimary: (dict["isPrimary"] as? Bool) ?? false
            )
        }
    }

    #if !os(Linux) || EDITION_SEARCH_CHECKS
    struct ArchiveRelation: Sendable {
        let link: LibraryStudyLink
        let matchedSide: Int
        let kind, rawKind: String
    }

    /// The point API cannot express gaps or group distinct provider records.
    /// Study callers can retain each ordered set of anchors and targets here.
    func archiveRelations(to locator: TextLocator) async throws -> [ArchiveRelation] {
        guard let archive = editionArchive, let index = graph?.index, index.hasSpans else {
            throw LibraryBackendError.capabilityUnavailable
        }
        guard locator.archiveSelection != nil else { throw LibraryBackendError.invalidLocator }
        _ = try await section(at: locator)
        return try archive.relations(locator, index: index)
    }
    #endif

    func related(to locator: TextLocator) async throws -> [TextLocator] {
        if editionArchive != nil {
            #if !os(Linux) || EDITION_SEARCH_CHECKS
            guard let graph else { throw LibraryBackendError.capabilityUnavailable }
            if graph.index?.hasSpans == true {
                var seen = Set<String>()
                return try await archiveRelations(to: locator).flatMap { $0.link.targetLocators }
                    .filter { seen.insert($0.persistenceKey).inserted }
            }
            guard locator.archiveSelection != nil else { throw LibraryBackendError.invalidLocator }
            _ = try await section(at: locator)
            if let index = graph.index, let archive = editionArchive {
                return try archive.indexedTargets(locator, in: index)
            }
            let targets = graph.destinations[locator.persistenceKey] ?? []
            for target in targets {
                try Task.checkCancellation()
                _ = try await section(at: target)
            }
            return targets
            #else
            throw LibraryBackendError.capabilityUnavailable
            #endif
        }
        let links = try await SefariaEmbeddedRelationshipsAdapter.shared.links(for: locator)
        return links.map(\.locator)
    }
}

import ZIPFoundation
#if os(Linux)
import Glibc
import CSHA
#if EDITION_ARCHIVE_CHECKS && canImport(CEditionFixture)
import CEditionFixture
#endif
#else
import Darwin
import CryptoKit
#endif

/// Generation-local reader. Only reviewed catalog IDs and actual source
/// references enter the lookup. No title or reference ever becomes a path.
private struct SefariaEditionArchive: Sendable {
    private static let schema = "internal-edition-archive-v1"
    private static let invalid = LibraryBackendError.corruptData("Invalid private edition archive")
    private static let catalogLimit = 32 << 20
    private static let bookLimit = 128 << 20

    private struct Book: Codable, Sendable {
        let workId, editionId, title, segmentsSHA256, sha256: String
        let size: Int
    }
    private struct Catalog: Codable {
        let schema, scope, reviewSHA256: String
        let books: [String: Book]
    }
    private struct Provenance: Codable, Sendable {
        let work_id, edition_id, title, license, source_url, attribution, revision, sha256: String
        let approved: Bool
    }
    private struct Version: Codable, Sendable {
        let editionId, language, versionTitle, license, versionSource, versionNotes: String
        var metadata: TextVersionMetadata {
            .init(title: versionTitle, language: language, actualLanguage: language,
                  sourceURL: URL(string: versionSource), license: license, notes: versionNotes, isPrimary: false)
        }
    }
    private struct Index: Codable {
        let schema, workId, editionId, title: String
        let categories: [String]
        let provenance: Provenance
        let versions: [Version]
    }
    private struct Review: Encodable {
        let provenance: Provenance
        let categories: [String]
        let language, versionTitle: String
    }
    private struct Row: Codable { let ref, text: String }
    private struct Edition: Sendable {
        let book: Book
        let version: Version
        let filename, revision: String
        let firstRef: String
        let categories: [String]
    }
    fileprivate let root: URL
    private let editions: [String: Edition]
    let catalogSHA256: String

    fileprivate static func digest(_ bytes: Data) -> String {
        #if os(Linux)
        var hash = [UInt8](repeating: 0, count: 32)
        _ = bytes.withUnsafeBytes { SHA256($0.bindMemory(to: UInt8.self).baseAddress, bytes.count, &hash) }
        #else
        let hash = SHA256.hash(data: bytes)
        #endif
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    fileprivate static func canonical<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    fileprivate static func decode<T: Codable>(_ type: T.Type, _ data: Data) throws -> T {
        let value = try JSONDecoder().decode(type, from: data)
        guard try canonical(value) == data else { throw invalid }
        return value
    }

    private static func valid(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            value.utf8.allSatisfy { $0 >= 32 && $0 != 127 }
    }

    fileprivate static func read(_ root: URL, book: String? = nil, graph: Bool = false, workLinks: Bool = false,
                                 limit: Int, pin: String) throws -> Data {
        guard root.isFileURL, (root.host ?? "").isEmpty,
              root.path == root.standardizedFileURL.resolvingSymlinksInPath().path else { throw invalid }
        let directory = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard directory >= 0 else { throw invalid }
        defer { close(directory) }
        let fd: Int32
        if let book {
            let library = openat(directory, "Library", O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
            guard library >= 0 else { throw invalid }
            defer { close(library) }
            fd = openat(library, book, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        } else {
            let name = workLinks ? "work-links.json" : (graph ? "relationships.json" : "catalog.json")
            fd = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        }
        guard fd >= 0 else { throw invalid }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_size <= limit,
              let data = try handle.read(upToCount: limit + 1), data.count == info.st_size,
              digest(data) == pin else { throw invalid }
        return data
    }

    private static func contents(_ root: URL, _ name: String, _ book: Book) throws -> (Index, [Row]) {
        let key = digest(try canonical([schema, book.workId, book.editionId]))
        guard name == key + ".zip", (1...bookLimit).contains(book.size) else { throw invalid }
        let data = try read(root, book: name, limit: book.size, pin: book.sha256)
        guard data.count == book.size else { throw invalid }
        let zip = try Archive(data: data, accessMode: .read)
        let index = key + "_index.json", segments = key + ".segments.json"
        var members = [String: Data]()
        for entry in zip {
            try Task.checkCancellation()
            let limit = entry.path == index ? catalogLimit : bookLimit
            guard entry.type == .file, entry.path == index || entry.path == segments,
                  members[entry.path] == nil, entry.uncompressedSize <= UInt64(limit) else { throw invalid }
            var bytes = Data()
            let checksum = try zip.extract(entry) { chunk in
                guard chunk.count <= limit - bytes.count else { throw invalid }
                bytes.append(chunk)
            }
            guard checksum == entry.checksum, bytes.count == entry.uncompressedSize else { throw invalid }
            members[entry.path] = bytes
        }
        guard let header = members[index], let rows = members[segments],
              digest(rows) == book.segmentsSHA256 else { throw invalid }
        let records = try decode([Row].self, rows)
        guard !records.isEmpty, Set(records.map(\.ref)).count == records.count,
              records.allSatisfy({ valid($0.ref) && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw invalid }
        return (try decode(Index.self, header), records)
    }

    init(root: URL, catalogSHA256: String, reviewSHA256: String) throws {
        let bytes = try Self.read(root, limit: Self.catalogLimit, pin: catalogSHA256)
        let catalog = try Self.decode(Catalog.self, bytes)
        let library = root.appendingPathComponent("Library")
        guard catalog.schema == Self.schema, catalog.scope == "INTERNAL_ONLY",
              catalog.reviewSHA256 == reviewSHA256, !catalog.books.isEmpty,
              library.resolvingSymlinksInPath().path == library.path,
              Set(try FileManager.default.contentsOfDirectory(atPath: library.path)) == Set(catalog.books.keys)
        else { throw Self.invalid }
        var mounted = [String: Edition](), reviews = [String: Review]()
        for (name, book) in catalog.books {
            try Task.checkCancellation()
            guard mounted[book.editionId] == nil,
                  [book.title, book.workId, book.editionId].allSatisfy(Self.valid) else { throw Self.invalid }
            let (index, rows) = try Self.contents(root, name, book)
            let proof = index.provenance
            guard index.schema == Self.schema, index.versions.count == 1, let v = index.versions.first,
                  index.workId.utf8.elementsEqual(book.workId.utf8), index.editionId.utf8.elementsEqual(book.editionId.utf8),
                  index.title.utf8.elementsEqual(book.title.utf8), proof.work_id.utf8.elementsEqual(book.workId.utf8),
                  proof.edition_id.utf8.elementsEqual(book.editionId.utf8), proof.title.utf8.elementsEqual(book.title.utf8),
                  proof.approved, proof.sha256 == book.segmentsSHA256, ["PD","CC0","CC-BY","CC-BY-SA"].contains(proof.license),
                  [proof.attribution, proof.revision, proof.source_url, v.versionTitle].allSatisfy(Self.valid),
                  v.editionId.utf8.elementsEqual(book.editionId.utf8), v.language == "he", v.license == proof.license,
                  v.versionSource == proof.source_url, v.versionNotes == proof.attribution,
                  !index.categories.isEmpty, index.categories.allSatisfy({ Self.valid($0) && !$0.contains("/") })
            else { throw Self.invalid }
            reviews[book.editionId] = Review(provenance: proof, categories: index.categories,
                                             language: v.language, versionTitle: v.versionTitle)
            mounted[book.editionId] = Edition(book: book, version: v, filename: name, revision: proof.revision,
                                              firstRef: rows[0].ref, categories: index.categories)
        }
        guard try Self.digest(Self.canonical(reviews)) == reviewSHA256 else { throw Self.invalid }
        self.root = root
        self.catalogSHA256 = catalogSHA256
        self.editions = mounted
    }

    struct Relationships: Sendable {
        let attribution: String
        let destinations: [String: [TextLocator]]
        #if !os(Linux) || EDITION_SEARCH_CHECKS
        var index: RelationshipIndex? = nil
        #endif
    }

    #if !os(Linux) || EDITION_SEARCH_CHECKS
    /// The large graph is opened only for an individual lookup. The file identity
    /// below includes change time so replacing the signed generation invalidates it.
    struct RelationshipIndex: Sendable {
        let url: URL
        let identity: [UInt64]
        let approved: Set<Data>
        let byWork: [Data: [String]]
        let pin: String
        let hasSpans, explicitSuppression: Bool

        /// v2 keeps provider strings separate from the canonical connection type.
        /// This is the subset shared by graph/links.py and OtzariaLineSourcesService.
        static func validateSpans(_ db: OpaquePointer, count: String, suppression: String?) throws {
            guard suppression == "explicit" || suppression == "unavailable" else { throw invalid }
            var validCount = false
            try rows(db, """
                SELECT CAST(count(*) AS TEXT), CAST(sum(
                  typeof(rawKind)='text' AND rawKind IN
                    ('commentary','midrash','','allusion','ein mishpat','mesorat hashas',
                     'mishnah in talmud','quotation','reference','related','sifrei mitzvot')
                  AND kind=CASE WHEN rawKind='' THEN 'REFERENCE' ELSE upper(replace(rawKind,' ','_')) END
                  AND length(ra)>0 AND length(rb)>0 AND length(ca)>0 AND length(cb)>0
                  AND (raEnd IS NULL OR length(raEnd)>0) AND (rbEnd IS NULL OR length(rbEnd)>0)
                  AND (a!=b OR ra!=rb OR coalesce(raEnd,ra)!=coalesce(rbEnd,rb))
                ) AS TEXT) FROM edges
                """) { validCount = $0 == [count, count] }
            guard validCount else { throw invalid }
            try rows(db, """
                SELECT 'invalid' FROM link_suppressed_side s LEFT JOIN edges e ON e.rowid=s.linkId
                WHERE e.rowid IS NULL OR s.side NOT IN (0,1) OR s.reasonMask<=0 OR ?='unavailable' LIMIT 1
                """, [suppression ?? ""]) { _ in throw invalid }
            try rows(db, """
                SELECT 'invalid' FROM link_coverage c LEFT JOIN edges e ON e.rowid=c.linkId
                WHERE e.rowid IS NULL OR c.side NOT IN (0,1) OR c.position<1 OR length(c.startRef)=0
                   OR (c.endRef IS NOT NULL AND length(c.endRef)=0) LIMIT 1
                """) { _ in throw invalid }
        }


        private static var invalid: LibraryBackendError { SefariaEditionArchive.invalid }

        static func stamp(_ url: URL) throws -> [UInt64] {
            var info = stat()
            guard url.path == url.standardizedFileURL.resolvingSymlinksInPath().path,
                  lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                  info.st_size > 0, info.st_size <= 1 << 30,
                  ["-wal", "-journal", "-shm"].allSatisfy({ suffix in
                      var side = stat()
                      return lstat(url.path + suffix, &side) == -1 && errno == ENOENT
                  }) else { throw invalid }
            #if os(Linux)
            let changed = info.st_ctim
            #else
            let changed = info.st_ctimespec
            #endif
            return [UInt64(truncatingIfNeeded: info.st_dev), UInt64(info.st_ino), UInt64(info.st_size),
                    UInt64(truncatingIfNeeded: changed.tv_sec), UInt64(changed.tv_nsec)]
        }

        static func verify(_ url: URL, pin: String) throws -> [UInt64] {
            let identity = try stamp(url)
            let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
            guard fd >= 0 else { throw invalid }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? handle.close() }
            var st = stat()
            guard fstat(fd, &st) == 0, UInt64(truncatingIfNeeded: st.st_dev) == identity[0],
                  UInt64(st.st_ino) == identity[1] else { throw invalid }
            #if os(Linux)
            var sha = SHA256_CTX()
            SHA256_Init(&sha)
            #else
            var sha = SHA256()
            #endif
            var remaining = Int(identity[2])
            while remaining > 0 {
                try Task.checkCancellation()
                guard let part = try handle.read(upToCount: min(1 << 20, remaining)), !part.isEmpty else { throw invalid }
                remaining -= part.count
                #if os(Linux)
                _ = part.withUnsafeBytes { SHA256_Update(&sha, $0.baseAddress, part.count) }
                #else
                sha.update(data: part)
                #endif
            }
            #if os(Linux)
            var bytes = [UInt8](repeating: 0, count: 32)
            SHA256_Final(&bytes, &sha)
            #else
            let bytes = sha.finalize()
            #endif
            guard bytes.map({ String(format: "%02x", $0) }).joined() == pin, try stamp(url) == identity else { throw invalid }
            return identity
        }

        static func read<T>(_ url: URL, identity: [UInt64], _ body: (OpaquePointer) throws -> T) throws -> T {
            guard try stamp(url) == identity else { throw invalid }
            var database: OpaquePointer?
            defer { sqlite3_close(database) }
            let uri = url.absoluteString + "?mode=ro&immutable=1"
            guard sqlite3_open_v2(uri, &database, SQLITE_OPEN_URI | SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
                  let db = database, sqlite3_db_readonly(db, "main") == 1 else { throw invalid }
            _ = sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 1 << 20)
            _ = sqlite3_limit(db, SQLITE_LIMIT_ATTACHED, 0)
            var moved: Int32 = 1
            guard sqlite3_file_control(db, "main", SQLITE_FCNTL_HAS_MOVED, &moved) == SQLITE_OK, moved == 0,
                  try stamp(url) == identity,
                  sqlite3_exec(db, "PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; PRAGMA cache_size=-2048",
                               nil, nil, nil) == SQLITE_OK else { throw invalid }
            let result = try body(db)
            guard try stamp(url) == identity else { throw invalid }
            return result
        }

        static func rows(_ db: OpaquePointer, _ sql: String, _ bindings: [String] = [],
                         _ visit: ([String]) throws -> Void) throws {
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement,
                  Int(sqlite3_bind_parameter_count(stmt)) == bindings.count else { throw invalid }
            for (i, value) in bindings.enumerated() {
                let status = value.withCString { sqlite3_bind_text(stmt, Int32(i + 1), $0, -1,
                                                                    unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
                guard status == SQLITE_OK else { throw invalid }
            }
            while true {
                try Task.checkCancellation()
                let step = sqlite3_step(stmt)
                if step == SQLITE_DONE { return }
                guard step == SQLITE_ROW else { throw invalid }
                var row = [String]()
                for i in 0..<sqlite3_column_count(stmt) {
                    guard sqlite3_column_type(stmt, i) == SQLITE_TEXT, let text = sqlite3_column_text(stmt, i),
                          let value = String(bytes: UnsafeBufferPointer(start: text, count: Int(sqlite3_column_bytes(stmt, i))),
                                             encoding: .utf8), SefariaEditionArchive.valid(value) else { throw invalid }
                    row.append(value)
                }
                try visit(row)
            }
        }
    }

    func indexedGraph(pin: String, source: String) throws -> Relationships {
        let url = root.appendingPathComponent("relationships.sqlite")
        let identity = try RelationshipIndex.verify(url, pin: pin)
        let catalog = try Self.decode(Catalog.self, Self.read(root, limit: Self.catalogLimit, pin: catalogSHA256))
        var inventory = [Data: Book]()
        var byWork = [Data: [String]]()
        for book in catalog.books.values {
            guard inventory.updateValue(book, forKey: Data(book.editionId.utf8)) == nil else { throw Self.invalid }
            byWork[Data(book.workId.utf8), default: []].append(book.editionId)
        }
        return try RelationshipIndex.read(url, identity: identity) { db in
            var meta = [String: String]()
            try RelationshipIndex.rows(db, "SELECT key,value FROM meta") { row in
                guard meta.count < 32, meta.updateValue(row[1], forKey: row[0]) == nil else { throw Self.invalid }
            }
            let hasSpans = meta["schema"] == "internal-edition-graph-sqlite-v2"
            guard (hasSpans || meta["schema"] == "internal-edition-graph-sqlite-v1"), meta["scope"] == "INTERNAL_ONLY",
                  meta["catalogSHA256"] == catalogSHA256, meta["sourceSHA256"] == source,
                  let attribution = meta["attribution"], let count = meta["edgeCount"], (Int(count) ?? 0) > 0
            else { throw Self.invalid }
            var intact = false
            try RelationshipIndex.rows(db, "PRAGMA integrity_check(1)") { intact = $0 == ["ok"] }
            guard intact else { throw Self.invalid }
            try RelationshipIndex.rows(db, "PRAGMA foreign_key_check") { _ in throw Self.invalid }
            var approved = Set<Data>()
            try RelationshipIndex.rows(db, """
                SELECT e.work,e.edition,b.title FROM editions e LEFT JOIN books b ON b.work=e.work
                """) { row in
                let id = Data(row[1].utf8)
                guard let book = inventory[id], book.workId.utf8.elementsEqual(row[0].utf8),
                      book.title.utf8.elementsEqual(row[2].utf8), approved.insert(id).inserted else { throw Self.invalid }
            }
            guard !approved.isEmpty else { throw Self.invalid }
            if hasSpans {
                try RelationshipIndex.validateSpans(db, count: count, suppression: meta["suppression"])
            } else {
                var verified = false
                try RelationshipIndex.rows(db, """
                    SELECT CAST(count(*) AS TEXT),CAST(sum(kind='commentary' AND (a!=b OR ra!=rb)
                        AND length(ra)>0 AND length(rb)>0 AND length(ca)>0 AND length(cb)>0) AS TEXT)
                    FROM edges
                    """) { verified = $0 == [count, count] }
                guard verified else { throw Self.invalid }
            }
            let index = RelationshipIndex(url: url, identity: identity, approved: approved, byWork: byWork,
                                          pin: pin, hasSpans: hasSpans,
                                          explicitSuppression: meta["suppression"] == "explicit")
            return Relationships(attribution: attribution, destinations: [:], index: index)
        }
    }

    func indexedTargets(_ locator: TextLocator, in index: RelationshipIndex) throws -> [TextLocator] {
        guard case .canonicalRef(let ref) = locator.position, let selection = locator.archiveSelection else {
            throw LibraryBackendError.invalidLocator
        }
        let source = selection.source
        let edges = try RelationshipIndex.read(index.url, identity: index.identity) { db in
            var found = [ProviderGraph.Edge]()
            var budget = Self.catalogLimit
            for (start, end) in [("a", "b"), ("b", "a")] {
                let sql = """
                    SELECT target.work,e.r\(end),target.title,e.kind,e.c\(start),e.c\(end)
                    FROM books s JOIN edges e INDEXED BY edges_\(start) ON e.\(start)=s.id
                    LEFT JOIN books target ON target.id=e.\(end)
                    WHERE s.work=? AND s.title=? AND e.r\(start)=? ORDER BY e.rowid
                    """
                try RelationshipIndex.rows(db, sql, [locator.workKey, source.title, ref]) { row in
                    budget -= row.reduce(0) { $0 + $1.utf8.count } + 256
                    guard budget >= 0 else { throw Self.invalid }
                    found.append(.init(a: .init(workId: locator.workKey), b: .init(workId: row[0]),
                                       row: [ref, row[1], row[3], source.title, row[2], row[4], row[5]]))
                }
            }
            return found
        }
        guard !edges.isEmpty else { return [] }
        guard index.approved.contains(Data(source.editionID.utf8)) else { throw Self.invalid }
        var members = [ProviderGraph.Member]()
        for work in Set([locator.workKey] + edges.map { $0.b.workId }) {
            guard let ids = index.byWork[Data(work.utf8)] else { throw Self.invalid }
            for id in ids { members.append(.init(workId: work, editionId: id)) }
        }
        let resolved = try resolvePairs(edges, members: members)
        guard let targets = resolved[locator.persistenceKey],
              targets.allSatisfy({ target in
                  guard let id = target.archiveSelection?.source.editionID else { return false }
                  return index.approved.contains(Data(id.utf8))
              }) else { throw Self.invalid }
        return targets
    }

    /// A span has only canonical endpoints. Its ordinals are discovered in one
    /// authenticated edition and are never reused in another edition.
    private struct Span {
        let first, last: String
    }

    /// Only keep address order for the source editions during one lookup.
    /// No text, ordinal or validation state is shared across requests.
    private struct SpanOrder {
        let refs: [String]
        let positions: [Data: Int]
    }

    private func resolveSpans(_ spans: [Span], work: String, title: String, index: RelationshipIndex,
                              orders: inout [Data: SpanOrder], anchor: TextLocator? = nil,
                              budget: inout Int) throws -> [TextLocator] {
        guard let ids = index.byWork[Data(work.utf8)] else { throw Self.invalid }
        var match: (Edition, SpanOrder, [(Int, Int)])?
        for id in ids {
            try Task.checkCancellation()
            guard let item = editions[id], item.book.editionId.utf8.elementsEqual(id.utf8),
                  item.book.workId.utf8.elementsEqual(work.utf8) else { throw Self.invalid }
            let key = Data(id.utf8)
            let order: SpanOrder
            if let cached = orders[key] {
                order = cached
            } else {
                let (_, rows) = try Self.contents(root, item.filename, item.book)
                let refs = rows.map(\.ref)
                order = SpanOrder(refs: refs, positions: Dictionary(uniqueKeysWithValues:
                    refs.enumerated().map { (Data($0.element.utf8), $0.offset) }))
                if anchor != nil { orders[key] = order }
            }
            let endpoints = spans.compactMap { span -> (Int, Int)? in
                guard let first = order.positions[Data(span.first.utf8)], let last = order.positions[Data(span.last.utf8)]
                else { return nil }
                return (first, last)
            }
            guard endpoints.count == spans.count else { continue }
            guard match == nil, item.book.title.utf8.elementsEqual(title.utf8),
                  index.approved.contains(Data(id.utf8)) else { throw Self.invalid }
            var previous = -1
            for (first, last) in endpoints {
                guard previous < first, first <= last else { throw Self.invalid }
                previous = last
            }
            match = (item, order, endpoints)
        }
        // Resolve uniqueness and validate every part even for non-matching spans.
        guard let (item, order, endpoints) = match else { throw Self.invalid }
        let id = item.book.editionId
        if let anchor {
            guard case .canonicalRef(let ref) = anchor.position,
                  let source = anchor.archiveSelection?.source, source.editionID.utf8.elementsEqual(id.utf8),
                  let position = order.positions[Data(ref.utf8)], Int64(position) == source.ordinal,
                  endpoints.contains(where: { $0.0 <= position && position <= $0.1 }) else { return [] }
        }
        var selected = [TextLocator]()
        for (first, last) in endpoints {
            for ordinal in first...last {
                let ref = order.refs[ordinal]
                budget -= 256 + ref.utf8.count
                guard budget >= 0 else { throw Self.invalid }
                let source = LibrarySearchHit.ArchiveSource(catalogSHA256: catalogSHA256, editionID: id,
                    segmentsSHA256: item.book.segmentsSHA256, revision: item.revision, title: title,
                    ordinal: Int64(ordinal))
                selected.append(.init(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef(ref),
                    archiveSelection: .init(source: source, versionTitle: item.version.versionTitle,
                                            language: item.version.language)))
            }
        }
        return selected
    }

    func relations(_ locator: TextLocator, index: RelationshipIndex) throws -> [SefariaEmbeddedTextAdapter.ArchiveRelation] {
        guard case .canonicalRef(let ref) = locator.position, let selection = locator.archiveSelection else {
            throw LibraryBackendError.invalidLocator
        }
        return try RelationshipIndex.read(index.url, identity: index.identity) { db in
            var links = [SefariaEmbeddedTextAdapter.ArchiveRelation]()
            var budget = Self.catalogLimit
            var orders = [Data: SpanOrder]()
            func spans(_ id: String, _ side: Int, _ first: String, _ last: String) throws -> [Span] {
                var parts = [Span(first: first, last: last)]
                try RelationshipIndex.rows(db, """
                    SELECT CAST(position AS TEXT),startRef,coalesce(endRef,startRef)
                    FROM link_coverage WHERE linkId=? AND side=? ORDER BY position
                    """, [id, String(side)]) { row in
                    budget -= 64 + row[1].utf8.count + row[2].utf8.count
                    guard budget >= 0, row[0] == String(parts.count) else { throw Self.invalid }
                    parts.append(Span(first: row[1], last: row[2]))
                }
                return parts
            }
            for (side, start, end) in [(0, "a", "b"), (1, "b", "a")] {
                let sql = """
                    SELECT CAST(e.rowid AS TEXT),e.kind,'!'||e.rawKind,e.r\(start),coalesce(e.r\(start)End,e.r\(start)),
                        t.work,t.title,e.r\(end),coalesce(e.r\(end)End,e.r\(end)),e.c\(end),
                        CAST(EXISTS(SELECT 1 FROM link_suppressed_side WHERE linkId=e.rowid AND side=0) AS TEXT)
                    FROM books s JOIN edges e INDEXED BY edges_\(start) ON e.\(start)=s.id
                    LEFT JOIN books t ON t.id=e.\(end)
                    WHERE s.work=? AND s.title=?
                      AND (e.r\(start)=? OR e.r\(start)End IS NOT NULL OR EXISTS(
                        SELECT 1 FROM link_coverage WHERE linkId=e.rowid AND side=\(side)))
                      AND NOT EXISTS(SELECT 1 FROM link_suppressed_side WHERE linkId=e.rowid AND side=\(side))
                    ORDER BY e.rowid
                    """
                try RelationshipIndex.rows(db, sql, [locator.workKey, selection.source.title, ref]) { row in
                    let id = row[0], kind = row[1], raw = String(row[2].dropFirst())
                    let dependent = kind == "COMMENTARY" || kind == "MIDRASH"
                    let sameWork = row[5].utf8.elementsEqual(locator.workKey.utf8)
                    if side == 1 && (dependent ? sameWork : !index.explicitSuppression) { return }
                    let current = try resolveSpans(spans(id, side, row[3], row[4]), work: locator.workKey,
                                                   title: selection.source.title, index: index, orders: &orders,
                                                   anchor: locator, budget: &budget)
                    guard current.contains(where: { $0.persistenceKey == locator.persistenceKey }) else { return }
                    let other = try resolveSpans(spans(id, 1-side, row[7], row[8]), work: row[5],
                                                 title: row[6], index: index, orders: &orders, budget: &budget)
                    if side == 1 && sameWork && row[10] == "0" &&
                        other.contains(where: { $0.persistenceKey == locator.persistenceKey }) { return }
                    guard let target = other.first else { throw Self.invalid }
                    let source = LibraryRelatedSource(locator: target, displayRef: row[6], heRef: row[7],
                        category: row[9], type: kind, collectiveTitle: nil, heCollectiveTitle: nil,
                        primaryText: nil, translation: nil, versionTitle: target.archiveSelection?.versionTitle,
                        heVersionTitle: nil, license: nil, anchorRefs: current.compactMap {
                            if case .canonicalRef(let ref) = $0.position { return ref }
                            return nil
                        })
                    let link = LibraryStudyLink(id: "\(index.pin)|\(id)|\(side)", sourceLocators: current,
                                                targetLocators: other, source: source)
                    links.append(.init(link: link, matchedSide: side, kind: kind, rawKind: raw))
                }
            }
            return links
        }
    }

    private struct ProviderGraph: Codable {
        struct Work: Codable { let workId: String }
        struct Member: Codable { let workId, editionId: String }
        struct Edge: Codable { let a, b: Work; let row: [String] }
        let schema, scope, catalogSHA256, sourceSHA256, attribution: String
        let editions: [Member]
        let edges: [Edge]
    }

    func graphBytes(pin: String) throws -> Data {
        try Self.read(root, graph: true, limit: Self.catalogLimit, pin: pin)
    }

    /// Keep provider direction in the signed record. Resolve the reverse edge
    /// from that same pair, never from line numbers or another edition's order.
    func resolveGraph(_ bytes: Data, source: String) throws -> Relationships {
        let graph = try Self.decode(ProviderGraph.self, bytes)
        guard graph.schema == "internal-edition-graph-v1", graph.scope == "INTERNAL_ONLY",
              graph.catalogSHA256 == catalogSHA256, graph.sourceSHA256 == source,
              Self.valid(graph.attribution), !graph.edges.isEmpty, !graph.editions.isEmpty
        else { throw Self.invalid }
        return try Relationships(attribution: graph.attribution,
                                 destinations: resolvePairs(graph.edges, members: graph.editions))
    }

    private func resolvePairs(_ edges: [ProviderGraph.Edge],
                              members: [ProviderGraph.Member]) throws -> [String: [TextLocator]] {
        struct Endpoint: Hashable {
            let work, ref, title: Data
            init(_ work: String, _ ref: String, _ title: String) {
                self.work = Data(work.utf8)
                self.ref = Data(ref.utf8)
                self.title = Data(title.utf8)
            }
        }
        var pairs = [(Endpoint, Endpoint)]()
        var needed = Set<Endpoint>()
        for edge in edges {
            let row = edge.row
            guard row.count == 7, row[2] == "commentary", row.allSatisfy(Self.valid) else { throw Self.invalid }
            let a = Endpoint(edge.a.workId, row[0], row[3])
            let b = Endpoint(edge.b.workId, row[1], row[4])
            guard a != b else { throw Self.invalid }
            pairs.append((a, b))
            needed.insert(a)
            needed.insert(b)
        }
        var resolved = [Endpoint: TextLocator]()
        var seen = Set<String>()
        for member in members {
            try Task.checkCancellation()
            guard seen.insert(member.editionId).inserted, let item = editions[member.editionId],
                  item.book.editionId.utf8.elementsEqual(member.editionId.utf8),
                  item.book.workId.utf8.elementsEqual(member.workId.utf8) else { throw Self.invalid }
            let (_, rows) = try Self.contents(root, item.filename, item.book)
            for (ordinal, row) in rows.enumerated() {
                let key = Endpoint(member.workId, row.ref, item.book.title)
                guard needed.contains(key) else { continue }
                guard resolved[key] == nil else { throw Self.invalid }
                let source = LibrarySearchHit.ArchiveSource(catalogSHA256: catalogSHA256, editionID: member.editionId,
                    segmentsSHA256: item.book.segmentsSHA256, revision: item.revision, title: item.book.title,
                    ordinal: Int64(ordinal))
                resolved[key] = TextLocator(backend: .sefariaEmbedded, workKey: member.workId,
                    position: .canonicalRef(row.ref), archiveSelection: .init(source: source,
                        versionTitle: item.version.versionTitle, language: item.version.language))
            }
        }
        var destinations = [String: [TextLocator]]()
        var inserted = Set<[String]>()
        for (a, b) in pairs {
            guard let from = resolved[a], let to = resolved[b] else { throw Self.invalid }
            for (start, end) in [(from, to), (to, from)] {
                let key = start.persistenceKey
                if inserted.insert([key, end.persistenceKey]).inserted {
                    destinations[key, default: []].append(end)
                }
            }
        }
        return destinations
    }

    #endif

    func versions(for work: String) -> [TextVersionMetadata] {
        editions.values.filter { $0.book.workId.utf8.elementsEqual(work.utf8) }
            .sorted { $0.book.editionId < $1.book.editionId }.map { $0.version.metadata }
    }

    func section(at locator: TextLocator, editionID: String?, end: String?,
                 evidence: (ordinal: Int64, revision: String)? = nil) throws -> LibraryTextSection {
        guard locator.backend == .sefariaEmbedded, case .canonicalRef(let ref) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        let matches = editions.values.filter { item in
            item.book.workId.utf8.elementsEqual(locator.workKey.utf8) &&
                (editionID.map { item.book.editionId.utf8.elementsEqual($0.utf8) } ?? true)
        }
        guard matches.count == 1, let item = matches.first else { throw LibraryBackendError.invalidLocator }
        _ = try Self.read(root, limit: Self.catalogLimit, pin: catalogSHA256)
        let (index, rows) = try Self.contents(root, item.filename, item.book)
        let positions = Dictionary(uniqueKeysWithValues: rows.enumerated().map { (Data($0.element.ref.utf8), $0.offset) })
        guard let first = positions[Data(ref.utf8)], let last = positions[Data((end ?? ref).utf8)], first <= last else {
            throw LibraryBackendError.invalidLocator
        }
        if let evidence {
            guard first == evidence.ordinal, index.provenance.revision.utf8.elementsEqual(evidence.revision.utf8)
            else { throw LibraryBackendError.invalidLocator }
        }
        let segments = rows[first...last].map {
            LibraryTextSegment(locator: first == last ? locator :
                                .init(backend: .sefariaEmbedded, workKey: locator.workKey, position: .canonicalRef($0.ref)),
                               heRef: $0.ref, primaryText: $0.text, translation: nil)
        }
        return .init(locator: locator, displayRef: item.book.title, heRef: ref, segments: segments,
                     previous: nil, next: nil, versions: [item.version.metadata], links: [], origin: .offline)
    }
}

#if !os(Linux) || EDITION_SEARCH_CHECKS
extension SefariaEmbeddedTextAdapter {
    /// An archive hit can never fall back to title-based text.load.
    func section(for hit: LibrarySearchHit) async throws -> LibraryTextSection {
        if let selection = hit.locator.archiveSelection {
            guard selection.source == hit.archiveSource, selection.versionTitle == hit.versionTitle,
                  selection.language == hit.language else { throw LibraryBackendError.invalidLocator }
        }
        guard let source = hit.archiveSource else {
            guard editionArchive == nil else { throw LibraryBackendError.invalidLocator }
            return try await section(at: hit.locator)
        }
        guard let editionArchive else { throw LibraryBackendError.invalidLocator }
        try editionArchive.validate(hit, source: source)
        return try editionArchive.section(at: hit.locator, editionID: source.editionID, end: nil,
                                          evidence: (source.ordinal, source.revision))
    }

    func studySegments(for links: [LibraryStudyLink]) throws -> [String: [LibraryTextSegment]] {
        guard let editionArchive else { throw LibraryBackendError.invalidLocator }
        return try editionArchive.studySegments(for: links)
    }

    var mountedCatalogSHA256: String? { editionArchive?.catalogSHA256 }
    var mountedEditionProofs: [[String]] { editionArchive?.proofs ?? [] }

    func editionLocator(from entry: TextLocator, reference: String) throws -> TextLocator {
        guard let editionArchive else { throw LibraryBackendError.unavailableOffline }
        return try editionArchive.locator(from: entry, reference: reference)
    }

    func workLinkEditionStarts(for works: Set<String>) -> [TextLocator] {
        editionArchive?.starts(for: works) ?? []
    }

    var mountedEditionStarts: [(TextLocator, [String])] { editionArchive?.starts ?? [] }

    func literalArchiveSearch(_ request: LibrarySearchRequest,
                              mode: SefariaOfflineMatchMode = .standard) throws -> LibrarySearchPage {
        guard let editionArchive else { throw LibraryBackendError.unavailableOffline }
        return try editionArchive.literal(request, mode: mode)
    }
}

private extension SefariaEditionArchive {
    var proofs: [[String]] {
        editions.values.map { [$0.book.workId, $0.book.editionId, $0.book.title, $0.book.segmentsSHA256, $0.revision] }
    }

    func validate(_ hit: LibrarySearchHit, source: LibrarySearchHit.ArchiveSource) throws {
        guard source.catalogSHA256 == catalogSHA256, let item = editions[source.editionID],
              item.book.editionId.utf8.elementsEqual(source.editionID.utf8),
              item.book.workId.utf8.elementsEqual(hit.locator.workKey.utf8),
              item.book.title.utf8.elementsEqual(source.title.utf8),
              item.book.segmentsSHA256 == source.segmentsSHA256, item.version.language == hit.language,
              let version = hit.versionTitle, item.version.versionTitle.utf8.elementsEqual(version.utf8)
        else { throw LibraryBackendError.invalidLocator }
    }

    /// A catalog entry identifies an edition, but its ordinal refers to the first row.
    /// Verify each ZIP once per batch. A saved ordinal only authenticates an exact address.
    func studySegments(for links: [LibraryStudyLink]) throws -> [String: [LibraryTextSegment]] {
        _ = try Self.read(root, limit: Self.catalogLimit, pin: catalogSHA256)
        let groups = Dictionary(grouping: links.flatMap(\.targetLocators)) { $0.archiveSelection?.source.editionID }
        var segments = [String: LibraryTextSegment]()
        for (id, targets) in groups {
            guard let id, let item = editions[id] else { throw Self.invalid }
            let (_, rows) = try Self.contents(root, item.filename, item.book)
            for target in targets {
                try Task.checkCancellation()
                guard let selection = target.archiveSelection, target.backend == .sefariaEmbedded,
                      case .canonicalRef(let ref) = target.position,
                      let i = Int(exactly: selection.source.ordinal), rows.indices.contains(i),
                      rows[i].ref.utf8.elementsEqual(ref.utf8),
                      item.revision.utf8.elementsEqual(selection.source.revision.utf8)
                else { throw Self.invalid }
                let hit = LibrarySearchHit(archiveSource: selection.source, locator: target, displayRef: ref,
                    heRef: nil, snippet: "", score: nil, versionTitle: selection.versionTitle, language: selection.language)
                try validate(hit, source: selection.source)
                segments[target.persistenceKey] = .init(locator: target, heRef: ref, primaryText: rows[i].text, translation: nil)
            }
        }
        var result = [String: [LibraryTextSegment]]()
        for link in links {
            result[link.id] = try link.targetLocators.map {
                guard let segment = segments[$0.persistenceKey] else { throw Self.invalid }
                return segment
            }
        }
        return result
    }

    /// Rebind by byte-exact reference in the authenticated ZIP before opening a new row.
    func locator(from entry: TextLocator, reference: String, exactOnly: Bool = false) throws -> TextLocator {
        guard entry.backend == .sefariaEmbedded, let selection = entry.archiveSelection,
              !reference.isEmpty, let item = editions[selection.source.editionID],
              selection.source.catalogSHA256 == catalogSHA256,
              selection.source.editionID.utf8.elementsEqual(item.book.editionId.utf8),
              entry.workKey.utf8.elementsEqual(item.book.workId.utf8),
              selection.source.title.utf8.elementsEqual(item.book.title.utf8),
              selection.source.segmentsSHA256 == item.book.segmentsSHA256,
              selection.source.revision.utf8.elementsEqual(item.revision.utf8),
              selection.versionTitle.utf8.elementsEqual(item.version.versionTitle.utf8),
              selection.language == item.version.language
        else { throw LibraryBackendError.invalidLocator }
        try Task.checkCancellation()
        _ = try Self.read(root, limit: Self.catalogLimit, pin: catalogSHA256)
        let (_, rows) = try Self.contents(root, item.filename, item.book)
        // A chapter or daf may name the parent of a series of numbered segments.
        let exact = rows.firstIndex { $0.ref.utf8.elementsEqual(reference.utf8) }
        if exactOnly && exact == nil { throw LibraryBackendError.invalidLocator }
        let prefix = (reference + ":").utf8
        guard let offset = exact ?? rows.firstIndex(where: { $0.ref.utf8.starts(with: prefix) }) else {
            throw LibraryBackendError.invalidLocator
        }
        let source = LibrarySearchHit.ArchiveSource(catalogSHA256: catalogSHA256,
            editionID: item.book.editionId, segmentsSHA256: item.book.segmentsSHA256,
            revision: item.revision, title: item.book.title, ordinal: Int64(offset))
        return .init(backend: .sefariaEmbedded, workKey: item.book.workId, position: .canonicalRef(rows[offset].ref),
            archiveSelection: .init(source: source, versionTitle: item.version.versionTitle, language: item.version.language))
    }

    /// Reuse the initial verified read. Refreshing a catalog never scans the ZIPs again.
    var starts: [(TextLocator, [String])] {
        editions.keys.sorted().compactMap { start(for: $0) }
    }

    func starts(for works: Set<String>) -> [TextLocator] {
        editions.values.filter { works.contains($0.book.workId) }
            .map { $0.book.editionId }.sorted().compactMap { start(for: $0)?.0 }
    }

    var workIDs: Set<String> { Set(editions.values.map { $0.book.workId }) }

    func start(for key: String) -> (TextLocator, [String])? {
        guard let item = editions[key], item.book.editionId.utf8.elementsEqual(key.utf8) else { return nil }
        let source = LibrarySearchHit.ArchiveSource(catalogSHA256: catalogSHA256, editionID: key,
            segmentsSHA256: item.book.segmentsSHA256, revision: item.revision, title: item.book.title, ordinal: 0)
        let locator = TextLocator(backend: .sefariaEmbedded, workKey: item.book.workId,
            position: .canonicalRef(item.firstRef), archiveSelection: .init(source: source,
                versionTitle: item.version.versionTitle, language: item.version.language))
        return (locator, item.categories)
    }

    func literal(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode) throws -> LibrarySearchPage {
        guard request.offset >= 0, request.limit > 0, request.offset <= Int.max - request.limit,
              !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw LibraryBackendError.invalidLocator }
        _ = try Self.read(root, limit: Self.catalogLimit, pin: catalogSHA256)
        let matcher = try ArchiveLiteralMatcher(request, mode: mode)
        var results = PackageResults(request: request)
        let scopes = Set(request.scopeWorkKeys.map { Data($0.utf8) })
        for key in editions.keys.sorted() {
            try Task.checkCancellation()
            guard let item = editions[key], scopes.isEmpty || scopes.contains(Data(item.book.workId.utf8)) else { continue }
            let path = (item.categories + [item.book.title]).joined(separator: "/")
            guard request.filters.isEmpty || request.filters.contains(where: {
                !$0.isEmpty && (path == $0 || path.hasPrefix($0 + "/"))
            }) else { continue }
            let (_, rows) = try Self.contents(root, item.filename, item.book)
            let composition = SefariaCompositionDate.lookup(workID: item.book.workId)
            for (ordinal, row) in rows.enumerated() {
                try Task.checkCancellation()
                guard let score = matcher.score(row.text) else { continue }
                let source = LibrarySearchHit.ArchiveSource(catalogSHA256: catalogSHA256, editionID: key,
                    segmentsSHA256: item.book.segmentsSHA256, revision: item.revision,
                    title: item.book.title, ordinal: Int64(ordinal))
                results.append(.init(archiveSource: source, locator: .init(backend: .sefariaEmbedded,
                    workKey: item.book.workId, position: .canonicalRef(row.ref)), displayRef: row.ref, heRef: row.ref,
                    snippet: row.text, score: score, versionTitle: item.version.versionTitle, language: item.version.language),
                    composition: composition)
            }
        }
        return results.page(backend: .sefariaEmbedded)
    }
}
#endif
