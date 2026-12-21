import Foundation
import XCTest
@testable import iTorahCommunicationKit

private let chatRoom = "study-chat-fixture"
private let chatIdentity = "chat-owner"
private let chatDate = 1_700_000_000_000.0
private func chatRow(_ sequence: Int64, revision: Int64? = nil, text: String = "fixture",
                     sender: String = chatIdentity, recipient: String? = nil,
                     deleted: Bool = false, clientID: String? = nil) -> MeetingChatMessage {
    MeetingChatMessage(id: "message-\(sequence)", clientID: clientID ?? "client-\(sequence)",
        roomID: chatRoom, senderIdentity: sender, recipientIdentity: recipient,
        text: deleted ? "" : text, sequence: sequence, revision: revision ?? sequence,
        createdAt: chatDate, updatedAt: chatDate, deleted: deleted)
}
private actor ChatServiceFixture: MeetingChatService {
    var rows: [MeetingChatMessage]
    var stateError: MeetingChatFailure?
    var actionError: MeetingChatFailure?
    var loseResponse = false
    var olderCursor: Int64?
    var sent: [MeetingChatOutgoing] = []
    var queries: [MeetingChatQuery] = []
    var typingCalls: [Bool] = []
    var pauseSend = false
    var sendIsPaused = false
    var sendContinuation: CheckedContinuation<MeetingChatMessage, Error>?
    var pausedRow: MeetingChatMessage?
    var pauseOlder = false
    var olderIsPaused = false
    var olderContinuation: CheckedContinuation<MeetingChatPage, Error>?
    var pausedPage: MeetingChatPage?

    init(rows: [MeetingChatMessage] = []) { self.rows = rows }
    func roomState(roomID: String) async throws -> StudyCanonicalRoomState {
        if let stateError { throw stateError }
        return StudyCanonicalRoomState(roomID: chatRoom, presenterIdentity: chatIdentity,
            presenterEpoch: "1", studySequence: "0", study: nil, ended: false,
            expiresAt: Date().addingTimeInterval(600).timeIntervalSince1970 * 1000,
            member: StudyCanonicalMember(identity: chatIdentity, role: "host", admission: "admitted"))
    }
    func page(roomID: String, query: MeetingChatQuery) async throws -> MeetingChatPage {
        queries.append(query)
        switch query {
        case let .history(before, limit, search):
            var visible = rows.filter { before == nil || $0.sequence < Int64(before!)! }
            if let search { visible = visible.filter { !$0.deleted && $0.text.contains(search) } }
            let newest = visible.sorted { $0.sequence > $1.sequence }
            let chosen = Array(newest.prefix(limit)).reversed().map { $0 }
            let page = MeetingChatPage(messages: chosen,
                nextCursor: newest.count > limit ? chosen.first.map { String($0.sequence) } : nil,
                revisionCursor: before != nil ? olderCursor ?? rows.map(\.revision).max() ?? 0 : rows.map(\.revision).max() ?? 0)
            if before != nil && pauseOlder {
                olderIsPaused = true; pausedPage = page
                return try await withCheckedThrowingContinuation { olderContinuation = $0 }
            }
            return page
        case let .changes(after, limit):
            let changes = rows.filter { $0.revision > after }.sorted { $0.revision < $1.revision }
            let chosen = Array(changes.prefix(limit))
            return MeetingChatPage(messages: chosen, nextRevision: chosen.last?.revision ?? after,
                                   hasMore: changes.count > limit)
        }
    }
    func send(roomID: String, message: MeetingChatOutgoing) async throws -> MeetingChatMessage {
        sent.append(message)
        let row: MeetingChatMessage
        if let previous = rows.first(where: { $0.clientID == message.clientID }) { row = previous }
        else {
            let seq = (rows.map(\.sequence).max() ?? 0) + 1
            row = MeetingChatMessage(id: "message-\(seq)", clientID: message.clientID, roomID: chatRoom,
                senderIdentity: chatIdentity, recipientIdentity: message.recipientIdentity, text: message.text,
                replyTo: message.replyTo, attachments: message.attachments, source: message.source,
                sequence: seq, revision: (rows.map(\.revision).max() ?? 0) + 1,
                createdAt: chatDate, updatedAt: chatDate)
            rows.append(row)
        }
        if loseResponse { loseResponse = false; throw MeetingChatFailure.serviceUnavailable }
        if pauseSend {
            sendIsPaused = true; pausedRow = row
            return try await withCheckedThrowingContinuation { sendContinuation = $0 }
        }
        return row
    }
    func action(roomID: String, messageID: String, action: MeetingChatAction) async throws -> MeetingChatMessage {
        if let actionError { throw actionError }
        guard let value = rows.first(where: { $0.id == messageID }) else { throw MeetingChatFailure.invalidInput }
        return value
    }
    func typing(roomID: String, active: Bool?) async throws -> [String] {
        if let active { typingCalls.append(active) }
        return ["peer-typing"]
    }
    func markRead(roomID: String, messageID: String) async throws -> Int64 {
        rows.first(where: { $0.id == messageID })?.sequence ?? 0
    }
    func replace(_ row: MeetingChatMessage) { rows.removeAll { $0.id == row.id }; rows.append(row) }
    func configure(stateError: MeetingChatFailure? = nil, actionError: MeetingChatFailure? = nil,
                   loseResponse: Bool = false, olderCursor: Int64? = nil, pauseSend: Bool = false, pauseOlder: Bool = false) {
        self.stateError = stateError; self.actionError = actionError; self.loseResponse = loseResponse
        self.olderCursor = olderCursor; self.pauseSend = pauseSend; self.pauseOlder = pauseOlder
    }
    func capturedQueries() -> [MeetingChatQuery] { queries }
    func capturedSends() -> [MeetingChatOutgoing] { sent }
    func capturedTyping() -> [Bool] { typingCalls }
    func waitingForSend() -> Bool { sendIsPaused }
    func waitingForOlder() -> Bool { olderIsPaused }
    func releaseSend() {
        if let continuation = sendContinuation, let row = pausedRow {
            sendContinuation = nil; continuation.resume(returning: row)
        }
    }
    func releaseOlder() {
        if let continuation = olderContinuation, let page = pausedPage {
            olderContinuation = nil; continuation.resume(returning: page)
        }
    }
}
private actor ChatHTTPFixture: MeetingChatHTTPTransport {
    var data: Data
    var status: Int
    var requests: [URLRequest] = []
    init(data: Data, status: Int = 200) { self.data = data; self.status = status }
    func send(_ request: URLRequest, maximumBytes: Int) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        return (data, response)
    }
    func captured() -> [URLRequest] { requests }
}

