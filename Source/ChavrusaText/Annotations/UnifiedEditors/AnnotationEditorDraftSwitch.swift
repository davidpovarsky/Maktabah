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
    let selection: NSRange?

    init(key: AnnotationEditorSessionKey, sourceEditor: AnnotationEditorKind,
         checkpointID: UUID, format: String, formatVersion: Int, bytes: Data,
         selection: NSRange? = nil) throws {
        guard !format.isEmpty, format.utf8.count <= 256, formatVersion > 0 else {
            throw AnnotationEditorSwitchError.invalidCheckpoint
        }
        self.key = key
        self.sourceEditor = sourceEditor
        self.checkpointID = checkpointID
        self.format = format
        self.formatVersion = formatVersion
        self.bytes = bytes
        self.selection = selection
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
    @ObservationIgnored private var isPublishing = false

    init(current: any AnnotationEditorDraftSession) {
        self.current = current
    }

    /// Publication must be synchronous and may throw only before admitting the
    /// prepared presentation. The outgoing draft remains owned until it succeeds.
    func switchEditor(using factory: any AnnotationEditorDraftFactory,
                      publish: @MainActor (any AnnotationEditorDraftSession) throws -> Void = { _ in }) async throws {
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
            // Once native presentation admission starts, a synchronous reentrant
            // cancellation cannot undo an already delivered original editor.
            isPublishing = true
            do { try publish(opened) }
            catch { isPublishing = false; throw error }
            current = opened
            candidate = nil
            source.retire()
            opened.setEditingEnabled(true)
            isPublishing = false
        } catch {
            if let candidate, candidate !== source { candidate.retire() }
            throw error
        }
    }

    /// Invalidate an awaited factory result. The original mounted session stays
    /// visible; a late candidate is retired when its async open eventually ends.
    func cancelSwitch() {
        guard isSwitching, !isPublishing else { return }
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

/// Full source from the captured ORIGINAL quick editor, including its native
/// UTF-16 selection. This is process-local handoff data, not another document
/// format, saved revision, or permission to create a note.
struct AnnotationEditorPlainDraftSnapshot: Equatable, Sendable {
    let bytes: Data
    let selection: NSRange
    let editGeneration: UInt64
}

/// These closures are supplied by the original mounted quick-editor control.
/// They never look up another window or the currently focused global editor.
@MainActor
struct AnnotationEditorPlainDraftAccess {
    let capture: @MainActor () throws -> AnnotationEditorPlainDraftSnapshot
    let setEditingEnabled: @MainActor (Bool) -> Void
    let ownsInputLock: @MainActor () -> Bool
}

/// One outgoing plain draft over an actual original local read owner. The
/// source controller and canonical record are not closed by a rejected attempt.
@MainActor
final class AnnotationEditorPlainDraftSession: AnnotationEditorDraftSession {
    let editor = AnnotationEditorKind.local
    let key: AnnotationEditorSessionKey
    private let access: AnnotationEditorPlainDraftAccess
    private let maximumBodyBytes: Int
    private let requireOriginalSource: @MainActor () throws -> Void
    private let retireReadOwner: @MainActor () -> Void
    private var retired = false
    private var checkpoint: AnnotationEditorDraft?
    private var originalCapture: AnnotationEditorPlainDraftSnapshot?

    init(key: AnnotationEditorSessionKey, access: AnnotationEditorPlainDraftAccess,
         maximumBodyBytes: Int,
         requireOriginalSource: @escaping @MainActor () throws -> Void,
         retireReadOwner: @escaping @MainActor () -> Void) throws {
        guard case .local = key.origin, maximumBodyBytes > 0 else {
            throw AnnotationEditorSwitchError.wrongIdentity
        }
        self.key = key
        self.access = access
        self.maximumBodyBytes = maximumBodyBytes
        self.requireOriginalSource = requireOriginalSource
        self.retireReadOwner = retireReadOwner
        try requireOriginalSource()
    }

    var canTransferDraft: Bool {
        !retired && (try? requireOriginalSource()) != nil
            && (try? access.capture()) != nil
    }

    func setEditingEnabled(_ enabled: Bool) {
        guard !retired else { return }
        access.setEditingEnabled(enabled)
    }

    func checkpointDraft() async throws -> AnnotationEditorDraft {
        try Task.checkCancellation()
        try requireOriginalSource()
        guard !retired, access.ownsInputLock() else {
            throw AnnotationEditorSwitchError.unavailable
        }
        let captured = try access.capture()
        guard captured.bytes.count <= maximumBodyBytes,
              !captured.bytes.contains(0),
              let text = String(data: captured.bytes, encoding: .utf8) else {
            throw AnnotationEditorSwitchError.invalidCheckpoint
        }
        let length = (text as NSString).length
        guard captured.selection.location != NSNotFound,
              captured.selection.location >= 0, captured.selection.length >= 0,
              captured.selection.location <= length,
              captured.selection.length <= length - captured.selection.location else {
            throw AnnotationEditorSwitchError.invalidCheckpoint
        }
        let draft = try AnnotationEditorDraft(key: key, sourceEditor: .local,
            checkpointID: UUID(), format: "text/plain", formatVersion: 1,
            bytes: captured.bytes, selection: captured.selection)
        try requireOriginalSource()
        guard !retired, access.ownsInputLock() else {
            throw AnnotationEditorSwitchError.unavailable
        }
        originalCapture = captured
        checkpoint = draft
        return draft
    }

    func isCheckpointCurrent(_ draft: AnnotationEditorDraft) -> Bool {
        guard !retired, access.ownsInputLock(), checkpoint == draft,
              let originalCapture, (try? requireOriginalSource()) != nil,
              let current = try? access.capture() else { return false }
        return current == originalCapture
    }

    func validateRestoredDraft(_ draft: AnnotationEditorDraft) throws {
        // This wrapper is only the outgoing ORIGINAL quick editor. It does not
        // claim an incoming Notebook or Pinkha restoration implementation.
        throw AnnotationEditorSwitchError.unavailable
    }

    func retire() {
        guard !retired else { return }
        retired = true
        retireReadOwner()
    }

    isolated deinit {
        // Rejected attempts release only their temporary original read owner.
        // Coordinator cancellation/failure releases this exact UI input lock.
        if !retired { retireReadOwner() }
    }
}
