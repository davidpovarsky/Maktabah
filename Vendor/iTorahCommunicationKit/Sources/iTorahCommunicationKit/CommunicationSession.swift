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
    private var attemptID: UUID?
    private var connectionTask: Task<Void, Never>?
    private var connectingAttemptID: UUID?
    private var leaving = false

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
        connectionTask?.cancel()
    }

    public func join(using provider: @escaping TokenProvider) async {
        guard !busy, room.connectionState == .disconnected else { return }
        let id = UUID()
        attemptID = id
        busy = true
        connectionFailed = false
        receivedSequences.removeAll()
        lastRemoteAnchor = nil
        lastRemoteAnchorEvent = nil

        let task = Task { @MainActor in
            defer {
                if self.connectingAttemptID == id { self.connectingAttemptID = nil }
                if self.attemptID == id {
                    self.attemptID = nil
                    self.connectionTask = nil
                    self.busy = false
                }
            }
            do {
                try Task.checkCancellation()
                let credentials = try await provider()
                guard self.attemptID == id else { return }
                try Task.checkCancellation()
                guard credentials.isValid else { throw CommunicationError.invalidCredentials }
                // Media remains opt-in. A leave cancels this exact SDK connection.
                self.connectingAttemptID = id
                try await self.room.connect(url: credentials.serverURL.absoluteString,
                                            token: credentials.token)
                try Task.checkCancellation()
            } catch {
                guard self.attemptID == id else { return }
                await self.room.disconnect()
                guard self.attemptID == id else { return }
                self.connectionFailed = !(error is CancellationError) && !Task.isCancelled
            }
        }
        connectionTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    public func leave() async {
        guard !leaving else { return }
        leaving = true
        let id = UUID()
        let pending = connectionTask
        let mustDrainConnection = connectingAttemptID != nil
        attemptID = id
        connectionTask = nil
        pending?.cancel()
        busy = true
        defer {
            leaving = false
            if attemptID == id {
                attemptID = nil
                busy = false
            }
        }
        await room.disconnect()
        // An in-flight SDK connection must finish its own cleanup before reuse.
        // A credential provider that ignores cancellation cannot hold Leave open.
        if mustDrainConnection {
            await pending?.value
            guard attemptID == id else { return }
            // The SDK may finish an async connect after the first disconnect.
            await room.disconnect()
        }
        guard attemptID == id else { return }
        receivedSequences.removeAll()
        lastRemoteAnchor = nil
        lastRemoteAnchorEvent = nil
        connectionFailed = false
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
