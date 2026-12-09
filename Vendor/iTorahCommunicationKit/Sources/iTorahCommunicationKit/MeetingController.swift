import Combine
import Foundation
@preconcurrency import LiveKit

@MainActor
public final class MeetingController: ObservableObject {
    public let session: CommunicationSession
    @Published public private(set) var details: MeetingDetails?
    @Published public private(set) var busy = false
    @Published public private(set) var failed = false
    private let client: InvitationClient
    private var nextSequence: UInt64 = 0

    public init(configuration: InvitationConfiguration) {
        self.client = InvitationClient(configuration: configuration)
        self.session = CommunicationSession()
    }
    public var isConnected: Bool { session.room.connectionState == .connected }

    public func redeem(_ code: String, role: InvitationRole) async {
        guard !busy, session.room.connectionState == .disconnected else { return }
        busy = true; failed = false; details = nil; nextSequence = 0
        defer { busy = false }
        do {
            let grant = try await client.redeem(code: code, role: role)
            await session.join {
                CommunicationCredentials(serverURL: grant.serverURL, token: grant.token)
            }
            guard isConnected else { failed = true; return }
            details = grant.details(role: role)
        } catch {
            failed = true
        }
    }

    public func sharePosition(bookID: String, locationID: String) async throws {
        guard isConnected, details?.role == .host else { throw InvitationError.refused }
        nextSequence += 1
        try await session.publish(StudyAnchor(bookID: bookID, locationID: locationID, sequence: nextSequence))
    }

    public func clearDisconnectedMeeting() {
        if session.room.connectionState == .disconnected && !busy { details = nil }
    }
}
