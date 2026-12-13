import Foundation
import Observation

// Explicit UI/observable-host boundaries. The driver inserts the actual source
// methods and classes; no boundary below implements the producer's permission,
// phase, selection latch, content-load revision, handoff or retirement rules.
enum RouteFailureCode { case unavailable, staleState }
struct UIRouteError: Error { let code: RouteFailureCode; let detail: String
    init(_ code: RouteFailureCode, _ detail: String) { self.code = code; self.detail = detail }
}
struct UIStableID { let rawValue: String }
struct UIDestinationID { let rawValue: String }
@MainActor class UIView { weak var window: UIWindow? }
@MainActor final class UIWindow: UIView {
    var isKeyWindow = true
    var isHidden = false
    var alpha = 1.0
    var windowScene: UIWindowScene?
    var rootViewController: UIViewController?
}
@MainActor final class UIWindowScene {
    enum Activation { case foregroundActive, background }
    struct Session { let persistentIdentifier: String }
    var activationState = Activation.foregroundActive
    let session: Session
    init(_ id: String) { session = .init(persistentIdentifier: id) }
}
@MainActor final class UIViewController {
    var viewIfLoaded: UIView?
    var presentedViewController: UIViewController?
    var isBeingPresented = false
    var isBeingDismissed = false
    var transitionCoordinator: Int?
    var children: [UIViewController] = []
}
@MainActor final class UITextView {}
@MainActor final class UIColor {
    init?(named: String) {}
    init() {}
    static var systemYellow: UIColor { UIColor() }
}
@MainActor struct Binding<Value> {
    let get: () -> Value
    let set: (Value) -> Void
    init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        self.get = get; self.set = set
    }
    init(get: @escaping () -> Value, set: @escaping (Value, TransactionBoundary) -> Void) {
        self.get = get; self.set = { set($0, .init()) }
    }
    var wrappedValue: Value { get { get() } nonmutating set { set(newValue) } }
    func transaction(_ transaction: TransactionBoundary) -> Self { self }
}
struct TransactionBoundary {}
enum NavigationSplitViewVisibility { case all, detailOnly }
enum iOSTab { case viewer, library
    var canonical: Self { self }
    var appMode: iOSNavigationManager.Mode { self == .viewer ? .viewer : .library }
}
// The real root publisher has an optional TOC parent. It remains nil in every
// control; these signatures permit compilation, not TOC behavior or authority.
@MainActor final class MaktabahNativeTOCQueryParentPublication {
    func retire() {}
    func originalColumnWillChange(root: MaktabahNativeRootPublicationSource, to: NavigationSplitViewVisibility) {}
    func originalColumnDidChange(root: MaktabahNativeRootPublicationSource, actual: NavigationSplitViewVisibility) {}
    func originalSelectionWillChange(root: MaktabahNativeRootPublicationSource, to: iOSTab) {}
    func originalSelectionDidChange(root: MaktabahNativeRootPublicationSource, actual: iOSTab) {}
    func originalSettingsWillChange(root: MaktabahNativeRootPublicationSource, to: Bool) {}
    func originalSettingsDidChange(root: MaktabahNativeRootPublicationSource, actual: Bool) {}
}
@MainActor final class AnyCancellable {}
@MainActor final class PublisherBoundary {
    private var callbacks: [(()) -> Void] = []
    func sink(_ callback: @escaping (()) -> Void) -> AnyCancellable {
        callbacks.append(callback); return AnyCancellable()
    }
    func send() { for callback in callbacks { callback(()) } }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID = BackendID.otzaria
    var generation: UInt64 = 1
    var isTransitioning = false
    let objectWillChange = PublisherBoundary()
}

