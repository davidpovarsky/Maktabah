import CryptoKit
import Foundation
import MaktabahVectorNative
import SQLite3

enum VectorFailure: Error {
    case invalid(String)
}

func verify(_ url: URL, sha256: String) throws {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var hash = SHA256()
    // Foundation may autorelease bridged NSData until the actor yields.
    // Drain each chunk before reading another large bundle block.
    while true {
        let more = try autoreleasepool {
            guard let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty else { return false }
            hash.update(data: chunk)
            return true
        }
        if !more { break }
    }
    let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
    guard actual == sha256 else { throw VectorFailure.invalid("SHA-256 mismatch: " + url.lastPathComponent) }
}

/// FP32 CPU queries against the existing, independently generated T4 document vectors.
final class E5QueryEncoder {
    static let revision = "614241f622f53c4eeff9890bdc4f31cfecc418b3"
    static let documentRecipe = "e5-small-t4-fp16-html-heb-preview16384-max512-mean-int8-v1"
    private let tokenizer: UnsafeMutableRawPointer
    private let model: UnsafeMutableRawPointer

    init(assets: URL) throws {
        let json = assets.appendingPathComponent("tokenizer.json")
        let onnx = assets.appendingPathComponent("model.onnx")
        try verify(json, sha256: "0b44a9d7b51c3c62626640cda0e2c2f70fdacdc25bbbd68038369d14ebdf4c39")
        try verify(onnx, sha256: "ca456c06b3a9505ddfd9131408916dd79290368331e7d76bb621f1cba6bc8665")
        guard let tokenizer = mq_tokenizer_open(json.path) else { throw VectorFailure.invalid("Tokenizer load") }
        var message = [CChar](repeating: 0, count: 1024)
        guard let model = mq_model_open(onnx.path, &message, message.count) else {
            mq_tokenizer_close(tokenizer)
            throw VectorFailure.invalid(String(cString: message))
        }
        self.tokenizer = tokenizer
        self.model = model
    }

    deinit { mq_tokenizer_close(tokenizer); mq_model_close(model) }

    func tokenIDs(for query: String) throws -> [Int64] {
        let plain = query.unicodeScalars.filter {
            !(0x591...0x5c7).contains($0.value) || $0.properties.canonicalCombiningClass.rawValue == 0
        }
        guard !String(plain).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw VectorFailure.invalid("Empty query")
        }
        let bytes = Array(("query: " + String(plain)).utf8)
        var ids = [Int64](repeating: 0, count: 512)
        let count = mq_encode(tokenizer, bytes, bytes.count, &ids, ids.count)
        guard (2...512).contains(count) else { throw VectorFailure.invalid("Invalid tokenization") }
        return Array(ids.prefix(count))
    }

    func embedding(for query: String) throws -> [Float] {
        let ids = try tokenIDs(for: query)
        var vector = [Float](repeating: 0, count: 384)
        var message = [CChar](repeating: 0, count: 1024)
        guard mq_model_query(model, ids, ids.count, &vector, &message, message.count) == 1 else {
            throw VectorFailure.invalid(String(cString: message))
        }
        return vector
    }
}

struct VectorHit: Codable {
    let workID: String
    let editionID: String
    let ref: String
    let score: Float
}

final class E5DocumentIndex {
    let db: OpaquePointer

    init(database: URL, sha256: String) throws {
        try verify(database, sha256: sha256)
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(database.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
        guard status == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw VectorFailure.invalid("Open document index")
        }
        struct Manifest: Decodable { let recipe, revision, model: String }
        do {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, "SELECT json FROM manifest", -1, &statement, nil) == SQLITE_OK else {
                throw VectorFailure.invalid("Document manifest")
            }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else {
                throw VectorFailure.invalid("Missing manifest")
            }
            let m = try JSONDecoder().decode(Manifest.self, from: Data(String(cString: text).utf8))
            guard m.recipe == E5QueryEncoder.documentRecipe, m.revision == E5QueryEncoder.revision,
                  m.model == "intfloat/multilingual-e5-small" else { throw VectorFailure.invalid("Document encoder mismatch") }
        } catch { sqlite3_close(handle); throw error }
        self.db = handle
    }

    deinit { sqlite3_close(db) }

    func search(_ query: String, encoder: E5QueryEncoder, limit: Int = 5) throws -> [VectorHit] {
        try nearest(encoder.embedding(for: query), limit: limit)
    }

    func nearest(_ query: [Float], limit: Int = 5) throws -> [VectorHit] {
        let norm = sqrt(query.reduce(Float(0)) { $0 + $1 * $1 })
        guard query.count == 384, norm.isFinite, norm > 0, (1...1000).contains(limit) else {
            throw VectorFailure.invalid("Invalid query vector or limit")
        }
        var statement: OpaquePointer?
        let sql = "SELECT work_id,edition_id,ref,vector FROM docs ORDER BY id"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw VectorFailure.invalid("Document schema")
        }
        defer { sqlite3_finalize(statement) }
        var hits: [VectorHit] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            let score = try documentCosine(statement, column: 3, query: query, norm: norm)
            if hits.count < limit || score > hits[hits.count - 1].score {
                let hit = VectorHit(workID: String(cString: sqlite3_column_text(statement, 0)),
                                    editionID: String(cString: sqlite3_column_text(statement, 1)),
                                    ref: String(cString: sqlite3_column_text(statement, 2)), score: score)
                let insertion = hits.firstIndex { $0.score < score } ?? hits.endIndex
                hits.insert(hit, at: insertion)
                if hits.count > limit { hits.removeLast() }
            }
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw VectorFailure.invalid(String(cString: sqlite3_errmsg(db))) }
        return hits
    }
}

func documentCosine(_ statement: OpaquePointer?, column: Int32, query: [Float], norm: Float) throws -> Float {
    guard sqlite3_column_bytes(statement, column) == 384, let raw = sqlite3_column_blob(statement, column) else {
        throw VectorFailure.invalid("Invalid stored vector")
    }
    let bytes = raw.assumingMemoryBound(to: Int8.self)
    var dot: Float = 0, sum: Float = 0
    for i in 0..<384 {
        let value = Float(bytes[i])
        dot += query[i] * value
        sum += value * value
    }
    guard sum > 0 else { throw VectorFailure.invalid("Empty stored vector") }
    return dot / (sqrt(sum) * norm)
}
