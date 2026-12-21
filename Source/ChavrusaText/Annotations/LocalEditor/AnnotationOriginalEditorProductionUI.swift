#if os(iOS) && canImport(AnytypeOriginalEditor)
import Foundation
import SwiftUI
import UIKit
import Observation
import AnytypeOriginalEditor
import HanlinMiniAppsBridge

/// Normal note editing can never replace an opaque rich body with its preview.
enum AnnotationOriginalEditorAvailability: Equatable {
    case checking, plain, rich, unavailable

    var allowsPlainEditing: Bool { self == .plain }
    var allowsExpansion: Bool { self == .plain || self == .rich }
}

/// Compare the mounted quick editor at the actual tap, including whitespace.
/// Static text from another window never grants ownership of this note.
struct AnnotationOriginalEditorEntryDraft {
    let text: String
    let nativeText: String?
    let nativeEditorIsMounted: Bool
    let selectedColorHex: String
    let isUnderline: Bool
    let tagsText: String
    var allowsPlainDraftTransfer = false

    func requireUnchanged(_ annotation: Annotation) throws {
        guard let id = annotation.id, id > 0,
              let recordID = annotation.ckRecordId, !recordID.isEmpty else {
            throw AnnotationOriginalEditorUIError.saveFirst
        }
        let originalColor = annotation.type == .underline
            && (annotation.colorHex.isEmpty || annotation.colorHex == "#000000")
            ? "#000000" : annotation.colorHex
        let originalText = annotation.note ?? ""
        guard nativeEditorIsMounted, let nativeText,
              text.utf8.elementsEqual(originalText.utf8),
              nativeText.utf8.elementsEqual(originalText.utf8),
              isUnderline == (annotation.type == .underline),
              selectedColorHex.utf8.elementsEqual(originalColor.utf8),
              tagsText.utf8.elementsEqual(annotation.tags.joined(separator: ", ").utf8) else {
            throw AnnotationOriginalEditorUIError.saveChangesFirst
        }
    }

    /// Transfer only a saved plain note's full current source. Style and tags
    /// remain owned by the quick editor and must still match the saved source.
    func captureSavedPlainText(_ annotation: Annotation) throws -> String {
        guard let id = annotation.id, id > 0,
              let recordID = annotation.ckRecordId, !recordID.isEmpty else {
            throw AnnotationOriginalEditorUIError.saveFirst
        }
        let originalColor = annotation.type == .underline
            && (annotation.colorHex.isEmpty || annotation.colorHex == "#000000")
            ? "#000000" : annotation.colorHex
        guard allowsPlainDraftTransfer, nativeEditorIsMounted, let nativeText,
              nativeText.utf8.elementsEqual(text.utf8),
              isUnderline == (annotation.type == .underline),
              selectedColorHex.utf8.elementsEqual(originalColor.utf8),
              tagsText.utf8.elementsEqual(annotation.tags.joined(separator: ", ").utf8) else {
            throw AnnotationOriginalEditorUIError.saveChangesFirst
        }
        return nativeText
    }
    /// Capture only this mounted quick editor. Reservation and persistence
    /// belong to the original first-Save owner, after the new editor is chosen.
    func captureFirstSave(_ annotation: Annotation) throws -> Annotation {
        guard annotation.id == nil, nativeEditorIsMounted, let nativeText,
              nativeText.utf8.elementsEqual(text.utf8) else {
            throw AnnotationOriginalEditorUIError.changed
        }
        var captured = annotation
        captured.note = nativeText
        captured.colorHex = isUnderline
            && (selectedColorHex.isEmpty || selectedColorHex == "#000000"
                || selectedColorHex.caseInsensitiveCompare(UIColor.label.hexString()) == .orderedSame)
            ? "#000000" : selectedColorHex
        captured.type = isUnderline ? .underline : .highlight
        // The same original quick-sheet tag projection; the original repository
        // still sanitizes these names in its one atomic first-Save transaction.
        captured.tags = tagsText.replacing("،", with: ",").split(separator: ",")
            .compactMap { let tag = String($0).trimmingCharacters(in: .whitespacesAndNewlines)
                return tag.isEmpty ? nil : tag }
        return captured
    }

}

#if !MAKTABAH_EXTENSION
/// Locks only the captured ORIGINAL UITextView while its full draft is handed
/// to another original editor. No global active-view lookup grants authority.
@MainActor @Observable
final class AnnotationOriginalEditorPlainDraftControl {
    private(set) var isLocked = false
    @ObservationIgnored private weak var textView: UITextView?
    @ObservationIgnored private var viewID: UUID?
    @ObservationIgnored private var mountGeneration: UInt64 = 0
    @ObservationIgnored private var editGeneration: UInt64 = 0
    @ObservationIgnored private var lockID: UUID?

    func attach(_ view: UITextView, id: UUID) {
        guard textView !== view || viewID != id else { return }
        mountGeneration &+= 1
        textView = view
        viewID = id
    }

    func sourceWillChange() { editGeneration &+= 1 }
    func sourceDidDisappear() { mountGeneration &+= 1 }

    func makeAccess(captureOriginalText: @escaping @MainActor () throws -> String) throws
        -> AnnotationEditorPlainDraftAccess {
        guard !isLocked, lockID == nil, let view = textView, let id = viewID,
              let window = view.window else { throw AnnotationEditorSwitchError.unavailable }
        _ = try captureOriginalText()
        let mount = mountGeneration
        let operation = UUID()
        var priorEditable: Bool?
        var priorInteraction: Bool?
        return AnnotationEditorPlainDraftAccess(capture: { [weak self, weak view, weak window] in
            guard let self, let view, let window, self.textView === view, self.viewID == id,
                  self.mountGeneration == mount, view.window === window,
                  self.lockID == nil || self.lockID == operation else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            let source = try captureOriginalText()
            guard Data((view.text ?? "").utf8) == Data(source.utf8) else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            return .init(bytes: Data(source.utf8), selection: view.selectedRange,
                         editGeneration: self.editGeneration)
        }, setEditingEnabled: { [weak self, weak view, weak window] enabled in
            guard let self else { return }
            if enabled {
                guard self.lockID == operation else { return }
                self.lockID = nil
                self.isLocked = false
                // The lock token may be released after a remount, but only
                // its captured window owner may restore these native flags.
                if let view, let window, self.textView === view, self.viewID == id,
                   self.mountGeneration == mount, view.window === window {
                    if let priorEditable { view.isEditable = priorEditable }
                    if let priorInteraction { view.isUserInteractionEnabled = priorInteraction }
                }
            } else {
                guard self.lockID == nil, !self.isLocked, let view, let window,
                      self.textView === view, self.viewID == id,
                      self.mountGeneration == mount, view.window === window,
                      (try? captureOriginalText()) != nil else { return }
                priorEditable = view.isEditable
                priorInteraction = view.isUserInteractionEnabled
                self.lockID = operation
                self.isLocked = true
                // Drain this window's pending native input before checkpointing.
                window.endEditing(true)
                guard self.lockID == operation, self.textView === view, self.viewID == id,
                      self.mountGeneration == mount, view.window === window else { return }
                view.isEditable = false
                view.isUserInteractionEnabled = false
            }
        }, ownsInputLock: { [weak self] in
            self?.lockID == operation && self?.isLocked == true
        })
    }
}
#endif