struct Annotation: Equatable {
    var id: Int64?
    var context: String
    var note: String?
    var backendLocator: TextLocator?
}
enum AnnotationMode { case highlight }
struct OtzariaLineAnchor: Equatable { let bookId: Int; let lineIndex: Int; let range: NSRange }
@MainActor final class BooksData {
    let id: Int
    var backendLocator: TextLocator?
    init(_ id: Int, _ locator: TextLocator) { self.id = id; backendLocator = locator }
}
struct SectionBoundary { var locator: TextLocator }
struct SegmentBoundary { var visualRange: NSRange }
struct RenderBoundary {
    var locator: TextLocator
    var range: NSRange
    func renderedSegment(for candidate: TextLocator) -> SegmentBoundary? {
        candidate == locator ? .init(visualRange: range) : nil
    }
}
@MainActor @Observable final class ReaderSelectionBoundary { var selectedRange: NSRange? }
@MainActor @Observable final class ReaderViewModel {
    enum State { case loaded, empty }
    var state = State.loaded
    var currentDestination: LibraryReaderDestination?
    var currentContentId = 7
    var currentReaderTextMode = LibraryReaderTextMode.source
    var selectedTextVersion: LibraryTextVersionSelection?
    var contentText: String
    var backendSection: SectionBoundary?
    var backendRenderModel: RenderBoundary?
    var selectedSegmentLocator: TextLocator?
    var selectedSegmentRange: NSRange?
    var otzariaSelectedLineAnchor: OtzariaLineAnchor?
    var currentBook: BooksData?
    var readerInspectorVisible = false
    var isPopoverPresented = false
    let readerState = ReaderSelectionBoundary()
    let contentLoadCoordinator = ReaderContentLoadCoordinator()
    // Explicit visibility boundary; never evidence of a mounted native view.
    @ObservationIgnored var isNativeReaderTextVisible: ((String, NSRange) -> Bool)? = { _, _ in true }
    init(book: BooksData, locator: TextLocator, text: String, range: NSRange) {
        currentBook = book; currentDestination = .init(sectionLocator: locator, focusLocator: locator)
        contentText = text; backendSection = .init(locator: locator)
        backendRenderModel = .init(locator: locator, range: range)
        selectedSegmentLocator = locator; selectedSegmentRange = range
        otzariaSelectedLineAnchor = .init(bookId: book.id, lineIndex: 7, range: range)
        readerState.selectedRange = range
    }
    // Only the original annotation factory is outside this portable boundary.
    // Its returned value is still checked by the complete original note binding.
    func makeAnnotationDraft(in range: NSRange, mode: AnnotationMode,
                             sourceText: String, color: UIColor) throws -> Annotation {
        .init(id: nil, context: (sourceText as NSString).substring(with: range), note: nil,
              backendLocator: selectedSegmentLocator)
    }
}
struct ReaderTabBoundary { let id: UUID; let book: BooksData; let viewModel: ReaderViewModel }
@MainActor @Observable final class iOSNavigationManager {
    enum Mode { case viewer, library }
    var openTabs: [ReaderTabBoundary]
    var activeTabId: UUID?
    var selectedBook: BooksData?
    var selectedContentId: Int?
    var nativeModePresentationRevision: UInt64? = 0
    var selectedBookPresentationRevision: UInt64? = 0
    var selectedBookForInfo: BooksData?
    var showingTabsList = false
    var alertMessage: String?
    var activeReaderViewModel: ReaderViewModel? { openTabs.first { $0.id == activeTabId }?.viewModel }
    private var mode = Mode.viewer
    @ObservationIgnored var onModeRead: (() -> Void)?
    var currentMode: Mode { get { onModeRead?(); return mode } set { mode = newValue } }
    init(reader: ReaderViewModel, book: BooksData, tabID: UUID = UUID()) {
        openTabs = [.init(id: tabID, book: book, viewModel: reader)]
        activeTabId = tabID; selectedBook = book; selectedContentId = reader.currentContentId
    }
}
@MainActor enum NativeNoteEditorTextVisibility {
    static func isVisible(_ view: UITextView, sceneID: UIStableID, expectedText: String) -> Bool { false }
}

