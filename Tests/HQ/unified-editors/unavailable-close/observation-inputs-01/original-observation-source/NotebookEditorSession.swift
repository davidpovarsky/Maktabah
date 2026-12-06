import Foundation
import Observation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

public struct NotebookEditorConfiguration: Sendable, Equatable {
    public var isReadOnly: Bool
    public var supportedCommands: Set<FormatCommand>
    public var toolbarCommands: [FormatCommand]
    public var showsWritingBar: Bool
    public init(isReadOnly: Bool = false,
                supportedCommands: Set<FormatCommand> = Set(FormatCommand.allCases),
                toolbarCommands: [FormatCommand] = [.bold, .italic, .checklist, .table],
                showsWritingBar: Bool = true) {
        self.isReadOnly = isReadOnly
        self.supportedCommands = supportedCommands
        self.toolbarCommands = toolbarCommands
        self.showsWritingBar = showsWritingBar
    }
}

/// An explicit host choice after the original provider proves a pending operation
/// committed and supplies an authoritative current snapshot that may have advanced.
public enum NotebookEditorCommittedDraftPolicy: Sendable, Equatable {
    case keepLocalDraft
    case adoptCurrent
}

/// Events contain presentation identity only, never opaqueState or private document contents.
/// Read session.source explicitly when the host needs a draft for its own recovery mechanism.
public enum NotebookEditorEvent {
    case documentChanged(documentID: String, projectionID: String, revision: String)
    case draftStarted(documentID: String, projectionID: String, operationID: UUID)
    case committedCreationResolved(documentID: String, projectionID: String, operationID: UUID,
                                   revision: String, draftPolicy: NotebookEditorCommittedDraftPolicy,
                                   hasFurtherEdits: Bool)
    case ownershipRetired(documentID: String, projectionID: String, operationID: UUID)
    case recoveryHandedOff(documentID: String, projectionID: String, operationID: UUID, handoffID: UUID)
    case edited(documentID: String, projectionID: String)
    case saved(documentID: String, revision: String, hasFurtherEdits: Bool)
    case committedSaveResolved(documentID: String, projectionID: String, operationID: UUID,
                               revision: String, draftPolicy: NotebookEditorCommittedDraftPolicy,
                               hasFurtherEdits: Bool)
    case cancelled(documentID: String)
    case selectionChanged(NSRange)
    case editingChanged(Bool)
    case openLink(LinkTarget.Kind)
    case quickLook(URL)
    case showReminder
    case embeddedContentRequested(NotebookEditorEmbeddedContentReference)
    case showTodoReminder(line: Int, part: TodoPart)
}

/// Owns one instance of Notebook's original editor. Storage remains with the injected provider.
/// Keep this session alive when moving its view between a window, pane and full-screen host.
@MainActor @Observable
public final class NotebookEditorSession: NSObject, EditorControllerDelegate {
    @ObservationIgnored public let controller: EditorController
    @ObservationIgnored private let storage: any NotebookEditorStorage
    public private(set) var document: NotebookEditorDocument?
    /// A genuine unsaved context. document remains nil until real provider content arrives.
    public private(set) var draft: NotebookEditorDraft?
    public private(set) var hasUnacknowledgedCreation = false
    public private(set) var committedWithoutOwnership: NotebookEditorCommittedWithoutOwnership?
    public private(set) var pendingRecoveryHandoff: NotebookEditorRecoveryHandoff?
    public private(set) var recoveryAcknowledgement: NotebookEditorRecoveryAcknowledgement?
    public private(set) var isClosedForRecovery = false
    public private(set) var isBusy = false
    public private(set) var hasUnacknowledgedSave = false
    public private(set) var draftTitle = ""
    public private(set) var selectedRange = NSRange(location: 0, length: 0)
    public var configuration: NotebookEditorConfiguration {
        didSet { applyConfiguration() }
    }
    @ObservationIgnored public var onEvent: ((NotebookEditorEvent) -> Void)?
    @ObservationIgnored public var resolveLink: ((String) -> URL?)?
    @ObservationIgnored public var linkSuggestions: ((String) -> [LinkSuggestion])?
    @ObservationIgnored public var linkToFile: ((URL) -> FileLink?)?
    /// Explicit provider/host asset permission. The SDK also checks document capabilities and the
    /// exact materialized base folder. No permission is inferred from a file URL alone.
    @ObservationIgnored public var mayWriteAssets: ((URL) -> Bool)?
    private var editGeneration = 0
    @ObservationIgnored private var applyingDocument = false
    @ObservationIgnored private var pendingSave: (changes: NotebookEditorChanges, baseline: NotebookEditorDocument)?
    @ObservationIgnored private var isLoadingDocument = false
    private struct PendingCreation {
        let request: NotebookEditorCreateRequest
        let draft: NotebookEditorDraft?
        var uncertain: Bool
    }
    @ObservationIgnored private var pendingCreation: PendingCreation?
    @ObservationIgnored private var recoveryControllerTitle: String?

