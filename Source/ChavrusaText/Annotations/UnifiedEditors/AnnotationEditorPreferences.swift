import Foundation
import Observation

/// Presentation preference only. Selecting an editor never chooses a store,
/// changes a CloudKit record, or enrolls a note in a shared workspace.
enum AnnotationEditorKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case local, notebook, pinkha
    var id: String { rawValue }
}

/// The document identifier is supplied by the existing annotation identity
/// resolver or Unified Documents owner, never derived from note text or title.
struct AnnotationEditorPreferenceScope: Codable, Hashable, Sendable {
    let profileID: UUID
    let documentID: String

    // Preference lookup/removal must retain the exact existing document ID,
    // including when two opaque IDs are canonically equivalent Unicode.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.profileID == rhs.profileID
            && lhs.documentID.utf8.elementsEqual(rhs.documentID.utf8)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(profileID)
        hasher.combine(Data(documentID.utf8))
    }

    init(profileID: UUID, documentID: String) throws {
        guard !documentID.isEmpty, documentID.utf8.count <= 1_024,
              !documentID.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw AnnotationEditorPreferenceError.invalidDocumentIdentity
        }
        self.profileID = profileID
        self.documentID = documentID
    }
}

enum AnnotationEditorPreferenceError: Error, Equatable {
    case invalidDocumentIdentity, invalidDocumentType, unsupportedPreferences
}

@MainActor @Observable
final class AnnotationEditorPreferences {
    static let shared = AnnotationEditorPreferences(defaults: .standard)
    static let storageKey = "otzaria.annotationEditor.preferences.v1"

    private struct DocumentOverride: Codable {
        let scope: AnnotationEditorPreferenceScope
        let editor: String
    }

    private struct Record: Codable {
        let version: Int
        var defaultEditor: String
        var documentTypes: [String: String]
        var documents: [DocumentOverride]
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var record: Record
    private(set) var storageIsSupported = true

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let empty = Record(version: 1, defaultEditor: AnnotationEditorKind.local.rawValue,
                           documentTypes: [:], documents: [])
        if let stored = defaults.object(forKey: Self.storageKey) {
            if let data = stored as? Data,
               let decoded = try? JSONDecoder().decode(Record.self, from: data), decoded.version == 1 {
                record = decoded
            } else {
                // Preserve unknown/corrupt preference bytes. No automatic reset,
                // rewrite, schema downgrade, or storage migration is attempted.
                record = empty
                storageIsSupported = false
            }
        } else {
            record = empty
        }
    }

    var defaultEditor: AnnotationEditorKind {
        AnnotationEditorKind(rawValue: record.defaultEditor) ?? .local
    }

    func editor(for documentType: String, scope: AnnotationEditorPreferenceScope? = nil) -> AnnotationEditorKind {
        if let scope, let selected = documentOverride(for: scope) { return selected }
        return typeOverride(for: documentType) ?? defaultEditor
    }

    func typeOverride(for documentType: String) -> AnnotationEditorKind? {
        record.documentTypes[documentType].flatMap(AnnotationEditorKind.init(rawValue:))
    }

    func documentOverride(for scope: AnnotationEditorPreferenceScope) -> AnnotationEditorKind? {
        // Duplicate entries, including different unknown editor values, cannot
        // silently select a winner after a corrupt or future-version write.
        let matches = record.documents.filter { $0.scope == scope }
        guard matches.count == 1 else { return nil }
        return AnnotationEditorKind(rawValue: matches[0].editor)
    }

    func setDefault(_ editor: AnnotationEditorKind) throws {
        try mutate { $0.defaultEditor = editor.rawValue }
    }

    func setEditor(_ editor: AnnotationEditorKind?, for documentType: String) throws {
        guard !documentType.isEmpty, documentType.utf8.count <= 256,
              !documentType.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw AnnotationEditorPreferenceError.invalidDocumentType
        }
        try mutate {
            if let editor { $0.documentTypes[documentType] = editor.rawValue }
            else { $0.documentTypes.removeValue(forKey: documentType) }
        }
    }

    func setEditor(_ editor: AnnotationEditorKind?, for scope: AnnotationEditorPreferenceScope) throws {
        try mutate {
            $0.documents.removeAll { $0.scope == scope }
            if let editor { $0.documents.append(DocumentOverride(scope: scope, editor: editor.rawValue)) }
        }
    }

    private func mutate(_ change: (inout Record) -> Void) throws {
        guard storageIsSupported else { throw AnnotationEditorPreferenceError.unsupportedPreferences }
        var next = record
        change(&next)
        let encoded = try JSONEncoder().encode(next)
        defaults.set(encoded, forKey: Self.storageKey)
        record = next
    }
}
