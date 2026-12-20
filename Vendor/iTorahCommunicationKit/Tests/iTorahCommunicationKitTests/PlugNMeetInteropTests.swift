import Foundation
import XCTest
@preconcurrency import LiveKit
@testable import iTorahCommunicationKit

final class PlugNMeetInteropTests: XCTestCase {
    private struct Grant: Decodable {
        let serverURL: URL
        let roomID: String
        let identity: String
        let token: String
        let sessionToken: String?
    }

    @MainActor
    func testPrivatePNMRoom() async throws {
        guard let path = ProcessInfo.processInfo.environment["ITC_PNM_GRANT"] else {
            throw XCTSkip("Private PNM run only")
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let grant = try JSONDecoder().decode(Grant.self, from: data)
        guard grant.serverURL.absoluteString == "ws://127.0.0.1:7880" else {
            return XCTFail("Only a forwarded private test endpoint is supported")
        }
        let session = CommunicationSession()
        await session.join { CommunicationCredentials(serverURL: grant.serverURL, token: grant.token) }
        guard session.room.connectionState == .connected else {
            await session.leave()
            return XCTFail("Swift could not join the PNM LiveKit room")
        }
        XCTAssertEqual(session.room.localParticipant.identity?.stringValue, grant.identity)
        XCTAssertEqual(session.room.name, grant.roomID)
        XCTAssertFalse(session.room.localParticipant.isCameraEnabled())
        XCTAssertFalse(session.room.localParticipant.isMicrophoneEnabled())
        print("PNM connected; camera and microphone off")
        var audio=false, video=false, peer=false
        for i in 0..<120 {
            for p in session.room.remoteParticipants.values {
                peer = true
                for t in p.trackPublications.values where t.isSubscribed && t.track != nil {
                    if t.kind == .audio { audio = true }
                    if t.kind == .video { video = true }
                }
            }
            if peer && i % 10 == 0 {
                do {
                    try await session.publish(StudyAnchor(bookID:"pnm-study", locationID:"native", sequence: UInt64(i+1)))
                } catch {
                    XCTFail("Study anchor publication failed")
                    break
                }
            }
            if audio && video && session.lastRemoteAnchor != nil { break }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        print("PNM peer=\(peer) received audio=\(audio) video=\(video) anchor=\(session.lastRemoteAnchor != nil)")
        XCTAssertTrue(peer)
        XCTAssertTrue(audio)
        XCTAssertTrue(video)
        XCTAssertNotNil(session.lastRemoteAnchor)
        await session.leave()
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }
}

private final class PrivateNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

extension PlugNMeetInteropTests {
    private struct Sources: Decodable {
        struct Item: Decodable { let id: String; let anchor: StudyShareAnchor; let text: String? }
        let shares: [Item]
    }

    @MainActor
    func testCanonicalWebStudy() async throws {
        guard let path = ProcessInfo.processInfo.environment["ITC_PNM_GRANT"] else {
            throw XCTSkip("Private PNM run only")
        }
        let grant = try JSONDecoder().decode(Grant.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let bearer = try XCTUnwrap(grant.sessionToken)
        guard grant.serverURL.absoluteString == "ws://127.0.0.1:7880",
              !bearer.isEmpty, !grant.roomID.contains("/"), grant.roomID != "..", grant.roomID != "." else {
            return XCTFail("Invalid private run configuration")
        }
        let api = URLSession(configuration: .ephemeral, delegate: PrivateNoRedirect(), delegateQueue: nil)
        defer { api.invalidateAndCancel() }
        func read<T:Decodable>(_ resource: String) async throws -> T {
            let url = URL(string:"http://127.0.0.1:14318/v2/rooms/")!.appendingPathComponent(grant.roomID).appendingPathComponent(resource)
            var request = URLRequest(url:url, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:5)
            request.setValue("Bearer "+bearer, forHTTPHeaderField:"Authorization")
            let (data,response) = try await api.data(for:request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw StudySharingFailure.refused }
            return try JSONDecoder().decode(T.self, from:data)
        }
        let session = CommunicationSession()
        await session.join { CommunicationCredentials(serverURL: grant.serverURL, token: grant.token) }
        do {
            guard session.room.connectionState == .connected, session.room.name == grant.roomID,
                  session.room.localParticipant.identity?.stringValue == grant.identity else {
                throw StudySharingFailure.invalidRoom
            }
            var audio=false, video=false, received=false
            for _ in 0..<75 {
                for p in session.room.remoteParticipants.values {
                    for t in p.trackPublications.values where t.isSubscribed && t.track != nil {
                        if t.kind == .audio { audio = true }
                        if t.kind == .video { video = true }
                    }
                }
                let snapshot: StudyCanonicalRoomState = try await read("state")
                guard snapshot.permits(roomID:grant.roomID,identity:grant.identity) else { throw StudySharingFailure.refused }
                if let study = snapshot.study {
                    let sources: Sources = try await read("shares")
                    let matching = sources.shares.first { $0.id == study.shareID && $0.anchor.source == study.event.anchor.source }
                    guard let matching, matching.text?.isEmpty == false else { throw StudySharingFailure.invalidShare }
                    var sync = try XCTUnwrap(StudyShareSyncState(roomID:grant.roomID,localIdentity:grant.identity,
                        presenterID:snapshot.presenterIdentity,presenterEpoch:snapshot.presenterEpoch))
                    XCTAssertTrue(sync.receiveCanonical(study.event,authenticatedSenderID:snapshot.presenterIdentity).accepted)
                    XCTAssertNil(sync.visibleAnchor)
                    sync.setFollowing(true)
                    XCTAssertEqual(sync.visibleAnchor,study.event.anchor)
                    received = true
                }
                if audio && video && received { break }
                try await Task.sleep(nanoseconds:1_000_000_000)
            }
            print("PNM canonical: audio=\(audio) video=\(video) study=\(received)")
            XCTAssertTrue(audio); XCTAssertTrue(video); XCTAssertTrue(received)
        } catch {
            await session.leave()
            throw error
        }
        await session.leave()
        XCTAssertEqual(session.room.connectionState,.disconnected)
    }
}