@MainActor final class PassiveOwnerBoundary {
    var isRequestedOrMounted = false
    private(set) var changes = 0
    func retire() { changes += 1 }
    func invalidate() { changes += 1 }
    func originalForeignStateWillChange() { changes += 1 }
    func originalStateWillChange() { changes += 1 }
    enum Kind { case foreign }
    func originalWillChange(_ kind: Kind) { changes += 1 }
    var hasOriginalUIKitPresentation = false
    var originalListOwner: UUID?
    func isAvailable() -> Bool { true }
    func originalModalWillChange(owner: UUID) { changes += 1 }
    func observeOriginalPresentation(owner: UUID) { changes += 1 }
    func originalPresentationWillChange(owner: UUID) { changes += 1 }
    func originalPresentationDidDisappear(owner: UUID) { changes += 1 }
}
@MainActor final class PresentationBoundary {
    private(set) var revocations = 0
    func revoke() { revocations += 1 }
}
@MainActor @Observable final class SidebarOverviewBoundary { var blocksRouting = false }
@MainActor @Observable final class SidebarBoundary { let overview = SidebarOverviewBoundary() }
@MainActor @Observable final class BindingsBoundary {
    var manager: iOSNavigationManager
    var ready = true
    var sidebar: SidebarBoundary?
    var rootPublications: MaktabahNativeRootPublicationSource? = .init()
    private var selected = iOSTab.viewer
    private var settings = false
    var selectedTab: Binding<iOSTab> {
        let raw = Binding(get: { self.selected }, set: { self.selected = $0 })
        return rootPublications.map { $0.selectionBinding(raw) } ?? raw
    }
    var showSettings: Binding<Bool> {
        let raw = Binding(get: { self.settings }, set: { self.settings = $0 })
        return rootPublications.map { $0.settingsBinding(raw) } ?? raw
    }
    @ObservationIgnored var onReadyRead: (() -> Void)?
    var isPresentationReady: Bool { onReadyRead?(); return ready }
    init(_ manager: iOSNavigationManager) { self.manager = manager }
}
@MainActor @Observable final class DonationManager {
    static let shared = DonationManager()
    var showDonationSheet = false
}
struct MappingEventBoundary: Equatable {
    enum Phase { case available, unavailable }
    var phase = Phase.available
    var epoch: UInt64 = 1
}
@MainActor @Observable final class MappingSourceBoundary {
    var event = MappingEventBoundary()
}
@MainActor struct MappingObservationBoundary {
    enum Coverage { case liveNativeSetters, projectionOnly }
    let coverage = Coverage.liveNativeSetters
    let scene: String
    let owner: ObjectIdentifier
    let source: MappingSourceBoundary
    let epoch: UInt64
    let projection: String
}
// Explicit workspace/mapping input boundary. The genuine workspace owner and
// projection-source classes retain/replace it; its mapping is not a native grant.
@MainActor @Observable final class StudyWorkspaceNavigationAdapter {
    var attached = true
    var isSwitching = false
    let sceneID: String
    let manager: iOSNavigationManager
    let mappingOwnershipSource = MappingSourceBoundary()
    init(sceneID: String, manager: iOSNavigationManager) { self.sceneID = sceneID; self.manager = manager }
    func mappingOwnershipObservation() -> MappingObservationBoundary? {
        .init(scene: sceneID, owner: ObjectIdentifier(manager), source: mappingOwnershipSource,
              epoch: mappingOwnershipSource.event.epoch, projection: "explicit-portable-workspace-input")
    }
}
struct CommandBoundary {
    struct Envelope { struct Route { let destination: UIDestinationID }; let route: Route }
    let route: Envelope
}
@MainActor @Observable final class SceneBoundary {
    var mounted = true
    var foreground = true
    var studyChatPresentationID: UUID?
    // ORIGINAL_CHAT_REVISION_DECLARATION
    // ORIGINAL_HISTORY_DECLARATIONS
    @ObservationIgnored var readerToolEditorPublicationRevision: UInt64? = 0
    @ObservationIgnored var noteEditorOwner: MaktabahNativeNoteEditorOwner?
    @ObservationIgnored var noteDraftBinding: MaktabahNativeNoteDraftBinding?
    @ObservationIgnored var command: CommandBoundary?
    let bindings: BindingsBoundary
    let sceneID = UIStableID(rawValue: "synthetic-portable-scene")
    let presentation = PresentationBoundary()
    let originalAnnotationPresentationPublication = NativeComponentSourcePublication()
    var workspaceProjectionSource: MaktabahNativeWorkspaceProjectionSource?
    var hasOriginalWorkspacePresentation = false
    var hasOriginalSefariaSurface = false
    var retainedSefariaSurface = false
    var readerTabBinding: PassiveOwnerBoundary?
    var workspaceSelectionBinding: PassiveOwnerBoundary?
    var librarySelectionBinding: PassiveOwnerBoundary?
    var libraryQueryBinding: PassiveOwnerBoundary?
    var bookInfoPresentation: PassiveOwnerBoundary?
    var savedResultsBinding: PassiveOwnerBoundary?
    var searchContinuationOwner: PassiveOwnerBoundary?
    var searchEntryBinding: PassiveOwnerBoundary?
    var publicSearchContinuationCatalog: PassiveOwnerBoundary?
    var sefariaRootSources: [String: PassiveOwnerBoundary] = [:]
    var completedSefariaRootSource: PassiveOwnerBoundary?
    var historyRecordBinding: PassiveOwnerBoundary?
    var annotationSelectionBinding: PassiveOwnerBoundary?
    var annotationEditorControls: PassiveOwnerBoundary?
    var annotationEditorOpening: PassiveOwnerBoundary?
    var inspectorSelection: PassiveOwnerBoundary?
    @ObservationIgnored private(set) var nativeStatePublications = 0
    init(_ manager: iOSNavigationManager) { bindings = BindingsBoundary(manager) }
    func nativeStateChanged() throws { nativeStatePublications += 1 }
    func beginTOCQueryIdleNoteRegistration(id: UUID, reader: ReaderViewModel, annotation: Binding<Annotation?>) -> Bool { false }
    func endTOCQueryIdleNoteRegistration(_ token: Bool) {}
    struct PresentationWitnessBoundary { let witnessedReader = true }
    func publicBindingPresentation() throws -> PresentationWitnessBoundary { .init() }
    // ORIGINAL_SCENE_METHODS
}
@MainActor final class StudyPresentationBoundary {
    func beginNote(id: UUID) -> Bool { true }
}
@MainActor final class WorkspaceBoundary {
    var editingAnnotation: Annotation?
    var nativeNoteEditorPresentationID = UUID()
    let nativeNoteEditorOwnerID: UUID
    let viewModel: ReaderViewModel
    weak var nativeRoutingSession: SceneBoundary?
    let nativeInspectorWorkspace = PassiveOwnerBoundary()
    let nativePhoneTOCAttachment = PassiveOwnerBoundary()
    let nativeStudyPresentation = StudyPresentationBoundary()
    var usesNativeStudySheet = false
    var showPanelSheet = false
    enum Host { case compactStudy, reader }
    var fallbackNoteHost = Host.reader
    var onRead: (() -> Void)?
    init(_ reader: ReaderViewModel, ownerID: UUID) { viewModel = reader; nativeNoteEditorOwnerID = ownerID }
    var binding: Binding<Annotation?> {
        .init(get: { self.onRead?(); return self.editingAnnotation }, set: { self.setEditingAnnotation($0) })
    }
    // ORIGINAL_WORKSPACE_SETTER
}

