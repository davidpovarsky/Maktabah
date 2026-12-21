import Foundation
import SQLite3
import Testing
import TorahInspectorCore
@testable import OtzariaSharedCorpus

@Suite("Original Otzaria reader export")
struct OtzariaSharedCorpusTests {
    @Test("Exported facade decodes actual split Zstd rows and preserves source identity")
    func compressedReadAndCitation() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: true)
        defer { fixture.remove() }
        let leases = ReaderLeaseRecorder()
        let reader = OtzariaCorpusReader(access: fixture.access(leases: leases))
        let book = try await reader.book(stableBookID: ReaderFixture.stableBook)
        let read = try await reader.read(book, startingAtLineIndex: 0, endingAtLineIndex: 2, limit: 3)
        #expect(read.lines.map(\.id) == [10, 11])
        #expect(read.lines.map(\.lineIndex) == [0, 2])
        #expect(Data(read.lines[0].content.utf8) == Data(ReaderFixture.markup.utf8))
        #expect(read.source.editionID == OtzariaCorpusEdition.baseLineContent.rawValue)
        #expect(read.source.generationID == book.generation.id)
        #expect(read.source.canonicalRef == "otzaria:range:v1:1:0:2")
        #expect(read.source.stableBookID.utf8.elementsEqual(ReaderFixture.stableBook.utf8))
        let quote = try read.citation()
        #expect(quote.segmentReferences == ["otzaria:v1:1:0", "otzaria:v1:1:2"])
        #expect(Data(quote.text.utf8) == Data("בְּרֵאשִׁית & אמת\nשָׁלוֹם".utf8))
        #expect(quote.attribution.title == "Synthetic original-reader fixture")
        #expect(leases.active == 0)
        await reader.retire()
    }

    @Test("Concrete registry factory reopens its range and uses original TOC and links")
    func registryRoundTrip() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: false)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let book = try await reader.book(stableBookID: ReaderFixture.stableBook)
        let read = try await reader.read(book, startingAtLineIndex: 0, endingAtLineIndex: 2, limit: 3)
        let registry = TorahProviderRegistry()
        try await registry.register(reader.providerRegistration(attribution: .init(title: "Fixture")))
        let descriptors = await registry.descriptors()
        #expect(descriptors.count == 1)
        #expect(descriptors[0].connectivity == .local)
        #expect(!descriptors[0].capabilities.contains(.search))
        #expect(!descriptors[0].capabilities.contains(.topics))
        let reopened = try await registry.read(.init(source: read.source), providerID: "otzaria")
        #expect(reopened.source == read.source)
        #expect(reopened.document.segments.map(\.text) == read.lines.map(\.text))
        let payload = try OtzariaCorpusProvenance.decode(rawProviderPayload: reopened.document.rawProviderPayload)
        #expect(payload.source == read.source)
        #expect(payload.attribution == read.attribution)
        #expect(payload.segmentReferences == ["otzaria:v1:1:0", "otzaria:v1:1:2"])
        let segment = try #require(reopened.document.segments.last)
        let transfer = TorahSourceTransfer(segment: segment, document: reopened.document)
        #expect(transfer.rawProviderPayload.utf8.elementsEqual(reopened.document.rawProviderPayload.utf8))
        let transferred = try OtzariaCorpusProvenance.decode(rawProviderPayload: transfer.rawProviderPayload)
        let exactPoint = try transferred.source(forCanonicalRef: transfer.canonicalRef)
        #expect(exactPoint.profileID == read.source.profileID)
        #expect(exactPoint.generationID == read.source.generationID)
        #expect(exactPoint.editionID == read.source.editionID)
        #expect(exactPoint.startLine == 2 && exactPoint.endLine == 2 && exactPoint.sectionRef == nil)
        let pointRead = try await registry.read(.init(source: exactPoint), providerID: "otzaria")
        #expect(pointRead.source == exactPoint)
        #expect(pointRead.document.segments.map(\.text) == [transfer.text])
        #expect(throws: OtzariaCorpusProvenance.ValidationError.sourceNotInPayload) {
            _ = try transferred.source(forCanonicalRef: "otzaria:v1:1:1")
        }
        #expect(throws: OtzariaCorpusProvenance.ValidationError.invalidPayload) {
            _ = try OtzariaCorpusProvenance.decode(rawProviderPayload: "{}")
        }

        let toc = try await reader.tableOfContents(book)
        #expect(toc.entries.count == 1)
        #expect(toc.entries[0].lineIndex == 0)
        #expect(toc.entries[0].title == "פתיחה")
        let links = try await reader.links(book, lineIndex: 0)
        #expect(links.sourceLine.id == 10)
        #expect(links.sources.count == 1)
        #expect(links.sources[0].linkedLineId == 20)
        #expect(links.sources[0].text == "פירוש ממשי")
        #expect(links.sources[0].linkedCategoryPath == ["תורה"])
        let sourceLinks = try await registry.links(for: read.source, allowNetwork: false)
        #expect(sourceLinks.count == 1)
        #expect(sourceLinks[0].sourceRef == "otzaria:v1:2:0")
        #expect(sourceLinks[0].canonicalBookID == "book:2")
        await reader.retire()
    }

    @Test("Strict no-fill projection keeps original row bytes and exact source admission")
    func strictNoFillPreservesOriginalProjectionAndIdentity() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: true)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let book = try await reader.book(stableBookID: ReaderFixture.stableBook)
        let read = try await reader.read(book, startingAtLineIndex: 0, endingAtLineIndex: 2, limit: 3)
        let registry = TorahProviderRegistry()
        try await registry.register(reader.providerRegistration(attribution: .init(title: "Fixture")))
        let original = try await registry.read(.init(source: read.source), providerID: "otzaria")
        let strict = try await registry.read(.init(source: read.source,
            textRequest: .init(fillInMissingSegments: false)), providerID: "otzaria")
        #expect(strict.source == read.source)
        #expect(strict.document.segments.map { Data($0.text.utf8) } == read.lines.map { Data($0.text.utf8) })
        #expect(strict.document.segments.map(\.canonicalRef) == ["otzaria:v1:1:0", "otzaria:v1:1:2"])
        #expect(strict.document.rawProviderPayload.utf8.elementsEqual(original.document.rawProviderPayload.utf8))

        func changing(stableBookID: String? = nil, editionID: String? = nil,
                      profileID: String? = nil, generationID: String? = nil) -> TorahSourceReference {
            .init(providerID: read.source.providerID,
                  stableBookID: stableBookID ?? read.source.stableBookID,
                  editionID: editionID ?? read.source.editionID,
                  profileID: profileID ?? read.source.profileID,
                  generationID: generationID ?? read.source.generationID,
                  canonicalRef: read.source.canonicalRef, sectionRef: read.source.sectionRef,
                  startLine: read.source.startLine, endLine: read.source.endLine)
        }
        for changed in [changing(stableBookID: "another-book"), changing(editionID: "another-edition"),
                        changing(profileID: "another-profile"), changing(generationID: "another-generation")] {
            await #expect(throws: TorahProviderError.staleSource) {
                _ = try await registry.read(.init(source: changed,
                    textRequest: .init(fillInMissingSegments: false)), providerID: "otzaria")
            }
        }
        await #expect(throws: TorahProviderError.capabilityUnavailable("otzaria")) {
            _ = try await registry.read(.init(source: read.source,
                textRequest: .init(language: "english", fillInMissingSegments: false)), providerID: "otzaria")
        }
        await #expect(throws: OtzariaCorpusReaderError.lineNotFound) {
            _ = try await registry.read(.init(reference: "otzaria:v1:1:1",
                textRequest: .init(fillInMissingSegments: false)), providerID: "otzaria")
        }
        await reader.retire()
    }

    @Test("A missing start and a missing range end never substitute a neighboring row")
    func missingAddress() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: false)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let book = try await reader.book(stableBookID: ReaderFixture.stableBook)
        await #expect(throws: OtzariaCorpusReaderError.lineNotFound) {
            _ = try await reader.read(book, startingAtLineIndex: 1)
        }
        await #expect(throws: OtzariaCorpusReaderError.lineNotFound) {
            _ = try await reader.read(book, startingAtLineIndex: 0, endingAtLineIndex: 1)
        }
        #expect(throws: OtzariaCorpusAddress.AddressError.invalidReference) {
            _ = try OtzariaCorpusAddress(reference: "otzaria:v1:01:0")
        }
        #expect(throws: OtzariaCorpusAddress.AddressError.invalidReference) {
            _ = try OtzariaCorpusAddress(reference: "otzaria:range:v1:1:0:1000")
        }
        await reader.retire()
    }

    @Test("Exact Hebrew labels require a unique address and a current book token")
    func exactHebrewReference() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: true, duplicateLabel: true)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let other = OtzariaCorpusReader(access: fixture.access())
        let book = try await reader.book(stableBookID: ReaderFixture.stableBook)
        let value = try await reader.read(book, exactHebrewReference: "בראשית ב")
        #expect(value.source.canonicalRef == "otzaria:v1:1:2")
        #expect(value.source.editionID == OtzariaCorpusEdition.baseLineContent.rawValue)
        for invalid in ["בראשית א", "פירוש א", "בראשית, ב", "בראשית ב "] {
            await #expect(throws: OtzariaCorpusReaderError.lineNotFound) {
                _ = try await reader.read(book, exactHebrewReference: invalid)
            }
        }
        await #expect(throws: OtzariaCorpusReaderError.foreignBook) {
            _ = try await other.read(book, exactHebrewReference: "בראשית ב")
        }
        try fixture.rotateGeneration()
        await #expect(throws: OtzariaCorpusReaderError.staleGeneration) {
            _ = try await reader.read(book, exactHebrewReference: "בראשית ב")
        }
        await reader.retire()
        await other.retire()
    }

    @Test("Original miniTest10 reference and compressed verse", .enabled(if: ProcessInfo.processInfo.environment["OTZARIA_MINITEST10_DB"] != nil))
    func exactHebrewOriginal() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["OTZARIA_MINITEST10_DB"])
        let db = try OtzariaSQLiteConnection.openReadOnly(url: URL(fileURLWithPath: path))
        defer { db.close() }
        let repo = OtzariaSQLiteBookTextRepository(database: db)
        let label = "בראשית, א, א"
        let result = try await repo.exactHebrewLine(bookId: 1, reference: label)
        let index = try #require(result)
        #expect(index == 2)
        let rows = try await repo.lines(bookId: 1, startingAtLineIndex: index, limit: 1)
        #expect(rows.first?.heRef == label)
        #expect(rows.first?.content.contains("אֱלֹהִ֑ים") == true)
        let wrong = try await repo.exactHebrewLine(bookId: 28, reference: label)
        let unsupported = try await repo.exactHebrewLine(bookId: 1, reference: "בראשית א:א")
        #expect(wrong == nil && unsupported == nil)
    }

    @Test("Book tokens reject another reader and a new canonical generation")
    func tokenFences() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: false)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let other = OtzariaCorpusReader(access: fixture.access())
        let book = try await reader.book(stableBookID: ReaderFixture.stableBook)
        await #expect(throws: OtzariaCorpusReaderError.foreignBook) {
            _ = try await other.read(book, startingAtLineIndex: 0)
        }
        try fixture.rotateGeneration()
        await #expect(throws: OtzariaCorpusReaderError.staleGeneration) {
            _ = try await reader.read(book, startingAtLineIndex: 0)
        }
        await reader.retire()
        await other.retire()
    }

    @Test("Retirement cancels and drains a lease held across an original validator await")
    func retirementDrains() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: false)
        defer { fixture.remove() }
        let leases = ReaderLeaseRecorder()
        let gate = ReaderValidatorGate()
        let reader = OtzariaCorpusReader(access: fixture.access(leases: leases, validator: { _ in
            try await gate.parkUntilCancellation()
        }))
        let pending = Task { try await reader.catalog() }
        await gate.waitUntilEntered()
        #expect(leases.active == 1)
        await reader.retire()
        #expect(leases.active == 0)
        switch await pending.result {
        case .success: Issue.record("Retired source work delivered a result.")
        case .failure(let error): #expect(error is CancellationError)
        }
        await #expect(throws: OtzariaCorpusReaderError.inactive) { _ = try await reader.catalog() }
    }
}

