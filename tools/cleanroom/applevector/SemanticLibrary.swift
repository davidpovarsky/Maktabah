import Foundation
import CryptoKit
import SQLite3

public struct SemanticPassage: Sendable {
    public let editionID, workKey, reference, snippet, versionTitle, language: String
    public struct Archive: Sendable {
        public let catalogSHA256, segmentsSHA256, revision, title: String
        public let ordinal: Int64
    }
    public let archive: Archive?
    public let score: Double
}

public enum SemanticOrder: Sendable { case relevance, canonical }

public struct SemanticPage: Sendable {
    public let hits: [SemanticPassage]
    public let total: Int
    public let nextOffset: Int?
}

/// Authority supplied by the host independently of the files selected for private import.
public struct TrustedSemanticPackage: Codable, Equatable, Sendable {
    public let catalogSHA256, manifestSHA256, sourceCatalogSHA256, inventorySHA256: String
    public let scope, profile, baseline: String

    public init(catalogSHA256: String, manifestSHA256: String, sourceCatalogSHA256: String,
                inventorySHA256: String, scope: String, profile: String, baseline: String) {
        self.catalogSHA256 = catalogSHA256
        self.manifestSHA256 = manifestSHA256
        self.sourceCatalogSHA256 = sourceCatalogSHA256
        self.inventorySHA256 = inventorySHA256
        self.scope = scope
        self.profile = profile
        self.baseline = baseline
    }

    public func validate() throws {
        for digest in [catalogSHA256, manifestSHA256, sourceCatalogSHA256, inventorySHA256] {
            guard digest.utf8.count == 64,
                  digest.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
            else { throw VectorFailure.invalid("Invalid trusted digest") }
        }
        guard !scope.isEmpty, !baseline.isEmpty, !profile.isEmpty, profile != "base", profile.utf8.count <= 64,
              profile.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                                       (97...122).contains($0) || $0 == 45 || $0 == 95 })
        else { throw VectorFailure.invalid("Invalid trusted profile") }
    }
}

private struct BundleConfig: Decodable {
    let format: Int
    let vectorSHA256, contentSHA256: String
}

private struct MobileManifest: Decodable {
    struct Bundle: Decodable {
        let config_sha256: String
        let editions, segments: Int
    }
    let readerSchema: String?
    let mobile, catalog, inventory_sha256, baseline, scope: String
    let assets: [String:String]
    let profiles: [String:[String]]
    let bundles: [String:Bundle]
}

private func loadJSON<T: Decodable>(_ file: URL, pin: String?) throws -> T {
    let data = try Data(contentsOf: file)
    if let pin, SHA256.hash(data:data).map({ String(format:"%02x",$0) }).joined() != pin {
        throw VectorFailure.invalid("Untrusted semantic metadata")
    }
    return try JSONDecoder().decode(T.self, from:data)
}

private func statement(_ db: OpaquePointer, _ sql: String) throws -> OpaquePointer {
    var value: OpaquePointer?
    guard sqlite3_prepare_v2(db,sql,-1,&value,nil) == SQLITE_OK, let value else {
        throw VectorFailure.invalid(String(cString: sqlite3_errmsg(db)))
    }
    return value
}

private func text(_ stmt: OpaquePointer, _ column: Int32) throws -> String {
    guard let bytes = sqlite3_column_text(stmt,column) else { throw VectorFailure.invalid("Missing projection field") }
    let buffer = UnsafeBufferPointer(start: bytes, count: Int(sqlite3_column_bytes(stmt, column)))
    guard let value = String(bytes: buffer, encoding: .utf8), !value.utf8.contains(0) else {
        throw VectorFailure.invalid("Invalid projection text")
    }
    return value
}

