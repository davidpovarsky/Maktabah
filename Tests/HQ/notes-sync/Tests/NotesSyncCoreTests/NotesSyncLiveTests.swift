import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import NotesSyncCore
import XCTest

/// The iPhone's side against real servers on this computer, with notes that Maayanot on Linux sent there before.
/// Runs only when NOTES_SYNC_SERVER is given; the account is made for the test, in a server made for the test.
final class NotesSyncLiveTests: XCTestCase {
    private struct Books: Decodable {
        struct Book: Decodable { let id: Int; let title: String; let lines: [String] }
        let books: [Book]
    }

    func testNotesFromLinux() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let address = environment["NOTES_SYNC_SERVER"], let file = environment["NOTES_SYNC_BOOKS"] else { throw XCTSkip("no server") }
        let server = try XCTUnwrap(URL(string: address))
        let books = try JSONDecoder().decode(Books.self, from: Data(contentsOf: URL(fileURLWithPath: file))).books
        let byID = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
        let library = AnnotationBookResolver.Library(
            title: { byID[$0]?.title },
            books: { title in books.filter { $0.title == title }.map(\.id) },
            line: { book, line in byID[book].flatMap { $0.lines.indices.contains(line) ? $0.lines[line] : nil } },
            lines: { book in (byID[book]?.lines ?? []).enumerated().map { (index: $0.offset, text: $0.element) } }
        )
        let transport: NotesSyncTransport = { request in
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }

        let account = NotesSyncAccount(server: server, secrets: MemorySecrets(), transport: transport)
        let request = try await account.start(name: "מעיינות")
        var page = try XCTUnwrap(URLComponents(url: request.address, resolvingAgainstBaseURL: false))
        page.scheme = server.scheme
        page.host = server.host
        page.port = server.port
        var approval = URLRequest(url: try XCTUnwrap(page.url))
        approval.httpMethod = "POST"
        approval.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        approval.setValue("https://api.itorah.pp.ua", forHTTPHeaderField: "Origin")
        approval.httpBody = Data("user_code=\(request.code)&account_action=signin&username=learner&password=long-password".utf8)
        let approved = try await transport(approval)
        XCTAssertEqual(approved.1, 200)
        try await account.finish(request) { _ in }

        let store = MemoryStore()
        var state = NotesSyncState()
        let engine = NotesSyncEngine(server: NotesSyncClient(server: server, account: account, transport: transport), store: store,
                                     resolver: AnnotationBookResolver(library: library)) { state = $0 }
        try await engine.run(state, library: "one")
        let notes = store.notes.values.sorted { $0.ckRecordId! < $1.ckRecordId! }
        XCTAssertEqual(notes.count + state.missing.count, Int(environment["NOTES_SYNC_COUNT"] ?? ""))
        // Only words that open several verses of the book may wait: their place isn't certain.
        let client = NotesSyncClient(server: server, account: account, transport: transport)
        for record in try await client.changes(after: "").records where state.missing.contains(record.id) {
            guard case let .written(note, title) = record.content else { XCTFail("a deletion waits"); continue }
            let places = library.books(title ?? "").flatMap { library.lines($0) }.filter {
                let line = $0.text as NSString
                return NSMaxRange(note.rangeDiacritics) <= line.length && line.substring(with: note.rangeDiacritics) == note.context
            }
            print("LIVE waits:", title ?? "-", note.context, "places:", places.count)
            XCTAssertGreaterThan(places.count, 1)
        }
        for note in notes {
            let text = try XCTUnwrap(library.line(note.bkId, note.contentId)) as NSString
            XCTAssertEqual(text.substring(with: note.rangeDiacritics), note.context)
            XCTAssertEqual(note.backendLocator?.workKey, "book:\(note.bkId)")
        }

        // An answer, a deletion, and a note of the iPhone's own.
        let now = Int64(Date().timeIntervalSince1970) + 1
        var answer = notes[0]
        answer.note = "תשובה מהאייפון"
        store.write(answer, at: now)
        store.delete(notes[1].ckRecordId!, at: now)
        var own = notes[2]
        own.ckRecordId = UUID().uuidString
        own.note = "חדשה מהאייפון"
        store.write(own, at: now)
        try await engine.run(state, library: "one")
        XCTAssertTrue(store.queue(.upload).isEmpty && store.queue(.delete).isEmpty)
    }
}
