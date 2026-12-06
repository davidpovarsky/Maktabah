// Explicit UI / SDK presentation boundaries only. No editor or store implementation.
import Foundation

struct AnyView { let token: String }
struct Annotation { var id: Int64?; var ckRecordId: String? = nil; var note: String? = nil }
struct AnnotationLocalEditorSnapshot {}
enum MappingCoverage { case liveNativeSetters, unavailable }
enum MappingPhase { case available, unavailable }
struct MappingEvent { var phase: MappingPhase; var epoch: UInt64 }
@MainActor final class MappingSource {
    var event = MappingEvent(phase: .available, epoch: 1)
}
struct MappingProjection: Equatable { let profileID: UUID }
@MainActor struct StudyWorkspaceMappingObservation {
    var coverage: MappingCoverage
    var source: MappingSource
    var owner: UUID
    var scene: String
    var epoch: UInt64
    var projection: MappingProjection
}
@MainActor final class StudyWorkspaceNavigationAdapter {
    var observation: StudyWorkspaceMappingObservation?
    func mappingOwnershipObservation() -> StudyWorkspaceMappingObservation? { observation }
}
@MainActor final class AnnotationEditorHostedPresentation {
    let editor: AnnotationEditorKind
    let mode: AnnotationEditorPresentationMode
    let id = UUID()
    let content: AnyView
    var abandoned = false
    init(editor: AnnotationEditorKind, mode: AnnotationEditorPresentationMode) {
        self.editor = editor; self.mode = mode; content = AnyView(token: editor.rawValue)
    }
    func abandonBeforePresentation() { abandoned = true }
}
@MainActor final class AnnotationEditorScenePresenter {
    var canPresent = true
    var presentations: [AnnotationEditorHostedPresentation] = []
    func present(_ next: AnnotationEditorHostedPresentation) throws {
        guard canPresent else { throw AnnotationEditorSwitchError.unavailable }
        presentations.append(next); canPresent = false
    }
}
enum AnnotationEditorDetachedWindow { static let sceneID = "fixture-original-editor-window" }

__ORIGINAL_REQUEST__
__ORIGINAL_FACTORY_PROTOCOL__

@MainActor final class FixtureFactory: AnnotationEditorViewFactory {
    let editor: AnnotationEditorKind
    let presentationModes = Set(AnnotationEditorPresentationMode.allCases)
    var available = true
    var opens = 0
    var capturedDrafts: [Annotation] = []
    init(_ editor: AnnotationEditorKind) { self.editor = editor }
    func availability(for request: AnnotationEditorViewRequest) -> AnnotationEditorAvailability {
        guard request.isReady, available else { return .sourceUnavailable }
        do { try request.requireCurrentOwner() } catch { return .sourceUnavailable }
        if request.annotation.id == nil {
            guard editor == .notebook else { return .savedNoteRequired }
            do {
                guard let capture = request.captureFirstSaveDraft else { return .draftTransferUnavailable }
                let draft = try capture()
                guard draft.id == nil else { return .sourceUnavailable }
                return .available
            } catch { return .draftTransferUnavailable }
        }
        do { try request.validateSavedDraft() } catch { return .draftTransferUnavailable }
        return .available
    }
    func makePresentation(for request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
        guard availability(for: request) == .available else { throw AnnotationEditorSwitchError.unavailable }
        if request.annotation.id == nil, let capture = request.captureFirstSaveDraft {
            capturedDrafts.append(try capture())
        }
        opens += 1
        return AnnotationEditorHostedPresentation(editor: editor, mode: request.mode)
    }
}
@MainActor final class AnnotationEditorViewRegistry {
    var factories: [AnnotationEditorKind: FixtureFactory] = [
        .notebook: FixtureFactory(.notebook), .pinkha: FixtureFactory(.pinkha)]
    func factory(for editor: AnnotationEditorKind) -> (any AnnotationEditorViewFactory)? { factories[editor] }
}