@MainActor final class World {
    let chat = UUID()
    let ownerID = UUID()
    let selected = "שָׁלוֹם 😀"
    let locator: TextLocator
    let reader: ReaderViewModel
    let book: BooksData
    let manager: iOSNavigationManager
    let scene: SceneBoundary
    let workspace: WorkspaceBoundary
    let owner: MaktabahNativeNoteEditorOwner
    let annotationOwnerID = UUID()
    let searchOwnerID = UUID()
    let nativeWindow = UIWindow()
    let nativeSourceView = UIView()
    let nativeWindowSource = MaktabahNativeWindowSource()
    let nativeWorkspaceOwner = MaktabahNativeWorkspaceOwner()
    let nativeWorkspace: StudyWorkspaceNavigationAdapter
    init(workKey: String = "book:1") throws {
        locator = TextLocator(backend: .otzaria, workKey: workKey, position: .legacyLine(7))
        let text = "ראש — שָׁלוֹם 😀 סוף"
        let range = (text as NSString).range(of: selected)
        book = BooksData(1, locator)
        reader = ReaderViewModel(book: book, locator: locator, text: text, range: range)
        manager = iOSNavigationManager(reader: reader, book: book)
        scene = SceneBoundary(manager)
        nativeWorkspace = StudyWorkspaceNavigationAdapter(sceneID: scene.sceneID.rawValue, manager: manager)
        try nativeWorkspaceOwner.replace(with: nativeWorkspace)
        scene.workspaceProjectionSource = .init(owner: nativeWorkspaceOwner, legacyWorkspace: nil)
        nativeWindow.windowScene = UIWindowScene(scene.sceneID.rawValue)
        nativeSourceView.window = nativeWindow
        nativeWindowSource.observe(nativeWindow, from: nativeSourceView)
        scene.attachWindowSource(nativeWindowSource)
        scene.observeAnnotationPresentation(owner: annotationOwnerID, isBlocked: { false })
        scene.observeSearchPresentation(owner: searchOwnerID, isBlocked: { false })
        workspace = WorkspaceBoundary(reader, ownerID: ownerID)
        workspace.nativeRoutingSession = scene
        scene.attachNoteEditor(id: ownerID, reader: reader, annotation: workspace.binding,
                               presentationID: { [workspace] in workspace.nativeNoteEditorPresentationID })
        owner = scene.noteEditorOwner!
        try scene.beginStudyChatPresentation(chat)
    }
    func capture() throws -> (request: ActionNoteDraftRequest,
                              handOff: @MainActor () throws -> Void,
                              validateSelection: @MainActor () throws -> Void) {
        try scene.captureHanlinNoteDraftSelection(sessionID: chat)
    }
    func finish() { scene.finishStudyChatPresentation(chat) }
    func beginInitial() -> ReaderInitialContentRequest {
        reader.contentLoadCoordinator.beginInitialContentRequest(source: .init(
            reader: ObjectIdentifier(reader), book: ObjectIdentifier(book), bookID: book.id,
            bookLocator: locator, input: .initial(nil), backend: .otzaria,
            backendGeneration: BackendCoordinator.shared.generation,
            originalDestination: reader.currentDestination))!
    }
    func reattachSameIdentity() {
        scene.detachNoteEditor(id: ownerID)
        scene.attachNoteEditor(id: ownerID, reader: reader, annotation: workspace.binding,
                               presentationID: { [workspace] in workspace.nativeNoteEditorPresentationID })
    }
    func rootSettingsABA() {
        scene.bindings.showSettings.wrappedValue = true
        scene.bindings.showSettings.wrappedValue = false
    }
    func rootSelectionABA() {
        scene.bindings.selectedTab.wrappedValue = .library
        scene.bindings.selectedTab.wrappedValue = .viewer
    }
    func windowABA() {
        nativeWindowSource.observe(nil, from: nativeSourceView)
        nativeWindowSource.observe(nativeWindow, from: nativeSourceView)
    }
    func workspaceOwnerABA() throws {
        let temporary = StudyWorkspaceNavigationAdapter(sceneID: scene.sceneID.rawValue, manager: manager)
        try nativeWorkspaceOwner.replace(with: temporary)
        try nativeWorkspaceOwner.replace(with: nativeWorkspace)
    }
    func annotationBlocker(_ callback: @escaping @MainActor () -> Bool) {
        scene.observeAnnotationPresentation(owner: annotationOwnerID, isBlocked: callback)
    }
}