private enum AnnotationOriginalEditorUIError: LocalizedError {
    case saveFirst, saveChangesFirst, unavailable, changed, closed
    var errorDescription: String? {
        switch self {
        case .saveFirst:
            String(localized: "Save this note before opening the expanded editor.", table: "OriginalAnnotationEditor")
        case .saveChangesFirst:
            String(localized: "Save your text, style and tag changes first.", table: "OriginalAnnotationEditor")
        case .unavailable:
            String(localized: "The expanded editor is unavailable for this note.", table: "OriginalAnnotationEditor")
        case .changed:
            String(localized: "This note changed. Close this sheet and open the note again.", table: "OriginalAnnotationEditor")
        case .closed:
            String(localized: "The editor has closed.", table: "OriginalAnnotationEditor")
        }
    }
}

@MainActor
struct AnnotationOriginalEditorModal: Identifiable {
    let id = UUID()
    let content: AnyView

    init<Content: View>(@ViewBuilder content: () -> Content) {
        self.content = AnyView(content())
    }
}

@MainActor
struct AnnotationOriginalEditorProductionEntry: View {
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.scenePhase) private var scenePhase
    let annotation: Annotation
    let draft: @MainActor () -> AnnotationOriginalEditorEntryDraft
    @Binding var availability: AnnotationOriginalEditorAvailability
    let present: @MainActor (AnnotationOriginalEditorModal) -> Void
    var showsOpenButton: Bool = true
    #if !MAKTABAH_EXTENSION
    var plainDraftControl: AnnotationOriginalEditorPlainDraftControl? = nil
    var admitPlainDraft: (@MainActor (AnnotationOriginalEditorModal) throws -> Void)? = nil
    #endif

    @State private var inspected: AnnotationLocalEditorSnapshot?
    @State private var inspection: AnnotationLocalEditorSession?
    @State private var inspectionGeneration: UInt64 = 0
    @State private var entryMessage: String?
    @State private var linkedState: AnnotationLocalEditorLinkedState?
    @State private var childPresented = false
    @State private var automaticAttempt: UUID?

    static var qualificationOwnsEntry: Bool {
        #if DEBUG && targetEnvironment(simulator)
        AnnotationOriginalEditorQualificationEntry.isRequested
        #else
        false
        #endif
    }


    #if !MAKTABAH_EXTENSION
    private var savedPlainDraftInput: AnnotationEditorSavedPlainDraftInput? {
        guard availability == .plain, !childPresented, let snapshot = inspected,
              let local = inspection, local.isCurrent, snapshot.sessionID == local.id,
              let plainDraftControl else { return nil }
        let generation = inspectionGeneration
        let validate: @MainActor () throws -> Void = {
            guard inspectionGeneration == generation, inspection === local, local.isCurrent,
                  inspected?.sessionID == snapshot.sessionID,
                  availability == .plain, !childPresented else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            _ = try draft().captureSavedPlainText(annotation)
        }
        return .init(localSessionID: local.id, validate: validate, makeAccess: {
            try validate()
            return try plainDraftControl.makeAccess(captureOriginalText: {
                try validate()
                return try draft().captureSavedPlainText(annotation)
            })
        })
    }
    #endif

    private var entryError: String? {
        do {
            try draft().requireUnchanged(annotation)
            guard workspace != nil, availability.allowsExpansion, let inspected else {
                throw AnnotationOriginalEditorUIError.unavailable
            }
            #if canImport(NotebookKit) && !MAKTABAH_EXTENSION
            if NotebookAnnotationProjection.documentType(in: inspected) != nil {
                return String(localized: "This note uses Notebook source. Use Notebook to edit it.",
                              table: "UnifiedAnnotationEditors")
            }
            #endif
            _ = try AnnotationOriginalEditorMount.nativeBody(in: inspected)
            return nil
        } catch { return error.localizedDescription }
    }

    private var cloudReviewError: String? {
        do {
            try draft().requireUnchanged(annotation)
            guard workspace != nil else { throw AnnotationOriginalEditorUIError.unavailable }
            return nil
        } catch { return error.localizedDescription }
    }

    var body: some View {
        if !Self.qualificationOwnsEntry {
            #if !MAKTABAH_EXTENSION
            if !showsOpenButton {
                AnnotationEditorChoiceRow(annotation: annotation, inspected: inspected,
                    isReady: availability.allowsExpansion && !childPresented,
                    allowsOriginalPlain: annotation.id == nil || availability.allowsPlainEditing,
                    validateSavedDraft: { try draft().requireUnchanged(annotation) },
                    captureFirstSaveDraft: { try draft().captureFirstSave(annotation) },
                    savedPlainDraft: savedPlainDraftInput,
                    present: { content in presentOwned(.init { content }) },
                    admitSavedPlainDraft: { try admitOwnedPlainDraft($0) })
            }
            #endif
            ThemeSection {
                if showsOpenButton {
                    Button {
                        do {
                            try draft().requireUnchanged(annotation)
                            guard let workspace, let inspected, availability.allowsExpansion else {
                                throw AnnotationOriginalEditorUIError.unavailable
                            }
                            presentOwned(.init {
                                AnnotationOriginalEditorProductionView(model: .init(annotation: annotation,
                                    inspected: inspected, workspace: workspace))
                            })
                        } catch { entryMessage = error.localizedDescription }
                    } label: {
                        Label {
                            Text("Open expanded editor", tableName: "OriginalAnnotationEditor")
                        } icon: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                        }
                    }
                    .accessibilityIdentifier("annotation-expanded-editor-open")
                    .disabled(entryError != nil)
                }

                if annotation.id != nil {
                    Button {
                        do {
                            try draft().requireUnchanged(annotation)
                            guard !childPresented, let workspace else { throw AnnotationOriginalEditorUIError.unavailable }
                            let owner = try AnnotationCloudConflictReviewOwner(annotation: annotation,
                                store: .shared, workspace: workspace)
                            presentOwned(.init {
                                AnnotationCloudConflictReviewView(load: { try await owner.load() },
                                    resolve: { snapshot, choice in try await owner.resolve(snapshot, choice: choice) })
                                    .onDisappear { owner.retire() }
                            })
                        } catch { entryMessage = error.localizedDescription }
                    } label: {
                        Label {
                            Text("Review iCloud note conflicts", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "exclamationmark.icloud") }
                    }
                    .accessibilityIdentifier("annotation-cloud-conflict-review-open")
                    .disabled(cloudReviewError != nil || childPresented)
                }

                if availability == .rich {
                    Button {
                        do {
                            try draft().requireUnchanged(annotation)
                            guard let workspace, let inspected, availability == .rich else {
                                throw AnnotationOriginalEditorUIError.unavailable
                            }
                            presentOwned(.init {
                                AnnotationOriginalEditorShareView(model: .init(annotation: annotation,
                                    inspected: inspected, workspace: workspace))
                            })
                        } catch { entryMessage = error.localizedDescription }
                    } label: {
                        Label {
                            Text("Share saved note with Anytype", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "square.and.arrow.up") }
                    }
                    .accessibilityIdentifier("annotation-anytype-share-open")
                    .disabled(entryError != nil)

                    Button {
                        do {
                            try draft().requireUnchanged(annotation)
                            guard let workspace, let inspected, availability == .rich else {
                                throw AnnotationOriginalEditorUIError.unavailable
                            }
                            presentOwned(.init {
                                AnnotationOriginalEditorReceiveView(model: .init(annotation: annotation,
                                    inspected: inspected, workspace: workspace, operationKind: .update))
                            })
                        } catch { entryMessage = error.localizedDescription }
                    } label: {
                        Label {
                            Text("Update saved note in Anytype", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
                    }
                    .accessibilityIdentifier("annotation-anytype-update-open")
                    .disabled(entryError != nil)

                    Button {
                        do {
                            try draft().requireUnchanged(annotation)
                            guard let workspace, let inspected, availability == .rich else {
                                throw AnnotationOriginalEditorUIError.unavailable
                            }
                            presentOwned(.init {
                                AnnotationOriginalEditorReceiveView(model: .init(annotation: annotation,
                                    inspected: inspected, workspace: workspace))
                            })
                        } catch { entryMessage = error.localizedDescription }
                    } label: {
                        Label {
                            Text("Receive saved changes from Anytype", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "square.and.arrow.down") }
                    }
                    .accessibilityIdentifier("annotation-anytype-receive-open")
                    .disabled(entryError != nil)

                    if linkedState?.links.isEmpty == false {
                        Button { openLinkedSync() } label: {
                            Label {
                                Text("Synchronize linked note", tableName: "OriginalAnnotationEditor")
                            } icon: { Image(systemName: "arrow.triangle.2.circlepath.circle") }
                        }
                        .accessibilityIdentifier("annotation-anytype-linked-sync-open")
                        .disabled(entryError != nil || childPresented)
                    }

                    Button {
                        do {
                            try draft().requireUnchanged(annotation)
                            guard let workspace, let inspected, availability == .rich else {
                                throw AnnotationOriginalEditorUIError.unavailable
                            }
                            presentOwned(.init {
                                AnnotationOriginalEditorLifecycleView(model: .init(annotation: annotation,
                                    inspected: inspected, workspace: workspace))
                            })
                        } catch { entryMessage = error.localizedDescription }
                    } label: {
                        Label {
                            Text("Manage the Anytype copy", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "archivebox") }
                    }
                    .accessibilityIdentifier("annotation-anytype-manage-open")
                    .disabled(entryError != nil)
                }

                if availability == .checking {
                    ProgressView {
                        Text("Checking the saved note…", tableName: "OriginalAnnotationEditor")
                    }
                } else if availability == .rich {
                    Text("This note has rich formatting. Use the expanded editor to preserve it.",
                         tableName: "OriginalAnnotationEditor")
                        .font(.footnote)
                }
                // The modern chooser can transfer an unsaved draft to Notebook.
                // Keep the legacy save-first hint only for its original route;
                // a real inspection/action error still remains visible here.
                if let message = entryMessage
                    ?? (annotation.id != nil || showsOpenButton ? entryError : nil) {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("annotation-expanded-editor-entry-status")
                }
            }
            .task { await inspectSavedNote(automaticallyResume: true) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && !childPresented {
                    automaticAttempt = nil
                    Task { await inspectSavedNote(automaticallyResume: true) }
                }
            }
            .onDisappear {
                inspectionGeneration &+= 1
                inspection?.retire()
                inspection = nil
            }

        }
    }

    #if !MAKTABAH_EXTENSION
    private func admitOwnedPlainDraft(_ content: AnyView) throws {
        guard !childPresented, let input = savedPlainDraftInput, let admitPlainDraft else {
            throw AnnotationEditorSwitchError.unavailable
        }
        try input.validate()
        let modal = AnnotationOriginalEditorModal {
            content.onDisappear {
                childPresented = false
                Task { await inspectSavedNote() }
            }
        }
        // Only this route requires an explicit acknowledgement that the
        // original quick sheet retained the exact prepared native presentation.
        try admitPlainDraft(modal)
        childPresented = true
    }
    #endif

    private func presentOwned(_ modal: AnnotationOriginalEditorModal) {
        childPresented = true
        present(.init {
            modal.content.onDisappear {
                childPresented = false
                Task { await inspectSavedNote() }
            }
        })
    }

    private func openLinkedSync() {
        do {
            try draft().requireUnchanged(annotation)
            guard !childPresented, let workspace, let inspected, availability == .rich,
                  linkedState?.links.isEmpty == false else { throw AnnotationOriginalEditorUIError.unavailable }
            automaticAttempt = inspected.version?.mutationID
            presentOwned(.init {
                AnnotationOriginalEditorReceiveView(model: .init(annotation: annotation,
                    inspected: inspected, workspace: workspace, operationKind: .synchronize))
            })
        } catch { entryMessage = error.localizedDescription }
    }

    private func inspectSavedNote(automaticallyResume: Bool = false) async {
        inspectionGeneration &+= 1
        let generation = inspectionGeneration
        inspection?.retire()
        inspection = nil
        inspected = nil
        entryMessage = nil
        linkedState = nil
        guard let id = annotation.id, id > 0,
              let recordID = annotation.ckRecordId, !recordID.isEmpty else {
            availability = .plain
            return
        }
        availability = .checking
        do {
            guard let uuid = try AnnotationStore.shared.resolveAnnotationExchangeIdentity(annotation: annotation) else {
                availability = .plain
                return
            }
            var formats = try AnnotationOriginalEditorMount.supportedFormats
            #if canImport(NotebookKit) && !MAKTABAH_EXTENSION
            formats.formUnion(try NotebookAnnotationProjection.supportedFormats)
            #endif
            let local = try AnnotationStore.shared.makeLocalAnnotationEditor(
                annotation: annotation, supportedFormats: formats
            )
            inspection = local
            var retainsSuccessfulInspection = false
            defer { if !retainsSuccessfulInspection { local.retire() } }
            let snapshot = try await local.read()
            try Task.checkCancellation()
            guard inspectionGeneration == generation, inspection === local else { return }
            guard snapshot.annotation.id == annotation.id,
                  snapshot.annotationUUID == uuid,
                  snapshot.annotation.ckRecordId.map({ Array($0.utf8) }) == annotation.ckRecordId.map({ Array($0.utf8) }),
                  snapshot.annotation.bkId == annotation.bkId,
                  snapshot.annotation.contentId == annotation.contentId,
                  snapshot.annotation.backendLocator == annotation.backendLocator,
                  snapshot.annotation.context.utf8.elementsEqual(annotation.context.utf8),
                  (snapshot.annotation.note ?? "").utf8.elementsEqual((annotation.note ?? "").utf8),
                  snapshot.annotation.colorHex.utf8.elementsEqual(annotation.colorHex.utf8),
                  snapshot.annotation.type == annotation.type,
                  snapshot.annotation.tags.map({ Array($0.utf8) }) == annotation.tags.map({ Array($0.utf8) }) else {
                throw AnnotationOriginalEditorUIError.changed
            }
            let hasOriginalNativeBody: Bool
            let hasRichBody: Bool
            #if canImport(NotebookKit) && !MAKTABAH_EXTENSION
            if NotebookAnnotationProjection.documentType(in: snapshot) != nil {
                _ = try NotebookAnnotationProjection.source(in: snapshot)
                hasOriginalNativeBody = false
                hasRichBody = true
            } else {
                hasOriginalNativeBody = try AnnotationOriginalEditorMount.nativeBody(in: snapshot) != nil
                hasRichBody = hasOriginalNativeBody
            }
            #else
            hasOriginalNativeBody = try AnnotationOriginalEditorMount.nativeBody(in: snapshot) != nil
            hasRichBody = hasOriginalNativeBody
            #endif
            let observedLinkedState = try await local.linkedState(snapshot: snapshot)
            try Task.checkCancellation()
            // Foreground and child-dismissal refreshes can supersede this read.
            // Publish only a complete observation from the latest visible owner.
            guard inspectionGeneration == generation, inspection === local else { return }
            retainsSuccessfulInspection = true
            inspected = snapshot
            linkedState = observedLinkedState
            availability = hasRichBody ? .rich : .plain
            // Resume only this unchanged, visible annotation in its original
            // scene/profile. A different editor/account owner is never stolen.
            if automaticallyResume && scenePhase == .active && !childPresented,
               hasOriginalNativeBody, availability == .rich, linkedState?.links.isEmpty == false,
               automaticAttempt != snapshot.version?.mutationID,
               linkedState?.unresolvedReconciliationLinks.isEmpty == true,
               !(linkedState?.deliveries.contains(where: {
                   $0.state == .dispatchMayHaveOccurred || $0.state == .needsReview ||
                       ($0.state == .pending && $0.notBefore > Int64(Date().timeIntervalSince1970))
               }) ?? true) {
                openLinkedSync()
            }
        } catch {
            // Retirement of a superseded inspection is expected. It must not
            // replace the newer observation with an unavailable/error state.
            guard inspectionGeneration == generation, !Task.isCancelled else { return }
            availability = .unavailable
            entryMessage = String(localized: "The saved note could not be checked. Close and reopen it before editing.",
                                  table: "OriginalAnnotationEditor")
        }
    }
}

