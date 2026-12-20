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
    private var redemptionID: UUID?
    private var redemptionTask: Task<InvitationGrant, Error>?
    private var cancelling = false

    public init(configuration: InvitationConfiguration) {
        self.client = InvitationClient(configuration: configuration)
        self.session = CommunicationSession()
    }
    public var isConnected: Bool { session.room.connectionState == .connected }

    public func redeem(_ code: String, role: InvitationRole) async {
        guard !busy, session.room.connectionState == .disconnected else { return }
        let id = UUID()
        redemptionID = id
        busy = true; failed = false; details = nil; nextSequence = 0
        let request = Task { try await client.redeem(code: code, role: role) }
        redemptionTask = request
        defer {
            if redemptionID == id {
                redemptionID = nil
                redemptionTask = nil
                busy = false
            }
        }
        do {
            let grant = try await withTaskCancellationHandler {
                try await request.value
            } onCancel: {
                request.cancel()
            }
            guard redemptionID == id, !Task.isCancelled else { return }
            await session.join {
                CommunicationCredentials(serverURL: grant.serverURL, token: grant.token)
            }
            guard redemptionID == id, !Task.isCancelled else { return }
            guard isConnected else { failed = true; return }
            details = grant.details(role: role)
        } catch {
            guard redemptionID == id else { return }
            failed = !(error is CancellationError) && !Task.isCancelled
        }
    }

    /// Cancels only the pending invitation/connection; collapsing a panel keeps calls alive.
    public func cancelPendingJoin() async {
        guard busy, !cancelling else { return }
        cancelling = true
        redemptionID = nil
        redemptionTask?.cancel()
        redemptionTask = nil
        await session.leave()
        details = nil
        nextSequence = 0
        failed = false
        busy = false
        cancelling = false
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
