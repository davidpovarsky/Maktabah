import CryptoKit
import Foundation
import SQLite3

/// Explicit internal review only. Neither overlay is an installed reader database.
/// Keep this non-Sendable session on one executor. The owner invalidates it on
/// catalog replacement or a change to the set of admitted, readable editions.
public final class CatalogGraphReviewProvider {
    public enum Failure: Error { case staleGeneration, invalidOverlay }
    public enum Overlay {
        case citations, topics, topicSidecar

        fileprivate var schema: String {
            switch self {
            case .citations: "internal-ref-overlay-v1"
            case .topics: "internal-topic-review-v1"
            case .topicSidecar: "internal-topic-sidecar-v1"
            }
        }

        fileprivate var digest: String {
            switch self {
            case .citations: "418d43aa09fe81bd40dab20634c28cc0ec03901255811451a9c736fa7d65d909"
            case .topicSidecar: "c20ca991e4553ad54bb23b1b87d6efd3b987242d55cff45ffdb548d30ddf32c2"
            case .topics: "4fcdc1214b0fb4d501ad888cd6a48742ae3226f1aed174e369616c879967d5b5"
            }
        }
    }

    public struct Citation {
        public let direction, kind, reference, textSHA256, provenance: String
        public let ordinal: Int
    }

    public struct Relation {
        public let direction, kind, topic: String
    }

    private let db: OpaquePointer
    private let overlay: Overlay
    private let editions: Set<String>
    private let isCurrent: () -> Bool

    /// Pass the active catalog digest and the owner's live generation check.
    /// A missing optional attachment does not search other folders or providers.
    public init?(reviewFile: URL?, overlay: Overlay, catalogSHA256: String,
                 readableEditions: Set<String>, isCurrent: @escaping () -> Bool) throws {
        guard let reviewFile else { return nil }
        guard isCurrent(), catalogSHA256 == "54289733f04044e121a74add5a7ef03bdf4b7dbd8d864e880cf85b60409799c1"
        else { throw Failure.staleGeneration }
        guard reviewFile.isFileURL else { throw Failure.invalidOverlay }
        let file = try FileHandle(forReadingFrom: reviewFile)
        defer { try? file.close() }
        let limit = 32 * 1024 * 1024
        guard let data = try file.read(upToCount: limit + 1), data.count <= limit,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == overlay.digest
        else { throw Failure.invalidOverlay }

        // Open exactly the authenticated bytes, never a later path or a sibling WAL.
        self.db = try Self.snapshot(data)
        self.overlay = overlay
        self.editions = readableEditions
        self.isCurrent = isCurrent
        let meta = try rows("SELECT key,value FROM meta", [], 2)
        let values = Dictionary(uniqueKeysWithValues: meta.map { ($0[0], $0[1]) })
        guard values["catalogSHA256"] == catalogSHA256,
              values["schema"] == overlay.schema,
              values["scope"] == (overlay == .citations ? "INTERNAL_ONLY" : "internal-review-only"),
              overlay == .citations || values["topicRights"] == "Sefaria, license unverified, no redistribution"
        else { throw Failure.invalidOverlay }
    }

    private static func snapshot(_ data: Data) throws -> OpaquePointer {
        var handle: OpaquePointer?
        guard sqlite3_open(":memory:", &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Failure.invalidOverlay
        }
        guard let bytes = sqlite3_malloc64(UInt64(data.count))?.assumingMemoryBound(to: UInt8.self) else {
            sqlite3_close(handle)
            throw Failure.invalidOverlay
        }
        data.copyBytes(to: bytes, count: data.count)
        // FREEONCLOSE also frees the buffer on deserialize failure.
        let flags = UInt32(SQLITE_DESERIALIZE_READONLY | SQLITE_DESERIALIZE_FREEONCLOSE)
        let size = Int64(data.count)
        guard sqlite3_deserialize(handle, "main", bytes, size, size, flags) == SQLITE_OK else {
            sqlite3_close(handle)
            throw Failure.invalidOverlay
        }
        return handle
    }

    deinit { sqlite3_close(db) }

    private func rows(_ sql: String, _ arguments: [String], _ count: Int) throws -> [[String]] {
        guard isCurrent() else { throw Failure.staleGeneration }
        let statement = try OtzariaSQLiteStatement(database: db, sql: sql)
        for (i, value) in arguments.enumerated() { try statement.bind(value, at: Int32(i + 1)) }
        var result = [[String]]()
        while try statement.step() {
            try Task.checkCancellation()
            result.append(try (0..<count).map {
                guard let value = statement.columnString(Int32($0)), !value.isEmpty else {
                    throw Failure.invalidOverlay
                }
                return value
            })
        }
        guard isCurrent() else { throw Failure.staleGeneration }
        return result
    }

