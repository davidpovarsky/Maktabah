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

/// Host-only key. Native account/space identity and a captured local editor
/// session are distinct scopes. A local handoff never invents remote identity.
struct AnnotationEditorSessionKey: Hashable, Sendable {
    enum Origin: Hashable, Sendable {
        case native(accountID: Data, spaceID: Data)
        case local(sessionID: UUID)
    }

    let profileID: UUID
    let documentID: String
    let origin: Origin

    // Opaque document identifiers remain exact UTF-8 across both source kinds.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.profileID == rhs.profileID
            && lhs.documentID.utf8.elementsEqual(rhs.documentID.utf8)
            && lhs.origin == rhs.origin
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(profileID)
        hasher.combine(Data(documentID.utf8))
        hasher.combine(origin)
    }

    init(profileID: UUID, documentID: String, accountID: String, spaceID: String) throws {
        _ = try AnnotationEditorPreferenceScope(profileID: profileID, documentID: documentID)
        guard [accountID, spaceID].allSatisfy({
            !$0.isEmpty && $0.utf8.count <= 1_024
                && !$0.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        }) else { throw AnnotationEditorSwitchError.wrongIdentity }
        self.profileID = profileID
        self.documentID = documentID
        origin = .native(accountID: Data(accountID.utf8), spaceID: Data(spaceID.utf8))
    }

    /// The caller supplies an actual original AnnotationLocalEditorSession.id.
    /// This read-owner key is temporary; documentID remains the saved note UUID.
    init(profileID: UUID, documentID: String, localSessionID: UUID) throws {
        _ = try AnnotationEditorPreferenceScope(profileID: profileID, documentID: documentID)
        self.profileID = profileID
        self.documentID = documentID
        origin = .local(sessionID: localSessionID)
    }
}
