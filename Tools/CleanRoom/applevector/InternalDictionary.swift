#if targetEnvironment(simulator) || os(macOS)
import CryptoKit
import Foundation

/// Explicit internal import into an existing, trusted private directory.
/// Never uses the native manager's path, release marker or download service.
/// Validate off the main actor before opening a read-only search session.
public struct InternalDictionary: Sendable {
    public enum Failure: Error { case disabled, invalidInput, invalidInstallation }
    private static let bytes = 147496960
    private static let digest = "90756f85d1c223136b19ac6d55f11ff3c14482d1a92feb2eebfff501158947f7"
    private static let marker = Data("""
    {"profile":"cleanroom-pd12","bytes":\(bytes),"sha256":"\(digest)"}
    """.utf8)
    private let root: URL
    private let enabled: Bool
    private var directory: URL { root.appendingPathComponent("cleanroom-pd12", isDirectory: true) }

    public init(root: URL, enabled: Bool = false) {
        self.root = root
        self.enabled = enabled
    }

    private static func require(_ url: URL, type: FileAttributeType, size: Int? = nil) throws {
        guard url.isFileURL, (url.host ?? "").isEmpty else { throw Failure.invalidInput }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == type,
              size == nil || (attributes[.size] as? NSNumber)?.intValue == size else {
            throw Failure.invalidInstallation
        }
    }

    private static func validate(_ folder: URL) throws -> URL {
        try require(folder, type: .typeDirectory)
        // Reject symlinks and any SQLite sidecars that could shadow the pinned bytes.
        guard Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)) ==
                ["lexical.db", "identity.json"] else { throw Failure.invalidInstallation }
        let identity = folder.appendingPathComponent("identity.json")
        try require(identity, type: .typeRegular, size: marker.count)
        guard try Data(contentsOf: identity) == marker else { throw Failure.invalidInstallation }
        let db = folder.appendingPathComponent("lexical.db")
        try require(db, type: .typeRegular, size: bytes)
        let file = try FileHandle(forReadingFrom: db)
        defer { try? file.close() }
        var hash = SHA256()
        // Drain Foundation's bridged NSData before the next chunk.
        while true {
            let more = try autoreleasepool {
                guard let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty else { return false }
                hash.update(data: chunk)
                return true
            }
            if !more { break }
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == digest else {
            throw Failure.invalidInstallation
        }
        return db
    }

    public func validatedDatabaseURL() throws -> URL {
        guard enabled else { throw Failure.disabled }
        try Self.require(root, type: .typeDirectory)
        return try Self.validate(directory)
    }

    /// Publish both files together. Do not overwrite an existing installation,
    /// even if its marker is stale or its contents were changed.
    @discardableResult
    public func install(from source: URL) throws -> URL {
        guard enabled else { throw Failure.disabled }
        try Self.require(root, type: .typeDirectory)
        try Self.require(source, type: .typeRegular, size: Self.bytes)
        let fm = FileManager.default
        let stage = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: false,
                               attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: stage) }
        let db = stage.appendingPathComponent("lexical.db")
        try fm.copyItem(at: source, to: db)
        try fm.setAttributes([.posixPermissions: 0o400], ofItemAtPath: db.path)
        try Self.marker.write(to: stage.appendingPathComponent("identity.json"), options: .withoutOverwriting)
        _ = try Self.validate(stage)
        try fm.moveItem(at: stage, to: directory)
        return try validatedDatabaseURL()
    }
}
#endif

#if targetEnvironment(simulator) || os(macOS)
import SQLite3

extension InternalDictionary {
    static func available(_ environment: [String: String]) -> Bool {
        environment["MAKTABAH_INTERNAL_DICTIONARY_SHA256"] == digest
    }

    struct Match: Identifiable, Sendable {
        let id: String
        let spellings: [String]
    }

