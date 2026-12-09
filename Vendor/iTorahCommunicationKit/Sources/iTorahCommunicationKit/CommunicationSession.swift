import Foundation
import Combine
@preconcurrency import LiveKit

public struct CommunicationCredentials: Sendable {
    public let serverURL: URL
    public let token: String
    public init(serverURL: URL, token: String) {
        self.serverURL = serverURL
        self.token = token
    }
    public var isValid: Bool {
        guard !token.isEmpty, let host = serverURL.host, !host.isEmpty,
              serverURL.user == nil, serverURL.password == nil else { return false }
        if serverURL.scheme == "wss" { return true }
        return serverURL.scheme == "ws" && ["localhost", "127.0.0.1", "::1"].contains(host)
    }
}

public enum CommunicationError: Error {
    case invalidCredentials, notConnected, invalidStudyAnchor
}

public struct StudyAnchorEvent: Equatable, Sendable {
    public let identity: String
    public let anchor: StudyAnchor
}

private struct AnchorEvent: Sendable {
    let identity: String
    let participantSID: String
    let anchor: StudyAnchor
}

private final class AnchorRelay: NSObject, RoomDelegate {
    private let continuation: AsyncStream<AnchorEvent>.Continuation
    init(continuation: AsyncStream<AnchorEvent>.Continuation) {
        self.continuation = continuation
    }
    func finish() { continuation.finish() }
    func room(_ room: Room, participant: RemoteParticipant?, didReceiveData data: Data,
              forTopic topic: String, encryptionType: EncryptionType) {
        guard topic == StudyAnchor.topic, let participant,
              let identity = participant.identity?.stringValue,
              let sid = participant.sid?.stringValue,
              let anchor = StudyAnchor.decode(data) else { return }
        continuation.yield(AnchorEvent(identity: identity, participantSID: sid, anchor: anchor))
    }
}

@MainActor
public final class CommunicationSession: ObservableObject {
    public typealias TokenProvider = @MainActor () async throws -> CommunicationCredentials
    public let room: Room
    @Published public private(set) var busy = false
    @Published public private(set) var connectionFailed = false
    @Published public private(set) var lastRemoteAnchor: StudyAnchor?
    @Published public private(set) var lastRemoteAnchorEvent: StudyAnchorEvent?
    public var onStudyAnchor: ((String, StudyAnchor) -> Void)?
    private let relay: AnchorRelay
    private var eventTask: Task<Void, Never>?
    private var receivedSequences: [String: UInt64] = [:]

    public init() {
        let stream = AsyncStream<AnchorEvent>.makeStream(bufferingPolicy: .bufferingNewest(64))
        let relay = AnchorRelay(continuation: stream.continuation)
        self.relay = relay
        self.room = Room(delegate: relay)
        self.eventTask = Task { @MainActor [weak self] in
            for await event in stream.stream {
                guard let self, self.room.connectionState == .connected,
                      self.room.remoteParticipants.values.contains(where: {
                          $0.sid?.stringValue == event.participantSID
                      }) else { continue }
                let activeSIDs = Set(self.room.remoteParticipants.values.compactMap { $0.sid?.stringValue })
                self.receivedSequences = self.receivedSequences.filter { activeSIDs.contains($0.key) }
                if let previous = self.receivedSequences[event.participantSID],
                   previous >= event.anchor.sequence { continue }
                self.receivedSequences[event.participantSID] = event.anchor.sequence
                self.lastRemoteAnchor = event.anchor
                self.lastRemoteAnchorEvent = StudyAnchorEvent(identity: event.identity, anchor: event.anchor)
                self.onStudyAnchor?(event.identity, event.anchor)
            }
        }
    }

    deinit {
        relay.finish()
        eventTask?.cancel()
    }

    public func join(using provider: TokenProvider) async {
        guard !busy, room.connectionState == .disconnected else { return }
        busy = true
        connectionFailed = false
        receivedSequences.removeAll()
        lastRemoteAnchor = nil
        lastRemoteAnchorEvent = nil
        defer { busy = false }
        do {
            let credentials = try await provider()
            guard credentials.isValid else { throw CommunicationError.invalidCredentials }
            // Media is enabled only by an explicit participant action.
            try await room.connect(url: credentials.serverURL.absoluteString, token: credentials.token)
        } catch {
            await room.disconnect()
            connectionFailed = true
        }
    }

    public func leave() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await room.disconnect()
        receivedSequences.removeAll()
        lastRemoteAnchor = nil
        lastRemoteAnchorEvent = nil
    }

    public func publish(_ anchor: StudyAnchor) async throws {
        guard room.connectionState == .connected else { throw CommunicationError.notConnected }
        guard anchor.isValid else { throw CommunicationError.invalidStudyAnchor }
        let data = try JSONEncoder().encode(anchor)
        guard data.count <= 2048 else { throw CommunicationError.invalidStudyAnchor }
        try await room.localParticipant.publish(data: data,
            options: DataPublishOptions(topic: StudyAnchor.topic, reliable: true))
    }
}