/// The visible review owns one original profile connection, scene mapping and
/// OS-resolved CloudKit account. A displayed CAS token is never reconstructed
/// from its receipt ID. Plain legacy notes do not need a rich-body head or an
/// Anytype account to review a saved CloudKit conflict.
@MainActor
private final class AnnotationCloudConflictReviewOwner {
    typealias Snapshot = AnnotationCloudEnvelopeStore.ReviewSnapshot
    private let annotation: Annotation
    private let store: AnnotationStore
    private let connection: AnnotationLocalEditorConnection
    private let workspace: StudyWorkspaceNavigationAdapter
    private let mapping: StudyWorkspaceMappingObservation
    private let lifetime = AnnotationLocalEditorLifetime()
    private var mappingSubscription: StudyWorkspaceMappingSubscription?
    private var cloud: AnnotationCloudImportOwner?
    private var acceptedDeletion = false

    init(annotation: Annotation, store: AnnotationStore, workspace: StudyWorkspaceNavigationAdapter) throws {
        guard let id = annotation.id, id > 0, let record = annotation.ckRecordId, !record.isEmpty,
              let mapping = workspace.mappingOwnershipObservation(), mapping.coverage == .liveNativeSetters,
              mapping.source.event.phase == .available, mapping.source.event.epoch == mapping.epoch else {
            throw AnnotationOriginalEditorUIError.unavailable
        }
        self.annotation = annotation; self.store = store; self.workspace = workspace; self.mapping = mapping
        connection = try store.repository.captureLocalEditorConnection()
        mappingSubscription = mapping.source.subscribeInvalidation(owner: self) { owner, _ in owner.retire() }
        try requireCurrent()
    }