    public init(storage: any NotebookEditorStorage,
                configuration: NotebookEditorConfiguration = .init(),
                onEvent: ((NotebookEditorEvent) -> Void)? = nil) {
        self.storage = storage
        self.configuration = configuration
        self.onEvent = onEvent
        controller = EditorController()
        super.init()
        controller.delegate = self
        applyConfiguration()
    }

    /// Exact source text. Reading it is explicit so typing does not copy a large document per key.
    public var source: String { controller.text }
    public var hasEditingContext: Bool { document != nil || draft != nil }
    public var hasPendingRecovery: Bool { committedWithoutOwnership != nil && !isClosedForRecovery }
    public var hasUnsavedChanges: Bool {
        _ = editGeneration
        if isClosedForRecovery { return false }
        if hasPendingRecovery || draft != nil || hasUnacknowledgedCreation { return true }
        guard let document else { return false }
        return hasUnacknowledgedSave || !Self.exactText(controller.text, document.source) || !Self.exactText(currentTitle, document.title)
    }
    private var permitsHostCallbacks: Bool { hasEditingContext && !hasPendingRecovery && !isClosedForRecovery }
    private var editingCapabilities: NotebookEditorCapabilities {
        document?.capabilities ?? draft?.capabilities ?? .readOnly
    }
    private var editingIdentity: (documentID: String, projectionID: String)? {
        if let document { return (document.documentID, document.projectionID) }
        if let draft { return (draft.documentID, draft.projectionID) }
        return nil
    }
    private var currentTitle: String {
        editingCapabilities.contains(.editTitle) ? controller.titleText : draftTitle
    }
    public var canSave: Bool {
        hasEditingContext && !isBusy && !configuration.isReadOnly && !hasPendingRecovery
            && !isClosedForRecovery && (pendingCreation == nil || pendingCreation?.draft != nil)
            && hasUnsavedChanges
    }
    public var pendingSaveOperationID: UUID? {
        _ = hasUnacknowledgedSave
        return pendingSave?.changes.operationID
    }
    public var pendingCreationOperationID: UUID? {
        _ = hasUnacknowledgedCreation
        return pendingCreation?.request.operationID
    }
    /// Explicit host access for recovery; unknown outcomes retry these exact values.
    public var pendingCreateRequest: NotebookEditorCreateRequest? {
        _ = hasUnacknowledgedCreation
        return pendingCreation?.request
    }

    /// Opens selected text in the original editor without creating a saved document or revision.
    public func beginDraft(_ draft: NotebookEditorDraft,
                           discardingUnsavedChanges: Bool = false) throws {
        try prepareToOpen(discardingUnsavedChanges: discardingUnsavedChanges)
        guard !configuration.isReadOnly else { throw NotebookEditorError.readOnly }
        guard !draft.documentID.isEmpty, !draft.projectionID.isEmpty,
              draft.capabilities.subtracting(.textEditing).isEmpty else {
            throw NotebookEditorError.invalidDraft
        }
        if let pendingCreation, pendingCreation.request.operationID == draft.operationID {
            throw NotebookEditorError.invalidCreationRetry
        }
        installDraft(draft)
        onEvent?(.draftStarted(documentID: draft.documentID, projectionID: draft.projectionID,
                              operationID: draft.operationID))
    }

    /// A read-only capture is permitted while creation awaits. The host must retain later captures
    /// before disposing of the view; the SDK does not create another draft journal.
    public func capturePendingCreationRecovery() throws -> NotebookEditorPendingCreationRecovery {
        try requireActiveAuthority()
        guard let pending = pendingCreation, pending.uncertain, let reserved = pending.draft else {
            throw NotebookEditorError.unresolvedCreation
        }
        let latest = NotebookEditorDraft(documentID: reserved.documentID,
            projectionID: reserved.projectionID, operationID: pending.request.operationID,
            title: currentTitle, source: controller.text, syntax: reserved.syntax,
            opaqueContext: reserved.opaqueContext, capabilities: reserved.capabilities)
        return NotebookEditorPendingCreationRecovery(request: pending.request,
            latestDraft: latest, selection: controller.sourceSelection)
    }