struct FixtureFailure: Error { let message: String }
@main @MainActor struct HanlinNoteDraftSelectionControls {
    static var failures = 0
    static var count = 0
    static func require(_ value: @autoclosure () -> Bool, _ reason: String = "assertion") throws {
        if !value() { throw FixtureFailure(message: reason) }
    }
    static func rejects(_ body: () throws -> Void) throws {
        var rejected = false
        do { try body() } catch { rejected = true }
        try require(rejected, "original operation unexpectedly accepted")
    }
    static func check(_ name: String, _ body: () throws -> Void) {
        count += 1
        do { try body(); print("PASS \(name)") }
        catch { failures += 1; print("FAIL \(name) :: \(error)") }
    }
    static func checkAsync(_ name: String, _ body: () async throws -> Void) async {
        count += 1
        do { try await body(); print("PASS \(name)") }
        catch { failures += 1; print("FAIL \(name) :: \(error)") }
    }
    enum PreparationStage { case capture, handoff }
    // Locate the FINAL original annotation callback in a successful execution
    // of the same exact producer/helper chain. This avoids silently targeting an
    // earlier callback that a later full validation would happen to catch.
    static func finalAnnotationReadCount(_ stage: PreparationStage) throws -> Int {
        let w = try World()
        var reads = 0
        if stage == .capture {
            w.annotationBlocker { reads += 1; return false }
            _ = try w.capture()
        } else {
            let captured = try w.capture(); w.finish()
            w.annotationBlocker { reads += 1; return false }
            try captured.handOff()
        }
        try require(reads >= 2, "original preparation callbacks did not execute")
        return reads
    }
    static func rejectsFinalAnnotationMutation(_ stage: PreparationStage,
        _ mutation: @escaping @MainActor (World) throws -> Void) throws {
        let target = try finalAnnotationReadCount(stage), w = try World()
        var reads = 0, fired = false, rejected = false
        var mutationFailure: Error?
        let callback: @MainActor () -> Bool = {
            reads += 1
            if reads == target {
                fired = true
                do { try mutation(w) } catch { mutationFailure = error }
            }
            return false
        }
        if stage == .capture {
            w.annotationBlocker(callback)
            do { _ = try w.capture() } catch { rejected = true }
        } else {
            let captured = try w.capture(); w.finish(); w.annotationBlocker(callback)
            do { try captured.handOff() } catch { rejected = true }
            if rejected { try rejects(captured.handOff); try rejects(captured.validateSelection) }
        }
        print("DETAIL final annotation callback stage=\(stage) target=\(target) reads=\(reads) mutation=\(fired) rejected=\(rejected)")
        try require(fired && mutationFailure == nil, "the original final-callback mutation did not run")
        try require(rejected, "final original annotation callback changed prior history without rejection")
    }
    static func main() async {
        check("original_finish_handoff_retain_apply_setter_allows_live_selection") {
            let w = try World(), captured = try w.capture()
            try require(captured.request.selectedText?.utf8.elementsEqual(w.selected.utf8) == true)
            let expectedLocator = try ActionAppIdentityBridge.actionRef(w.locator)
            try require(captured.request.proposedText == nil && captured.request.locator == expectedLocator)
            let before = w.scene.readerToolEditorPublicationRevision
            w.finish(); try captured.handOff()
            let bound = try w.scene.retainNoteDraft(captured.request, sourceFence: captured.validateSelection)
            try bound.apply(); try bound.validate(); try captured.validateSelection()
            try require(bound.isApplied && w.workspace.editingAnnotation == bound.draft && bound.draft.id == nil)
            try require(bound.draft.context.utf8.elementsEqual(w.selected.utf8) && bound.draft.note == nil)
            try require(w.scene.readerToolEditorPublicationRevision == before.map { $0 + 1 })
            try require(w.workspace.nativeInspectorWorkspace.changes == 1 && w.workspace.nativePhoneTOCAttachment.changes == 1)
        }
        check("capture_requires_live_matching_non_nil_chat") {
            let w = try World()
            try rejects { _ = try w.scene.captureHanlinNoteDraftSelection(sessionID: UUID()) }
            w.finish(); try rejects { _ = try w.capture() }
        }
        check("capture_rejects_pending_initial_content") {
            let w = try World(); _ = w.beginInitial()
            try rejects { _ = try w.capture() }
        }
        check("capture_rejects_selection_without_original_anchor") {
            let w = try World(); w.reader.backendRenderModel = nil; w.reader.otzariaSelectedLineAnchor = nil
            try rejects { _ = try w.capture() }
        }
        check("handoff_before_actual_dismissal_permanently_retires") {
            let w = try World(), captured = try w.capture()
            try rejects(captured.handOff); w.finish()
            try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        check("premature_selection_validation_permanently_retires") {
            let w = try World(), captured = try w.capture()
            try rejects(captured.validateSelection); w.finish(); try rejects(captured.handOff)
        }
        check("duplicate_handoff_retires_the_existing_selection_fence") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        check("pre_handoff_chat_A_B_nil_cannot_revive_A") {
            let w = try World(), captured = try w.capture(); w.finish()
            let other = UUID(); try w.scene.beginStudyChatPresentation(other)
            w.scene.finishStudyChatPresentation(other)
            try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        check("post_handoff_chat_nil_B_nil_cannot_revive_selection") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            let other = UUID(); try w.scene.beginStudyChatPresentation(other)
            w.scene.finishStudyChatPresentation(other)
            try rejects(captured.validateSelection); try rejects(captured.validateSelection)
        }
        check("selection_range_ABA_is_one_way_before_handoff") {
            let w = try World(), captured = try w.capture(), original = w.reader.selectedSegmentRange
            w.reader.selectedSegmentRange = NSRange(location: 0, length: 1)
            w.reader.selectedSegmentRange = original; w.finish()
            try rejects(captured.handOff); try rejects(captured.handOff)
        }
        check("source_text_ABA_is_one_way_after_handoff") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            let original = w.reader.contentText; w.reader.contentText = "different"; w.reader.contentText = original
            try rejects(captured.validateSelection); try rejects(captured.validateSelection)
        }
        check("same_initial_content_start_and_cancel_retires_captured_source") {
            let w = try World(), captured = try w.capture(); let pending = w.beginInitial(); pending.invalidate()
            try require(w.reader.contentLoadCoordinator.initialContentSourceObservation()?.pendingRequestID == nil)
            w.finish(); try rejects(captured.handOff)
        }
        check("initial_content_replacement_after_handoff_retires_source") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            _ = w.reader.contentLoadCoordinator.beginRequest(backend: .otzaria, workKey: w.locator.workKey, sectionLocator: w.locator)
            try rejects(captured.validateSelection)
        }
        check("detach_reattach_equal_owner_id_reader_before_handoff_rejected") {
            let w = try World(), captured = try w.capture(); w.reattachSameIdentity()
            try require(w.scene.noteEditorOwner?.id == w.owner.id && w.scene.noteEditorOwner !== w.owner)
            w.finish(); try rejects(captured.handOff)
        }
        check("detach_reattach_equal_owner_id_reader_after_handoff_rejected") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            w.reattachSameIdentity(); try rejects(captured.validateSelection)
        }
        check("manager_replacement_with_same_reader_and_tab_rejected") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            w.scene.bindings.manager = iOSNavigationManager(reader: w.reader, book: w.book, tabID: w.manager.activeTabId!)
            try rejects(captured.validateSelection)
        }
        check("mounted_foreground_ABA_retires_lifetime") {
            let w = try World(), captured = try w.capture()
            w.scene.foreground = false; w.scene.foreground = true; w.finish()
            try rejects(captured.handOff)
        }
        check("original_note_publication_ABA_before_handoff_rejected") {
            let w = try World(), captured = try w.capture(); w.finish()
            try w.owner.present(.init(id: nil, context: "manual", note: "manual", backendLocator: w.locator))
            let presentation = w.workspace.nativeNoteEditorPresentationID
            w.workspace.setEditingAnnotation(nil); _ = w.owner.didDismiss(presentationID: presentation)
            try require(w.owner.current == nil && !w.owner.presentationActive)
            try rejects(captured.handOff)
        }
        check("owner_getter_reentry_retires_outer_handoff_even_when_caught") {
            let w = try World(), captured = try w.capture(); w.finish(); var nestedRejected = false
            w.workspace.onRead = { w.workspace.onRead = nil
                do { try captured.handOff() } catch { nestedRejected = true }
            }
            try rejects(captured.handOff); try require(nestedRejected)
            try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        check("presentation_getter_reentry_retires_outer_handoff_even_when_caught") {
            let w = try World(), captured = try w.capture(); w.finish(); var nestedRejected = false
            w.scene.bindings.onReadyRead = { w.scene.bindings.onReadyRead = nil
                do { try captured.handOff() } catch { nestedRejected = true }
            }
            try rejects(captured.handOff); try require(nestedRejected); try rejects(captured.validateSelection)
        }
        check("reader_getter_reentry_retires_selection_even_when_caught") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff(); var nestedRejected = false
            w.manager.onModeRead = { w.manager.onModeRead = nil
                do { try captured.validateSelection() } catch { nestedRejected = true }
            }
            try rejects(captured.validateSelection); try require(nestedRejected); try rejects(captured.validateSelection)
        }
        check("original_root_settings_setter_ABA_before_handoff_rejected") {
            let w = try World(), captured = try w.capture()
            let before = w.scene.bindings.rootPublications!.settingsRevision
            w.rootSettingsABA()
            try require(w.scene.bindings.rootPublications!.settingsRevision == before.map { $0 + 2 })
            w.finish(); try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        check("original_root_selection_setter_ABA_before_handoff_rejected") {
            let w = try World(), captured = try w.capture()
            let before = w.scene.bindings.rootPublications!.selectionRevision
            w.rootSelectionABA()
            try require(w.scene.bindings.rootPublications!.selectionRevision == before.map { $0 + 2 })
            w.finish(); try rejects(captured.handOff)
        }
        check("original_window_source_detach_reattach_same_window_rejected") {
            let w = try World(), captured = try w.capture(); w.windowABA(); w.finish()
            try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        check("original_workspace_owner_replace_ABA_before_handoff_rejected") {
            let w = try World(), captured = try w.capture()
            try w.workspaceOwnerABA()
            try require(w.nativeWorkspaceOwner.current === w.nativeWorkspace)
            w.finish(); try rejects(captured.handOff)
        }
        check("original_search_publication_restored_false_before_handoff_rejected") {
            let w = try World(), captured = try w.capture()
            w.scene.originalSearchPresentationWillChange(owner: w.searchOwnerID)
            w.finish(); try rejects(captured.handOff)
        }
        check("original_annotation_publication_restored_false_before_handoff_rejected") {
            let w = try World(), captured = try w.capture()
            w.scene.originalAnnotationPresentationWillChange(owner: w.annotationOwnerID)
            w.finish(); try rejects(captured.handOff)
        }
        check("workspace_attachment_observation_ABA_before_handoff_rejected") {
            let w = try World(), captured = try w.capture()
            w.nativeWorkspace.attached = false; w.nativeWorkspace.attached = true
            w.finish(); try rejects(captured.handOff)
        }
        check("original_history_is_captured_before_first_owner_getter") {
            let w = try World(); var fired = false
            w.workspace.onRead = { w.workspace.onRead = nil; fired = true; w.rootSettingsABA() }
            try rejects { _ = try w.capture() }; try require(fired)
        }
        check("capture_requires_original_root_window_and_authoritative_workspace") {
            let root = try World(); root.scene.bindings.rootPublications = nil
            try rejects { _ = try root.capture() }
            let window = try World(); window.nativeWindowSource.observe(nil, from: window.nativeSourceView)
            try rejects { _ = try window.capture() }
            let workspace = try World()
            workspace.scene.workspaceProjectionSource = .init(owner: nil, legacyWorkspace: workspace.nativeWorkspace)
            try rejects { _ = try workspace.capture() }
        }
        check("final_annotation_callback_original_root_settings_ABA_during_capture_rejected") {
            try rejectsFinalAnnotationMutation(.capture) { $0.rootSettingsABA() }
        }
        check("final_annotation_callback_original_root_settings_ABA_during_handoff_rejected") {
            try rejectsFinalAnnotationMutation(.handoff) { $0.rootSettingsABA() }
        }
        check("final_annotation_callback_original_window_history_during_handoff_rejected") {
            try rejectsFinalAnnotationMutation(.handoff) { $0.windowABA() }
        }
        check("final_annotation_callback_original_workspace_owner_ABA_during_handoff_rejected") {
            try rejectsFinalAnnotationMutation(.handoff) { try $0.workspaceOwnerABA() }
        }
        check("final_annotation_callback_original_search_history_during_handoff_rejected") {
            try rejectsFinalAnnotationMutation(.handoff) {
                $0.scene.originalSearchPresentationWillChange(owner: $0.searchOwnerID)
            }
        }
        check("final_annotation_callback_own_annotation_history_during_handoff_rejected") {
            try rejectsFinalAnnotationMutation(.handoff) {
                $0.scene.originalAnnotationPresentationWillChange(owner: $0.annotationOwnerID)
            }
        }
        await checkAsync("cancelled_capture_never_returns_a_request") {
            let w = try World()
            let rejected = await Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                do { _ = try w.capture(); return false } catch is CancellationError { return true } catch { return false }
            }.value
            try require(rejected)
        }
        await checkAsync("cancelled_handoff_cannot_be_retried_uncancelled") {
            let w = try World(), captured = try w.capture(); w.finish()
            let rejected = await Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                do { try captured.handOff(); return false } catch is CancellationError { return true } catch { return false }
            }.value
            try require(rejected); try rejects(captured.handOff); try rejects(captured.validateSelection)
        }
        await checkAsync("cancelled_selection_cannot_be_retried_uncancelled") {
            let w = try World(), captured = try w.capture(); w.finish(); try captured.handOff()
            let rejected = await Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                do { try captured.validateSelection(); return false } catch is CancellationError { return true } catch { return false }
            }.value
            try require(rejected); try rejects(captured.validateSelection)
        }
        check("canonical_anchor_without_rendered_segment_survives_original_full_note_path") {
            let w = try World(workKey: "תנך/תורה/בראשית.txt")
            w.reader.backendRenderModel = nil
            let selection = try MaktabahNativeNoteDraftBinding.sourceSelection(manager: w.manager, owner: w.owner)
            try require(selection.0 === w.reader && selection.1 == w.locator)
            try require(selection.2 == w.reader.otzariaSelectedLineAnchor?.range && selection.3 == w.reader.contentText)
            let captured = try w.capture()
            w.finish(); try captured.handOff()
            let bound = try w.scene.retainNoteDraft(captured.request, sourceFence: captured.validateSelection)
            try bound.apply(); try bound.validate(); try captured.validateSelection()
            try require(bound.isApplied && w.workspace.editingAnnotation == bound.draft && bound.draft.id == nil)
            try require(bound.draft.backendLocator == w.locator && bound.draft.context == w.selected)
        }
        check("canonical_rendered_selection_preserves_original_no_anchor_path") {
            let w = try World(workKey: "תנך/תורה/בראשית.txt")
            w.reader.otzariaSelectedLineAnchor = nil
            let selection = try MaktabahNativeNoteDraftBinding.sourceSelection(manager: w.manager, owner: w.owner)
            try require(selection.0 === w.reader && selection.1 == w.locator && selection.2 == w.reader.selectedSegmentRange)
            let captured = try w.capture()
            w.finish(); try captured.handOff(); try captured.validateSelection()
        }
        check("canonical_note_fallback_rejects_wrong_anchor_book_id") {
            let w = try World(workKey: "תנך/תורה/בראשית.txt")
            w.reader.backendRenderModel = nil
            w.reader.otzariaSelectedLineAnchor = .init(bookId: 2, lineIndex: 7, range: w.reader.selectedSegmentRange!)
            try rejects { _ = try MaktabahNativeNoteDraftBinding.sourceSelection(manager: w.manager, owner: w.owner) }
        }
        check("canonical_note_fallback_requires_exact_line_index") {
            let w = try World(workKey: "תנך/תורה/בראשית.txt")
            w.reader.backendRenderModel = nil
            w.reader.otzariaSelectedLineAnchor = .init(bookId: w.book.id, lineIndex: 107, range: w.reader.selectedSegmentRange!)
            try rejects { _ = try MaktabahNativeNoteDraftBinding.sourceSelection(manager: w.manager, owner: w.owner) }
        }
        check("canonical_note_fallback_requires_exact_original_range") {
            let w = try World(workKey: "תנך/תורה/בראשית.txt")
            w.reader.backendRenderModel = nil
            w.reader.otzariaSelectedLineAnchor = .init(bookId: w.book.id, lineIndex: 7, range: NSRange(location: 0, length: 1))
            try rejects { _ = try MaktabahNativeNoteDraftBinding.sourceSelection(manager: w.manager, owner: w.owner) }
        }
        check("canonical_note_fallback_keeps_original_utf16_scalar_boundary_guard") {
            let w = try World(workKey: "תנך/תורה/בראשית.txt")
            w.reader.backendRenderModel = nil; w.reader.contentText = "😀tail"
            w.reader.selectedSegmentRange = NSRange(location: 1, length: 1)
            w.reader.otzariaSelectedLineAnchor = .init(bookId: w.book.id, lineIndex: 7, range: w.reader.selectedSegmentRange!)
            try rejects { _ = try MaktabahNativeNoteDraftBinding.sourceSelection(manager: w.manager, owner: w.owner) }
        }
        print("RESULT \(count - failures)/\(count) passed; portable original-source methods only")
        if failures != 0 { exit(1) }
    }
}