    private func requireCurrent() throws {
        try Task.checkCancellation(); try lifetime.requireCurrent(); try connection.lifetime.requireCurrent()
        guard let current = workspace.mappingOwnershipObservation(), current.coverage == .liveNativeSetters,
              current.source === mapping.source, current.owner == mapping.owner,
              current.scene.utf8.elementsEqual(mapping.scene.utf8), current.epoch == mapping.epoch,
              current.projection == mapping.projection, current.source.event.phase == .available,
              current.source.event.epoch == mapping.epoch else { throw AnnotationOriginalEditorUIError.changed }
        // Outside every held DB/account lock. This rejects a new profile; it
        // never replaces the captured connection with whichever one is current.
        let actual = try store.repository.captureLocalEditorConnection()
        guard actual.database === connection.database, actual.lifetime === connection.lifetime,
              actual.databaseURL == connection.databaseURL else { throw AnnotationOriginalEditorUIError.changed }
    }

    private func accountOwner() async throws -> AnnotationCloudImportOwner {
        try requireCurrent()
        if let cloud {
            try await cloud.validate()
            try requireCurrent()
            return cloud
        }
        let captured = try await AnnotationCloudImportOwner.capture(repository: store.repository,
            zone: CloudKitCoreManager.shared.zoneId)
        try requireCurrent()
        guard captured.store.connection.database === connection.database,
              captured.store.connection.lifetime === connection.lifetime,
              captured.store.connection.databaseURL == connection.databaseURL else {
            throw AnnotationOriginalEditorUIError.changed
        }
        cloud = captured
        return captured
    }

    func load() async throws -> [AnnotationCloudConflictReviewItem<Snapshot>] {
        let captured = try await accountOwner()
        if acceptedDeletion { return [] }
        let rows = try captured.store.reviewSnapshots(annotationID: annotation.id,
            expectedRecordID: annotation.ckRecordId,
            destination: captured.destination, account: captured.client.account.lifetime)
        return rows.map { snapshot in
            let kind: AnnotationCloudConflictKind
            switch snapshot.kind {
            case .rich: kind = .rich
            case .plain: kind = .plain
            case .deletion: kind = .deletion
            case .unsupported: kind = .unsupported
            }
            return .init(id: snapshot.id, snapshot: snapshot, kind: kind,
                currentPreview: snapshot.currentPreview, incomingPreview: snapshot.incomingPreview,
                canKeepLocal: snapshot.canKeepLocal, canAcceptIncoming: snapshot.canAcceptIncoming)
        }
    }

    func resolve(_ snapshot: Snapshot, choice: AnnotationCloudConflictChoice) async throws {
        guard let captured = cloud else { throw AnnotationOriginalEditorUIError.changed }
        try requireCurrent()
        try await captured.validate()
        try requireCurrent()
        // No await separates this final original scene/profile check from the
        // synchronous original SQLite/account CAS and its atomic receipt.
        let resolved = try captured.store.resolve(snapshot,
            choice: choice == .keepLocal ? .keepLocal : .acceptIncoming,
            account: captured.client.account.lifetime, repository: store.repository)
        acceptedDeletion = choice == .acceptIncoming && snapshot.kind == .deletion
        // These are post-commit publication effects, never rollback claims.
        // A later refresh failure cannot turn the saved choice into a retry.
        store.clearAllCaches()
        if let resolved {
            store.events.send(.updated(resolved))
            if choice == .keepLocal {
                CloudKitSyncManager.shared.upload(annotations: [resolved], trackPending: false)
            }
        } else if let id = annotation.id {
            store.events.send(.deleted(id: id, annotation: annotation))
        }
    }

