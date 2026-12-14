import Foundation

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
    /// Completion guard for an already authenticated canonical snapshot.
    /// Admission and session lifetime remain the adapter's responsibility.
    func hasSameStudySelection(as previous: StudyCanonicalRoomState) -> Bool {
        guard let expected = previous.study else { return false }
        return roomID == previous.roomID && presenterIdentity == previous.presenterIdentity &&
            presenterEpoch == previous.presenterEpoch && studySequence == previous.studySequence &&
            study == expected
    }

    func permitsReaderResolution(from previous: StudyCanonicalRoomState, state: StudyShareSyncState?) -> Bool {
        guard hasSameStudySelection(as: previous), let expected = previous.study else { return false }
        return state?.following == true && state?.visibleAnchor == expected.event.anchor
    }
}
