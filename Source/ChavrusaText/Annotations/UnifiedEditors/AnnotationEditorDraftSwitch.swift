import Foundation
import Observation

/// An immutable original-SDK export. The host treats the bytes as opaque and
/// never turns an unsupported rich document into its text preview.
struct AnnotationEditorDraft: Equatable, Sendable {
    let key: AnnotationEditorSessionKey
    let sourceEditor: AnnotationEditorKind
    let checkpointID: UUID
    let format: String
    let formatVersion: Int
    let bytes: Data

    init(key: AnnotationEditorSessionKey, sourceEditor: AnnotationEditorKind,
         checkpointID: UUID, format: String, formatVersion: Int, bytes: Data) throws {
        guard !format.isEmpty, format.utf8.count <= 256, formatVersion > 0 else {
            throw AnnotationEditorSwitchError.invalidCheckpoint
        }
        self.key = key
        self.sourceEditor = sourceEditor
        self.checkpointID = checkpointID
        self.format = format
        self.formatVersion = formatVersion
        self.bytes = bytes
    }
}

enum AnnotationEditorSwitchError: Error, Equatable {
    case busy, unavailable, wrongIdentity, invalidCheckpoint, staleCheckpoint, cancelled
}

/// Implemented by wrappers around ORIGINAL SDK sessions only.
/// checkpointDraft must drain registered edits and return a nonterminal,
/// complete export without saving the canonical document or retiring its UI.
/// The current Anytype terminal capture cannot satisfy this protocol.
@MainActor
protocol AnnotationEditorDraftSession: AnyObject {
    var editor: AnnotationEditorKind { get }
    var key: AnnotationEditorSessionKey { get }
    var canTransferDraft: Bool { get }
    func setEditingEnabled(_ enabled: Bool)
    func checkpointDraft() async throws -> AnnotationEditorDraft
    func isCheckpointCurrent(_ draft: AnnotationEditorDraft) -> Bool
    /// Must inspect the original SDK's completed import/retention receipt.
    /// The source checkpoint and unsupported bytes must still be represented.
    func validateRestoredDraft(_ draft: AnnotationEditorDraft) throws
    /// Revoke this exact view/session synchronously; never delete stored data.
    func retire()
}

/// Restores the complete original export into the target original editor.
/// Unsupported blocks must be preserved or cause a refusal before publication.
/// A failed/cancelled factory is responsible for retiring its partial session.
@MainActor
protocol AnnotationEditorDraftFactory {
    var editor: AnnotationEditorKind { get }
    func open(restoring draft: AnnotationEditorDraft) async throws -> any AnnotationEditorDraftSession
}

/// One UI handoff owner, separate from storage, database revision CAS and sync.
/// The outgoing editor and its exported bytes survive every rejected handoff.
@MainActor @Observable
final class AnnotationEditorDraftSwitch {
    private(set) var current: any AnnotationEditorDraftSession
    private(set) var retainedDraft: AnnotationEditorDraft?
    private(set) var isSwitching = false
    @ObservationIgnored private var generation: UInt64 = 0
    @ObservationIgnored private var retainedDraftGeneration: UInt64 = 0

    init(current: any AnnotationEditorDraftSession) {
        self.current = current
    }

    func switchEditor(using factory: any AnnotationEditorDraftFactory) async throws {
        guard !isSwitching else { throw AnnotationEditorSwitchError.busy }
        guard factory.editor != current.editor else { return }
        guard current.canTransferDraft else { throw AnnotationEditorSwitchError.unavailable }
        try Task.checkCancellation()

        generation &+= 1
        let operation = generation
        let source = current
        var candidate: (any AnnotationEditorDraftSession)?
        isSwitching = true
        source.setEditingEnabled(false)
        defer {
            if generation == operation {
                isSwitching = false
                if current === source { source.setEditingEnabled(true) }
            }
        }

        do {
            let draft = try await source.checkpointDraft()
            guard draft.key == source.key, draft.sourceEditor == source.editor else {
                throw AnnotationEditorSwitchError.wrongIdentity
            }
            // Retain the completed export even if cancellation occurred during
            // capture. Cancellation must not erase the only recoverable bytes.
            if current === source, operation >= retainedDraftGeneration {
                retainedDraft = draft
                retainedDraftGeneration = operation
            }
            try requireCurrent(operation: operation, source: source)
            guard source.isCheckpointCurrent(draft) else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            try requireCurrent(operation: operation, source: source)

            let opened = try await factory.open(restoring: draft)
            candidate = opened
            try requireCurrent(operation: operation, source: source)
            guard opened !== source, opened.editor == factory.editor, opened.key == draft.key else {
                throw AnnotationEditorSwitchError.wrongIdentity
            }
            try opened.validateRestoredDraft(draft)
            guard source.isCheckpointCurrent(draft) else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            try requireCurrent(operation: operation, source: source)
            // No suspension between final ownership check and publication.
            current = opened
            candidate = nil
            source.retire()
            opened.setEditingEnabled(true)
        } catch {
            if let candidate, candidate !== source { candidate.retire() }
            throw error
        }
    }

    /// Invalidate an awaited factory result. The original mounted session stays
    /// visible; a late candidate is retired when its async open eventually ends.
    func cancelSwitch() {
        guard isSwitching else { return }
        generation &+= 1
        isSwitching = false
        current.setEditingEnabled(true)
    }

    private func requireCurrent(operation: UInt64, source: any AnnotationEditorDraftSession) throws {
        try Task.checkCancellation()
        guard generation == operation, isSwitching, current === source else {
            throw AnnotationEditorSwitchError.cancelled
        }
    }
}
