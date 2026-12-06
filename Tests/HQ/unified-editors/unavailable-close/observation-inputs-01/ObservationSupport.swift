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