    func retire() {
        lifetime.retire()
        cloud?.client.account.lifetime.retire()
    }
}

@MainActor @Observable
final class AnnotationOriginalEditorProductionPresentation: Identifiable {
    enum Stage { case opening, editing, saving, saved, failed, closed }

    let id = UUID()
    private(set) var annotation: Annotation
    private var inspected: AnnotationLocalEditorSnapshot?
    private let workspace: StudyWorkspaceNavigationAdapter
    private let requireOriginalOwner: @MainActor () throws -> Void
    private let presentationLifetime = AnnotationLocalEditorLifetime()
    private var local: AnnotationLocalEditorSession?
    private var source: AnnotationOriginalEditorSourceObservation?
    private var operation: Task<Void, Never>?
    private var retainedOpening: Task<Void, Never>?
    private var started = false
    private var closed = false
    private(set) var mount: AnnotationOriginalEditorMount?
    private(set) var stage: Stage = .opening
    @ObservationIgnored var onReady: (() -> Void)?
    @ObservationIgnored var onOpenFailure: ((Error) -> Void)?
    var isConfirmingMiniAppsLaunch = false
    @ObservationIgnored private var pendingMiniAppsContext: AnytypeOriginalEditorMiniAppsContext?

    init(annotation: Annotation, inspected: AnnotationLocalEditorSnapshot?,
         workspace: StudyWorkspaceNavigationAdapter,
         requireOriginalOwner: @escaping @MainActor () throws -> Void = {}) {
        self.annotation = annotation
        self.inspected = inspected
        self.workspace = workspace
        self.requireOriginalOwner = requireOriginalOwner
    }

    var canSave: Bool { stage == .editing && !closed }
    var canClose: Bool { stage != .saving && !closed }
    var hasUnconfirmedSave: Bool { mount?.hasUnconfirmedSave == true }
    var canRetrySave: Bool { stage == .failed && !closed && mount?.canRetrySave == true }
    var requiresDiscardConfirmation: Bool {
        !closed && (stage == .editing || hasUnconfirmedSave)
    }

    #if !MAKTABAH_EXTENSION
    /// Presentation preference only, bound to this live original source owner.
    /// It cannot save, close, retire or move the current private draft.
    func editorPreferenceScope() throws -> AnnotationEditorPreferenceScope {
        guard canSave, let source else { throw AnnotationEditorSwitchError.unavailable }
        try source.requireCurrent()
        return try .init(profileID: source.profileID, documentID: source.annotationUUID.uuidString)
    }
    #endif

    func beginRetainedOpening() {
        guard retainedOpening == nil, !started, !closed else { return }
        retainedOpening = Task { [self] in
            await begin()
            retainedOpening = nil
        }
    }

    func begin() async {
        guard !started, !closed else { return }
        started = true
        do {
            try await open(expected: inspected)
            let ready = onReady
            onReady = nil
            ready?()
        } catch {
            mount?.retire()
            source?.retire()
            local?.retire()
            if !closed { stage = .failed }
            let failed = onOpenFailure
            onOpenFailure = nil
            failed?(error)
        }
    }

    private func open(expected: AnnotationLocalEditorSnapshot?) async throws {
        // Opening can run after the chooser has yielded the main actor.
        // Recheck its captured mapping before observing the active source.
        try requireOriginalOwner()
        mount?.retire()
        source?.retire()
        local?.retire()
        let observation = try AnnotationOriginalEditorSourceObservation(
            annotation: annotation, store: AnnotationStore.shared, workspace: workspace,
            presentationLifetime: presentationLifetime
        )
        source = observation
        let local = try AnnotationStore.shared.makeLocalAnnotationEditor(
            annotation: annotation, supportedFormats: AnnotationOriginalEditorMount.supportedFormats
        )
        self.local = local
        try observation.bindLocal(local)
        let snapshot = try await local.read()
        try observation.requireCurrent()
        if let expected {
            guard snapshot.annotationUUID == expected.annotationUUID,
                  snapshot.annotation.id == expected.annotation.id,
                  snapshot.databaseURL.absoluteString.utf8.elementsEqual(expected.databaseURL.absoluteString.utf8),
                  snapshot.source == expected.source,
                  snapshot.revision == expected.revision,
                  snapshot.version == expected.version else {
                throw AnnotationOriginalEditorUIError.changed
            }
        }
        let opened = try await AnnotationOriginalEditorMount.openLocalAnnotation(
            local: local, snapshot: snapshot, source: observation,
            appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier
        )
        guard !closed, !Task.isCancelled else {
            opened.retire()
            throw AnnotationOriginalEditorUIError.closed
        }
        mount = opened
        annotation = snapshot.annotation
        inspected = snapshot
        try opened.setMiniAppsAction { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let context): self.requestMiniApps(context: context)
            case .failure(let error):
                OtzariaMiniAppsCoordinator.shared.show(error: error, sourceView: self.mount?.viewController.view)
            }
        }
        OtzariaMiniAppsCoordinator.shared.registerOriginalEditor(self)
        stage = .editing
    }

    func save() { startSave(retrying: false) }

    func retrySave() { startSave(retrying: true) }

    private func startSave(retrying: Bool) {
        guard operation == nil, let mount, retrying ? canRetrySave : canSave else { return }
        stage = .saving
        operation = Task { [self] in
            defer { operation = nil }
            do {
                let outcome: AnnotationLocalEditorOutcome
                if retrying { outcome = try await mount.retrySave() }
                else { outcome = try await mount.save() }
                switch outcome {
                case .committed, .completedWithoutOwnership:
                    if !closed { stage = .saved }
                }
            } catch {
                if !closed { stage = .failed }
            }
        }
    }


    /// Opening a chooser does not authorize saving or syncing a private draft.
    func requestMiniApps(context: AnytypeOriginalEditorMiniAppsContext? = nil) {
        guard canSave, operation == nil, !isConfirmingMiniAppsLaunch else { return }
        pendingMiniAppsContext = context
        isConfirmingMiniAppsLaunch = true
    }

    func cancelMiniAppsLaunch() {
        isConfirmingMiniAppsLaunch = false
        pendingMiniAppsContext = nil
    }

    func confirmMiniAppsLaunch() {
        let context = pendingMiniAppsContext
        pendingMiniAppsContext = nil
        isConfirmingMiniAppsLaunch = false
        launchMiniApps(context: context)
    }

    private func launchMiniApps(context supplied: AnytypeOriginalEditorMiniAppsContext? = nil) {
        guard canSave, operation == nil, let mount else { return }
        stage = .saving
        operation = Task { [self] in
            defer { operation = nil }
            do {
                let context: AnytypeOriginalEditorMiniAppsContext
                if let supplied { context = supplied }
                else { context = try await mount.miniAppsContext() }
                let launch = try await mount.prepareMiniAppsLaunch(context: context)
                switch launch.outcome {
                case .committed(let saved):
                    annotation = saved.snapshot.annotation
                    try await open(expected: saved.snapshot)
                    guard let reopened = self.mount else { throw AnnotationOriginalEditorUIError.closed }
                    let restored = try await reopened.restoreMiniAppsContext(launch.context)
                    let files = try await reopened.miniAppsFiles(context: restored)
                    // Use the archive's durable witness for the external request.
                    // The restored context owns this mount and its file reads;
                    // its private object IDs can change after a cold import.
                    OtzariaMiniAppsCoordinator.shared.showOriginalEditor(annotation: annotation,
                        context: launch.context, liveContext: restored, files: files,
                        editorID: id, sourceView: reopened.viewController.view)
                case .completedWithoutOwnership:
                    if !closed { stage = .saved }
                }
            } catch {
                let resumed = await self.mount?.resumeMiniAppsEditingAfterConflict() ?? false
                if !closed { stage = resumed ? .editing : .failed }
                OtzariaMiniAppsCoordinator.shared.show(error: error, sourceView: self.mount?.viewController.view)
            }
        }
    }

    func applyMiniApps(_ result: MiniAppResult, context: AnytypeOriginalEditorMiniAppsContext, text: String,
                      attachments: [AnytypeOriginalEditorMiniAppsAttachment]) async throws
        -> AnnotationLocalEditorOutcome {
        guard canSave, operation == nil, let mount else { throw AnnotationLocalEditorError.busy }
        stage = .saving
        do {
            let restored = try await mount.restoreMiniAppsContext(context)
            let outcome = try await mount.applyMiniApps(result, context: restored,
                text: text, attachments: attachments)
            switch outcome {
            case .committed(let saved):
                annotation = saved.snapshot.annotation
                do { try await open(expected: saved.snapshot) }
                catch { if !closed { stage = .failed } }
            case .completedWithoutOwnership:
                if !closed { stage = .saved }
            }
            // Do not hide an actual commit if the presentation cannot reopen.
            return outcome
        } catch {
            let resumed = await mount.resumeMiniAppsEditingAfterConflict()
            if !closed { stage = resumed ? .editing : .failed }
            throw error
        }
    }

    @discardableResult
    func close(discardingChanges: Bool = false) -> Bool {
        guard canClose, !requiresDiscardConfirmation || discardingChanges else { return false }
        retire()
        return true
    }

    func retire() {
        guard !closed else { return }
        closed = true
        cancelMiniAppsLaunch()
        OtzariaMiniAppsCoordinator.shared.unregisterOriginalEditor(id: id)
        presentationLifetime.retire()
        retainedOpening?.cancel()
        operation?.cancel()
        mount?.retire()
        source?.retire()
        local?.retire()
        stage = .closed
    }

    isolated deinit {
        OtzariaMiniAppsCoordinator.shared.unregisterOriginalEditor(id: id)
        presentationLifetime.retire()
        retainedOpening?.cancel()
        operation?.cancel()
        mount?.retire()
        source?.retire()
        local?.retire()
    }
}