    private static let exact = """
        WITH exact AS (
            SELECT r.work,r.ref,r.edition,p.id,p.ordinal,p.textSHA
            FROM resolution r JOIN endpoint p ON p.id=r.point AND p.ref=r.ref AND p.edition=r.edition
            JOIN editions e ON e.edition=r.edition AND e.work=r.work
            WHERE r.status='exact' AND p.ordinal>=0 AND length(p.textSHA)=64
              AND e.license IN ('CC-BY','CC-BY-SA','CC0','PD')
              AND length(e.attribution)>0 AND length(e.revision)>0 AND length(e.segments)=64
        )
        """

    public func links(from edition: String, reference: String, to target: String) throws -> [Citation] {
        guard editions.contains(edition), editions.contains(target) else { return [] }
        return try rows(Self.exact + """
            , directed AS (
              SELECT a AS src,ra AS origin,b AS dst,rb AS dest,kind,provenance,'forward' AS direction
              FROM edges WHERE ra=?
              UNION ALL SELECT b,rb,a,ra,kind,provenance,'reverse' FROM edges WHERE rb=?
            )
            SELECT direction,kind,dest,t.textSHA,provenance,t.ordinal FROM directed
            JOIN exact s ON s.work=src AND s.ref=origin AND s.edition=?
            JOIN exact t ON t.work=dst AND t.ref=dest AND t.edition=?
            ORDER BY dest,kind,provenance
            """, [reference, reference, edition, target], 6).map {
                guard let ordinal = Int($0[5]) else { throw Failure.invalidOverlay }
                return Citation(direction: $0[0], kind: $0[1], reference: $0[2],
                                textSHA256: $0[3], provenance: $0[4], ordinal: ordinal)
            }
    }

    public func related(to topic: String) throws -> [Relation] {
        guard overlay != .citations else { return [] }
        return try rows("""
            SELECT 'out',kind,dst FROM topic_edge WHERE src=?
            UNION SELECT 'in',kind,src FROM topic_edge WHERE dst=? ORDER BY 1,2,3
            """, [topic, topic], 3).map { Relation(direction: $0[0], kind: $0[1], topic: $0[2]) }
    }

    public func topics(edition: String, reference: String) throws -> [String] {
        guard overlay != .citations, editions.contains(edition) else { return [] }
        return try rows(Self.exact + """
             SELECT DISTINCT topic FROM exact JOIN about USING(work,ref)
             WHERE edition=? AND ref=? ORDER BY topic
            """, [edition, reference], 1).map { $0[0] }
    }

    public func references(topic: String, edition: String) throws -> [String] {
        guard overlay != .citations, editions.contains(edition) else { return [] }
        return try rows(Self.exact + """
             SELECT DISTINCT ref FROM about JOIN exact USING(work,ref)
             WHERE topic=? AND edition=? ORDER BY ref
            """, [topic, edition], 1).map { $0[0] }
    }

    /// Only prevalidated same-parent ranges in this immutable generation qualify.
    public func span(topic: String, edition: String, range: String) throws -> [String] {
        guard overlay != .citations, editions.contains(edition) else { return [] }
        let points = try rows(Self.exact + """
             SELECT DISTINCT s.position,p.ref,p.ordinal FROM span_point s JOIN exact p ON p.id=s.point
             WHERE s.topic=? AND p.edition=? AND s.ref=? ORDER BY s.position
            """, [topic, edition, range], 3)
        guard (2...512).contains(points.count), let first = Int(points[0][2]),
              points.enumerated().allSatisfy({ i, p in Int(p[0]) == i && Int(p[2]) == first + i })
        else { return [] }
        return points.map { $0[1] }
    }

    public func covering(edition: String, reference: String) throws -> [(topic: String, range: String)] {
        guard overlay != .citations, editions.contains(edition) else { return [] }
        return try rows(Self.exact + """
             SELECT DISTINCT s.topic,s.ref FROM exact p JOIN span_point s ON s.point=p.id
             WHERE p.edition=? AND p.ref=? ORDER BY 1,2
            """, [edition, reference], 2).map { ($0[0], $0[1]) }
    }
}
