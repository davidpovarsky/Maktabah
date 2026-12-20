import Foundation
import XCTest
@preconcurrency import LiveKit
@testable import iTorahCommunicationKit
#if canImport(iTorah3DApple)
import iTorah3DApple
#endif

/// Canonical service fixtures are local to tests. They are never an account fallback.
private actor NativeStudyFixtureStore {
    let roomID: String
    let presenter: String
    var study: StudyPersistedShare?
    var writes = 0
    var denied = false
    init(roomID: String, presenter: String) { self.roomID = roomID; self.presenter = presenter }
    func state(identity: String) -> StudyCanonicalRoomState {
        StudyCanonicalRoomState(roomID: roomID, presenterIdentity: presenter, presenterEpoch: "1",
            studySequence: study?.event.sequence ?? "0", study: study, ended: false,
            expiresAt: Date().addingTimeInterval(600).timeIntervalSince1970 * 1000,
            member: StudyCanonicalMember(identity: identity, role: identity == presenter ? "host" : "participant", admission: "admitted"))
    }
    func persist(_ value: StudyPersistedShare, identity: String) throws -> StudyPersistedShare {
        guard !denied, identity == presenter, value.event.presenterID == presenter,
              value.event.roomID == roomID, value.event.presenterEpoch == "1" else { throw StudySharingFailure.refused }
        study = value; writes += 1
        return value
    }
    func hasPersisted() -> Bool { study != nil }
    func writeCount() -> Int { writes }
    func refuseWrites() { denied = true }
}
private struct NativeStudyFixtureService: StudyCanonicalService {
    let store: NativeStudyFixtureStore
    let identity: String
    func roomState(roomID: String) async throws -> StudyCanonicalRoomState { await store.state(identity: identity) }
    func persist(_ study: StudyPersistedShare) async throws -> StudyPersistedShare {
        try await store.persist(study, identity: identity)
    }
}
private actor NativeStudyFixtureLookup: StudyContentEngineLookup {
    private var calls = 0
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability {
        calls += 1
        return StudySourceAvailability(local: StudyLocalContent(source: anchor.source, locationID: anchor.locationID,
            readable: true, handle: "actual-contract-source-fixture"))
    }
    func count() -> Int { calls }
}
final class StudySharingTransportTests: XCTestCase {
    private func anchor() throws -> StudyShareAnchor {
        let wire = try StudyFixtureResources.vectors()[0]["json"] as! String
        return try XCTUnwrap(StudyShareContract.decodeEvent(Data(wire.utf8))).anchor
    }
    @MainActor
    private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return condition()
    }
    func testCanonicalAdmissionAndExpiryGates() {
        let valid = StudyCanonicalRoomState(roomID: "room", presenterIdentity: "host", presenterEpoch: "1",
            studySequence: "0", study: nil, ended: false, expiresAt: 2_000_000,
            member: StudyCanonicalMember(identity: "viewer", role: "participant", admission: "admitted"))
        XCTAssertTrue(valid.permits(roomID: "room", identity: "viewer", now: Date(timeIntervalSince1970: 1000)))
        XCTAssertFalse(valid.permits(roomID: "other", identity: "viewer", now: Date(timeIntervalSince1970: 1000)))
        XCTAssertFalse(valid.permits(roomID: "room", identity: "different", now: Date(timeIntervalSince1970: 1000)))
        XCTAssertFalse(valid.permits(roomID: "room", identity: "viewer", now: Date(timeIntervalSince1970: 2000)))
        let waiting = StudyCanonicalRoomState(roomID: "room", presenterIdentity: "host", presenterEpoch: "1",
            studySequence: "0", study: nil, ended: false, expiresAt: 2_000_000,
            member: StudyCanonicalMember(identity: "viewer", role: "participant", admission: "waiting"))
        XCTAssertFalse(waiting.permits(roomID: "room", identity: "viewer", now: Date(timeIntervalSince1970: 1000)))
    }
    func testCanonicalClientRejectsAlternativeAccountOrigins() {
        for raw in ["http://api.itorah.pp.ua/meetings", "https://other.example/meetings",
                    "https://api.itorah.pp.ua/meetings?token=not-allowed", "https://api.itorah.pp.ua/another-path"] {
            XCTAssertThrowsError(try StudyCanonicalAPIClient(brokerURL: URL(string: raw)!, sessionProvider: { "unused-fixture" }))
        }
    }
    @MainActor
    func testDisconnectedAdapterCannotStartOrEnableSharing() async throws {
        let room = Room()
        let store = NativeStudyFixtureStore(roomID: "room", presenter: "host")
        let service = NativeStudyFixtureService(store: store, identity: "host")
        let resolver = StudyContentAvailabilityResolver(lookup: NativeStudyFixtureLookup(),
            policy: StudyContentResolutionPolicy(maxTransferBytes: 0, allowedRemoteOrigins: []))
        let transport = StudySharingTransport(room: room, roomID: "room", service: service,
                                              resolver: resolver, supportedContentTypes: [.document])
        do { try await transport.start(); XCTFail("Disconnected room must be refused") }
        catch { XCTAssertEqual(error as? StudySharingFailure, .notConnected) }
        XCTAssertThrowsError(try transport.setSharingEnabled(true))
        XCTAssertFalse(transport.active)
        await transport.stop()
        XCTAssertEqual(room.connectionState, .disconnected)
    }
    /// Real original LiveKit clients/RTC/RPC; canonical account and reader adapters
    /// are controlled fixtures. This is not full app, physical-device or production-auth acceptance.
    @MainActor
    func testOriginalNativeRoomV2PersistenceFollowAndCapabilityRPC() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["ITC_TEST_URL"], let url = URL(string: address),
              let tokenA = env["ITC_TEST_TOKEN_A"], let tokenB = env["ITC_TEST_TOKEN_B"] else {
            throw XCTSkip("Requires the existing isolated native LiveKit acceptance server")
        }
        let a = CommunicationSession(), b = CommunicationSession()
        await a.join { CommunicationCredentials(serverURL: url, token: tokenA) }
        await b.join { CommunicationCredentials(serverURL: url, token: tokenB) }
        let roomID = try XCTUnwrap(a.room.name)
        let identityA = try XCTUnwrap(a.room.localParticipant.identity?.stringValue)
        let identityB = try XCTUnwrap(b.room.localParticipant.identity?.stringValue)
        let store = NativeStudyFixtureStore(roomID: roomID, presenter: identityA)
        let lookupA = NativeStudyFixtureLookup(), lookupB = NativeStudyFixtureLookup()
        let policy = StudyContentResolutionPolicy(maxTransferBytes: 0, allowedRemoteOrigins: [])
        let transportA = StudySharingTransport(room: a.room, roomID: roomID,
            service: NativeStudyFixtureService(store: store, identity: identityA),
            resolver: StudyContentAvailabilityResolver(lookup: lookupA, policy: policy), supportedContentTypes: [.document])
        let transportB = StudySharingTransport(room: b.room, roomID: roomID,
            service: NativeStudyFixtureService(store: store, identity: identityB),
            resolver: StudyContentAvailabilityResolver(lookup: lookupB, policy: policy), supportedContentTypes: [.document])
        var readerLocations: [String] = []
        var callbackObservedPersistence = false
        transportB.onResolvedSource = { anchor, resolution in
            callbackObservedPersistence = await store.hasPersisted()
            if case .local = resolution { readerLocations.append(anchor.locationID) }
        }
        do {
            let peersReady = await eventually {
                a.room.remoteParticipants.values.contains { $0.identity?.stringValue == identityB } &&
                b.room.remoteParticipants.values.contains { $0.identity?.stringValue == identityA }
            }
            XCTAssertTrue(peersReady)
            #if canImport(iTorah3DApple)
            let feed = CameraFeed()
            b.room.add(delegate: feed)
            defer { b.room.remove(delegate: feed); feed.incoming.continuation.finish() }
            let view = SceneCamera(sceneID: UUID().uuidString,position: [2,3,4],target: [0,0,0],
                                   time: 1.5,selection: "beam",variant: "open")
            var delivered = false
            let receive = Task { @MainActor in
                for await (sender,frame) in feed.incoming.stream {
                    XCTAssertEqual(frame,view)
                    XCTAssertFalse(CameraFeed.accepts(frame,from: sender,presenter: identityB,sceneID: view.sceneID,following: true))
                    XCTAssertFalse(CameraFeed.accepts(frame,from: sender,presenter: identityA,sceneID: view.sceneID,following: false))
                    XCTAssertFalse(CameraFeed.accepts(frame,from: sender,presenter: identityA,sceneID: "other",following: true))
                    delivered = CameraFeed.accepts(frame,from: sender,presenter: identityA,sceneID: view.sceneID,following: true)
                    break
                }
            }
            defer { receive.cancel() }
            try await a.room.localParticipant.publish(data: JSONEncoder().encode(view),
                options: DataPublishOptions(topic: CameraFeed.topic,reliable: false))
            let received = await eventually { delivered }
            XCTAssertTrue(received)
            print("VIS-08 camera packet received and presenter, scene and follow gates verified: \(received)")
            #endif
            try await transportA.start(); try await transportB.start()
            transportB.setCapabilityConsent(true)
            try await transportB.setFollowing(true)
            try transportA.setSharingEnabled(true)
            let first = try anchor()
            let receipt = try await transportA.publish(first, shareID: "selected-source-fixture")
            XCTAssertTrue(receipt.realtimeDelivered)
            let firstReceived = await eventually { readerLocations == [first.locationID] }
            XCTAssertTrue(firstReceived)
            XCTAssertTrue(callbackObservedPersistence, "A reader never sees an unpersisted RTC anchor")
            let capabilities = try await transportA.requestCapabilities(from: identityB)
            XCTAssertEqual(capabilities.status, .exact)
            XCTAssertEqual(capabilities.contentTypes, [.document])
            try await transportB.setFollowing(false)
            let second = StudyShareAnchor(source: first.source, locationID: "line:2", contentType: first.contentType)
            _ = try await transportA.publish(second, shareID: "selected-source-fixture")
            let sharedAdvanced = await eventually { transportB.state?.sharedAnchor?.locationID == "line:2" }
            XCTAssertTrue(sharedAdvanced)
            XCTAssertEqual(readerLocations, [first.locationID], "Private follow opt-out must not navigate")
            try await transportB.setFollowing(true)
            XCTAssertEqual(readerLocations.last, "line:2")
            let writesBefore = await store.writeCount()
            await store.refuseWrites()
            do { _ = try await transportA.publish(first, shareID: "selected-source-fixture"); XCTFail("Commit refusal must block publication") }
            catch { XCTAssertEqual(error as? StudySharingFailure, .refused) }
            let writesAfter = await store.writeCount()
            XCTAssertEqual(writesAfter, writesBefore)
            XCTAssertFalse(transportA.active, "Canonical refusal clears shared access")
            await transportA.stop(); await transportB.stop()
            XCTAssertEqual(a.room.connectionState, .connected, "Detaching study sharing must preserve original call")
            XCTAssertEqual(b.room.connectionState, .connected)
            let registeredA = await a.room.isRpcMethodRegistered(StudySharingTransport.capabilityMethod)
            let registeredB = await b.room.isRpcMethodRegistered(StudySharingTransport.capabilityMethod)
            XCTAssertFalse(registeredA); XCTAssertFalse(registeredB)
            XCTAssertFalse(a.room.localParticipant.isCameraEnabled())
            XCTAssertFalse(a.room.localParticipant.isMicrophoneEnabled())
        } catch {
            await transportA.stop(); await transportB.stop(); await a.leave(); await b.leave(); throw error
        }
        await a.leave(); await b.leave()
    }
}