private struct ReaderFixture: Sendable {
    static let stableBook = "תּוֹרָה.txt"
    static let markup = "<b>בְּרֵאשִׁית</b> &amp; אמת"
    let root: URL
    let paths: TorahCorpusPaths

    static func make(splitCompressed: Bool, duplicateLabel: Bool = false) async throws -> ReaderFixture {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("OtzariaSharedReader-\(UUID().uuidString)", isDirectory: true)
        let paths = try TorahCorpusPaths(rootURL: root, profileID: "miniTest10")
        try FileManager.default.createDirectory(at: paths.databaseRootURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: paths.zayitIndexURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: paths.lexicalDatabaseURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let contentColumn = splitCompressed ? "" : ", content BLOB"
        var sql = """
        CREATE TABLE category(id INTEGER PRIMARY KEY,parentId INTEGER,title TEXT,level INTEGER,orderIndex INTEGER);
        INSERT INTO category VALUES(1,NULL,'תורה',0,0);
        CREATE TABLE book(id INTEGER PRIMARY KEY,title TEXT,categoryId INTEGER,orderIndex INTEGER,totalLines INTEGER,
          heShortDesc TEXT,filePath TEXT,fileType TEXT,isBaseBook INTEGER,hasTeamim INTEGER,hasNekudot INTEGER,
          hasTargumConnection INTEGER,hasReferenceConnection INTEGER,hasSourceConnection INTEGER,
          hasCommentaryConnection INTEGER,hasOtherConnection INTEGER);
        INSERT INTO book VALUES(1,'ספר מקור',1,0,3,NULL,'  \(stableBook)  ','txt',1,0,1,0,0,0,1,0);
        INSERT INTO book VALUES(2,'פירוש',1,1,1,NULL,NULL,'txt',0,0,0,0,0,0,1,0);
        CREATE TABLE line(id INTEGER PRIMARY KEY,bookId INTEGER,lineIndex INTEGER,heRef TEXT\(contentColumn));
        CREATE TABLE tocText(id INTEGER PRIMARY KEY,text TEXT);
        INSERT INTO tocText VALUES(1,'<b>פתיחה</b>');
        CREATE TABLE tocEntry(id INTEGER PRIMARY KEY,bookId INTEGER,parentId INTEGER,textId INTEGER,level INTEGER,
                             lineId INTEGER,hasChildren INTEGER);
        INSERT INTO tocEntry VALUES(1,1,NULL,1,0,10,0);
        CREATE TABLE connection_type(id INTEGER PRIMARY KEY,name TEXT);
        INSERT INTO connection_type VALUES(1,'COMMENTARY');
        CREATE TABLE link(id INTEGER PRIMARY KEY,sourceLineId INTEGER,targetLineId INTEGER,sourceBookId INTEGER,
                          targetBookId INTEGER,connectionTypeId INTEGER);
        INSERT INTO link VALUES(1,10,20,1,2,1);
        """
        if splitCompressed {
            let frame = try compressed(Data(markup.utf8))
            let hex = frame.map { String(format: "%02x", $0) }.joined()
            sql += """
            CREATE TABLE zstd_dict(dict BLOB);
            INSERT INTO zstd_dict VALUES(X'7261772d666978747572652d64696374696f6e617279');
            CREATE TABLE line_content(id INTEGER PRIMARY KEY,content BLOB);
            INSERT INTO line VALUES(10,1,0,'בראשית א'),(11,1,2,'בראשית ב'),(20,2,0,'פירוש א');
            INSERT INTO line_content VALUES(10,X'\(hex)'),(11,'שָׁלוֹם'),(20,'פירוש ממשי');
            """
        } else {
            sql += """
            INSERT INTO line VALUES(10,1,0,'בראשית א','\(markup)'),(11,1,2,'בראשית ב','שָׁלוֹם'),
                                   (20,2,0,'פירוש א','פירוש ממשי');
            """
        }
        sql += "CREATE INDEX idx_line_book_index ON line(bookId,lineIndex);"
        if duplicateLabel {
            sql += "INSERT INTO line(id,bookId,lineIndex,heRef) VALUES(12,1,3,'בראשית א');"
        }
        try execute(sql, at: paths.databaseURL)
        try execute("CREATE TABLE lexical_fixture(id INTEGER PRIMARY KEY);", at: paths.lexicalDatabaseURL)
        let databaseBytes = try Data(contentsOf: paths.databaseURL).count
        let lexicalBytes = try Data(contentsOf: paths.lexicalDatabaseURL).count
        let databaseSHA = try await TorahCorpusAccess.sha256(paths.databaseURL)
        let lexicalSHA = try await TorahCorpusAccess.sha256(paths.lexicalDatabaseURL)
        let compressedSHA = String(repeating: "a", count: 64)
        try writeJSON([
            "profileID": "miniTest10", "profileVersion": 1, "releaseTag": "reader-fixture",
            "databaseFileSize": databaseBytes, "digest": "sha256:" + compressedSHA
        ], to: paths.databaseManifestURL)
        try writeJSON([
            "manifestSchemaVersion": 1, "profileID": "miniTest10", "profileVersion": 1,
            "artifactIdentity": "reader-fixture-index-1", "component": "zayitIndex",
            "requiredDatabase": ["releaseTag": "reader-fixture", "compressedAssetSHA256": compressedSHA,
                                 "canonicalSHA256": databaseSHA, "bytes": databaseBytes],
            "engine": ["indexSchemaVersion": 2], "counts": ["documents": 3],
            "stableBookIdentity": ["field": "stable_book_key", "fallback": "book_id"],
            "sharedLexicalDatabase": ["sha256": lexicalSHA, "bytes": lexicalBytes]
        ], to: paths.zayitManifestURL)
        try writeJSON(["schema_version": 2, "database_sha256": databaseSHA, "index_documents": 3],
                      to: paths.zayitMetadataURL)
        // Synthetic metadata only: this suite exercises the exported original
        // SQLite reader. It provides no evidence that a Zayit index was opened.
        try writeJSON(["schema": [["name": "text"]], "segments": [["segment_id": "reader-fixture"]]],
                      to: paths.zayitIndexURL.appendingPathComponent("meta.json"))
        return ReaderFixture(root: root, paths: paths)
    }

    func access(
        leases: ReaderLeaseRecorder = ReaderLeaseRecorder(),
        validator: @escaping TorahCorpusAccess.IndexValidator = { _ in }
    ) -> TorahCorpusAccess {
        TorahCorpusAccess(paths: paths, leaseProvider: leases,
                          attribution: [.init(title: "Synthetic original-reader fixture")],
                          indexValidator: validator)
    }

    func rotateGeneration() throws {
        var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: paths.zayitManifestURL))
                                  as? [String: Any])
        object["artifactIdentity"] = "reader-fixture-index-2"
        try Self.writeJSON(object, to: paths.zayitManifestURL)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    private static func compressed(_ data: Data) throws -> Data {
        var output = Data(count: ZSTD_compressBound(data.count))
        let written = output.withUnsafeMutableBytes { destination in
            data.withUnsafeBytes { source in
                ZSTD_compress(destination.baseAddress, destination.count, source.baseAddress, source.count, 1)
            }
        }
        guard ZSTD_isError(written) == 0 else { throw FixtureError.compression }
        output.count = written
        return output
    }

    private static func execute(_ sql: String, at url: URL) throws {
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else { throw FixtureError.sqlite }
        defer { sqlite3_close(db) }
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw FixtureError.sqlite }
    }

    private static func writeJSON(_ object: [String: Any], to url: URL) throws {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]).write(to: url)
    }

    private enum FixtureError: Error { case sqlite, compression }
}

private final class ReaderLeaseRecorder: TorahCorpusLeaseProviding, @unchecked Sendable {
    private let mutex = NSLock()
    private var count = 0
    var active: Int { mutex.lock(); defer { mutex.unlock() }; return count }
    private func increment() { mutex.lock(); count += 1; mutex.unlock() }
    private func decrement() { mutex.lock(); count -= 1; mutex.unlock() }

    func acquireReadLease(paths: TorahCorpusPaths) async throws -> TorahCorpusReadLease {
        let lease = try await TorahCorpusFileLeaseProvider().acquireReadLease(paths: paths)
        increment()
        return TorahCorpusReadLease(paths: paths, validate: { try lease.validate() }, release: { [self] in
            lease.release()
            decrement()
        })
    }
}

private actor ReaderValidatorGate {
    private var entered = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func parkUntilCancellation() async throws {
        entered = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume() }
        try await Task.sleep(for: .seconds(30))
        throw CancellationError()
    }
}
