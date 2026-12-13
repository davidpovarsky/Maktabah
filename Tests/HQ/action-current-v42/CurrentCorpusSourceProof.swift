import Foundation
import SQLite3
import OtzariaActionCore

// The source port below reads the full isolated, read-only production SQLite
// corpus. App readiness/state is an explicit host port, not an Apple UI claim.
// The original generic normalizer is compiled as a complete source projection.
enum TextPosition: Sendable { case legacyLine(Int) }
struct TextLocator: Sendable {
    let backend: ActionBackendID
    let workKey: String
    let position: TextPosition
}
enum LibraryBackendError: Error { case invalidLocator }
struct SourceObservation: Codable, Sendable {
    let name: String
    let sql: String
    let rows: [[String]]
}
struct ProbeCase: Codable, Sendable {
    let name: String
    let passed: Bool
    let expected: String
    let observed: String
}
struct CorpusProofReport: Codable {
    let scope: String
    let passed: Int
    let failed: Int
    let cases: [ProbeCase]
    let sourceObservations: [SourceObservation]
}
actor CurrentCorpusSource: ActionResolverDataPort, ActionBackendStatePort {
    let path: String
    let current = ActionBackendSnapshot(backend: .otzaria, generation: 42, rpcEpoch: nil)
    var observations: [SourceObservation] = []
    init(path: String) { self.path = path }
    func snapshot() async throws -> ActionBackendSnapshot { current }
    func report(for backend: ActionBackendID) async throws -> ActionBackendReport { .init(id: backend, operations: [:]) }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: true)
    }
    private func database() throws -> SQLiteDatabase {
        try SQLiteDatabase(path: path, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
    }
    func sourceObservations() -> [SourceObservation] { observations }
    func catalog(for backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogEntry] {
        guard backend == .otzaria else { throw ActionPortError.notSupported }
        let db = try database()
        let columns = try db.fetch(query: "PRAGMA table_info(book)") { $0.string(at: 1) ?? "" }
        guard !columns.contains("filePath") else { throw ActionPortError.invalidResponse }
        let sql = "SELECT id,title FROM book ORDER BY id"
        let rows = try db.fetch(query: sql) { row in (row.int(at: 0), row.string(at: 1) ?? "") }
        guard rows.count == 8300 else { throw ActionPortError.invalidResponse }
        observations.append(.init(name: "complete_original_catalog_rows", sql: sql,
            rows: [["count", String(rows.count)]] + rows.filter { $0.1.contains("כלי יקר") }.map { [String($0.0),$0.1] }))
        // This is the same current schema's source-owned numeric fallback.
        // No extra aliases, titles or locators are introduced.
        return rows.map { .init(workRef: .init(backend: .otzaria, workKey: "book:\($0.0)"),
            title: $0.1, aliases: [], provenance: "actual_v42_SQLite_book") }
    }
    private func bookID(_ work: ActionWorkRef) throws -> Int {
        guard work.backend == .otzaria, work.workKey.hasPrefix("book:"),
              let id = Int(work.workKey.dropFirst(5)), id > 0, work.workKey == "book:\(id)" else {
            throw ActionPortError.invalidResponse
        }
        return id
    }
    func referenceCandidates(_ query: ActionResolveReferenceQuery,
                             invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        if let work = query.workRef, let section = query.section {
            let id = try bookID(work)
            let db = try database()
            let sql = """
                SELECT t.id,txt.text,l.id,l.lineIndex FROM tocEntry t
                JOIN tocText txt ON txt.id=t.textId
                JOIN line l ON l.id=t.lineId AND l.bookId=t.bookId
                WHERE t.bookId=? ORDER BY l.lineIndex,t.id
                """
            let rows = try db.fetch(query: sql, parameters: [id]) { row in
                (row.int(at: 0),row.string(at: 1) ?? "",row.int(at: 2),row.int(at: 3))
            }
            observations.append(.init(name: "source_TOC_for_\(work.workKey)_\(section)", sql: sql,
                rows: rows.map { [String($0.0),$0.1,String($0.2),String($0.3)] }))
            let entries = rows.map { ActionSourceSectionEntry(
                locator: .init(backend: .otzaria, workKey: work.workKey, position: .legacyLine(Int64($0.3))), title: $0.1) }
            return try CatalogActionResolver.sourceSectionCandidates(section: section, work: work,
                entries: entries, invocation: invocation)
        }
        guard let text = query.text else { return .notFound }
        do {
            let original = try await OriginalOtzariaReferenceParser().normalizedLocator(for: text)
            switch original.position {
            case .legacyLine(let line):
                return .unique(.init(backend: original.backend, workKey: original.workKey,
                    position: .legacyLine(Int64(line))))
            }
        } catch LibraryBackendError.invalidLocator { return .notFound }
    }
    func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        let id = try bookID(.init(backend: ref.backend, workKey: ref.workKey))
        guard case .legacyLine(let line) = ref.position else { throw ActionPortError.invalidResponse }
        let db = try database()
        let sql = "SELECT l.id,l.bookId,l.lineIndex,b.title FROM line l JOIN book b ON b.id=l.bookId WHERE l.bookId=? AND l.lineIndex=?"
        let rows = try db.fetch(query: sql, parameters: [id,line]) { row in
            [String(row.int(at: 0)),String(row.int(at: 1)),String(row.int(at: 2)),row.string(at: 3) ?? ""]
        }
        observations.append(.init(name: "exact_SQL_source_validation", sql: sql, rows: rows))
        guard rows.count == 1 else { throw ActionPortError.notFound }
        return ref
    }
}
@main struct CurrentCorpusSourceProof {
    static func describe(_ resolution: ActionResolution<ActionTextRef>) -> String {
        switch resolution {
        case .notFound:return "not_found"
        case .unique(let value):
            switch value.position {
            case .legacyLine(let line):return "\(value.workKey)|\(line)"
            case .canonicalRef(let text):return "\(value.workKey)|\(text)"
            }
        case .ambiguous(let values):return "ambiguous:\(values.count)"
        }
    }
    static func main() async throws {
        let path=CommandLine.arguments[1], output=URL(fileURLWithPath: CommandLine.arguments[2])
        let source=CurrentCorpusSource(path:path)
        let resolver=CatalogActionResolver(data:source,state:source)
        var checks:[ProbeCase]=[]
        func invocation() -> ActionPortInvocation {
            .init(requestId:UUID(),snapshot:.init(backend:.otzaria,generation:42,rpcEpoch:nil),
                  deadlineUptimeNanoseconds:DispatchTime.now().uptimeNanoseconds+30_000_000_000)
        }
        let work=ActionWorkRef(backend:.otzaria,workKey:"book:3478")
        let found=try await resolver.resolveWork(.init(backend:.otzaria,query:"כלי יקר על דברים"),invocation:invocation())
        let workMatch:Bool
        if case .unique(let actual)=found { workMatch=actual==work } else { workMatch=false }
        checks.append(.init(name:"exact_current_canonical_work",passed:workMatch,expected:"book:3478",observed:String(describing:found)))
        let cases:[(String,ActionResolveReferenceQuery,String)]=[
            ("whole_canonical_title",.init(backend:.otzaria,text:"כלי יקר על דברים"),"book:3478|0"),
            ("whole_title_whitespace",.init(backend:.otzaria,text:"  כלי   יקר על דברים  "),"book:3478|0"),
            ("whole_title_original_chapter",.init(backend:.otzaria,text:"כלי יקר על דברים פרק א"),"book:3478|2"),
            ("explicit_root_TOC_proof",.init(backend:.otzaria,workRef:work,section:"כלי יקר על דברים"),"book:3478|0"),
            ("explicit_chapter_TOC_proof",.init(backend:.otzaria,workRef:work,section:"פרק א"),"book:3478|2"),
            ("original_numeric_parser_and_source",.init(backend:.otzaria,text:"3478|2"),"book:3478|2"),
            ("foreign_book_title_is_not_a_section",.init(backend:.otzaria,workRef:work,section:"כלי יקר על שמות"),"not_found"),
            ("absent_source_chapter",.init(backend:.otzaria,text:"כלי יקר על דברים פרק קכט"),"not_found"),
            ("unreported_alias",.init(backend:.otzaria,text:"Kli Yakar Deuteronomy"),"not_found")
        ]
        for (name,query,expected) in cases {
            let result=try await resolver.resolveReference(query,invocation:invocation())
            let actual=describe(result)
            checks.append(.init(name:name,passed:actual==expected,expected:expected,observed:actual))
        }
        let report=CorpusProofReport(scope:"Complete current original ActionCore resolver and source-section matcher; full real v42 catalog/TOC/existence SQL via original SQLite connection. App backend readiness/scene and catalogue transport are explicit ports. No Apple UI acceptance.",
            passed:checks.filter(\.passed).count,failed:checks.filter{ !$0.passed }.count,
            cases:checks,sourceObservations:await source.sourceObservations())
        let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        try encoder.encode(report).write(to:output)
        print("REAL_V42_RESOLVER passed=\(report.passed) failed=\(report.failed)")
        if report.failed>0 { exit(1) }
    }
}
