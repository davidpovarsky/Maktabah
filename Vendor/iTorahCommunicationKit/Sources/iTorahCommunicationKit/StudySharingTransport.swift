import Combine
import Foundation
@preconcurrency import LiveKit

public enum StudySharingFailure: String, Error, Sendable {
    case invalidConfiguration, invalidRoom, notConnected, notStarted, alreadyStarted
    case refused, serviceUnavailable, invalidResponse, invalidAnchor, invalidShare
    case sharingNotEnabled, sequenceExhausted, publicationInProgress, realtimeUnavailable
}
public struct StudyCanonicalMember: Codable, Equatable, Sendable {
    public let identity: String
    public let role: String
    public let admission: String
    public init(identity: String, role: String, admission: String) {
        self.identity = identity; self.role = role; self.admission = admission
    }
}
public struct StudyPersistedShare: Codable, Equatable, Sendable {
    public let event: StudyShareEvent
    public let shareID: String
    public init(event: StudyShareEvent, shareID: String) { self.event = event; self.shareID = shareID }
    public var isValid: Bool {
        StudyShareContract.encode(event) != nil && StudyShareContract.isBoundedID(shareID)
    }
}
public struct StudyCanonicalRoomState: Codable, Equatable, Sendable {
    public let roomID: String
    public let presenterIdentity: String
    public let presenterEpoch: String
    public let studySequence: String
    public let study: StudyPersistedShare?
    public let ended: Bool
    /// Unix milliseconds, matching the canonical service.
    public let expiresAt: Double
    public let member: StudyCanonicalMember
    enum CodingKeys: String, CodingKey {
        case roomID, presenterIdentity, presenterEpoch, studySequence, study, ended, expiresAt
        case member = "self"
    }
    public init(roomID: String, presenterIdentity: String, presenterEpoch: String, studySequence: String,
                study: StudyPersistedShare?, ended: Bool, expiresAt: Double, member: StudyCanonicalMember) {
        self.roomID = roomID; self.presenterIdentity = presenterIdentity; self.presenterEpoch = presenterEpoch
        self.studySequence = studySequence; self.study = study; self.ended = ended; self.expiresAt = expiresAt; self.member = member
    }
    public func permits(roomID: String, identity: String, now: Date = Date()) -> Bool {
        guard self.roomID == roomID, member.identity == identity, member.admission == "admitted", !ended,
              expiresAt.isFinite, expiresAt > now.timeIntervalSince1970 * 1000,
              StudyShareContract.isBoundedID(roomID), StudyShareContract.isBoundedID(presenterIdentity),
              StudyShareContract.isUInt64Decimal(presenterEpoch), StudyShareContract.isUInt64Decimal(studySequence) else { return false }
        if let study {
            return study.isValid && study.event.roomID == roomID &&
                study.event.presenterID == presenterIdentity && study.event.presenterEpoch == presenterEpoch &&
                study.event.sequence == studySequence
        }
        return true
    }
}
/// The original iTorah account/meeting service supplies the scoped bearer session.
/// A media JWT is not a canonical service credential.
public protocol StudyCanonicalService: Sendable {
    func roomState(roomID: String) async throws -> StudyCanonicalRoomState
    func persist(_ study: StudyPersistedShare) async throws -> StudyPersistedShare
}
private final class StudyNoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
/// Concrete adapter to the existing canonical /meetings/v2 service.
/// Credentials are injected by the existing host account integration.
public actor StudyCanonicalAPIClient: StudyCanonicalService {
    public typealias SessionProvider = @Sendable () async throws -> String
    private let brokerURL: URL
    private let sessionProvider: SessionProvider
    private let session: URLSession
    public init(brokerURL: URL, sessionProvider: @escaping SessionProvider) throws {
        guard let parts = URLComponents(url: brokerURL, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.host?.lowercased() == "api.itorah.pp.ua",
              parts.port == nil || parts.port == 443, parts.percentEncodedPath == "/meetings",
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            throw StudySharingFailure.invalidConfiguration
        }
        self.brokerURL = brokerURL; self.sessionProvider = sessionProvider
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false; config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config, delegate: StudyNoRedirectDelegate(), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }
    public func roomState(roomID: String) async throws -> StudyCanonicalRoomState {
        let data = try await request(roomID: roomID, action: "state", method: "GET", body: nil)
        guard let state = try? JSONDecoder().decode(StudyCanonicalRoomState.self, from: data) else {
            throw StudySharingFailure.invalidResponse
        }
        return state
    }
    public func persist(_ study: StudyPersistedShare) async throws -> StudyPersistedShare {
        guard study.isValid else { throw StudySharingFailure.invalidShare }
        let body = try JSONEncoder().encode(study)
        let data = try await request(roomID: study.event.roomID, action: "study", method: "POST", body: body)
        guard let persisted = try? JSONDecoder().decode(StudyPersistedShare.self, from: data),
              persisted.isValid, persisted == study else { throw StudySharingFailure.invalidResponse }
        return persisted
    }
    private func request(roomID: String, action: String, method: String, body: Data?) async throws -> Data {
        guard StudyShareContract.isBoundedID(roomID) else { throw StudySharingFailure.invalidRoom }
        try Task.checkCancellation()
        let bearer = try await sessionProvider()
        try Task.checkCancellation()
        guard !bearer.isEmpty, bearer.utf8.count <= 4096,
              !bearer.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else {
            throw StudySharingFailure.refused
        }
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let roomSegment = roomID.addingPercentEncoding(withAllowedCharacters: unreserved),
              var parts = URLComponents(url: brokerURL, resolvingAgainstBaseURL: false) else {
            throw StudySharingFailure.invalidRoom
        }
        parts.percentEncodedPath += "/v2/rooms/" + roomSegment + "/" + action
        guard let url = parts.url else { throw StudySharingFailure.invalidRoom }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = method; request.httpBody = body
        request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw StudySharingFailure.invalidResponse }
        if http.statusCode == 401 || http.statusCode == 403 || http.statusCode == 410 { throw StudySharingFailure.refused }
        guard http.statusCode == 200 else { throw StudySharingFailure.serviceUnavailable }
        guard data.count <= 65_536 else { throw StudySharingFailure.invalidResponse }
        return data
    }
}
public struct StudyPublicationReceipt: Equatable, Sendable {
    public let persisted: StudyPersistedShare
    /// A false result does not undo the already durable canonical commit.
    public let realtimeDelivered: Bool
}
private enum StudyTransportSignal: Sendable {
    case packet(StudyShareEvent, identity: String, participantSID: String)
    case refresh
    case disconnected
}
private final class StudySharingRelay: NSObject, RoomDelegate, @unchecked Sendable {
    let continuation: AsyncStream<StudyTransportSignal>.Continuation
    init(_ continuation: AsyncStream<StudyTransportSignal>.Continuation) { self.continuation = continuation }
    func finish() { continuation.finish() }
    func room(_ room: Room, participant: RemoteParticipant?, didReceiveData data: Data,
              forTopic topic: String, encryptionType: EncryptionType) {
        guard topic == StudyShareContract.topic, let participant,
              let identity = participant.identity?.stringValue, let sid = participant.sid?.stringValue,
              let event = StudyShareContract.decodeEvent(data) else { return }
        continuation.yield(.packet(event, identity: identity, participantSID: sid))
    }
    func roomDidConnect(_ room: Room) { continuation.yield(.refresh) }
    func room(_ room: Room, didCompleteReconnectWithMode reconnectMode: ReconnectMode) { continuation.yield(.refresh) }
    func room(_ room: Room, didDisconnectWithError error: LiveKitError?) { continuation.yield(.disconnected) }
}