    /// Restores host-persisted unknown creation without I/O. The next Save retries the ORIGINAL
    /// request; later local typing is never recaptured under that operation UUID.
    public func restorePendingCreation(_ recovery: NotebookEditorPendingCreationRecovery,
                                       discardingUnsavedChanges: Bool = false) throws {
        try prepareToOpen(discardingUnsavedChanges: discardingUnsavedChanges)
        let latest = recovery.latestDraft
        let request = recovery.request
        let range = recovery.selection
        let length = (latest.source as NSString).length
        guard let reservedID = request.reservedDocumentID, !reservedID.isEmpty,
              Self.exactText(reservedID, latest.documentID), !latest.projectionID.isEmpty,
              request.operationID == latest.operationID, request.syntax == latest.syntax,
              request.opaqueContext == latest.opaqueContext,
              latest.capabilities.subtracting(.textEditing).isEmpty,
              range.location != NSNotFound, range.location >= 0, range.length >= 0,
              range.location <= length, range.length <= length - range.location else {
            throw NotebookEditorError.invalidDraft
        }
        installDraft(latest)
        pendingCreation = PendingCreation(request: request, draft: latest, uncertain: true)
        hasUnacknowledgedCreation = true
        // Range was validated against the exact source before replacing any existing context.
        _ = controller.selectSourceRange(range)
        selectedRange = controller.sourceSelection
        applyConfiguration()
        onEvent?(.draftStarted(documentID: latest.documentID, projectionID: latest.projectionID,
                              operationID: request.operationID))
    }

    /// Keeps the current document and its draft if loading fails or is cancelled.
    public func open(documentID: String, discardingUnsavedChanges: Bool = false) async throws {
        try prepareToOpen(discardingUnsavedChanges: discardingUnsavedChanges)
        isBusy = true
        isLoadingDocument = true
        applyConfiguration()
        defer { isBusy = false; isLoadingDocument = false; applyConfiguration() }
        let loaded = try await storage.load(documentID: documentID)
        try Task.checkCancellation()
        guard Self.exactText(loaded.documentID, documentID), !loaded.projectionID.isEmpty, !loaded.revision.isEmpty else {
            throw NotebookEditorError.invalidStorageResponse
        }
        install(loaded)
    }

    /// Immediate creation remains available. A reserved identity uses the genuine draft lifecycle
    /// before dispatch, so an old visible document cannot become the new creation's recovery draft.
    /// Prefer beginDraft followed by the user's first explicit Save.
    public func create(_ request: NotebookEditorCreateRequest,
                       discardingUnsavedChanges: Bool = false) async throws {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard !configuration.isReadOnly else { throw NotebookEditorError.readOnly }
        let preservingUnknownOutcome = pendingCreation?.uncertain == true
        if let pendingCreation {
            guard Self.sameCreation(request, pendingCreation.request) else {
                throw NotebookEditorError.invalidCreationRetry
            }
            if pendingCreation.draft != nil {
                _ = try await saveDraft()
                return
            }
        } else {
            try prepareToOpen(discardingUnsavedChanges: discardingUnsavedChanges)
            if let reservedID = request.reservedDocumentID {
                guard !reservedID.isEmpty else { throw NotebookEditorError.invalidDraft }
                installDraft(NotebookEditorDraft(documentID: reservedID, operationID: request.operationID,
                    title: request.title, source: request.source, syntax: request.syntax,
                    opaqueContext: request.opaqueContext))
                _ = try await saveDraft(announceDraft: true)
                return
            }
            pendingCreation = PendingCreation(request: request, draft: nil, uncertain: true)
        }
        isBusy = true
        isLoadingDocument = true
        pendingCreation?.uncertain = true
        hasUnacknowledgedCreation = true
        applyConfiguration()
        defer { isBusy = false; isLoadingDocument = false; applyConfiguration() }
        do {
            let created = try await storage.create(request: request)
            // Durable success survives caller cancellation during the await.
            guard !created.documentID.isEmpty, !created.projectionID.isEmpty,
                  !created.revision.isEmpty, created.syntax == request.syntax else {
                throw NotebookEditorError.invalidStorageResponse
            }
            install(created)
        } catch {
            if error is NotebookEditorStorageError && !preservingUnknownOutcome {
                pendingCreation?.uncertain = false
                hasUnacknowledgedCreation = false
            }
            throw error
        }
    }