@MainActor
struct AnnotationOriginalEditorProductionView: View {
    @Environment(\.dismiss) private var dismiss
    #if !MAKTABAH_EXTENSION
    @Environment(\.annotationRetainedEditorClose) private var closeRetainedPresentation
    #endif
    let model: AnnotationOriginalEditorProductionPresentation
    var retainsModelWhenHidden = false
    @State private var showDiscardConfirmation = false

    var body: some View {
        NavigationStack {
            Group {
                switch model.stage {
                case .opening:
                    ProgressView {
                        Text("Opening the saved note…", tableName: "OriginalAnnotationEditor")
                    }
                case .editing, .saving:
                    if let mount = model.mount {
                        AnnotationOriginalEditorProductionController(controller: mount.viewController)
                            .id(ObjectIdentifier(mount.viewController))
                            .accessibilityIdentifier("annotation-expanded-editor-host")
                            .accessibilityElement(children: .contain)
                            .disabled(model.stage == .saving)
                    }
                case .saved:
                    ContentUnavailableView {
                        Label {
                            Text("Note saved", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "checkmark.circle") }
                    } description: {
                        Text("The full note has been saved. You can close the editor.",
                             tableName: "OriginalAnnotationEditor")
                    }
                case .failed:
                    ContentUnavailableView {
                        Label {
                            Text("The editor could not finish", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "exclamationmark.triangle") }
                    } description: {
                        if model.canRetrySave {
                            Text("The save could not be confirmed. Your captured changes remain available while this editor stays open.",
                                 tableName: "OriginalAnnotationEditor")
                        } else if model.hasUnconfirmedSave {
                            Text("This editor can no longer save this draft. Saving has not been confirmed.",
                                 tableName: "OriginalAnnotationEditor")
                        } else {
                            Text("Close the editor and reopen the note to check the saved version.",
                                 tableName: "OriginalAnnotationEditor")
                        }
                    } actions: {
                        if model.canRetrySave {
                            Button { model.retrySave() } label: {
                                Text("Retry Save", tableName: "OriginalAnnotationEditor")
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("annotation-expanded-editor-retry-save")
                        }
                    }
                case .closed:
                    EmptyView()
                }
            }
            .navigationTitle(Text("Expanded note", tableName: "OriginalAnnotationEditor"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                DisclosureGroup {
                    Text(model.annotation.context)
                        .font(.callout)
                        .lineLimit(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("The formatted note is stored on this device.",
                         tableName: "OriginalAnnotationEditor")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } label: {
                    Label(model.annotation.resolvedBookTitle, systemImage: "book.closed")
                        .font(.subheadline)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .toolbar {
                #if !MAKTABAH_EXTENSION
                ToolbarItem(placement: .topBarTrailing) {
                    AnnotationEditorNextOpeningMenu(isEnabled: model.canSave,
                        scope: { try model.editorPreferenceScope() })
                }
                #endif
                ToolbarItem(placement: .bottomBar) {
                    Button { model.requestMiniApps() } label: {
                        Label(MaayanotName.addOns.text, systemImage: "square.grid.2x2")
                    }
                    .disabled(!model.canSave)
                    .accessibilityIdentifier("annotation-expanded-editor-miniapps")
                    .confirmationDialog(
                        Text("Save before opening \(MaayanotName.addOns.text)?", tableName: "OriginalAnnotationEditor"),
                        isPresented: Binding(
                            get: { model.isConfirmingMiniAppsLaunch },
                            set: { model.isConfirmingMiniAppsLaunch = $0 }
                        ), titleVisibility: .visible
                    ) {
                        Button { model.confirmMiniAppsLaunch() } label: {
                            Text("Save and open \(MaayanotName.addOns.text)", tableName: "OriginalAnnotationEditor")
                        }
                        .accessibilityIdentifier("annotation-miniapps-save-confirm")
                        Button(role: .cancel) { model.cancelMiniAppsLaunch() } label: {
                            Text("Continue editing", tableName: "OriginalAnnotationEditor")
                        }
                        .accessibilityIdentifier("annotation-miniapps-save-cancel")
                    } message: {
                        Text("\(MaayanotName.addOns.text) use the saved note. Save your current changes to continue.",
                             tableName: "OriginalAnnotationEditor")
                    }

                }
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if model.requiresDiscardConfirmation { showDiscardConfirmation = true }
                        else { closeOriginalEditor() }
                    } label: {
                        Text("Close", tableName: "OriginalAnnotationEditor")
                    }
                    .disabled(!model.canClose)
                    .accessibilityIdentifier("annotation-expanded-editor-close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.stage == .saving {
                        ProgressView()
                            .accessibilityLabel(Text("Saving note…", tableName: "OriginalAnnotationEditor"))
                    } else if model.canSave {
                        Button { model.save() } label: {
                            Text("Save", tableName: "OriginalAnnotationEditor")
                        }
                        .accessibilityIdentifier("annotation-expanded-editor-save")
                    }
                }
            }
            .confirmationDialog(
                Text("Discard this draft?", tableName: "OriginalAnnotationEditor"),
                isPresented: $showDiscardConfirmation, titleVisibility: .visible
            ) {
                Button(role: .destructive) { closeOriginalEditor(discardingChanges: true) } label: {
                    Text("Discard draft", tableName: "OriginalAnnotationEditor")
                }
                Button(role: .cancel) {} label: {
                    if model.hasUnconfirmedSave {
                        Text("Keep draft open", tableName: "OriginalAnnotationEditor")
                    } else {
                        Text("Continue editing", tableName: "OriginalAnnotationEditor")
                    }
                }
            } message: {
                if model.hasUnconfirmedSave {
                    Text("Saving has not been confirmed. Closing discards this draft; an earlier save may already have updated the saved note.",
                         tableName: "OriginalAnnotationEditor")
                } else {
                    Text("The saved note will stay unchanged.", tableName: "OriginalAnnotationEditor")
                }
            }
        }
        .interactiveDismissDisabled(model.requiresDiscardConfirmation || !model.canClose)
        .task {
            if !retainsModelWhenHidden { await model.begin() }
        }
        .onDisappear {
            if !retainsModelWhenHidden { model.retire() }
        }
    }

    private func closeOriginalEditor(discardingChanges: Bool = false) {
        guard model.close(discardingChanges: discardingChanges) else { return }
        #if !MAKTABAH_EXTENSION
        if let closeRetainedPresentation { closeRetainedPresentation(); return }
        #endif
        dismiss()
    }
}

/// The source is frozen before authentication. Neither a changed row nor a
/// newly selected profile may be silently adopted after the account UI returns.
@MainActor @Observable
private final class AnnotationOriginalEditorSharePresentation: Identifiable {
    enum Stage { case opening, authenticating, confirmation, sending, copied, failed, closing, closeFailed, closed }
    let id = UUID()
    let annotation: Annotation
    private let inspected: AnnotationLocalEditorSnapshot
    private let workspace: StudyWorkspaceNavigationAdapter
    private let lifetime = AnnotationLocalEditorLifetime()
    private var local: AnnotationLocalEditorSession?
    private var observation: AnnotationOriginalEditorSourceObservation?
    private var snapshot: AnnotationLocalEditorSnapshot?
    private var presentation: AnytypeOriginalEditorAccountSession.Presentation?
    private var account: AnytypeOriginalEditorAccountSession?
    private var attempt: AnnotationOriginalEditorImportAttempt?
    private var startupTask: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    // Retirement is monotonic; late history never reopens the presentation.
    private var closeRequested = false
    private var closeTask: Task<Void, Never>?
    private var began = false
    private(set) var stage = Stage.opening
    private(set) var receiptURL: URL?
    private(set) var localStopNeedsRetry = false
    var controller: UIViewController? { presentation?.viewController }
    var spaceID: String? { account?.identity.spaceID }
    var canClose: Bool { !closeRequested && stage != .sending && stage != .closing && stage != .closed }

    init(annotation: Annotation, inspected: AnnotationLocalEditorSnapshot,
         workspace: StudyWorkspaceNavigationAdapter) {
        self.annotation = annotation
        self.inspected = inspected
        self.workspace = workspace
    }

    func begin() async {
        guard !began, !closeRequested, !Task.isCancelled else { return }
        began = true
        let startup = Task { [self] in await beginOwned() }
        startupTask = startup
        // The SwiftUI caller can disappear while the original detached I/O
        // continues. Close retains and joins the actual admitted worker.
        await withTaskCancellationHandler {
            await startup.value
        } onCancel: { startup.cancel() }
        startupTask = nil
    }

    private func requireOpen() throws {
        guard !closeRequested else { throw AnnotationLocalEditorError.retired }
        try Task.checkCancellation()
    }

    private func advance(to next: Stage) {
        guard !closeRequested else { return }
        stage = next
    }

    private func beginOwned() async {
        do {
            try requireOpen()
            let observation = try AnnotationOriginalEditorSourceObservation(
                annotation: annotation, store: AnnotationStore.shared,
                workspace: workspace, presentationLifetime: lifetime)
            self.observation = observation
            let local = try AnnotationStore.shared.makeLocalAnnotationEditor(
                annotation: annotation, supportedFormats: AnnotationOriginalEditorMount.supportedFormats)
            self.local = local
            try observation.bindLocal(local)
            let snapshot = try await local.read()
            try observation.requireCurrent()
            guard snapshot.annotationUUID == inspected.annotationUUID,
                  snapshot.source == inspected.source, snapshot.revision == inspected.revision,
                  snapshot.version == inspected.version,
                  snapshot.databaseURL == inspected.databaseURL,
                  try AnnotationOriginalEditorMount.nativeBody(in: snapshot) != nil else {
                throw AnnotationOriginalEditorUIError.changed
            }
            try requireOpen()
            self.snapshot = snapshot
            try await AnnotationOriginalEditorReplayCoordinator.shared.prepareForOriginalEditor()
            try observation.requireCurrent(); try requireOpen()
            localStopNeedsRetry = true
            try await AnytypeOriginalEditorModule.suspendLocalAnnotationRuntime(
                appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier)
            localStopNeedsRetry = false
            try observation.requireCurrent()
            try requireOpen()
            presentation = try AnytypeOriginalEditorAccountSession.makePresentation(
                appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier,
                onReady: { [weak self] session in self?.selected(session) },
                onFailure: { [weak self] _ in self?.authenticationFailed() })
            advance(to: .authenticating)
        } catch {
            if stage != .closing && stage != .closed { advance(to: .failed) }
        }
    }

    func retryLocalStop() {
        guard !closeRequested, stage == .failed, localStopNeedsRetry, presentation == nil,
              operation == nil, let observation else { return }
        advance(to: .opening)
        operation = Task { [self] in
            defer { operation = nil }
            do {
                try await AnytypeOriginalEditorModule.retrySuspendLocalAnnotationRuntime(
                    appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier)
                localStopNeedsRetry = false
                try observation.requireCurrent()
                try requireOpen()
                presentation = try AnytypeOriginalEditorAccountSession.makePresentation(
                    appGroup: ITorahSharedContainer.chavrusaTextAppGroupIdentifier,
                    onReady: { [weak self] session in self?.selected(session) },
                    onFailure: { [weak self] _ in self?.authenticationFailed() })
                advance(to: .authenticating)
            } catch {
                if stage != .closing && stage != .closed { advance(to: .failed) }
            }
        }
    }

    private func selected(_ session: AnytypeOriginalEditorAccountSession) {
        guard !closeRequested, stage == .authenticating else { return }
        do {
            try observation?.requireCurrent()
            guard lifetime.isCurrent, observation != nil else { throw AnnotationOriginalEditorUIError.closed }
            try session.validateCurrent()
            account = session
            advance(to: .confirmation)
        } catch { advance(to: .failed) }
    }

    private func authenticationFailed() {
        guard stage != .closing, stage != .closed, stage != .closeFailed else { return }
        advance(to: .failed)
    }

    func sendSavedNote() {
        guard !closeRequested, stage == .confirmation, operation == nil,
              let local, let snapshot, let observation, let account else { return }
        advance(to: .sending)
        operation = Task { [self] in
            defer { operation = nil }
            do {
                try observation.requireCurrent()
                try account.validateCurrent()
                let prepared = try await AnnotationOriginalEditorImportAttempt.prepare(
                    local: local, snapshot: snapshot, observation: observation, account: account)
                switch prepared {
                case .recordedWithoutOwnership:
                    throw AnnotationOriginalEditorUIError.changed
                case .prepared(let attempt):
                    self.attempt = attempt
                    try requireOpen()
                    let invocation = try await attempt.invoke()
                    switch invocation {
                    case .recordedWithoutOwnership:
                        throw AnnotationOriginalEditorUIError.changed
                    case .nativeAwaitReturned:
                        // The returned await is NOT success. Only its independent
                        // genuine readback and completed durable write earn this UI.
                        receiptURL = try await attempt.history.durableNativeReceipt()
                        advance(to: .copied)
                    }
                }
            } catch { advance(to: .failed) }
        }
    }

    func close(retrying: Bool = false) {
        guard canClose || (retrying && stage == .closeFailed) else { return }
        guard closeTask == nil else { return }
        closeRequested = true
        // Neither admitted worker awaits closeTask, so this cannot join itself.
        let startup = startupTask
        let pending = operation
        startup?.cancel(); pending?.cancel()
        lifetime.retire()
        observation?.retire()
        local?.retire()
        attempt?.requestCancellation()
        attempt?.retire()
        stage = .closing
        closeTask = Task { [self] in
            defer { closeTask = nil }
            do {
                if let startup { await startup.value }
                if let pending { await pending.value }
                // A cancelled invoke waiter can precede the original callback.
                // Keep its account until actual drain and durable writing finish.
                if let attempt, let actual = try await attempt.drainAdmittedOutcome(retrying: retrying) {
                    receiptURL = actual
                }
                if let presentation {
                    if retrying { try await presentation.retryClose() }
                    else { try await presentation.close() }
                }
                account = nil
                presentation = nil
                stage = .closed
            } catch { stage = .closeFailed }
        }
    }

    func removed() {
        guard !closeRequested else { return }
        // Covers scene/window removal independently of the close button. The
        // original one-use import keeps its late drained history and never retries.
        if stage == .sending { advance(to: .failed) }
        close()
    }

    isolated deinit {
        lifetime.retire()
        observation?.retire()
        local?.retire()
        attempt?.retire()
    }
}

@MainActor
private struct AnnotationOriginalEditorShareView: View {
    @Environment(\.dismiss) private var dismiss
    let model: AnnotationOriginalEditorSharePresentation

    var body: some View {
        NavigationStack {
            Group {
                switch model.stage {
                case .opening, .sending, .closing:
                    ProgressView {
                        Text("Finishing the original Anytype operation…", tableName: "OriginalAnnotationEditor")
                    }
                case .authenticating:
                    if let controller = model.controller {
                        AnnotationOriginalEditorProductionController(controller: controller)
                            .accessibilityIdentifier("annotation-anytype-original-account")
                    }
                case .confirmation:
                    VStack(spacing: 20) {
                        Text("Send this saved note?", tableName: "OriginalAnnotationEditor").font(.title2)
                        Text("Only the saved rich note will be copied to the selected Anytype space.",
                             tableName: "OriginalAnnotationEditor")
                        if let spaceID = model.spaceID {
                            Text(spaceID).font(.caption).textSelection(.enabled)
                                .accessibilityIdentifier("annotation-anytype-selected-space")
                        }
                        Button { model.sendSavedNote() } label: {
                            Text("Send saved note", tableName: "OriginalAnnotationEditor")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("annotation-anytype-share-confirm")
                    }.padding()
                case .copied:
                    ContentUnavailableView {
                        Label {
                            Text("Copy verified in Anytype", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "checkmark.circle") }
                    } description: {
                        Text("Anytype read back the complete note and its object mapping. Delivery to another device has not yet been verified.",
                             tableName: "OriginalAnnotationEditor")
                    }
                    .accessibilityIdentifier("annotation-anytype-native-copy-verified")
                case .failed:
                    ContentUnavailableView {
                        Label {
                            Text("Sharing could not finish", tableName: "OriginalAnnotationEditor")
                        } icon: { Image(systemName: "exclamationmark.triangle") }
                    } description: {
                        Text("Close this screen and check Anytype before trying again. A started transfer may already have created a copy; it will not be sent twice automatically.",
                             tableName: "OriginalAnnotationEditor")
                    } actions: {
                        if model.localStopNeedsRetry {
                            Button { model.retryLocalStop() } label: {
                                Text("Retry closing the local editor", tableName: "OriginalAnnotationEditor")
                            }
                            .accessibilityIdentifier("annotation-anytype-retry-local-stop")
                        }
                    }
                case .closeFailed:
                    VStack(spacing: 20) {
                        Text("Anytype has not finished closing. Retry the original close operation before switching accounts.",
                             tableName: "OriginalAnnotationEditor")
                        Button { model.close(retrying: true) } label: {
                            Text("Retry close", tableName: "OriginalAnnotationEditor")
                        }
                        .accessibilityIdentifier("annotation-anytype-retry-close")
                    }.padding()
                case .closed:
                    EmptyView()
                }
            }
            .navigationTitle(Text("Share with Anytype", tableName: "OriginalAnnotationEditor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { model.close() } label: {
                        Text("Close", tableName: "OriginalAnnotationEditor")
                    }
                    .disabled(!model.canClose || model.stage == .closeFailed)
                    .accessibilityIdentifier("annotation-anytype-share-close")
                }
            }
        }
        .task { await model.begin() }
        .onChange(of: model.stage) { _, stage in if stage == .closed { dismiss() } }
        .onDisappear { model.removed() }
    }
}

/// The complete supplied controller belongs to the original native SDK.
@MainActor
struct AnnotationOriginalEditorProductionController: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
#endif