/// Attaches only additive v2 data and RPC handlers to the original CommunicationSession.room.
/// This adapter never connects/disconnects the Room or changes camera/microphone state.
@MainActor
public final class StudySharingTransport: ObservableObject {
    public static let capabilityMethod = "itorah.study.source.v2"
    public let room: Room
    public let roomID: String
    @Published public private(set) var state: StudyShareSyncState?
    @Published public private(set) var active = false
    @Published public private(set) var sharingEnabled = false
    @Published public private(set) var capabilityConsent = false
    @Published public private(set) var failure: StudySharingFailure?
    /// The original reader adapter opens the verified local handle or authorized selected content.
    public var onResolvedSource: (@MainActor (StudyShareAnchor, StudyContentResolution) async -> Void)?
    /// Clear only room-scoped temporary shared content, never the user's original library.
    public var onClearSharedContent: (@MainActor () async -> Void)?
    private let service: any StudyCanonicalService
    private let resolver: StudyContentAvailabilityResolver
    private let supportedContentTypes: [StudyShareContentType]
    private var canonical: StudyCanonicalRoomState?
    private var generation: UUID?
    private var relay: StudySharingRelay?
    private var eventTask: Task<Void, Never>?
    private var canonicalPollTask: Task<Void, Never>?
    private var startTask: Task<Void, Error>?
    private var refreshTask: Task<Void, Error>?
    private var publicationTask: Task<StudyPublicationReceipt, Error>?
    private var rpcRegistered = false
    private var stopping = false