/// Actor-isolated native handles. Only the most recent query's score array is retained.
public actor SemanticLibrary {
    private static let encoderAssets = ["model.onnx":"ca456c06b3a9505ddfd9131408916dd79290368331e7d76bb621f1cba6bc8665",
                                  "tokenizer.json":"0b44a9d7b51c3c62626640cda0e2c2f70fdacdc25bbbd68038369d14ebdf4c39"]
    private let encoder: E5QueryEncoder
    private let indexes: [E5DocumentIndex]
    private let expectedRows: [Int?]
    private struct Key: Hashable { let shard: Int; let local: Int64 }
    private struct Edition { let identity, title, version, language, path, work, digest, revision: String }
    public nonisolated let archiveCatalog: String?
    public nonisolated let archiveInventory: String?

    /// Same ordered inventory as semantic_layout.py. Compare UTF-8 bytes
    /// directly so punctuation and different Unicode representations survive.
    public static func inventoryDigest(_ proofs: [[String]]) throws -> String {
        let sorted = proofs.sorted { lhs, rhs in
            lhs.lexicographicallyPrecedes(rhs) { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return try SHA256.hash(data: encoder.encode(sorted)).map { String(format: "%02x", $0) }.joined()
    }
    private struct Row { let edition: Key; let id, ordinal: Int64; let score: Float }
    private let editions: [Key: Edition]
    private var previousQuery: String?
    private var previousScores: [Row] = []

    /// The original single-library initializer remains available for older catalogs.
    public init(directory: URL) throws {
        try self.init(directories:[directory], pins:[nil])
    }

    /// Caller supplies independent pins from the mounted mobile catalog and
    /// trusted installation receipt. Never follow paths supplied by JSON.
    public init(directory: URL, addons: URL, manifestSHA256: String, mobileCatalogSHA256: String) throws {
        let manifest: MobileManifest = try loadJSON(addons.appendingPathComponent("manifest.json"), pin:manifestSHA256)
        guard manifest.scope == "INTERNAL_ONLY", manifest.baseline == "public-dev06/semantic",
              manifest.mobile == mobileCatalogSHA256,
              manifest.mobile == "72541dd6c40fc29344d85a9bd01b026edaebbbb0b046318fdab603a0654031ba",
              manifest.catalog == "011cc01f162662a07dddbebf264ea0d7ae8ae6b03e524ceb001d74819a7e88f3",
              manifest.inventory_sha256 == "fab6d8e02b56ca8f547ca86beac871839415832479c8058a74ad16a922c01b9c",
              manifest.profiles["mobile09"] == ["base","mobile09"],
              manifest.assets == Self.encoderAssets,
              let base = manifest.bundles["base"], let mobile = manifest.bundles["mobile09"] else {
            throw VectorFailure.invalid("Invalid mobile profile")
        }
        try self.init(directories:[directory,addons.appendingPathComponent("mobile09")], pins:[base,mobile])
    }

    /// Host-authorized import. The profile component comes from the host, never from package paths.
    public init(directory: URL, trusted: TrustedSemanticPackage) throws {
        try trusted.validate()
        let addons = directory.appendingPathComponent("addons")
        let manifest: MobileManifest = try loadJSON(addons.appendingPathComponent("manifest.json"), pin: trusted.manifestSHA256)
        guard manifest.scope == trusted.scope, manifest.baseline == trusted.baseline,
              manifest.mobile == trusted.catalogSHA256, manifest.catalog == trusted.sourceCatalogSHA256,
              manifest.inventory_sha256 == trusted.inventorySHA256,
              manifest.profiles[trusted.profile] == ["base", trusted.profile],
              manifest.assets == Self.encoderAssets,
              let base = manifest.bundles["base"], let extra = manifest.bundles[trusted.profile] else {
            throw VectorFailure.invalid("Untrusted installation profile")
        }
        guard manifest.readerSchema == nil || manifest.readerSchema == "internal-edition-archive-v1" else {
            throw VectorFailure.invalid("Unsupported reader schema")
        }
        try self.init(directories: [directory, addons.appendingPathComponent(trusted.profile)], pins: [base, extra],
                      archiveCatalog: manifest.readerSchema == nil ? nil : manifest.mobile,
                      archiveInventory: manifest.readerSchema == nil ? nil : manifest.inventory_sha256)
    }

    private init(directories: [URL], pins: [MobileManifest.Bundle?], archiveCatalog: String? = nil,
                 archiveInventory: String? = nil) throws {
        self.archiveInventory = archiveInventory
        self.archiveCatalog = archiveCatalog
        var indexes: [E5DocumentIndex] = []
        var editions: [Key:Edition] = [:]
        var ids = Set<String>()
        for (shard, directory) in directories.enumerated() {
            let (index, inventory) = try Self.open(directory, pin:pins[shard], archive: archiveCatalog != nil)
            indexes.append(index)
            for (number, edition) in inventory {
                guard ids.insert(edition.identity).inserted else { throw VectorFailure.invalid("Repeated edition") }
                editions[Key(shard:shard,local:number)] = edition
            }
        }
        if let archiveInventory {
            let proofs = editions.values.map { [$0.work, $0.identity, $0.title, $0.digest, $0.revision] }
            guard try Self.inventoryDigest(proofs) == archiveInventory else {
                throw VectorFailure.invalid("Unbound semantic edition inventory")
            }
        }
        self.indexes = indexes
        self.editions = editions
        expectedRows = pins.map { $0?.segments }
        encoder = try E5QueryEncoder(assets:directories[0])
    }

    private static func open(_ directory: URL, pin: MobileManifest.Bundle?, archive: Bool) throws -> (E5DocumentIndex,[Int64:Edition]) {
        let config: BundleConfig = try loadJSON(directory.appendingPathComponent("semantic-config.json"), pin:pin?.config_sha256)
        guard config.format == 1 else { throw VectorFailure.invalid("Unsupported semantic bundle") }
        let content = directory.appendingPathComponent("semantic-content.sqlite")
        if archive {
            for file in [content, directory.appendingPathComponent("e5-fp16.sqlite")] {
                guard file.resolvingSymlinksInPath().path == file.path,
                      ["-wal","-journal","-shm"].allSatisfy({ !FileManager.default.fileExists(atPath: file.path + $0) })
                else { throw VectorFailure.invalid("Unsealed edition projection") }
            }
        }
        try verify(content,sha256: config.contentSHA256)
        let index = try E5DocumentIndex(database: directory.appendingPathComponent("e5-fp16.sqlite"),sha256: config.vectorSHA256)
        let db = index.db
        let attach = try statement(db,"ATTACH DATABASE ? AS content")
        defer { sqlite3_finalize(attach) }
        let uri = content.absoluteString + "?mode=ro"
        try uri.withCString { ptr in
            guard sqlite3_bind_text(attach,1,ptr,-1,unsafeBitCast(-1,to: sqlite3_destructor_type.self)) == SQLITE_OK,
                  sqlite3_step(attach) == SQLITE_DONE else { throw VectorFailure.invalid("Cannot open projection") }
        }
        let meta = try statement(db,"SELECT profile,index_sha FROM content.bundle")
        defer { sqlite3_finalize(meta) }
        guard sqlite3_step(meta) == SQLITE_ROW, sqlite3_column_int(meta,0) == 1,
              try text(meta,1) == config.vectorSHA256 else { throw VectorFailure.invalid("Incompatible projection") }
        let rows = try statement(db, archive ? """
            SELECT e.id,e.title,e.version,e.language,e.path,e.edition_id,e.work_id,v.segments_sha256,v.revision
            FROM content.editions e LEFT JOIN main.evidence v ON v.edition_id=e.edition_id
            """ : "SELECT id,title,version,language,path,edition_id,title,'','' FROM content.editions")
        defer { sqlite3_finalize(rows) }
        var inventory: [Int64: Edition] = [:]
        var status = sqlite3_step(rows)
        while status == SQLITE_ROW {
            let id = sqlite3_column_int64(rows,0)
            let edition = try Edition(identity:text(rows,5),title:text(rows,1),version:text(rows,2),
                language:text(rows,3),path:text(rows,4),work:text(rows,6),digest:text(rows,7),revision:text(rows,8))
            guard inventory[id] == nil, !archive || (!edition.work.isEmpty && !edition.identity.isEmpty &&
                  !edition.revision.isEmpty && edition.digest.utf8.count == 64 && edition.language == "he") else {
                throw VectorFailure.invalid("Ambiguous or incomplete edition evidence")
            }
            inventory[id] = edition
            status = sqlite3_step(rows)
        }
        guard status == SQLITE_DONE, !inventory.isEmpty else { throw VectorFailure.invalid("Invalid edition inventory") }
        if let pin, pin.editions != inventory.count || pin.segments < inventory.count {
            throw VectorFailure.invalid("Unexpected inventory")
        }
        return (index, inventory)
    }

    private func scores(_ query: String) throws -> [Row] {
        if query == previousQuery { return previousScores }
        let vector = try encoder.embedding(for: query)
        let norm = sqrt(vector.reduce(Float(0)) { $0 + $1*$1 })
        var values: [Row] = []
        for (shard,index) in indexes.enumerated() {
            let start = values.count
            let scan = try statement(index.db,"""
                SELECT d.id,p.edition,p.ordinal,d.vector,
                       d.ref=p.ref AND d.work_id=e.work_id AND d.edition_id=e.edition_id
                FROM docs d LEFT JOIN content.passages p ON p.doc=d.id
                LEFT JOIN content.editions e ON e.id=p.edition ORDER BY d.id
                """)
            defer { sqlite3_finalize(scan) }
            var status = sqlite3_step(scan)
            while status == SQLITE_ROW {
                if values.count % 1024 == 0 { try Task.checkCancellation() }
                guard sqlite3_column_int(scan,4) == 1 else { throw VectorFailure.invalid("Mismatched canonical reference") }
                let similarity = try documentCosine(scan,column:3,query:vector,norm:norm)
                values.append(Row(edition:Key(shard:shard,local:sqlite3_column_int64(scan,1)),id:sqlite3_column_int64(scan,0),
                                  ordinal:sqlite3_column_int64(scan,2),score:similarity))
                status = sqlite3_step(scan)
            }
            guard status == SQLITE_DONE else { throw VectorFailure.invalid("Incomplete document scan") }
            if let expected = expectedRows[shard], values.count-start != expected {
                throw VectorFailure.invalid("Incomplete profile")
            }
        }
        previousQuery = query
        previousScores = values
        return values
    }

    public func search(query: String, offset: Int, limit: Int, scopes: [String], filters: [String],
                       order: SemanticOrder = .relevance, reverse: Bool = false) throws -> SemanticPage {
        guard offset >= 0, limit > 0, offset <= Int.max-limit else { throw VectorFailure.invalid("Invalid pagination") }
        try Task.checkCancellation()
        let keys = Set(scopes)
        let selected = editions.filter { entry in
            (keys.isEmpty || keys.contains(entry.value.work)) &&
            (filters.isEmpty || filters.contains { entry.value.path == $0 || entry.value.path.hasPrefix($0 + "/") })
        }
        if selected.isEmpty || query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            return SemanticPage(hits:[],total:0,nextOffset:nil)
        }
        var candidates = try scores(query).filter { selected[$0.edition] != nil }
        candidates.sort { left,right in
            let (a,b) = reverse ? (right,left) : (left,right)
            if order == .relevance {
                if a.score != b.score { return a.score > b.score }
                return (a.edition.shard,a.id) < (b.edition.shard,b.id)
            }
            if a.edition == b.edition { return a.ordinal < b.ordinal }
            let lhs = selected[a.edition]!.title, rhs = selected[b.edition]!.title
            return lhs == rhs ? (a.edition.shard,a.edition.local) < (b.edition.shard,b.edition.local) : lhs < rhs
        }
        let total = candidates.count
        guard offset < total else { return SemanticPage(hits:[],total:total,nextOffset:nil) }
        let end = min(total,offset+limit)
        var lookups: [OpaquePointer] = []
        defer { for lookup in lookups { sqlite3_finalize(lookup) } }
        for index in indexes {
            lookups.append(try statement(index.db,"SELECT ref,snippet FROM content.passages WHERE doc=?"))
        }
        var hits: [SemanticPassage] = []
        for row in candidates[offset..<end] {
            try Task.checkCancellation()
            let lookup = lookups[row.edition.shard]
            guard let edition=selected[row.edition], sqlite3_bind_int64(lookup,1,row.id)==SQLITE_OK,
                  sqlite3_step(lookup)==SQLITE_ROW else { throw VectorFailure.invalid("Missing passage") }
            let archive = archiveCatalog.map {
                SemanticPassage.Archive(catalogSHA256: $0, segmentsSHA256: edition.digest, revision: edition.revision,
                                        title: edition.title, ordinal: row.ordinal)
            }
            hits.append(try SemanticPassage(editionID:edition.identity,workKey:edition.work,reference:text(lookup,0),snippet:text(lookup,1),
                        versionTitle:edition.version,language:edition.language,archive:archive,score:Double(row.score)))
            sqlite3_reset(lookup)
        }
        return SemanticPage(hits:hits,total:total,nextOffset:end < total ? end : nil)
    }
}