    /// Saves one captured edit. Typing can continue during the await; newer edits remain dirty.
    /// After an unknown error, calling again retries exactly the same operation before a later edit.
    @discardableResult
    public func save() async throws -> NotebookEditorDocument {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard !configuration.isReadOnly else { throw NotebookEditorError.readOnly }
        if draft != nil && (pendingCreation == nil || pendingCreation?.draft != nil) {
            return try await saveDraft()
        }
        guard pendingCreation == nil else { throw NotebookEditorError.unresolvedCreation }
        guard let baseline = document else { throw NotebookEditorError.noDocument }
        let preservingUnknownOutcome = pendingSave != nil
        if pendingSave == nil {
            let sourceChange = Self.exactText(controller.text, baseline.source) ? nil : controller.text
            let title = currentTitle
            let titleChange = Self.exactText(title, baseline.title) ? nil : title
            if sourceChange == nil && titleChange == nil { return baseline }
            if sourceChange != nil && !baseline.capabilities.contains(.editSource) { throw NotebookEditorError.readOnly }
            if titleChange != nil && !baseline.capabilities.contains(.editTitle) { throw NotebookEditorError.readOnly }
            draftTitle = title
            pendingSave = (NotebookEditorChanges(source: sourceChange, title: titleChange), baseline)
            hasUnacknowledgedSave = true
        }
        guard let request = pendingSave else { throw NotebookEditorError.unresolvedSave }
        isBusy = true
        defer { isBusy = false; applyConfiguration() }
        do {
            let saved = try await storage.save(changes: request.changes, basedOn: request.baseline)
            guard Self.exactText(saved.documentID, request.baseline.documentID),
                  Self.exactText(saved.projectionID, request.baseline.projectionID),
                  saved.syntax == request.baseline.syntax,
                  !saved.revision.isEmpty, !Self.exactText(saved.revision, request.baseline.revision),
                  Self.exactText(saved.source, request.changes.source ?? request.baseline.source),
                  Self.exactText(saved.title, request.changes.title ?? request.baseline.title) else {
                throw NotebookEditorError.invalidStorageResponse
            }
            let latestTitle = currentTitle
            document = saved
            pendingSave = nil
            hasUnacknowledgedSave = false
            // Do not reload: that would erase an edit/selection made while save was awaiting storage.
            draftTitle = latestTitle
            controller.updateAssetBaseURL(saved.assetBaseURL)
            editGeneration += 1
            onEvent?(.saved(documentID: saved.documentID, revision: saved.revision, hasFurtherEdits: hasUnsavedChanges))
            return saved
        } catch {
            // A first-attempt pre-dispatch refusal may release the operation. A retry refusal
            // cannot retract an earlier possible commit; keep its original UUID and baseline.
            if error is NotebookEditorStorageError && !preservingUnknownOutcome {
                pendingSave = nil
                hasUnacknowledgedSave = false
            }
            throw error
        }
    }

    private func saveDraft(announceDraft: Bool = false) async throws -> NotebookEditorDocument {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard !configuration.isReadOnly else { throw NotebookEditorError.readOnly }
        guard let draft else { throw NotebookEditorError.noDocument }
        let preservingUnknownOutcome = pendingCreation?.uncertain == true
        if pendingCreation == nil {
            let request = NotebookEditorCreateRequest(operationID: draft.operationID,
                title: currentTitle, source: controller.text, syntax: draft.syntax,
                opaqueContext: draft.opaqueContext, reservedDocumentID: draft.documentID)
            pendingCreation = PendingCreation(request: request, draft: draft, uncertain: true)
        }
        guard let pending = pendingCreation, pending.draft != nil else {
            throw NotebookEditorError.unresolvedCreation
        }
        isBusy = true
        pendingCreation?.uncertain = true
        hasUnacknowledgedCreation = true
        applyConfiguration()
        defer { isBusy = false; applyConfiguration() }
        if announceDraft {
            // A synchronous host callback cannot replace the admitted creation before dispatch.
            onEvent?(.draftStarted(documentID: draft.documentID, projectionID: draft.projectionID,
                                  operationID: draft.operationID))
        }
        do {
            let created = try await storage.create(request: pending.request)
            guard Self.exactText(created.documentID, draft.documentID),
                  !created.projectionID.isEmpty, !created.revision.isEmpty,
                  created.syntax == pending.request.syntax,
                  Self.exactText(created.source, pending.request.source),
                  Self.exactText(created.title, pending.request.title) else {
                throw NotebookEditorError.invalidStorageResponse
            }
            adoptCreatedBaseline(created)
            onEvent?(.documentChanged(documentID: created.documentID,
                projectionID: created.projectionID, revision: created.revision))
            onEvent?(.saved(documentID: created.documentID, revision: created.revision,
                           hasFurtherEdits: hasUnsavedChanges))
            return created
        } catch {
            // Keep the immutable request even on a definitive refusal. Correction requires an
            // explicit safe discard/new host reservation, never changed bytes under the same UUID.
            if error is NotebookEditorStorageError && !preservingUnknownOutcome {
                pendingCreation?.uncertain = false
                hasUnacknowledgedCreation = false
            }
            throw error
        }
    }

    private func adoptCreatedBaseline(_ created: NotebookEditorDocument) {
        let latestTitle = currentTitle
        document = created
        draft = nil
        pendingCreation = nil
        hasUnacknowledgedCreation = false
        draftTitle = latestTitle
        // Preserve the original controller, undo and any typing/selection made during creation.
        controller.updateAssetBaseURL(created.assetBaseURL)
        editGeneration += 1
        applyConfiguration()
    }

