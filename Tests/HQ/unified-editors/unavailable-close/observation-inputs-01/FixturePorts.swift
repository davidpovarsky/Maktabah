import Foundation
import SwiftUI
import Observation

// Explicit boundaries only: no SDK editor, canonical store, SQLite, native window,
// CloudKit account, attachment engine or source-navigation engine is implemented here.
struct Annotation { let id: Int?; let note: String? }
struct AnnotationLocalEditorSnapshot {}
enum FixtureError: Error { case refused, notCurrent, openFailed }
@MainActor final class RetirementProbe {
    private(set) var retireCount = 0
    func retire() { retireCount += 1 }
}
@MainActor final class AnnotationLocalEditorLifetime {
    private(set) var retireCount = 0
    func retire() { retireCount += 1 }
}
@MainActor final class StudyWorkspaceNavigationAdapter {
    var source = StudyWorkspaceMappingSource(available: true)
    var scene = "reader-מקור"
    var projection: StudyWorkspaceMappingProjection
    let reader = RetirementProbe()
    var replacementReader: RetirementProbe?
    init() {
        let profile = UUID(), group = UUID(), tab = UUID()
        projection = .init(profileID: profile, groupID: group, profileIDs: [profile], groupIDs: [group],
            activeTabID: tab, targets: [tab: .init(backend: .otzaria, bookID: 107,
                workKey: "otzaria:107", readerOwner: nil)])
    }
    func mappingOwnershipObservation() -> StudyWorkspaceMappingObservation? {
        guard source.event.phase == .available, let epoch = source.event.epoch else { return nil }
        return .init(source: source, owner: ObjectIdentifier(self), scene: scene, epoch: epoch,
                     coverage: .liveNativeSetters, projection: projection)
    }
    func invalidate(_ kind: String) {
        let prior = projection
        source.beginChange([.selection])
        switch kind {
        case "profile":
            let profile = UUID()
            projection = .init(profileID: profile, groupID: prior.groupID, profileIDs: [profile],
                groupIDs: prior.groupIDs, activeTabID: prior.activeTabID, targets: prior.targets)
        case "scene": scene += "-replacement"
        case "reader":
            replacementReader = RetirementProbe()
            var targets = prior.targets
            if let tab = prior.activeTabID, let old = targets[tab] {
                targets[tab] = .init(backend: old.backend, bookID: old.bookID, workKey: old.workKey,
                                    readerOwner: ObjectIdentifier(replacementReader!))
            }
            projection = .init(profileID: prior.profileID, groupID: prior.groupID,
                profileIDs: prior.profileIDs, groupIDs: prior.groupIDs,
                activeTabID: prior.activeTabID, targets: targets)
        default: break
        }
        source.finishChange(available: true)
        if kind == "aba" {
            source.beginChange([.selection])
            projection = prior
            source.finishChange(available: true)
        }
        if kind == "retire" { source.retire() }
    }
}

@MainActor final class FixturePinkhaMount {
    var hasUnconfirmedSave = false
    var draft = Data([0x00, 0xff, 0x81, 0x5b, 0xd7, 0x90])
    private(set) var retireCount = 0

    var canRetrySave = true
    private(set) var saveCount = 0
    private var completion: CheckedContinuation<AnnotationLocalEditorOutcome, Error>?
    func save() async throws -> AnnotationLocalEditorOutcome {
        saveCount += 1; hasUnconfirmedSave = true
        let outcome = try await withCheckedThrowingContinuation { completion = $0 }
        hasUnconfirmedSave = false
        return outcome
    }
    func retrySave() async throws -> AnnotationLocalEditorOutcome { try await save() }
    func completeSuccess() {
        let pending = completion; completion = nil; pending?.resume(returning: .committed)
    }
    func completeFailure() {
        let pending = completion; completion = nil; pending?.resume(throwing: FixtureError.refused)
    }
    func retire() { retireCount += 1 }
}
@MainActor final class OtzariaMiniAppsCoordinator {
    static let shared = OtzariaMiniAppsCoordinator()
    private(set) var unregistered: [UUID] = []
    func unregisterOriginalEditor(id: UUID) { unregistered.append(id) }
}
@MainActor struct AnnotationOriginalEditorProductionView: View {
    let model: AnnotationOriginalEditorProductionPresentation
    var retainsModelWhenHidden: Bool
    var body: some View { EmptyView() }
}
@MainActor struct NotebookAnnotationEditorView: View {
    let model: NotebookAnnotationEditorPresentation
    var retainsModelWhenHidden: Bool
    var body: some View { EmptyView() }
}

struct NotebookEditorDraft { let body: Data }
enum NotebookEditorError: Error { case busy, unresolvedSave, unsavedChanges, invalidDraft }
enum NotebookAnnotationDeliveryError: Error { case committedWithoutOwnership }
@MainActor protocol NotebookAnnotationEditorStorage: AnyObject {
    var isCurrent: Bool { get }
    var editorDocumentID: String { get }
    var committedWithoutDelivery: UUID? { get }
    func requireCurrent() throws
    func retire()
}
@MainActor final class FixtureNotebookStorage: NotebookAnnotationEditorStorage {
    var isCurrent = true
    let editorDocumentID = UUID().uuidString
    var committedWithoutDelivery: UUID?
    let draft = NotebookEditorDraft(body: Data([0xff, 0x00, 0xd7, 0x90, 0xcc, 0x81]))
    private(set) var retireCount = 0
    func requireCurrent() throws { if !isCurrent { throw FixtureError.notCurrent } }
    func retire() { retireCount += 1; isCurrent = false }
}
@MainActor @Observable final class NotebookEditorSession {
    struct Configuration {
        var showsWritingBar: Bool
        var isReadOnly = false
    }
    var configuration: Configuration
    var mayWriteAssets: ((String) -> Bool)?
    var canSave = true
    var isBusy = false
    var hasUnacknowledgedSave = false
    var hasUnacknowledgedCreation = false
    var hasUnsavedChanges = true
    var bodyBytes = Data([0xff, 0x00, 0xd7, 0x90, 0xcc, 0x81])
    var throwOnCancel = false
    private(set) var openCount = 0
    private(set) var saveCount = 0
    private(set) var cancelCount = 0
    @ObservationIgnored private var completion: CheckedContinuation<UUID, Error>?
    init(storage: any NotebookAnnotationEditorStorage, configuration: Configuration) {
        self.configuration = configuration
    }
    func beginDraft(_ draft: NotebookEditorDraft) throws {
        bodyBytes = draft.body; hasUnsavedChanges = true
    }
    func open(documentID: String) async throws { openCount += 1 }
    func cancelEditing() throws {
        if throwOnCancel { throw FixtureError.refused }
        cancelCount += 1; hasUnsavedChanges = false
    }
    func save() async throws -> UUID {
        saveCount += 1; isBusy = true; hasUnacknowledgedSave = true
        let receipt = try await withCheckedThrowingContinuation { completion = $0 }
        isBusy = false; hasUnacknowledgedSave = false; hasUnsavedChanges = false
        return receipt
    }
    func completeActualFixtureReceipt() {
        let pending = completion; completion = nil; pending?.resume(returning: UUID())
    }
}

enum AnnotationLocalEditorOutcome { case committed, completedWithoutOwnership }