    static func search(root: URL, environment: [String: String], query: String) throws -> [Match] {
        guard available(environment) else { throw Failure.disabled }
        guard query.utf8.count <= 512, !query.contains("\0") else { throw Failure.invalidInput }
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var folded = ""
        for scalar in raw.decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .format: continue
            default: break
            }
            switch scalar.value {
            case 0x05f3, 0x2018, 0x2019: folded += "'"
            case 0x05f4, 0x201c, 0x201d: folded += "\""
            case 0x05be: folded += " "
            default: folded.unicodeScalars.append(scalar)
            }
        }
        let key = folded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !key.isEmpty else { return [] }
        try Task.checkCancellation()
        let store = InternalDictionary(root: root, enabled: true)
        try require(root, type: .typeDirectory)
        let file: URL
        if try FileManager.default.contentsOfDirectory(atPath: root.path).contains(store.directory.lastPathComponent) {
            file = try store.validatedDatabaseURL()
        } else {
            let source = root.appendingPathComponent("lexicon-full12", isDirectory: true)
            try require(source, type: .typeDirectory)
            file = try store.install(from: source.appendingPathComponent("lexical.db"))
        }
        try Task.checkCancellation()
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(file.absoluteString + "?immutable=1", &db,
                              SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            throw Failure.invalidInstallation
        }
        let sql = """
            WITH matches AS (
                SELECT base_id FROM surface WHERE value IN (?1,?2)
                UNION SELECT id FROM base WHERE value IN (?1,?2)
                UNION SELECT s.base_id FROM variant v
                    JOIN surface_variant sv ON sv.variant_id=v.id
                    JOIN surface s ON s.id=sv.surface_id WHERE v.value IN (?1,?2)
            )
            SELECT b.value,s.value,v.value FROM matches m JOIN base b ON b.id=m.base_id
            LEFT JOIN surface s ON s.base_id=b.id
            LEFT JOIN surface_variant sv ON sv.surface_id=s.id
            LEFT JOIN variant v ON v.id=sv.variant_id
            """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_bind_text(stmt, 1, raw, -1, copy) == SQLITE_OK,
              sqlite3_bind_text(stmt, 2, key, -1, copy) == SQLITE_OK else {
            throw Failure.invalidInstallation
        }
        var rows: [String: Set<String>] = [:]
        while true {
            try Task.checkCancellation()
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                guard let value = sqlite3_column_text(stmt, 0) else { throw Failure.invalidInstallation }
                let base = String(cString: value)
                rows[base, default: []].insert(base)
                for i: Int32 in [1, 2] {
                    if let form = sqlite3_column_text(stmt, i) {
                        rows[base, default: []].insert(String(cString: form))
                    }
                }
            case SQLITE_DONE:
                return rows.keys.sorted().map { base in
                    Match(id: base, spellings: (rows[base] ?? []).filter { $0 != base }.sorted())
                }
            default: throw Failure.invalidInstallation
            }
        }
    }
}
#endif

#if targetEnvironment(simulator) && os(iOS)
import SwiftUI

struct InternalDictionaryView: View {
    @State private var query = ""
    @State private var matches: [InternalDictionary.Match] = []
    @State private var submission: UUID?
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        List {
            if busy { ProgressView() }
            if !status.isEmpty { Text(status) }
            ForEach(matches) { match in
                Section {
                    Text(verbatim: match.id).font(.headline).textSelection(.enabled)
                    ForEach(match.spellings, id: \.self) { form in
                        Text(verbatim: form).textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("מילון")
        .searchable(text: $query, prompt: "חיפוש במילון")
        .onSubmit(of: .search) { submission = UUID() }
        .onChange(of: query) { _ in
            submission = nil
            busy = false
            matches = []
            status = ""
        }
        .task(id: submission) {
            guard let id = submission, ResourceSearchModel.isEnabled else { return }
            let input = query
            busy = true
            status = ""
            matches = []
            defer { if id == submission { busy = false } }
            let work = Task.detached(priority: .userInitiated) {
                let folder = URL.documentsDirectory.appendingPathComponent("MaktabahInternal", isDirectory: true)
                return try InternalDictionary.search(root: folder,
                    environment: ProcessInfo.processInfo.environment, query: input)
            }
            do {
                let found = try await withTaskCancellationHandler(operation: { try await work.value },
                                                                  onCancel: { work.cancel() })
                guard !Task.isCancelled, id == submission else { return }
                matches = found
                if found.isEmpty { status = "אין תוצאות" }
            } catch {
                if !Task.isCancelled, id == submission { status = "המילון אינו זמין" }
            }
        }
    }
}
#endif
