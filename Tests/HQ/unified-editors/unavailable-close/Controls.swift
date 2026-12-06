import Foundation
import SwiftUI

@MainActor final class Check {
    var assertions = 0
    var failures: [String] = []
    func expect(_ value: Bool, _ message: String) {
        assertions += 1
        if !value { failures.append(message) }
    }
    func refuses(_ body: () throws -> Void, _ message: String) {
        do { try body(); expect(false, message) }
        catch { expect(true, message) }
    }
}
@MainActor final class Fixture {
    let kind: String
    let workspace = StudyWorkspaceNavigationAdapter()
    let presenter = AnnotationEditorScenePresenter()
    let request: AnnotationEditorViewRequest
    let presentation: AnnotationEditorHostedPresentation
    let pinkha: AnnotationOriginalEditorProductionPresentation?
    let notebook: NotebookAnnotationEditorPresentation?
    let storage: FixtureNotebookStorage?
    let originalBytes: Data

    init(_ kind: String, _ mode: AnnotationEditorPresentationMode = .sidebar) throws {
        self.kind = kind
        let annotation = Annotation(id: kind == "notebook-first" ? nil : 41,
                                    note: "בְּרֵאשִׁית אבג\u{05B0}")
        request = .init(annotation: annotation, workspace: workspace,
            owner: workspace.mappingOwnershipObservation(), inspected: .init(),
            isReady: true, mode: mode, validateSavedDraft: {})
        if kind == "pinkha" {
            let model = AnnotationOriginalEditorProductionPresentation()
            pinkha = model; notebook = nil; storage = nil
            originalBytes = model.mount!.draft
            presentation = try CapturedOriginalFactory.pinkha(model: model, request: request)
        } else {
            let store = FixtureNotebookStorage()
            let model = NotebookAnnotationEditorPresentation(annotation: annotation, storage: store,
                lifetime: AnnotationLocalEditorLifetime())
            pinkha = nil; notebook = model; storage = store
            originalBytes = store.draft.body
            if kind == "notebook-first" {
                presentation = try CapturedOriginalFactory.notebookFirst(model: model, storage: store, request: request)
            } else {
                presentation = try CapturedOriginalFactory.notebookSaved(model: model, request: request)
            }
        }
    }
    var retireCount: Int { pinkha?.mount?.retireCount ?? storage!.retireCount }
    var privateBytes: Data { pinkha?.mount?.draft ?? notebook!.session.bodyBytes }
    func admit() throws { try presenter.present(presentation) }
    func invalidate(_ kind: String = "profile") {
        workspace.invalidate(kind)
        storage?.isCurrent = false
    }
    func assertRetained(_ c: Check) {
        c.expect(!presentation.isClosed, "original presentation remains open")
        c.expect(presenter.presentation === presentation && !presenter.canPresent, "scene retains exact presentation")
        c.expect(AnnotationEditorWindowRegistry.shared.presentation(for: presentation.id) === presentation,
                 "registry retains exact identity")
        c.expect(retireCount == 0, "original model was not retired")
        c.expect(privateBytes == originalBytes, "opaque private draft bytes remain exact")
    }
    func assertReleased(_ c: Check) {
        c.expect(presentation.isClosed && !presentation.isVisible, "original presentation closed")
        c.expect(presenter.presentation == nil && presenter.canPresent, "scene can present a subsequent note")
        c.expect(AnnotationEditorWindowRegistry.shared.presentation(for: presentation.id) == nil,
                 "only closed original registry key released")
        c.expect(retireCount == 1, "captured original model retired exactly once")
    }
}
@MainActor
func drain(_ predicate: () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(2))
    while !predicate() && clock.now < deadline { await Task.yield() }
    return predicate()
}
@MainActor
func run(_ name: String, _ c: Check) async throws {
    let parts = name.split(separator: "|").map(String.init)
    let kind = parts[0], scenario = parts[1]
    let mode: AnnotationEditorPresentationMode = parts.count > 2 && parts[2] == "window" ? .window : .sidebar
    let f = try Fixture(kind, mode)
    if scenario == "not-admitted" {
        f.invalidate()
        c.expect(!f.presentation.mayDiscardUnavailableDraft, "unadmitted discard unavailable")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "unadmitted explicit close rejected")
        c.expect(!f.presentation.isClosed && f.retireCount == 0, "unadmitted model retained")
        c.expect(f.privateBytes == f.originalBytes, "unadmitted draft unchanged")
        f.presentation.abandonBeforePresentation()
        return
    }
    try f.admit()
    if let model = f.notebook, kind == "notebook-saved" {
        c.expect(await drain { model.fixtureOpeningFinished }, "original saved Notebook opening completed")
    }
    if scenario == "live-owner" {
        c.expect(f.presentation.mayRenderOriginalContent, "original live owner can render")
        c.expect(!f.presentation.mayDiscardUnavailableDraft, "unavailable close not offered for live owner")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "cannot bypass live original editor")
        f.assertRetained(c)
        return
    }
    if scenario == "active-save" && kind != "pinkha" {
        let model = f.notebook!
        model.save()
        c.expect(await drain { model.session.saveCount == 1 }, "original save operation admitted")
        f.invalidate()
        c.expect(!f.presentation.mayDiscardUnavailableDraft, "active original task refuses close")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "active original task retained")
        c.expect(model.session.hasUnacknowledgedSave && model.session.isBusy, "pending receipt not relabeled rollback")
        f.assertRetained(c)
        model.session.completeActualFixtureReceipt()
        c.expect(await drain { model.fixtureSaveFinished }, "original operation delivered and drained")
        c.expect(f.presentation.mayDiscardUnavailableDraft, "same presentation can close after exact operation drains")
        try f.presentation.discardUnavailableDraft()
        f.assertReleased(c)
        return
    }
    f.invalidate(scenario == "aba" ? "aba" : scenario == "scene" ? "scene" : scenario == "reader" ? "reader" : "profile")
    f.presentation.disappeared()
    f.presenter.isSidebarPresented = false
    c.expect(!f.presentation.mayRenderOriginalContent && !f.presentation.isOwnerCurrent,
             "invalid original content remains concealed")
    f.assertRetained(c)
    switch scenario {
    case "unacknowledged-save", "unacknowledged-creation", "unacknowledged-both", "busy", "host-save-task":
        let model = f.notebook!
        if scenario.contains("save") || scenario == "unacknowledged-both" {
            model.session.hasUnacknowledgedSave = true
        }
        if scenario.contains("creation") || scenario == "unacknowledged-both" {
            model.session.hasUnacknowledgedCreation = true
        }
        if scenario == "busy" { model.session.isBusy = true }
        c.expect(!f.presentation.mayDiscardUnavailableDraft, "original unresolved/busy policy refuses")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "explicit discard cannot bypass original refusal")
        f.assertRetained(c)
        c.expect(model.session.cancelCount == 0, "original private draft cancel not invoked while unresolved")
    case "active-save":
        f.pinkha!.stage = .saving
        c.expect(!f.presentation.mayDiscardUnavailableDraft, "Pinkha original saving stage refuses close")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "Pinkha admitted writer preserved")
        f.assertRetained(c)
    case "uncertain-warning":
        let model = f.pinkha!
        model.stage = .failed; model.mount!.hasUnconfirmedSave = true
        c.expect(f.presentation.hasUnconfirmedSave, "original uncertainty exposed for explicit warning")
        c.expect(f.presentation.mayDiscardUnavailableDraft, "Pinkha original warned-discard policy preserved")
        f.assertRetained(c)
        try f.presentation.discardUnavailableDraft()
        f.assertReleased(c)
        c.expect(model.mount!.hasUnconfirmedSave, "explicit discard never fabricates a save acknowledgement")
    case "throwing-close":
        let model = f.notebook!
        model.session.throwOnCancel = true
        c.expect(f.presentation.mayDiscardUnavailableDraft, "original canClose permits an attempted private discard")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "original cancel failure propagated")
        f.assertRetained(c)
        c.expect(model.session.hasUnsavedChanges, "failure retains original unsaved flag")
        model.session.throwOnCancel = false
        try f.presentation.discardUnavailableDraft()
        f.assertReleased(c)
        c.expect(model.session.cancelCount == 1, "explicit successful retry cancels original draft once")
    case "receipt-after-refusal":
        let model = f.notebook!
        model.session.hasUnacknowledgedSave = true
        f.storage!.committedWithoutDelivery = UUID()
        c.expect(f.presentation.hasUnconfirmedSave, "captured uncertain receipt exposed")
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "unresolved delivery cannot release owner")
        f.assertRetained(c)
        model.session.hasUnacknowledgedSave = false
        f.storage!.committedWithoutDelivery = nil
        c.expect(!f.presentation.hasUnconfirmedSave, "same captured model observes delivery resolution")
        try f.presentation.discardUnavailableDraft()
        f.assertReleased(c)
    case "stale-callback-new-note":
        let oldCallback = f.presentation.onOriginalClose
        try f.presentation.discardUnavailableDraft()
        f.assertReleased(c)
        let next = try Fixture(kind, mode)
        try f.presenter.present(next.presentation)
        if let model = next.notebook, kind == "notebook-saved" {
            c.expect(await drain { model.fixtureOpeningFinished }, "replacement original opening drained")
        }
        let nextDraft = next.privateBytes
        oldCallback?()
        f.presentation.originalEditorDidClose()
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "old repeated discard refused")
        c.expect(f.presenter.presentation === next.presentation && !f.presenter.canPresent, "old completion cannot clear new live note")
        c.expect(AnnotationEditorWindowRegistry.shared.presentation(for: next.presentation.id) === next.presentation,
                 "new registry key remains retained")
        c.expect(!next.presentation.isClosed && next.presentation.mayRenderOriginalContent, "replacement owner stays active")
        c.expect(next.retireCount == 0 && next.privateBytes == nextDraft, "new note model and rich draft never mutated")
    default:
        c.expect(f.presentation.mayDiscardUnavailableDraft, "hidden unavailable original can explicitly discard")
        // Reading the affordance or hiding never invokes destructive original close.
        f.assertRetained(c)
        try f.presentation.discardUnavailableDraft()
        f.assertReleased(c)
        c.refuses({ try f.presentation.discardUnavailableDraft() }, "second discard rejected")
        c.expect(f.retireCount == 1, "second action cannot retire twice")
    }
}
@main struct UnavailableOwnerControls {
    @MainActor static func main() async {
        let name = CommandLine.arguments[1]
        let c = Check()
        do { try await run(name, c) }
        catch { c.expect(false, "unexpected error: \(error)") }
        let value: [String: Any] = ["case": name, "status": c.failures.isEmpty ? "PASS" : "FAIL",
                                   "assertions": c.assertions, "failures": c.failures]
        let data = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(c.failures.isEmpty ? 0 : 1)
    }
}