    /// A proven historical creation may have owned CURRENT content already changed by another
    /// writer. Its real projection may differ from the draft's presentation identity. The host
    /// validates original authored proof separately; source similarity alone is never proof.
    public func resolveCommittedCreation(operationID: UUID, currentDocument: NotebookEditorDocument,
                                         draftPolicy: NotebookEditorCommittedDraftPolicy = .keepLocalDraft) throws {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard let pending = pendingCreation, pending.uncertain, let reserved = pending.draft,
              pending.request.operationID == operationID,
              Self.exactText(currentDocument.documentID, reserved.documentID),
              !currentDocument.projectionID.isEmpty, !currentDocument.revision.isEmpty,
              currentDocument.syntax == pending.request.syntax else {
            throw NotebookEditorError.invalidCommittedResolution
        }
        switch draftPolicy {
        case .keepLocalDraft: adoptCreatedBaseline(currentDocument)
        case .adoptCurrent: install(currentDocument, notify: false)
        }
        onEvent?(.committedCreationResolved(documentID: currentDocument.documentID,
            projectionID: currentDocument.projectionID, operationID: operationID,
            revision: currentDocument.revision, draftPolicy: draftPolicy,
            hasFurtherEdits: hasUnsavedChanges))
    }

    /// Records authored commit proof when the original authority retired. A committed operation
    /// must NOT be reported as a no-write permissionDenied/notFound error. No CURRENT content is
    /// installed here, no revision is invented and no redispatch becomes permissible.
    public func markCommittedWithoutOwnership(operationID: UUID, documentID: String,
                                              projectionID: String, receipt: Data) throws {
        guard !isBusy else { throw NotebookEditorError.busy }
        guard !isClosedForRecovery else { throw NotebookEditorError.closedForRecovery }
        let proof = NotebookEditorCommittedWithoutOwnership(operationID: operationID,
            documentID: documentID, projectionID: projectionID, receipt: receipt)
        if let existing = committedWithoutOwnership {
            guard Self.sameRetiredCommit(existing, proof) else {
                throw NotebookEditorError.invalidCommittedResolution
            }
            return
        }
        guard !receipt.isEmpty else { throw NotebookEditorError.invalidCommittedResolution }
        let expected: (UUID, String, String)
        if let pendingSave, hasUnacknowledgedSave {
            expected = (pendingSave.changes.operationID, pendingSave.baseline.documentID,
                        pendingSave.baseline.projectionID)
        } else if let pending = pendingCreation, pending.uncertain, let reserved = pending.draft {
            expected = (pending.request.operationID, reserved.documentID, reserved.projectionID)
        } else {
            // Legacy creation without reservation has no stable editor scope for this handoff.
            throw NotebookEditorError.invalidCommittedResolution
        }
        guard expected.0 == operationID, Self.exactText(expected.1, documentID),
              Self.exactText(expected.2, projectionID) else {
            throw NotebookEditorError.invalidCommittedResolution
        }
        let latestTitle = currentTitle
        committedWithoutOwnership = proof
        document = nil
        draftTitle = latestTitle
        // Proven mutation, absent current ownership: keep original input for durable handoff.
        hasUnacknowledgedSave = false
        hasUnacknowledgedCreation = false
        controller.updateAssetBaseURL(nil)
        editGeneration += 1
        applyConfiguration()
        onEvent?(.ownershipRetired(documentID: documentID, projectionID: projectionID,
                                   operationID: operationID))
    }

