import Foundation

/// These are host presentation modes. An SDK factory must actually supply its
/// original editor for each advertised mode; a descriptor alone is insufficient.
enum AnnotationEditorPresentationMode: String, CaseIterable, Codable, Hashable, Sendable {
    case sidebar, window, fullScreen
}

enum AnnotationEditorAvailability: Equatable, Sendable {
    case available
    case sdkUnavailable
    case unsupportedContent
    case savedNoteRequired
    case draftTransferUnavailable
    case sourceUnavailable
}

/// Host-only key. It carries an existing document identity and authorization
/// scope through asynchronous UI handoff; it neither creates nor grants access.
struct AnnotationEditorSessionKey: Hashable, Sendable {
    let profileID: UUID
    let documentID: String
    let accountID: String
    let spaceID: String

    // These are opaque identifiers. Unicode-equivalent spellings must not
    // cross a document or authorization boundary during an editor handoff.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.profileID == rhs.profileID
            && lhs.documentID.utf8.elementsEqual(rhs.documentID.utf8)
            && lhs.accountID.utf8.elementsEqual(rhs.accountID.utf8)
            && lhs.spaceID.utf8.elementsEqual(rhs.spaceID.utf8)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(profileID)
        hasher.combine(Data(documentID.utf8))
        hasher.combine(Data(accountID.utf8))
        hasher.combine(Data(spaceID.utf8))
    }

    init(profileID: UUID, documentID: String, accountID: String, spaceID: String) throws {
        _ = try AnnotationEditorPreferenceScope(profileID: profileID, documentID: documentID)
        guard [accountID, spaceID].allSatisfy({
            !$0.isEmpty && $0.utf8.count <= 1_024
                && !$0.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        }) else { throw AnnotationEditorSwitchError.wrongIdentity }
        self.profileID = profileID
        self.documentID = documentID
        self.accountID = accountID
        self.spaceID = spaceID
    }
}
