#if targetEnvironment(simulator) || os(macOS)
import Foundation
import SQLite3

public struct ResourceCitation: Hashable, Sendable {
    public struct Address: Decodable, Hashable, Sendable {
        public let format: Int
        public let work: String
        public let nodes: [String]
        public let numbers: [String]

        fileprivate var valid: Bool {
            format == 1 && work.hasPrefix("he:") && work.count > 3 && nodes.count <= 32 &&
                nodes.allSatisfy { !$0.isEmpty } && (1...32).contains(numbers.count) &&
                numbers.allSatisfy { $0.range(of: #"^[1-9][0-9]{0,3}[ab]?$"#, options: .regularExpression) != nil }
        }
    }

    public let reference: String
    public let start: Address
    public let end: Address
    fileprivate var conflictingEvidence = false

    init(reference: String, start: Address, end: Address) {
        self.reference = reference
        self.start = start
        self.end = end
    }

    /// The mounted catalog supplies both work titles. Named schema nodes require
    /// a bilingual node identity from that edition, which this catalog does not expose.
    public func endpointRefs(title: String, hebrewTitle: String) -> (start: String, end: String)? {
        guard !conflictingEvidence, !title.isEmpty, reference.hasPrefix(title + " ") else { return nil }
        let normalized = hebrewTitle.precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: "״", with: "\"").replacingOccurrences(of: "׳", with: "'")
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard start.valid, end.valid, !normalized.isEmpty,
              start.work == "he:" + normalized, start.work == end.work,
              start.nodes.isEmpty, end.nodes.isEmpty, start.numbers.count == end.numbers.count,
              !end.numbers.lexicographicallyPrecedes(start.numbers, by: {
                  $0.compare($1, options: .numeric, locale: Locale(identifier: "en_US_POSIX")) == .orderedAscending
              }) else { return nil }
        let suffix = String(reference.dropFirst(title.count + 1))
        let boundaries = suffix.split(separator: "-", omittingEmptySubsequences: false)
        guard (1...2).contains(boundaries.count) else { return nil }
        let first = boundaries[0].components(separatedBy: ":")
        guard !first.isEmpty, start.numbers.starts(with: first) else { return nil }
        if boundaries.count == 2 {
            let last = boundaries[1].components(separatedBy: ":")
            guard !last.isEmpty, last.count <= first.count,
                  end.numbers.starts(with: Array(first.dropLast(last.count)) + last) else { return nil }
        } else if !end.numbers.starts(with: first) { return nil }
        return (title + " " + start.numbers.joined(separator: ":"),
                title + " " + end.numbers.joined(separator: ":"))
    }
}

public struct ResourceHit: Identifiable, Sendable {
    public let id, title, summary: String
    public let citations: [ResourceCitation]
    public var references: [String] { citations.map(\.reference) }
}

private final class ReviewDB {
    let handle: OpaquePointer
    private let snapshot: URL
    init(_ file: URL, pin: String) throws {
        // Snapshot the two files independently of the book catalog. Never open
        // untrusted SQLite journals or mutable databases beside the inputs.
        let attr = try file.resourceValues(forKeys: [.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey])
        guard attr.isRegularFile == true, attr.isSymbolicLink == false,
              let size = attr.fileSize, (1...100_000_000).contains(size) else { throw VectorFailure.invalid("File") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder,withIntermediateDirectories: false)
        var keep = false
        defer { if !keep { try? FileManager.default.removeItem(at:folder) } }
        let copy = folder.appendingPathComponent("snapshot.sqlite")
        try Data(contentsOf: file).write(to: copy,options: .withoutOverwriting)
        try verify(copy,sha256: pin)
        var db: OpaquePointer?
        guard sqlite3_open_v2(copy.absoluteString + "?immutable=1", &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
              let db else { sqlite3_close(db); throw VectorFailure.invalid("Open") }
        // Apple's SQLite may reopen the snapshot during deferred page reads.
        snapshot = folder
        handle = db
        keep = true
    }
    deinit {
        sqlite3_close(handle)
        try? FileManager.default.removeItem(at:snapshot)
    }

    func each(_ sql: String, _ value: String? = nil, row: (OpaquePointer) throws -> Void) throws {
        var ptr: OpaquePointer?
        guard sqlite3_prepare_v2(handle,sql,-1,&ptr,nil) == SQLITE_OK, let ptr else {
            throw VectorFailure.invalid("Resource schema")
        }
        defer { sqlite3_finalize(ptr) }
        if let value {
            guard sqlite3_bind_text(ptr,1,value,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) == SQLITE_OK else {
                throw VectorFailure.invalid("Binding")
            }
        }
        while true {
            try Task.checkCancellation()
            switch sqlite3_step(ptr) {
            case SQLITE_ROW: try row(ptr)
            case SQLITE_DONE: return
            default: throw VectorFailure.invalid("Resource row")
            }
        }
    }
}

private func field(_ stmt: OpaquePointer, _ column: Int32) throws -> String {
    guard let raw = sqlite3_column_text(stmt,column) else { throw VectorFailure.invalid("Missing field") }
    return String(cString: raw)
}

private func label(_ stmt: OpaquePointer, _ column: Int32) throws -> String {
    let values = try JSONDecoder().decode([String:String].self,from:Data(field(stmt,column).utf8))
    return values["he"] ?? values["en"] ?? ""
}

public actor ResourceSearch {
    private var encoder: E5QueryEncoder?
    private let directory: URL
    private let index, metadata: ReviewDB

    public init(directory: URL, indexPin: String, metadataPin: String) throws {
        let db = try ReviewDB(directory.appendingPathComponent("search.db"),pin:indexPin)
        let side = try ReviewDB(directory.appendingPathComponent("resources.sqlite"),pin:metadataPin)
        var meta: [String:String] = [:]
        try side.each("SELECT key,value FROM meta") { meta[try field($0,0)] = try field($0,1) }
        var valid = 0
        try db.each("""
            SELECT source,scope,json_extract(recipe,'$.revision') FROM meta
            WHERE json_extract(recipe,'$.dimensions')=384
              AND json_extract(recipe,'$.vector')='signed-int8-per-row-maxabs-cosine'
              AND json_extract(recipe,'$.model')='intfloat/multilingual-e5-small'
              AND json_extract(recipe,'$.pool')='masked-mean-l2'
              AND json_extract(recipe,'$.query_prefix')='query: '
              AND json_extract(recipe,'$.doc_prefix')='passage: '
              AND json_extract(recipe,'$.lexical')='unicode-word-nfd-strip-marks-v1'
            """) { stmt in
            if try field(stmt,0) == meta["resources"], try field(stmt,1) == "internal-review-only",
               try field(stmt,2) == E5QueryEncoder.revision { valid += 1 }
        }
        guard meta["scope"] == "internal-review-only", meta["format"] == "canonical-1", valid == 1 else {
            throw VectorFailure.invalid("Unverified resource metadata")
        }
        self.directory = directory
        index = db
        metadata = side
    }

    public func search(_ query: String, semantic: Bool, limit: Int = 20) throws -> [ResourceHit] {
        guard (1...100).contains(limit), query.utf8.count <= 4096, !query.contains("\0") else {
            throw VectorFailure.invalid("Query")
        }
        let plain = String(query.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            $0.properties.canonicalCombiningClass.rawValue == 0
        })
        let terms = plain.split { !$0.isLetter && !$0.isNumber }
        guard !terms.isEmpty, terms.count <= 64 else { throw VectorFailure.invalid("Terms") }
        var candidates: [String:Float] = [:]
        if semantic {
            if encoder == nil { encoder = try E5QueryEncoder(assets:directory) }
            guard let encoder else { throw VectorFailure.invalid("Encoder") }
            let v = try encoder.embedding(for:query)
            let norm = sqrt(v.reduce(Float(0)) { $0 + $1 * $1 })
            guard v.count == 384, norm.isFinite, norm > 0 else { throw VectorFailure.invalid("Embedding") }
            try index.each("SELECT id,vector FROM docs") {
                candidates[try field($0,0)] = try documentCosine($0,column:1,query:v,norm:norm)
            }
        } else {
            try index.each("SELECT id,field,bm25(lex) FROM lex WHERE lex MATCH ?", "\""+terms.joined(separator:" ")+"\"") {
                let id = try field($0,0), name = try field($0,1)
                let weight: Float = name == "titles" ? 1.5 : name == "aliases" ? 1.3 : 1
                candidates[id] = max(candidates[id] ?? 0, -Float(sqlite3_column_double($0,2))*weight)
            }
        }
        let ranked = candidates.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        // Mirror enrichment/search.py. Neighbors can only boost existing matches,
        // so graph edges cannot add false positives to exact phrase results.
        var support: [String:Double] = [:]
        for (offset,match) in ranked.prefix(20).enumerated() {
            try metadata.each("""
                SELECT target,type,weight,'out' FROM edge WHERE source=?1
                UNION SELECT source,type,weight,'in' FROM edge WHERE target=?1
                """,match.key) { stmt in
                let weight = max(0,sqlite3_column_double(stmt,2))
                support[try field(stmt,0),default:0] += weight/(1 + weight)/Double(offset+1)
            }
        }
        var scored: [(id:String,score:Double)] = []
        for (offset,match) in ranked.prefix(max(100,limit*3)).enumerated() {
            let boost = min(0.05, (support[match.key] ?? 0)*0.08)
            let score = (1.0 + boost)/Double(11 + offset)
            scored.append((match.key,score))
        }
        scored.sort { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }
        return try scored.prefix(limit).map { id,_ in
            var citations: [ResourceCitation] = []
            try metadata.each("SELECT DISTINCT ref,start,end FROM citation WHERE resource_id=? ORDER BY ref,start,end",id) { row in
                let ref = try field(row,0)
                if citations.last?.reference == ref {
                    citations[citations.count - 1].conflictingEvidence = true
                    return
                }
                let decoder = JSONDecoder()
                let start = try decoder.decode(ResourceCitation.Address.self, from: Data(field(row,1).utf8))
                let end = try decoder.decode(ResourceCitation.Address.self, from: Data(field(row,2).utf8))
                citations.append(.init(reference:ref, start:start, end:end))
            }
            var hit: ResourceHit?
            try metadata.each("SELECT titles,summaries,aliases,site FROM resource WHERE id=? AND kind!='relation'",id) {
                let name = try label($0,0)
                let aliases = try JSONDecoder().decode([String].self,from:Data(field($0,2).utf8))
                let fallback = try field($0,3)
                hit = ResourceHit(id:id,title:name.isEmpty ? aliases.first ?? fallback : name,
                                  summary:try label($0,1),citations:citations)
            }
            guard let hit else { throw VectorFailure.invalid("Missing resource") }
            return hit
        }
    }
}
#endif