    /// Transfers recovery durably through the host's original authority. Failure retains the same
    /// handoff UUID/payload. A valid host ACK closes this session terminally without delivering
    /// retired content, advancing a baseline, emitting saved or dispatching any mutation.
    @discardableResult
    public func handoffCommittedRecovery(to persistence: any NotebookEditorRecoveryPersistence) async throws -> NotebookEditorRecoveryAcknowledgement {
        guard !isBusy else { throw NotebookEditorError.busy }
        guard !isClosedForRecovery else { throw NotebookEditorError.closedForRecovery }
        guard let commit = committedWithoutOwnership else { throw NotebookEditorError.recoveryRequired }
        if pendingRecoveryHandoff == nil {
            let operation: NotebookEditorRecoveryOperation
            let syntax: NoteSyntax
            if let pendingSave {
                operation = .save(basedOn: pendingSave.baseline, changes: pendingSave.changes)
                syntax = pendingSave.baseline.syntax
            } else if let pending = pendingCreation, let reserved = pending.draft {
                operation = .create(draft: reserved, request: pending.request)
                syntax = reserved.syntax
            } else {
                throw NotebookEditorError.invalidRecoveryHandoff
            }
            pendingRecoveryHandoff = NotebookEditorRecoveryHandoff(handoffID: UUID(), commit: commit,
                operation: operation, localTitle: currentTitle, localSource: controller.text,
                syntax: syntax, selection: controller.sourceSelection)
            recoveryControllerTitle = controller.titleText
        }
        guard let handoff = pendingRecoveryHandoff, recoveryDraftMatches(handoff) else {
            throw NotebookEditorError.recoveryDraftChanged
        }
        isBusy = true
        applyConfiguration()
        defer { isBusy = false; applyConfiguration() }
        let acknowledgement = try await persistence.persistEditorRecovery(handoff)
        guard acknowledgement.handoffID == handoff.handoffID,
              acknowledgement.operationID == commit.operationID,
              !acknowledgement.durableReceipt.isEmpty else {
            throw NotebookEditorError.invalidRecoveryHandoff
        }
        // Detect programmatic changes too; disabling the text view alone is insufficient.
        guard recoveryDraftMatches(handoff) else { throw NotebookEditorError.recoveryDraftChanged }
        recoveryAcknowledgement = acknowledgement
        isClosedForRecovery = true
        pendingSave = nil
        pendingCreation = nil
        draft = nil
        hasUnacknowledgedSave = false
        hasUnacknowledgedCreation = false
        applyConfiguration()
        onEvent?(.recoveryHandedOff(documentID: commit.documentID, projectionID: commit.projectionID,
                                    operationID: commit.operationID, handoffID: handoff.handoffID))
        return acknowledgement
    }

    private func recoveryDraftMatches(_ handoff: NotebookEditorRecoveryHandoff) -> Bool {
        guard let recoveryControllerTitle, let commit = committedWithoutOwnership else { return false }
        return Self.sameRetiredCommit(commit, handoff.commit)
            && Self.exactText(controller.text, handoff.localSource)
            && Self.exactText(currentTitle, handoff.localTitle)
            && Self.exactText(controller.titleText, recoveryControllerTitle)
            && controller.sourceSelection == handoff.selection
    }

    private static func sameRetiredCommit(_ a: NotebookEditorCommittedWithoutOwnership,
                                          _ b: NotebookEditorCommittedWithoutOwnership) -> Bool {
        a.operationID == b.operationID && exactText(a.documentID, b.documentID)
            && exactText(a.projectionID, b.projectionID) && a.receipt == b.receipt
    }

    private static func sameCreation(_ a: NotebookEditorCreateRequest, _ b: NotebookEditorCreateRequest) -> Bool {
        let identityMatches: Bool
        switch (a.reservedDocumentID, b.reservedDocumentID) {
        case (nil, nil): identityMatches = true
        case let (a?, b?): identityMatches = exactText(a, b)
        default: identityMatches = false
        }
        return identityMatches && a.operationID == b.operationID && exactText(a.title, b.title)
            && exactText(a.source, b.source) && a.syntax == b.syntax && a.opaqueContext == b.opaqueContext
    }

    /// Resolves a known committed operation using the provider's authoritative CURRENT
    /// snapshot, after the host has verified the original authored receipt and presented
    /// its reconciliation choice. This method does not itself prove a native commit.
    ///
    /// Keeping the local draft is the default: source/title/selection remain in the native
    /// editor, become dirty against the supplied baseline when different, and are never
    /// automatically rebased or resubmitted. adoptCurrent explicitly discards that draft.
    /// The provider must also resolve this same operation in its own adapter before a
    /// later explicit save; never translate a committed action into a no-write conflict.
    public func resolveCommittedSave(operationID: UUID, currentDocument: NotebookEditorDocument,
                                     draftPolicy: NotebookEditorCommittedDraftPolicy = .keepLocalDraft) throws {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard let pendingSave, hasUnacknowledgedSave,
              pendingSave.changes.operationID == operationID,
              Self.exactText(currentDocument.documentID, pendingSave.baseline.documentID),
              Self.exactText(currentDocument.projectionID, pendingSave.baseline.projectionID),
              currentDocument.syntax == pendingSave.baseline.syntax,
              !currentDocument.revision.isEmpty else {
            throw NotebookEditorError.invalidCommittedResolution
        }
        let latestTitle = currentTitle
        self.pendingSave = nil
        hasUnacknowledgedSave = false
        switch draftPolicy {
        case .keepLocalDraft:
            document = currentDocument
            draftTitle = latestTitle
            controller.updateAssetBaseURL(currentDocument.assetBaseURL)
            editGeneration += 1
            applyConfiguration()
        case .adoptCurrent:
            install(currentDocument, notify: false)
        }
        onEvent?(.committedSaveResolved(documentID: currentDocument.documentID,
            projectionID: currentDocument.projectionID, operationID: operationID,
            revision: currentDocument.revision, draftPolicy: draftPolicy,
            hasFurtherEdits: hasUnsavedChanges))
    }

