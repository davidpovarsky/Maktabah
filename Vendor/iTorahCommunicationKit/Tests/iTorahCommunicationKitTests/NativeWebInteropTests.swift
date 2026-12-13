import Foundation
import CryptoKit
import XCTest
@preconcurrency import LiveKit
@testable import iTorahCommunicationKit

// This test talks only to a finite localhost broker/SFU created by its runner.
// The original account origin remains enforced by the production chat client;
// the internal XCTest transport maps its requests to this explicit test server.
// It is SDK/browser integration, not full Otzaria, public TLS or physical acceptance.
private struct NativeWebConfiguration: Decodable, Sendable {
    let roomID: String
    let identity: String
    let hostIdentity: String
    let sessionToken: String
    let mediaToken: String
    let serverURL: URL
    let shareID: String
    let anchor: StudyShareAnchor
    let localSourcePath: String
}
private enum NativeWebFailure: Error { case configuration, phase(String), invalidResponse }
private actor NativeWebLoopbackTransport: MeetingChatHTTPTransport {
    private let session: URLSession
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false; config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }
    deinit { session.invalidateAndCancel() }
    func send(_ request: URLRequest, maximumBytes: Int) async throws -> (Data, HTTPURLResponse) {
        guard let original = request.url,
              var parts = URLComponents(url: original, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.host == "api.itorah.pp.ua",
              parts.path.hasPrefix("/meetings/v2/rooms/"), parts.user == nil, parts.password == nil else {
            throw NativeWebFailure.configuration
        }
        parts.scheme = "http"; parts.host = "127.0.0.1"; parts.port = 4318
        parts.percentEncodedPath = String(parts.percentEncodedPath.dropFirst("/meetings".count))
        guard let destination = parts.url else { throw NativeWebFailure.configuration }
        var local = request; local.url = destination; local.timeoutInterval = 10
        let (data, response) = try await session.data(for: local)
        guard data.count <= maximumBytes, let http = response as? HTTPURLResponse,
              http.url?.host == "127.0.0.1", http.url?.port == 4318,
              let canonicalResponse = HTTPURLResponse(url: original, statusCode: http.statusCode,
                  httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
            throw NativeWebFailure.invalidResponse
        }
        return (data, canonicalResponse)
    }
}
private struct NativeWebStudyService: StudyCanonicalService {
    let chat: MeetingChatAPIClient
    let transport: NativeWebLoopbackTransport
    let bearer: String
    func roomState(roomID: String) async throws -> StudyCanonicalRoomState {
        do { return try await chat.roomState(roomID: roomID) }
        catch let error as MeetingChatFailure where error.terminalSession { throw StudySharingFailure.refused }
    }
    func persist(_ study: StudyPersistedShare) async throws -> StudyPersistedShare {
        guard study.isValid else { throw StudySharingFailure.invalidShare }
        let url = URL(string: "https://api.itorah.pp.ua/meetings/v2/rooms/")!
            .appendingPathComponent(study.event.roomID).appendingPathComponent("study")
        var request = URLRequest(url: url); request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(study)
        request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await transport.send(request, maximumBytes: 65_536)
        if [401, 403, 410].contains(response.statusCode) { throw StudySharingFailure.refused }
        guard response.statusCode == 200 else { throw StudySharingFailure.serviceUnavailable }
        let result = try JSONDecoder().decode(StudyPersistedShare.self, from: data)
        guard result == study else { throw StudySharingFailure.invalidResponse }
        return result
    }
}
private actor NativeWebLocalSource: StudyContentEngineLookup {
    let source: StudySharedSource
    let verifiedHash: String
    init(source: StudySharedSource, data: Data) {
        self.source = source
        verifiedHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability {
        guard anchor.source == source, anchor.contentHash == verifiedHash else { return StudySourceAvailability() }
        return StudySourceAvailability(local: StudyLocalContent(source: source, locationID: anchor.locationID,
            readable: true, handle: "preexisting-native-StudyAnchor.swift"))
    }
}
final class NativeWebInteropTests: XCTestCase {
    @MainActor
    private func eventually(_ name: String, seconds: Double = 20,
                            _ condition: @MainActor () async throws -> Bool) async throws {
        let limit = Date().addingTimeInterval(seconds)
        while Date() < limit {
            try Task.checkCancellation()
            if try await condition() { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw NativeWebFailure.phase(name)
    }
    private func write(_ root: URL, _ name: String, _ value: [String: Any] = ["ready": true]) throws {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .prettyPrinted])
        try data.write(to: root.appendingPathComponent(name + ".json"), options: .atomic)
    }
    private func selecting(_ anchor: StudyShareAnchor, start: Int, end: Int) -> StudyShareAnchor {
        StudyShareAnchor(source: anchor.source, locationID: anchor.locationID, contentType: anchor.contentType,
            documentID: anchor.documentID, fileID: anchor.fileID, page: anchor.page,
            selection: StudyShareSelection(startUTF16: start, endUTF16: end), commentaryIDs: anchor.commentaryIDs,
            layoutID: anchor.layoutID, tabID: anchor.tabID, scroll: anchor.scroll, pointer: anchor.pointer)
    }
    @MainActor
    func testActualBrowserAndNativeSDKStudyChatAndShutdown() async throws {
        guard let path = ProcessInfo.processInfo.environment["ITC_NATIVE_WEB_RUN_DIRECTORY"] else {
            throw XCTSkip("Requires the finite native/browser acceptance runner")
        }
        guard path.hasPrefix("/Users/m1/builds/itorah-meetings-contract-f3696f61/native-web/") else {
            throw NativeWebFailure.configuration
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        let config = try JSONDecoder().decode(NativeWebConfiguration.self,
            from: Data(contentsOf: directory.appendingPathComponent("native-config.json")))
        guard config.serverURL.scheme == "ws", config.serverURL.host == "127.0.0.1", config.serverURL.port == 18497,
              config.localSourcePath == "/Users/m1/builds/itorah-meetings-contract-f3696f61/SwiftPackage/Sources/iTorahCommunicationKit/StudyAnchor.swift" else {
            throw NativeWebFailure.configuration
        }
        let installedBytes = try Data(contentsOf: URL(fileURLWithPath: config.localSourcePath))
        let installedHash = SHA256.hash(data: installedBytes).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(installedHash, config.anchor.contentHash)
        let http = NativeWebLoopbackTransport()
        let client = try MeetingChatAPIClient(brokerURL: URL(string: "https://api.itorah.pp.ua/meetings")!,
            sessionProvider: { config.sessionToken }, transport: http)
        let session = CommunicationSession()
        await session.join { CommunicationCredentials(serverURL: config.serverURL, token: config.mediaToken) }
        let sharing = StudySharingTransport(room: session.room, roomID: config.roomID,
            service: NativeWebStudyService(chat: client, transport: http, bearer: config.sessionToken),
            resolver: StudyContentAvailabilityResolver(lookup: NativeWebLocalSource(source: config.anchor.source, data: installedBytes),
                policy: StudyContentResolutionPolicy(maxTransferBytes: 0, allowedRemoteOrigins: [])),
            supportedContentTypes: [config.anchor.contentType])
        let chat = MeetingChatController(roomID: config.roomID, identity: config.identity, service: client,
            draftStore: MeetingChatMemoryDraftStore(), room: session.room)
        var opened: [StudyShareAnchor] = [], localOnly = true, cleanups = 0
        sharing.onResolvedSource = { anchor, resolution in
            if case .local = resolution {} else { localOnly = false }
            opened.append(anchor)
        }
        sharing.onClearSharedContent = { cleanups += 1 }
        do {
            try await eventually("original Room connection") { session.room.connectionState == .connected }
            XCTAssertEqual(session.room.name, config.roomID)
            XCTAssertFalse(session.room.localParticipant.isCameraEnabled())
            XCTAssertFalse(session.room.localParticipant.isMicrophoneEnabled())
            try await sharing.start(); sharing.setCapabilityConsent(true); try await sharing.setFollowing(true)
            try await chat.start()
            try await eventually("exact preexisting native source") { opened.last?.contentHash == installedHash && localOnly }
            try write(directory, "native-ready", ["connected": true, "sourceSHA256": installedHash,
                "localSourceTransfers": 0, "camera": false, "microphone": false, "chatHintsAttached": chat.hintsAttached])

            try await eventually("browser selection delivered through RTC and canonical service") {
                opened.last?.selection == StudyShareSelection(startUTF16: 0, endUTF16: 8)
            }
            try write(directory, "native-followed-selection", ["startUTF16": 0, "endUTF16": 8])
            try await eventually("browser requests independent reading") {
                FileManager.default.fileExists(atPath: directory.appendingPathComponent("request-opt-out.json").path)
            }
            try await sharing.setFollowing(false)
            let privateAnchor = selecting(config.anchor, start: 1, end: 3)
            sharing.setPrivateAnchor(privateAnchor); let openCount = opened.count
            try write(directory, "native-opted-out")
            try await eventually("shared source advanced while native reading remains independent") {
                sharing.state?.sharedAnchor?.selection == StudyShareSelection(startUTF16: 8, endUTF16: 16)
            }
            XCTAssertEqual(sharing.state?.visibleAnchor, privateAnchor); XCTAssertEqual(opened.count, openCount)
            try await sharing.setFollowing(true)
            XCTAssertEqual(opened.last?.selection, StudyShareSelection(startUTF16: 8, endUTF16: 16))
            try write(directory, "native-returned-to-shared-source")

            try await eventually("authoritative presenter handover reaches native without a study packet") {
                sharing.state?.presenterID == config.identity
            }
            try sharing.setSharingEnabled(true)
            let declined = try await sharing.requestCapabilities(from: config.hostIdentity)
            XCTAssertEqual(declined.status, .declined); XCTAssertEqual(declined.maxTransferBytes, 0)
            XCTAssertTrue(declined.contentTypes.isEmpty)
            try write(directory, "native-browser-consent-declined")
            try await eventually("browser source capability consent") {
                FileManager.default.fileExists(atPath: directory.appendingPathComponent("browser-capability-consent.json").path)
            }
            let exact = try await sharing.requestCapabilities(from: config.hostIdentity)
            XCTAssertEqual(exact.status, .exact)
            let next = selecting(config.anchor, start: 16, end: 24)
            let publication = try await sharing.publish(next, shareID: config.shareID)
            XCTAssertTrue(publication.realtimeDelivered)
            try write(directory, "native-published-source", ["startUTF16": 16, "endUTF16": 24,
                "realtimeDelivered": publication.realtimeDelivered, "capability": exact.status.rawValue])

            try await eventually("browser public chat reaches native") {
                chat.visibleMessages.contains { $0.text == "Browser to Swift acceptance" }
            }
            let parent = try XCTUnwrap(chat.visibleMessages.first { $0.text == "Browser to Swift acceptance" })
            try chat.updateDraft("Swift to browser acceptance")
            let sent = try await chat.send(replyTo: parent.id, source: MeetingChatSource(shareID: config.shareID, anchor: next))
            try write(directory, "native-chat-sent", ["replyTo": parent.id, "messageID": sent.id, "pending": chat.pending.count])
            try await eventually("browser observes native message and source card") {
                FileManager.default.fileExists(atPath: directory.appendingPathComponent("browser-chat-observed.json").path)
            }
            try await chat.edit(sent, text: "Swift edited canonical message")
            try write(directory, "native-chat-edited")
            try await eventually("prepare private reading before shared source removal") {
                FileManager.default.fileExists(atPath: directory.appendingPathComponent("request-native-independent-before-delete.json").path)
            }
            try await sharing.setFollowing(false); sharing.setPrivateAnchor(privateAnchor)
            try write(directory, "native-independent-before-delete")
            try await eventually("deleted shared source is removed without closing private reading") {
                sharing.active && sharing.state?.sharedAnchor == nil && cleanups > 0
            }
            XCTAssertEqual(sharing.state?.visibleAnchor, privateAnchor)
            XCTAssertTrue(chat.active); XCTAssertEqual(session.room.connectionState, .connected)
            try write(directory, "native-share-revoked", ["sharedCleared": true, "privateReadingPreserved": true,
                "callConnected": true, "chatActive": true])
            try await eventually("host end revokes native study and chat", seconds: 30) {
                !sharing.active && !chat.active && session.room.connectionState == .disconnected
            }
            XCTAssertGreaterThan(cleanups, 0); XCTAssertTrue(chat.messages.isEmpty); XCTAssertTrue(chat.draft.isEmpty)
            try write(directory, "native-complete", ["studyRevoked": true, "chatRevoked": true,
                "roomDisconnected": true, "temporaryCleanupCallbacks": cleanups, "localSourceTransfers": 0,
                "sourceSHA256": installedHash, "fullOtzariaApp": false, "physicalDevice": false, "publicInternet": false])
        } catch {
            try? write(directory, "native-failure", ["failed": true, "errorType": String(reflecting: type(of: error))])
            await sharing.stop(); await chat.stop(clearDrafts: true); await session.leave()
            throw error
        }
        await sharing.stop(); await chat.stop(clearDrafts: true); await session.leave()
    }
}