@MainActor final class OpeningFixture {
    let suite = "OTZ-PreferredFirstDraft-" + UUID().uuidString
    let defaults: UserDefaults
    var preferences: AnnotationEditorPreferences
    let registry = AnnotationEditorViewRegistry()
    var workspace: StudyWorkspaceNavigationAdapter?
    var expectedOwner: StudyWorkspaceMappingObservation?
    var annotation: Annotation
    var inspected: AnnotationLocalEditorSnapshot? = AnnotationLocalEditorSnapshot()
    var isReady = true
    var allowsOriginalPlain = true
    var scope: AnnotationEditorPreferenceScope?
    var message: String?
    var automaticAttempt: String?
    var selectedPresentation: AnnotationEditorPresentationMode?
    var preferredPresentation = AnnotationEditorPresentationMode.fullScreen.rawValue
    var supportsMultipleWindows = true
    var presenter: AnnotationEditorScenePresenter? = AnnotationEditorScenePresenter()
    var returnToReader: (@MainActor () -> Void)?
    var documentType = "text/plain"
    var mountedDraft = true
    var draftText = "טיוטה מקורית — keep every byte\n"
    var dirtySavedDraft = false
    var visible: [String] = []
    var windowCalls = 0
    var dismissCalls = 0
    private var lastTaskIdentity: AutomaticOpen?
    lazy var validateSavedDraft: @MainActor () throws -> Void = { [unowned self] in
        guard self.annotation.id != nil, !self.dirtySavedDraft else { throw AnnotationEditorSwitchError.staleCheckpoint }
    }
    lazy var captureFirstSaveDraft: (@MainActor () throws -> Annotation)? = { [unowned self] in
        guard self.annotation.id == nil, self.mountedDraft else { throw AnnotationEditorSwitchError.unavailable }
        var draft = self.annotation; draft.note = self.draftText; return draft
    }
    lazy var present: @MainActor (AnyView) -> Void = { [unowned self] view in
        self.visible.append(view.token)
    }
    func openWindow(id: String, value: UUID) { windowCalls += 1 }
    func dismiss() { dismissCalls += 1 }

    init(saved: Bool = false, preferred: AnnotationEditorKind = .notebook) throws {
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        preferences = AnnotationEditorPreferences(defaults: defaults)
        try preferences.setDefault(preferred)
        annotation = Annotation(id: saved ? 17 : nil)
        let adapter = StudyWorkspaceNavigationAdapter()
        let owner = StudyWorkspaceMappingObservation(coverage: .liveNativeSetters, source: MappingSource(),
            owner: UUID(), scene: "original-reader", epoch: 1, projection: .init(profileID: UUID()))
        adapter.observation = owner; workspace = adapter; expectedOwner = owner
        if saved { scope = try .init(profileID: owner.projection.profileID, documentID: "existing-original-record") }
    }
    func close() { defaults.removePersistentDomain(forName: suite) }
    var factory: FixtureFactory { registry.factories[.notebook]! }
    func automatic() { openPreferredSavedEditorIfReady() }
    func manual(_ editor: AnnotationEditorKind) { choose(editor, rememberForNote: true) }
    func tick() {
        let next = __ORIGINAL_AUTOMATIC_TASK_ID__
        guard next != lastTaskIdentity else { return }
        lastTaskIdentity = next
        openPreferredSavedEditorIfReady()
    }
    func taskIdentity() -> AnyHashable { AnyHashable(__ORIGINAL_AUTOMATIC_TASK_ID__) }
    var preferenceBytes: Data? { defaults.data(forKey: AnnotationEditorPreferences.storageKey) }

__ORIGINAL_PREFERRED__
__ORIGINAL_PRESENTATION_MODE__
__ORIGINAL_REQUEST_GETTER__
__ORIGINAL_CAN_CHOOSE__
__ORIGINAL_CHOOSE__
__ORIGINAL_AUTOMATIC_AND_ATTEMPT__
__ORIGINAL_SHOW_ERROR__
__ORIGINAL_AUTOMATIC_ID_TYPE__
}