    /// Discards only uncommitted local edits. It never claims to cancel a remote write.
    public func cancelEditing() throws {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard pendingSave == nil else { throw NotebookEditorError.unresolvedSave }
        guard pendingCreation?.uncertain != true else { throw NotebookEditorError.unresolvedCreation }
        let refusedCreation = pendingCreation != nil
        pendingCreation = nil
        hasUnacknowledgedCreation = false
        if let draft {
            clearDraft()
            onEvent?(.cancelled(documentID: draft.documentID))
            return
        }
        guard let document else {
            if refusedCreation { return }
            throw NotebookEditorError.noDocument
        }
        install(document, notify: false)
        onEvent?(.cancelled(documentID: document.documentID))
    }

    public func perform(_ command: FormatCommand) {
        guard !applyingDocument, hasEditingContext, editingCapabilities.contains(.editSource),
              !controller.isReadOnly, !configuration.isReadOnly, !isLoadingDocument,
              !hasPendingRecovery, !isClosedForRecovery,
              configuration.supportedCommands.contains(command) else { return }
        controller.beginEditing(then: command)
    }

    /// UTF-16 source coordinates, matching TextKit and NSRange. Invalid input is rejected.
    public func select(_ range: NSRange) throws {
        try requireActiveAuthority()
        guard hasEditingContext else { throw NotebookEditorError.noDocument }
        guard controller.selectSourceRange(range) else { throw NotebookEditorError.invalidSelection }
    }

    /// An explicit host text edit uses the same undo, parsing and delegate path as native typing.
    public func replaceSelection(with text: String) throws {
        try requireActiveAuthority()
        guard hasEditingContext else { throw NotebookEditorError.noDocument }
        guard !controller.isReadOnly else { throw NotebookEditorError.readOnly }
        guard controller.replace(controller.sourceSelection, with: text) else { throw NotebookEditorError.invalidSelection }
    }

    /// The host/runtime remains the capability authority. This callback mounts only a reference
    /// belonging to this exact document projection and keeps its original instance identity.
    @discardableResult
    public func activateEmbeddedContent(_ reference: NotebookEditorEmbeddedContentReference) -> Bool {
        guard !hasPendingRecovery, !isClosedForRecovery,
              let document, Self.exactText(document.documentID, reference.documentID),
              Self.exactText(document.projectionID, reference.projectionID),
              !reference.instanceID.isEmpty else { return false }
        onEvent?(.embeddedContentRequested(reference))
        return true
    }

    /// Source and title are provider-owned exact text. Swift String equality folds
    /// canonically equivalent Unicode, which must not hide an edit or accept a
    /// normalized acknowledgement for different bytes.
    nonisolated static func exactText(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }

    private func requireActiveAuthority() throws {
        guard !applyingDocument else { throw NotebookEditorError.busy }
        guard !isClosedForRecovery else { throw NotebookEditorError.closedForRecovery }
        guard !hasPendingRecovery else { throw NotebookEditorError.recoveryRequired }
    }

    private func prepareToOpen(discardingUnsavedChanges: Bool) throws {
        try requireActiveAuthority()
        guard !isBusy else { throw NotebookEditorError.busy }
        guard pendingSave == nil else { throw NotebookEditorError.unresolvedSave }
        guard pendingCreation?.uncertain != true else { throw NotebookEditorError.unresolvedCreation }
        guard discardingUnsavedChanges || !hasUnsavedChanges else { throw NotebookEditorError.unsavedChanges }
    }

    private func installDraft(_ value: NotebookEditorDraft) {
        applyingDocument = true
        document = nil
        draft = value
        pendingCreation = nil
        hasUnacknowledgedCreation = false
        draftTitle = value.title
        controller.load(text: value.source, folder: nil, title: value.title, meta: "", syntax: value.syntax)
        selectedRange = controller.sourceSelection
        editGeneration += 1
        applyingDocument = false
        applyConfiguration()
    }

    private func clearDraft() {
        applyingDocument = true
        draft = nil
        document = nil
        draftTitle = ""
        controller.load(text: "", folder: nil, title: "", meta: "", syntax: .markdown)
        selectedRange = controller.sourceSelection
        editGeneration += 1
        applyingDocument = false
        applyConfiguration()
    }