@MainActor
final class MeetingChatTests: XCTestCase {
    private func controller(_ service: ChatServiceFixture, drafts: MeetingChatMemoryDraftStore? = nil) -> MeetingChatController {
        MeetingChatController(roomID: chatRoom, identity: chatIdentity, service: service,
                              draftStore: drafts ?? MeetingChatMemoryDraftStore())
    }
    private func eventually(_ predicate: () async -> Bool) async -> Bool {
        for _ in 0..<100 {
            if await predicate() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return await predicate()
    }
    func testCanonicalOriginCannotBeReplacedAndMediaJWTIsNotAnAPISession() async throws {
        let urls = ["http://api.itorah.pp.ua/meetings", "https://other.example/meetings",
                    "https://api.itorah.pp.ua/other", "https://api.itorah.pp.ua/meetings?code=x",
                    "https://api.itorah.pp.ua/meetings#x", "https://api.itorah.pp.ua:444/meetings",
                    "https://fixture@api.itorah.pp.ua/meetings"]
        for raw in urls {
            XCTAssertThrowsError(try MeetingChatAPIClient(brokerURL: URL(string: raw)!, sessionProvider: { "fixture" }))
        }
        let http = ChatHTTPFixture(data: Data("{}".utf8))
        let api = try MeetingChatAPIClient(brokerURL: URL(string: "https://api.itorah.pp.ua/meetings")!,
            sessionProvider: { "header.payload.signature" }, transport: http)
        do { _ = try await api.roomState(roomID: chatRoom); XCTFail("A media JWT must never reach the API") }
        catch { XCTAssertEqual(error as? MeetingChatFailure, .server(code: "session_required", status: 401)) }
        let requests = await http.captured()
        XCTAssertTrue(requests.isEmpty)
    }
    func testOutgoingWireAndEditRevisionMatchCanonicalAPI() async throws {
        let row = chatRow(1)
        let http = ChatHTTPFixture(data: try JSONEncoder().encode(row))
        let api = try MeetingChatAPIClient(brokerURL: URL(string: "https://api.itorah.pp.ua/meetings")!,
            sessionProvider: { String(repeating: "a", count: 43) }, transport: http)
        _ = try await api.send(roomID: chatRoom, message: MeetingChatOutgoing(clientID: "same-client", text: "שלום"))
        _ = try await api.action(roomID: chatRoom, messageID: row.id, action: .edit(text: "תיקון", expectedRevision: 17))
        let requests = await http.captured()
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests[0].url?.absoluteString, "https://api.itorah.pp.ua/meetings/v2/rooms/\(chatRoom)/chat")
        XCTAssertEqual(requests[0].httpMethod, "POST")
        XCTAssertNil(requests[0].url?.query)
        XCTAssertEqual(requests[0].value(forHTTPHeaderField: "Cache-Control"), "no-store")
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: requests[0].httpBody!) as? [String: Any])
        XCTAssertEqual(Set(sent.keys), Set(["clientID", "text", "attachments"]))
        XCTAssertEqual(sent["clientID"] as? String, "same-client")
        XCTAssertEqual(sent["text"] as? String, "שלום")
        let edit = try XCTUnwrap(JSONSerialization.jsonObject(with: requests[1].httpBody!) as? [String: Any])
        XCTAssertEqual(Set(edit.keys), Set(["text", "expectedRevision"]))
        XCTAssertEqual(edit["expectedRevision"] as? Int, 17)
        XCTAssertTrue(requests[1].url!.path.hasSuffix("/chat/message-1/edit"))
    }
    func testHTTP410IsTerminalButMessagePermissionRefusalIsNot() async throws {
        let http = ChatHTTPFixture(data: Data(#"{"error":"room_ended"}"#.utf8), status: 410)
        let api = try MeetingChatAPIClient(brokerURL: URL(string: "https://api.itorah.pp.ua/meetings")!,
            sessionProvider: { String(repeating: "a", count: 43) }, transport: http)
        do { _ = try await api.roomState(roomID: chatRoom); XCTFail("Room end must be refused") }
        catch {
            let failure = try XCTUnwrap(error as? MeetingChatFailure)
            XCTAssertEqual(failure.safeCode, "room_ended"); XCTAssertTrue(failure.terminalSession)
        }
        XCTAssertFalse(MeetingChatFailure.server(code: "author_required", status: 403).terminalSession)
        XCTAssertFalse(MeetingChatFailure.server(code: "file_unavailable", status: 410).terminalSession)
    }
    func testOversizedHTTPBodyIsRejectedBeforeDecode() async throws {
        let http = ChatHTTPFixture(data: Data(repeating: 32, count: 4 * 1024 * 1024 + 1))
        let api = try MeetingChatAPIClient(brokerURL: URL(string: "https://api.itorah.pp.ua/meetings")!,
            sessionProvider: { String(repeating: "a", count: 43) }, transport: http)
        do { _ = try await api.page(roomID: chatRoom, query: .history()); XCTFail("Oversized response accepted") }
        catch { XCTAssertEqual(error as? MeetingChatFailure, .invalidResponse) }
    }
    func testPrivateAudienceAndReplyNeverLeakIntoGroup() async throws {
        let publicRow = chatRow(1)
        let privateRow = chatRow(2, sender: "alice", recipient: chatIdentity)
        let otherPrivate = chatRow(3, recipient: "bob")
        let service = ChatServiceFixture(rows: [publicRow, privateRow, otherPrivate])
        let chat = controller(service); try await chat.start()
        XCTAssertEqual(chat.visibleMessages.map(\.id), [publicRow.id])
        try chat.setRecipient("alice")
        XCTAssertEqual(chat.visibleMessages.map(\.id), [privateRow.id])
        try chat.updateDraft("private draft"); try await chat.setTyping(true)
        let typing = await service.capturedTyping(); XCTAssertTrue(typing.isEmpty)
        XCTAssertTrue(chat.typingIdentities.isEmpty)
        try chat.setRecipient(nil); try chat.updateDraft("group reply")
        do { _ = try await chat.send(replyTo: privateRow.id); XCTFail("Private reply crossed its audience") }
        catch { XCTAssertEqual((error as? MeetingChatFailure)?.safeCode, "reply_audience_mismatch") }
        XCTAssertEqual(chat.draft, "group reply")
        let sent = await service.capturedSends(); XCTAssertTrue(sent.isEmpty)
        await chat.stop()
    }
    func testForeignPrivateResponseFailsClosed() async throws {
        let service = ChatServiceFixture(rows: [chatRow(1, sender: "alice", recipient: "bob")])
        let chat = controller(service)
        do { try await chat.start(); XCTFail("Foreign private message accepted") }
        catch { XCTAssertEqual(error as? MeetingChatFailure, .invalidResponse) }
        XCTAssertFalse(chat.active); XCTAssertTrue(chat.messages.isEmpty)
    }
    func testLostSendResponseRetriesSameIDAndPayloadWithoutDuplicating() async throws {
        let service = ChatServiceFixture()
        await service.configure(loseResponse: true)
        let chat = controller(service); try await chat.start(); try chat.updateDraft("stable payload")
        do { _ = try await chat.send(); XCTFail("The fixture loses the first response") } catch {}
        let pending = try XCTUnwrap(chat.pending.first); XCTAssertTrue(pending.failed)
        try chat.updateDraft("new unsent draft")
        _ = try await chat.retry(clientID: pending.clientID)
        let sent = await service.capturedSends()
        XCTAssertEqual(sent.count, 2); XCTAssertEqual(sent[0], sent[1])
        XCTAssertEqual(chat.messages.count, 1); XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertEqual(chat.draft, "new unsent draft")
        await chat.stop()
    }
    func testHistoryPagesDoNotAdvanceDeltaCursorAndOldEditsDeleteInPlace() async throws {
        let service = ChatServiceFixture(rows: (1...60).map { chatRow(Int64($0)) })
        let chat = controller(service); try await chat.start()
        await service.configure(olderCursor: 500)
        try await chat.loadEarlier()
        await service.replace(chatRow(5, revision: 99, text: "edited old row"))
        await service.replace(chatRow(10, revision: 100, deleted: true))
        try await chat.refresh()
        let queries = await service.capturedQueries()
        XCTAssertTrue(queries.contains(.changes(afterRevision: 60, limit: 100)))
        XCTAssertEqual(chat.messages.first(where: { $0.id == "message-5" })?.text, "edited old row")
        XCTAssertTrue(chat.messages.first(where: { $0.id == "message-10" })?.deleted == true)
        XCTAssertEqual(chat.messages.map(\.sequence), (1...60).map(Int64.init))
        try await chat.refresh()
        let updated = await service.capturedQueries()
        XCTAssertTrue(updated.contains(.changes(afterRevision: 100, limit: 100)))
        await chat.stop()
    }
    func testOlderPageCannotRacePastAMutationAndLoseIt() async throws {
        let service = ChatServiceFixture(rows: (1...60).map { chatRow(Int64($0)) })
        let chat = controller(service); try await chat.start()
        await service.configure(pauseOlder: true)
        let load = Task { try await chat.loadEarlier() }
        let paused = await eventually { await service.waitingForOlder() }
        XCTAssertTrue(paused)
        do { try await chat.refresh(); XCTFail("Cursor cannot advance while an older snapshot is in flight") }
        catch { XCTAssertEqual(error as? MeetingChatFailure, .operationInProgress) }
        await service.replace(chatRow(5, revision: 61, text: "newest after older snapshot"))
        await service.releaseOlder(); try await load.value
        try await chat.refresh()
        XCTAssertEqual(chat.messages.first(where: { $0.id == "message-5" })?.text, "newest after older snapshot")
        await chat.stop()
    }
    func testRevocationClearsAllRoomDraftsPendingAndVisiblePrivateState() async throws {
        let service = ChatServiceFixture(rows: [chatRow(1)])
        let drafts = MeetingChatMemoryDraftStore()
        try drafts.save("other room", roomID: "other-room", identity: chatIdentity, recipientIdentity: nil)
        let chat = controller(service, drafts: drafts); try await chat.start()
        try chat.updateDraft("group draft"); try chat.setRecipient("alice"); try chat.updateDraft("private draft")
        await service.configure(stateError: .server(code: "room_ended", status: 410))
        do { try await chat.refresh(); XCTFail("Revoked room must clear access") } catch {}
        XCTAssertFalse(chat.active); XCTAssertTrue(chat.messages.isEmpty); XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertTrue(chat.draft.isEmpty); XCTAssertTrue(chat.typingIdentities.isEmpty)
        XCTAssertEqual(drafts.load(roomID: chatRoom, identity: chatIdentity, recipientIdentity: nil), "")
        XCTAssertEqual(drafts.load(roomID: chatRoom, identity: chatIdentity, recipientIdentity: "alice"), "")
        XCTAssertEqual(drafts.load(roomID: "other-room", identity: chatIdentity, recipientIdentity: nil), "other room")
    }
    func testPermissionFailurePreservesAuthorizedHistoryAndDraft() async throws {
        let row = chatRow(1, sender: "alice")
        let service = ChatServiceFixture(rows: [row])
        let chat = controller(service); try await chat.start(); try chat.updateDraft("keep draft")
        await service.configure(actionError: .server(code: "author_required", status: 403))
        do { try await chat.edit(row, text: "not allowed"); XCTFail("Permission failure was ignored") } catch {}
        XCTAssertTrue(chat.active); XCTAssertEqual(chat.messages.count, 1); XCTAssertEqual(chat.draft, "keep draft")
        await chat.stop()
    }
    func testLateResponseAfterRevokeCannotResurrectMessages() async throws {
        let service = ChatServiceFixture(); await service.configure(pauseSend: true)
        let chat = controller(service); try await chat.start(); try chat.updateDraft("in flight")
        let send = Task { try await chat.send() }
        let paused = await eventually { await service.waitingForSend() }; XCTAssertTrue(paused)
        await chat.revoke(); await service.releaseSend()
        do { _ = try await send.value; XCTFail("Late response revived a revoked generation") } catch {}
        XCTAssertFalse(chat.active); XCTAssertTrue(chat.messages.isEmpty); XCTAssertTrue(chat.pending.isEmpty)
    }
    func testDraftPersistenceIsScopedAndClearedWithoutTouchingAnotherRoom() throws {
        let suite = "itorah.chat.tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = MeetingChatDefaultsDraftStore(defaults: defaults)
        try first.save("group", roomID: chatRoom, identity: chatIdentity, recipientIdentity: nil)
        try first.save("private", roomID: chatRoom, identity: chatIdentity, recipientIdentity: "alice")
        try first.save("another", roomID: "another-room", identity: chatIdentity, recipientIdentity: nil)
        let reloaded = MeetingChatDefaultsDraftStore(defaults: defaults)
        XCTAssertEqual(reloaded.load(roomID: chatRoom, identity: chatIdentity, recipientIdentity: nil), "group")
        XCTAssertEqual(reloaded.load(roomID: chatRoom, identity: chatIdentity, recipientIdentity: "alice"), "private")
        XCTAssertEqual(reloaded.load(roomID: chatRoom, identity: "different-user", recipientIdentity: nil), "")
        reloaded.clear(roomID: chatRoom, identity: chatIdentity)
        XCTAssertEqual(reloaded.load(roomID: chatRoom, identity: chatIdentity, recipientIdentity: "alice"), "")
        XCTAssertEqual(reloaded.load(roomID: "another-room", identity: chatIdentity, recipientIdentity: nil), "another")
    }
    func testContentFreeHintRequiresExactRoomShapeAndByteLimit() throws {
        let valid = try XCTUnwrap(MeetingChatHint.encode(roomID: chatRoom))
        XCTAssertTrue(MeetingChatHint.valid(valid, roomID: chatRoom))
        XCTAssertFalse(MeetingChatHint.valid(valid, roomID: "another-room"))
        XCTAssertFalse(MeetingChatHint.valid(Data(#"{"protocolVersion":true,"roomID":"study-chat-fixture"}"#.utf8), roomID: chatRoom))
        XCTAssertFalse(MeetingChatHint.valid(Data(#"{"protocolVersion":1,"roomID":"study-chat-fixture","message":"private"}"#.utf8), roomID: chatRoom))
        XCTAssertFalse(MeetingChatHint.valid(Data(repeating: 32, count: 257), roomID: chatRoom))
        XCTAssertEqual(MeetingChatHint.topic, "itorah.meetings.chat.changed.v1")
    }
}
