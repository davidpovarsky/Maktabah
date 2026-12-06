import Foundation
import Observation
@MainActor @Observable
final class AnnotationOriginalEditorProductionPresentation {
    let id = UUID()
    var closed = false
    var stage: Stage = .editing
    var mount: FixturePinkhaMount? = FixturePinkhaMount()
    let presentationLifetime = AnnotationLocalEditorLifetime()
    var retainedOpening: Task<Void, Never>?
    var operation: Task<Void, Never>?
    var source: RetirementProbe? = RetirementProbe()
    var local: RetirementProbe? = RetirementProbe()
    private(set) var openingCount = 0
    private(set) var miniAppsCancelCount = 0
    func beginRetainedOpening() { openingCount += 1 }
    func cancelMiniAppsLaunch() { miniAppsCancelCount += 1 }
enum Stage { case opening, editing, saving, saved, failed, closed }
var canClose: Bool { stage != .saving && !closed }
var hasUnconfirmedSave: Bool { mount?.hasUnconfirmedSave == true }
var requiresDiscardConfirmation: Bool {
        !closed && (stage == .editing || hasUnconfirmedSave)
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
var canSave: Bool { stage == .editing && !closed }
var canRetrySave: Bool { stage == .failed && !closed && mount?.canRetrySave == true }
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
}