@main struct PreferredOriginalEditorOpeningControls {
    @MainActor static func main() throws {
        var rows: [[String: Any]] = []
        var assertions = 0
        func run(_ name: String, _ body: @MainActor (OpeningFixture, (Bool, String) -> Void) throws -> Void,
                 saved: Bool = false, preferred: AnnotationEditorKind = .notebook) throws {
            let f = try OpeningFixture(saved: saved, preferred: preferred)
            defer { f.close() }
            var failures: [String] = []
            try body(f) { ok, message in
                assertions += 1
                if !ok { failures.append(message) }
            }
            rows.append(["case": name, "passed": failures.isEmpty, "failures": failures])
        }
        try run("saved Notebook keeps original scoped opening", { f, check in
            let before = f.preferenceBytes
            f.automatic()
            check(f.visible == ["notebook"], "saved Notebook must open once")
            check(f.factory.opens == 1, "existing factory opens once")
            check(f.preferenceBytes == before, "automatic must not change preferences")
        }, saved: true)
        try run("saved Pinkha keeps original scoped opening", { f, check in
            f.automatic()
            check(f.visible == ["pinkha"], "saved original Pinkha remains available")
            check(f.registry.factories[.pinkha]!.opens == 1, "one real factory boundary")
        }, saved: true, preferred: .pinkha)
        try run("unsaved default Notebook opens original first-save route", { f, check in
            let before = f.preferenceBytes
            f.automatic()
            check(f.visible == ["notebook"], "new note must honor default Notebook")
            check(f.factory.capturedDrafts.count == 1, "factory owns the one draft capture")
            check(f.factory.capturedDrafts.first?.id == nil, "opening must not save or mint an annotation ID")
            check(f.factory.capturedDrafts.first?.note == f.draftText, "full draft bytes reach original factory boundary")
            check(f.preferenceBytes == before && f.scope == nil, "no invented saved-document preference scope")
        })
        try run("unsaved document-type Notebook preference opens", { f, check in
            try f.preferences.setDefault(.local)
            try f.preferences.setEditor(.notebook, for: "text/plain")
            f.automatic()
            check(f.visible == ["notebook"], "type preference must reach unsaved original route")
        })
        try run("local default stays in original quick editor", { f, check in
            f.automatic()
            check(f.visible.isEmpty && f.factory.opens == 0, "no replacement or forced editor")
        }, preferred: .local)
        try run("unsaved Pinkha cannot pretend to support first-save", { f, check in
            f.automatic()
            check(f.visible.isEmpty, "saved-only SDK route remains unavailable")
            check(f.registry.factories[.pinkha]!.opens == 0, "no unsupported SDK construction")
        }, preferred: .pinkha)
        try run("mounted draft readiness changes original task identity", { f, check in
            f.mountedDraft = false
            let before = f.taskIdentity(); f.tick()
            check(f.visible.isEmpty, "unmounted draft must not be captured")
            f.mountedDraft = true
            let after = f.taskIdentity(); f.tick()
            check(before != after, "original task id must notice actual factory readiness")
            check(f.visible == ["notebook"], "mounted original draft eventually opens once")
        })
        try run("source object switch while waiting never retargets", { f, check in
            f.mountedDraft = false; f.tick()
            f.workspace!.observation!.source = MappingSource()
            f.mountedDraft = true; f.tick(); f.automatic()
            check(f.visible.isEmpty && f.factory.opens == 0, "old captured source cannot open in new source")
        })
        try run("profile switch while waiting never retargets", { f, check in
            let before = f.preferenceBytes
            f.mountedDraft = false; f.tick()
            f.workspace!.observation!.projection = .init(profileID: UUID())
            f.mountedDraft = true; f.tick(); f.automatic()
            check(f.visible.isEmpty && f.preferenceBytes == before, "no opening or preference change under a new profile")
        })
        try run("unavailable owner and phase keep draft private", { f, check in
            f.expectedOwner!.source.event.phase = .unavailable
            f.automatic()
            check(f.visible.isEmpty && f.factory.capturedDrafts.isEmpty, "owner unavailable is not a usable editor")
        })
        try run("manual unsaved open suppresses queued automatic open", { f, check in
            f.manual(.notebook); f.automatic(); f.tick()
            check(f.visible == ["notebook"] && f.factory.opens == 1, "manual and automatic cannot open twice")
        })
        try run("automatic unsaved rerenders cannot open twice", { f, check in
            f.automatic(); f.automatic(); f.tick()
            check(f.visible == ["notebook"] && f.factory.opens == 1, "one automatic attempt per original chooser")
        })
        try run("manual local choice preserves current unsaved quick draft", { f, check in
            let before = f.preferenceBytes
            f.manual(.local); f.automatic(); f.tick()
            check(f.visible.isEmpty && f.factory.opens == 0, "explicit manual local choice wins over queued default")
            check(f.preferenceBytes == before && f.scope == nil, "manual choice does not invent a saved identity")
        })
        try run("saved manual opening still suppresses automatic duplicate", { f, check in
            f.manual(.notebook); f.automatic(); f.tick()
            check(f.visible == ["notebook"] && f.factory.opens == 1, "saved exact attempt remains deduplicated")
        }, saved: true)
        try run("saved note without original scope does not impersonate new draft", { f, check in
            f.scope = nil; f.automatic()
            check(f.visible.isEmpty, "unknown saved identity cannot use unsaved route")
        }, saved: true)
        try run("missing original factory remains unavailable", { f, check in
            f.registry.factories[.notebook] = nil
            f.automatic(); f.tick()
            check(f.visible.isEmpty, "a preference is not proof of a real registered SDK")
        })
        try run("original saved dirty draft is not flushed implicitly", { f, check in
            let before = f.preferenceBytes
            f.dirtySavedDraft = true; f.automatic()
            check(f.visible.isEmpty && f.factory.opens == 0, "dirty original saved draft must remain in its editor")
            check(f.preferenceBytes == before, "no preference write to bypass original guard")
        }, saved: true)
        let passed = rows.filter { ($0["passed"] as? Bool) == true }.count
        let result: [String: Any] = ["cases": rows, "passed": passed, "failed": rows.count - passed,
            "total": rows.count, "assertions": assertions, "fixture_errors": 0,
            "scope": "original host callback and Preferences component with explicit UI/SDK boundaries only",
            "native_editor_or_app_acceptance": false]
        let bytes = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted])
        FileHandle.standardOutput.write(bytes); FileHandle.standardOutput.write(Data([10]))
        if passed != rows.count { exit(1) }
    }
}