    private func install(_ loaded: NotebookEditorDocument, notify: Bool = true) {
        applyingDocument = true
        document = loaded
        draft = nil
        pendingCreation = nil
        hasUnacknowledgedCreation = false
        draftTitle = loaded.title
        controller.load(text: loaded.source, folder: loaded.assetBaseURL, title: loaded.title, meta: "", syntax: loaded.syntax)
        selectedRange = controller.sourceSelection
        editGeneration += 1
        applyingDocument = false
        applyConfiguration()
        if notify { onEvent?(.documentChanged(documentID: loaded.documentID, projectionID: loaded.projectionID, revision: loaded.revision)) }
    }

    private func applyConfiguration() {
        let frozen = isLoadingDocument || hasPendingRecovery || isClosedForRecovery
            || (pendingCreation?.uncertain == true && pendingCreation?.draft == nil)
        controller.isReadOnly = configuration.isReadOnly || frozen || !hasEditingContext
            || !editingCapabilities.contains(.editSource)
        controller.allowsTitleEditing = !configuration.isReadOnly && !frozen
            && editingCapabilities.contains(.editTitle)
        controller.supportedCommands = configuration.supportedCommands
        #if os(iOS)
        // A restricted host supplies its selected native toolbar actions; the full app writing
        // bar includes other app-level commands and is only shown for the unrestricted command set.
        controller.textView.inputAccessoryView = !controller.isReadOnly && configuration.showsWritingBar
            && configuration.supportedCommands == Set(FormatCommand.allCases)
            ? controller.writingBar : nil
        if controller.textView.isFirstResponder { controller.textView.reloadInputViews() }
        #endif
    }

    public func editorTextDidChange(_ editor: EditorController) {
        guard !applyingDocument, permitsHostCallbacks, let identity = editingIdentity else { return }
        editGeneration += 1
        onEvent?(.edited(documentID: identity.documentID, projectionID: identity.projectionID))
    }
    public func editorTitleDidChange(_ editor: EditorController) {
        guard !applyingDocument, let identity = editingIdentity, controller.allowsTitleEditing,
              !configuration.isReadOnly else { return }
        draftTitle = editor.titleText
        editGeneration += 1
        onEvent?(.edited(documentID: identity.documentID, projectionID: identity.projectionID))
    }
    public func editorSelectionDidChange(_ editor: EditorController) {
        guard !applyingDocument else { return }
        let range = editor.sourceSelection
        guard range != selectedRange else { return }
        selectedRange = range
        if permitsHostCallbacks { onEvent?(.selectionChanged(range)) }
    }
    public func editor(_ editor: EditorController, commitTitle title: String) {
        guard !applyingDocument, let identity = editingIdentity, controller.allowsTitleEditing,
              !configuration.isReadOnly else { return }
        guard !Self.exactText(draftTitle, title) else { return }
        draftTitle = title
        editor.setTitle(title)
        editGeneration += 1
        onEvent?(.edited(documentID: identity.documentID, projectionID: identity.projectionID))
    }
    public func editor(_ editor: EditorController, open target: LinkTarget.Kind) {
        if permitsHostCallbacks { onEvent?(.openLink(target)) }
    }
    public func editor(_ editor: EditorController, quickLook url: URL) {
        if permitsHostCallbacks { onEvent?(.quickLook(url)) }
    }
    public func editor(_ editor: EditorController, suggestionsFor query: String) -> [LinkSuggestion] {
        permitsHostCallbacks ? (linkSuggestions?(query) ?? []) : []
    }
    public func editor(_ editor: EditorController, resolve target: String) -> URL? {
        permitsHostCallbacks ? resolveLink?(target) : nil
    }
    public func editor(_ editor: EditorController, linkTo url: URL) -> FileLink? {
        permitsHostCallbacks ? linkToFile?(url) : nil
    }
    public func editorNoteName(_ editor: EditorController) -> String { draftTitle }
    public func editorEditingDidChange(_ editor: EditorController) {
        if !applyingDocument && permitsHostCallbacks { onEvent?(.editingChanged(editor.isFocused || editor.isEditingTitle)) }
    }
    public func editorShowReminder(_ editor: EditorController) {
        if permitsHostCallbacks { onEvent?(.showReminder) }
    }
    public func editor(_ editor: EditorController, showTodoReminderOnLine line: Int, part: TodoPart) {
        if permitsHostCallbacks { onEvent?(.showTodoReminder(line: line, part: part)) }
    }
    public func editor(_ editor: EditorController, mayWriteIn folder: URL) -> Bool {
        guard !configuration.isReadOnly, !hasPendingRecovery, !isClosedForRecovery,
              document?.capabilities.contains([.editSource, .importAttachments]) == true,
              document?.assetBaseURL?.standardizedFileURL == folder.standardizedFileURL else { return false }
        return mayWriteAssets?(folder) == true
    }
    #if os(iOS)
    public func editor(_ editor: EditorController, askToWriteIn folder: URL) async -> Bool {
        self.editor(editor, mayWriteIn: folder)
    }
    #endif
}
