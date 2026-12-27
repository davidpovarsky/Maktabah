import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import TextCorrectionsCore
import XCTest

private final class Secrets: NotesSyncSecretStore, @unchecked Sendable {
    private var data: Data? = Data(#"{"client":"c","refresh":"r"}"#.utf8)
    func load() -> Data? { data }
    func save(_ data: Data?) throws { self.data = data }
}

private actor Server {
    private(set) var requests: [URLRequest] = []
    private var answers: [(String, Int)]

    init(_ answers: [(String, Int)]) { self.answers = answers }

    func answer(_ request: URLRequest) -> (Data, Int) {
        if request.url?.path == "/oauth/corrections/token" {
            return (Data(#"{"access_token":"a","refresh_token":"r2","expires_in":900}"#.utf8), 200)
        }
        requests.append(request)
        let (body, status) = answers.removeFirst()
        return (Data(body.utf8), status)
    }
}

final class CorrectionsClientTests: XCTestCase {
    private let place = CorrectionPlace(reference: "פרקי אבות, א, א", lineNumber: 3, text: "ומסרה ליהשוע ויהושע",
                                        selection: NSRange(location: 6, length: 6))!

    private func client(_ answers: [(String, Int)]) -> (CorrectionsClient, Server) {
        let server = Server(answers), address = URL(string: "https://example.test")!
        let transport: NotesSyncTransport = { await server.answer($0) }
        let account = NotesSyncAccount(server: address, path: CorrectionsClient.accountPath, secrets: Secrets(), transport: transport)
        return (CorrectionsClient(server: address, account: account, transport: transport), server)
    }

    func testWhatIsSent() async throws {
        let (client, server) = client([(#"{"error":"unauthorized"}"#, 401), (#"{"id":"1","others":2,"kind":"typo"}"#, 200)])
        let proposal = try XCTUnwrap(place.proposals(replacingWith: "ליהושע").first)
        let receipt = try await client.send(proposal, title: "פרקי אבות", version: nil, at: place, isVariant: false, note: "",
                                            photo: Data([1, 2]), key: "k")
        XCTAssertEqual(receipt.others, 2)

        // The token had ended, so it was asked twice, with the same key.
        let requests = await server.requests
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Idempotency-Key") }, ["k", "k"])
        XCTAssertEqual(requests.last?.url?.path, "/corrections/v1/libraries/itorah/corrections")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: requests.last?.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(body as NSDictionary, ["title": "פרקי אבות", "reference": "א, א", "old": "ליהשוע", "new": "ליהושע",
                                              "before": "ומסרה", "after": "ויהושע", "hint": 3, "photo": "AQI="] as NSDictionary)
    }

    func testTheVersionTheLearnerReadIsSent() async throws {
        let (client, server) = client([(#"{"id":"1","others":0,"kind":"typo"}"#, 200)])
        let proposal = try XCTUnwrap(place.proposals(replacingWith: "ליהושע").first)
        _ = try await client.send(proposal, title: "משנה אבות", version: "דפוס וילנה", at: place, isVariant: false, note: "", photo: nil, key: "k")
        let request = await server.requests.last
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request?.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(body["version"] as? String, "דפוס וילנה")
    }

    /// The server accepts 200 code points, and each vowel point is one.
    func testALongNameWithVowelPointsFitsTheServersLimit() throws {
        let title = String(repeating: "בָּ", count: 100)
        let line = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(0))
        let segment = LibraryTextSegment(locator: line, heRef: nil, primaryText: "משה", translation: nil,
                                         sourceCredit: LibraryTextCredit(title: title, language: "he", role: .source))
        let page = LibraryTextSection(locator: line, displayRef: "", heRef: nil, segments: [segment], previous: nil, next: nil,
                                      versions: [], links: [], origin: .offline)
        let version = try XCTUnwrap(page.displayedTextVersion(for: line, in: LibraryReaderRenderModel(section: page, preferredMode: .source)))
        XCTAssertEqual(version.title.unicodeScalars.count, 200)
        XCTAssertTrue(title.unicodeScalars.starts(with: version.title.unicodeScalars))
        XCTAssertEqual(version.credit.title, title)
    }

    func testARefusalKeepsItsReason() async throws {
        let (client, _) = client([(#"{"error":"already_corrected"}"#, 409)])
        do {
            try await client.withdraw("1")
            XCTFail("It was refused")
        } catch { XCTAssertEqual(error as? NotesSyncError, .server(code: "already_corrected", status: 409)) }
    }

    func testAnswersAreRead() async throws {
        let (client, _) = client([
            (#"{"suggestion":null}"#, 200), (#"{"suggestion":""}"#, 200),
            (#"""
            {"items":[{"id":"1","title":"ת","edition":"","reference":"","old":"א","new":"ב","before":"ג","after":"","kind":"missing_word",
            "state":"approved","others":1,"proposed":"ב ד","publication":"published","outcome":"wording","reason":null,"accepted":"ה",
            "credits":5,"photo":null}]}
            """#, 200),
            (#"""
            {"id":"1","role":"learner","appointment":null,"approved":1,"rejected":0,"reliability":1,"frozen":false,"balance":7,
            "next_role":"reviewer","needed":19,"required_percent":85,"credits":true,"redemption":false,"fix_credit":5,"evidence_credit":2,
            "duplicate_credit":1,"review_credit":1,"daily_cap":50,"week_cost":50}
            """#, 200),
        ])
        let none = try await client.suggestion(for: place), delete = try await client.suggestion(for: place)
        XCTAssertNil(none)
        XCTAssertEqual(delete, "")
        let sent = try await client.sent()
        XCTAssertEqual(sent.first?.proposal, CorrectionProposal(old: "א", new: "ב ד", before: "ג", after: ""))
        XCTAssertEqual(sent.first?.outcome, .wording)
        let profile = try await client.profile()
        XCTAssertEqual(profile.nextRole, .reviewer)
        XCTAssertEqual(profile.weekCost, 50)
    }
}