    public init(room: Room, roomID: String, service: any StudyCanonicalService,
                resolver: StudyContentAvailabilityResolver, supportedContentTypes: [StudyShareContentType]) {
        self.room = room; self.roomID = roomID; self.service = service; self.resolver = resolver
        self.supportedContentTypes = Array(Set(supportedContentTypes.map(\.rawValue))).sorted().compactMap(StudyShareContentType.init(rawValue:))
    }
    deinit {
        canonicalPollTask?.cancel(); eventTask?.cancel(); startTask?.cancel(); refreshTask?.cancel(); publicationTask?.cancel()
        if let relay { relay.finish(); room.remove(delegate: relay) }
        if rpcRegistered {
            let retainedRoom = room
            Task { await retainedRoom.unregisterRpcMethod("itorah.study.source.v2") }
        }
    }
    public func start() async throws {
        guard !active, !stopping, startTask == nil, refreshTask == nil, publicationTask == nil else { throw StudySharingFailure.alreadyStarted }
        guard room.connectionState == .connected, room.name == roomID,
              room.localParticipant.identity != nil else { throw StudySharingFailure.notConnected }
        let id = UUID(); generation = id; failure = nil
        let task = Task { @MainActor [weak self] in
            guard let self else { throw CancellationError() }
            do {
                try Task.checkCancellation()
                let authoritative = try await self.service.roomState(roomID: self.roomID)
                try self.ensureCurrent(id)
                try self.validate(authoritative)
                try await self.room.registerRpcMethod(Self.capabilityMethod) { [weak self] invocation in
                    guard let self else { throw CancellationError() }
                    return try await self.answerCapabilities(payload: invocation.payload,
                                                             callerIdentity: invocation.callerIdentity.stringValue)
                }
                self.rpcRegistered = true
                try self.ensureCurrent(id)
                let stream = AsyncStream<StudyTransportSignal>.makeStream(bufferingPolicy: .bufferingNewest(32))
                let relay = StudySharingRelay(stream.continuation)
                self.relay = relay; self.room.add(delegate: relay); self.active = true
                self.eventTask = Task { @MainActor [weak self] in
                    for await signal in stream.stream {
                        guard let self, !Task.isCancelled else { break }
                        await self.handle(signal)
                    }
                }
                try await self.applyCanonical(authoritative, generation: id)
                try self.ensureCurrent(id)
                // Canonical presenter grants and terminal state need not emit RTC.
                // This task belongs only to the active SDK adapter; it never owns
                // the Room lifecycle and is cancelled without awaiting itself.
                self.canonicalPollTask = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        do { try await Task.sleep(nanoseconds: 2_500_000_000) }
                        catch { return }
                        guard let current = self, current.active, current.generation == id else { return }
                        do { try await current.refreshFromCanonicalState() }
                        catch is CancellationError { return }
                        catch {
                            guard current.active, current.generation == id else { return }
                            current.failure = error as? StudySharingFailure ?? .serviceUnavailable
                        }
                    }
                }
            } catch {
                if self.rpcRegistered {
                    await self.room.unregisterRpcMethod(Self.capabilityMethod)
                    self.rpcRegistered = false
                }
                if let relay = self.relay { relay.finish(); self.room.remove(delegate: relay); self.relay = nil }
                self.canonicalPollTask?.cancel(); self.canonicalPollTask = nil
                self.eventTask?.cancel(); self.eventTask = nil; self.active = false
                if self.generation == id { self.failure = error as? StudySharingFailure ?? .serviceUnavailable }
                throw error
            }
        }
        startTask = task
        defer { startTask = nil }
        try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
    /// Detaches this adapter only; the existing native call continues.
    public func stop() async {
        guard !stopping else { return }
        stopping = true
        defer { stopping = false }
        generation = nil; active = false; sharingEnabled = false; capabilityConsent = false
        canonicalPollTask?.cancel(); canonicalPollTask = nil
        startTask?.cancel(); refreshTask?.cancel(); publicationTask?.cancel(); eventTask?.cancel()
        if let relay { relay.finish(); room.remove(delegate: relay); self.relay = nil }
        eventTask = nil; state = nil; canonical = nil; failure = nil
        if rpcRegistered { await room.unregisterRpcMethod(Self.capabilityMethod); rpcRegistered = false }
        await onClearSharedContent?()
    }
    public func setSharingEnabled(_ enabled: Bool) throws {
        if enabled {
            guard active, let state, state.presenterID == room.localParticipant.identity?.stringValue else {
                throw StudySharingFailure.refused
            }
        }
        sharingEnabled = enabled
    }
    public func setCapabilityConsent(_ enabled: Bool) { capabilityConsent = enabled && active }
    public func setFollowing(_ enabled: Bool) async throws {
        if enabled { try await refreshFromCanonicalState() }
        guard active, let id = generation, var next = state else { throw StudySharingFailure.notStarted }
        next.setFollowing(enabled); state = next
        if enabled, let anchor = next.sharedAnchor { try await resolveForReader(anchor, generation: id) }
    }
    public func setPrivateAnchor(_ anchor: StudyShareAnchor) {
        guard var next = state, next.setPrivateAnchor(anchor) else { return }
        state = next
    }
    public func refreshFromCanonicalState() async throws {
        guard active, let id = generation else { throw StudySharingFailure.notStarted }
        if let refreshTask { try await refreshTask.value; return }
        let task = Task { @MainActor [weak self] in
            guard let self else { throw CancellationError() }
            let authoritative = try await self.service.roomState(roomID: self.roomID)
            try self.ensureCurrent(id)
            try await self.applyCanonical(authoritative, generation: id)
        }
        refreshTask = task
        defer { refreshTask = nil }
        do { try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() } }
        catch {
            if error as? StudySharingFailure == .refused { await stop() }
            throw error
        }
    }
    /// Persists the exact event before using the original SDK reliable data path.
    public func publish(_ anchor: StudyShareAnchor, shareID: String) async throws -> StudyPublicationReceipt {
        guard active, sharingEnabled, let id = generation, let state,
              state.presenterID == room.localParticipant.identity?.stringValue else { throw StudySharingFailure.sharingNotEnabled }
        guard publicationTask == nil else { throw StudySharingFailure.publicationInProgress }
        guard anchor.isValid, StudyShareContract.isBoundedID(shareID) else { throw StudySharingFailure.invalidAnchor }
        guard let current = UInt64(state.lastSequence ?? canonical?.studySequence ?? "0"), current < UInt64.max else {
            throw StudySharingFailure.sequenceExhausted
        }
        let event = StudyShareEvent(eventID: UUID().uuidString.lowercased(), roomID: roomID,
                                    presenterID: state.presenterID, presenterEpoch: state.presenterEpoch,
                                    sequence: String(current + 1), anchor: anchor)
        let desired = StudyPersistedShare(event: event, shareID: shareID)
        let task = Task { @MainActor [weak self] in
            guard let self else { throw CancellationError() }
            try self.ensureCurrent(id)
            let persisted = try await self.service.persist(desired)
            try self.ensureCurrent(id)
            guard persisted == desired, persisted.isValid, var next = self.state,
                  next.presenterID == event.presenterID, next.presenterEpoch == event.presenterEpoch,
                  self.sharingEnabled else { throw StudySharingFailure.invalidResponse }
            let accepted = next.recordLocal(event)
            guard accepted.accepted else { throw StudySharingFailure.invalidResponse }
            self.state = next
            if let previous = self.canonical {
                self.canonical = StudyCanonicalRoomState(roomID: previous.roomID, presenterIdentity: previous.presenterIdentity,
                    presenterEpoch: previous.presenterEpoch, studySequence: event.sequence, study: persisted,
                    ended: previous.ended, expiresAt: previous.expiresAt, member: previous.member)
            }
            guard let bytes = StudyShareContract.encode(event) else { throw StudySharingFailure.invalidAnchor }
            do {
                try self.ensureCurrent(id)
                try await self.room.localParticipant.publish(data: bytes, options: DataPublishOptions(topic: StudyShareContract.topic, reliable: true))
                try self.ensureCurrent(id)
                self.failure = nil
                return StudyPublicationReceipt(persisted: persisted, realtimeDelivered: true)
            } catch is CancellationError { throw CancellationError() }
            catch {
                self.failure = .realtimeUnavailable
                return StudyPublicationReceipt(persisted: persisted, realtimeDelivered: false)
            }
        }
        publicationTask = task
        defer { publicationTask = nil }
        do { return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() } }
        catch {
            if error as? StudySharingFailure == .refused { await stop() }
            throw error
        }
    }
    /// The presenter may ask only about the source currently selected in canonical state.
    public func requestCapabilities(from identity: String) async throws -> StudyShareCapabilityResponse {
        try await refreshFromCanonicalState()
        guard let id = generation, let canonical, let selected = canonical.study, active,
              canonical.presenterIdentity == room.localParticipant.identity?.stringValue,
              room.remoteParticipants.values.contains(where: { $0.identity?.stringValue == identity }) else {
            throw StudySharingFailure.refused
        }
        let request = StudyShareCapabilityRequest(requestID: UUID().uuidString.lowercased(), anchor: selected.event.anchor)
        let bytes = try JSONEncoder().encode(request)
        guard bytes.count <= 2048 else { throw StudySharingFailure.invalidAnchor }
        let response = try await room.localParticipant.performRpc(destinationIdentity: Participant.Identity(from: identity),
            method: Self.capabilityMethod, payload: String(decoding: bytes, as: UTF8.self), responseTimeout: 15)
        try ensureCurrent(id)
        guard self.canonical?.study?.event.anchor == selected.event.anchor else { throw StudySharingFailure.refused }
        guard let answer = StudyShareContract.decodeCapabilityResponse(Data(response.utf8), requestID: request.requestID) else {
            throw StudySharingFailure.invalidResponse
        }
        return answer
    }
    private func answerCapabilities(payload: String, callerIdentity: String) async throws -> String {
        guard active, let id = generation,
              let request = StudyShareContract.decodeCapabilityRequest(Data(payload.utf8)) else { throw StudySharingFailure.refused }
        try await refreshFromCanonicalState()
        try ensureCurrent(id)
        guard let canonical, let anchor = canonical.study?.event.anchor,
              canonical.presenterIdentity == callerIdentity,
              room.remoteParticipants.values.contains(where: { $0.identity?.stringValue == callerIdentity }),
              request.source == anchor.source, request.locationID == anchor.locationID else { throw StudySharingFailure.refused }
        var answer = StudyShareCapabilityResponse(requestID: request.requestID, status: .declined)
        if capabilityConsent {
            let resolution = try await resolver.resolve(anchor)
            try ensureCurrent(id)
            guard capabilityConsent, self.canonical?.study?.event.anchor == anchor else { throw StudySharingFailure.refused }
            let status: StudyShareAvailability
            switch resolution { case .local: status = .exact; case .mapped: status = .mapped; default: status = .missing }
            answer = StudyShareCapabilityResponse(requestID: request.requestID, status: status,
                contentTypes: supportedContentTypes, maxTransferBytes: resolver.policy.maxTransferBytes)
        }
        let bytes = try JSONEncoder().encode(answer)
        guard answer.isValid, bytes.count <= 2048 else { throw StudySharingFailure.invalidResponse }
        return String(decoding: bytes, as: UTF8.self)
    }
    private func handle(_ signal: StudyTransportSignal) async {
        guard active else { return }
        switch signal {
        case let .packet(event, identity, sid):
            guard event.roomID == roomID, event.presenterID == identity,
                  room.remoteParticipants.values.contains(where: { $0.sid?.stringValue == sid && $0.identity?.stringValue == identity }) else { return }
        case .refresh: break
        case .disconnected: await stop(); return
        }
        do { try await refreshFromCanonicalState() }
        catch is CancellationError {}
        catch { failure = error as? StudySharingFailure ?? .serviceUnavailable }
    }
    private func validate(_ canonical: StudyCanonicalRoomState) throws {
        guard room.connectionState == .connected, room.name == roomID,
              let identity = room.localParticipant.identity?.stringValue,
              canonical.permits(roomID: roomID, identity: identity) else { throw StudySharingFailure.refused }
    }
    private func applyCanonical(_ authoritative: StudyCanonicalRoomState, generation id: UUID) async throws {
        try ensureCurrent(id); try validate(authoritative)
        let previouslySelected = canonical?.study != nil || state?.sharedAnchor != nil
        let identity = room.localParticipant.identity!.stringValue
        var next: StudyShareSyncState
        if let previous = state {
            next = previous
            guard let incoming = UInt64(authoritative.presenterEpoch), let current = UInt64(previous.presenterEpoch),
                  incoming >= current else { return }
            if incoming > current {
                _ = next.applyPresenterGrant(roomID: roomID, presenterID: authoritative.presenterIdentity,
                                             presenterEpoch: authoritative.presenterEpoch)
                sharingEnabled = false
            } else if authoritative.presenterIdentity != previous.presenterID { throw StudySharingFailure.invalidResponse }
            else if let last = previous.lastSequence, let lastNumber = UInt64(last),
                    let incomingSequence = UInt64(authoritative.studySequence), incomingSequence < lastNumber { return }
        } else {
            guard let initial = StudyShareSyncState(roomID: roomID, localIdentity: identity,
                presenterID: authoritative.presenterIdentity, presenterEpoch: authoritative.presenterEpoch) else {
                throw StudySharingFailure.invalidResponse
            }
            next = initial
        }
        canonical = authoritative
        var navigate = false
        if let study = authoritative.study {
            if next.presenterID == identity {
                let privateAnchor = next.visibleAnchor
                _ = next.recordLocal(study.event)
                if !next.following, let privateAnchor { _ = next.setPrivateAnchor(privateAnchor) }
                navigate = next.following
            } else {
                navigate = next.receive(study.event, authenticatedSenderID: authoritative.presenterIdentity).applied
            }
        } else {
            // Only the authenticated canonical response may revoke a selected
            // share. Preserve private reading and replay/sequence barriers.
            next.clearSharedStatePreservingPrivateAnchor()
        }
        state = next
        if authoritative.study == nil && previouslySelected {
            await onClearSharedContent?()
            try ensureCurrent(id)
        }
        if navigate, let anchor = next.visibleAnchor { try await resolveForReader(anchor, generation: id) }
    }
    private func resolveForReader(_ anchor: StudyShareAnchor, generation id: UUID) async throws {
        let shareID = canonical?.study?.shareID
        let resolution = try await resolver.resolve(anchor)
        try ensureCurrent(id)
        guard state?.following == true, state?.visibleAnchor == anchor,
              canonical?.study?.shareID == shareID, canonical?.study?.event.anchor == anchor else { return }
        await onResolvedSource?(anchor, resolution)
    }
    private func ensureCurrent(_ id: UUID) throws {
        try Task.checkCancellation()
        guard generation == id, room.connectionState == .connected, room.name == roomID else { throw CancellationError() }
        if let canonical, let identity = room.localParticipant.identity?.stringValue,
           !canonical.permits(roomID: roomID, identity: identity) { throw StudySharingFailure.refused }
    }
}
