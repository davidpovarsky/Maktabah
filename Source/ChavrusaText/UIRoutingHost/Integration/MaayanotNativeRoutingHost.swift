#if os(iOS)
import SwiftUI
import UIKit
import Observation
import OtzariaUIRouting
import OtzariaActionCore
import ChavrusaUIRoutingHost

private struct MaayanotNativeRoutingSessionKey: EnvironmentKey {
    static let defaultValue: MaayanotNativeSceneSession? = nil
}
private struct MaayanotNativeWorkspaceOwnerKey: EnvironmentKey {
    static let defaultValue: MaayanotNativeWorkspaceOwner? = nil
}
extension EnvironmentValues {
    var maayanotNativeWorkspaceOwner: MaayanotNativeWorkspaceOwner? {
        get { self[MaayanotNativeWorkspaceOwnerKey.self] }
        set { self[MaayanotNativeWorkspaceOwnerKey.self] = newValue }
    }
    var maayanotNativeRoutingSession: MaayanotNativeSceneSession? {
        get { self[MaayanotNativeRoutingSessionKey.self] }
        set { self[MaayanotNativeRoutingSessionKey.self] = newValue }
    }
}

/// The window retains its replacement barrier even when SwiftUI discards a
/// routing modifier. The keys are the actual observed UIKit windows, never a
/// connected-scenes lookup or a shared application-wide execution lock.
@MainActor private enum MaayanotNativeRoutingWindows {
    static let owners = NativeRoutingRootRetirements<MaayanotNativeRoutingMount>()
}

@MainActor @Observable
private final class MaayanotNativeRoutingMount {
    let session: MaayanotNativeSceneSession
    let chat: OtzariaHanlinChatOwner
    private(set) var guidedTour: UIGuideRun?
    @ObservationIgnored private let composition: MaayanotNativeRoutingComposition
    @ObservationIgnored private var stoppingTour: Task<Void, Never>?
    @ObservationIgnored private var retirement: Task<Void, any Error>?

    init(session: MaayanotNativeSceneSession, chat: OtzariaHanlinChatOwner,
         guidedTour: UIGuideRun?, composition: MaayanotNativeRoutingComposition) {
        self.session = session; self.chat = chat; self.guidedTour = guidedTour
        self.composition = composition
    }

    @discardableResult
    func stopGuidedTour() -> Task<Void, Never>? {
        if let stoppingTour { return stoppingTour }
        guard let run = guidedTour else { return nil }
        guidedTour = nil
        let task = Task { @MainActor in await run.stop() }
        stoppingTour = task
        return task
    }

    func retire() -> Task<Void, any Error> {
        if let retirement { return retirement }
        let task = Task { @MainActor [self] in
            let closing = chat.retire()
            let tour = stopGuidedTour()
            let result = await closing.result
            await tour?.value
            try result.get()
        }
        retirement = task
        chat.retire()
        stopGuidedTour()
        composition.unmount(session)
        return task
    }
}

/// Mount outside native tabs, inside the existing workspace lifecycle modifier.
/// Existing UIKit supplies identity; no global connected-scene lookup is used.
struct MaayanotNativeRoutingHost: ViewModifier {
    let manager: iOSNavigationManager
    @MaayanotNativeRecordedBinding var selectedTab: iOSTab
    @MaayanotNativeRecordedBinding var columnVisibility: NavigationSplitViewVisibility
    @MaayanotNativeRecordedBinding var showSettings: Bool
    let sidebar: ReaderSidebarPageCoordinator?
    let rootPublications: MaayanotNativeRootPublicationSource
    @Environment(\.scenePhase) private var phase
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.maayanotNativeWorkspaceOwner) private var workspaceOwner
    @State private var sceneID = ""
    @State private var windowSource = MaayanotNativeWindowSource()
    @State private var rootOwner: NativeRoutingRootRetirement<MaayanotNativeRoutingMount>?
    @State private var rootRequest: NativeRoutingRootRetirement<MaayanotNativeRoutingMount>.Request?
    @State private var requestedKey: RootKey?
    @State private var windowID: ObjectIdentifier?
    @State private var visible = false
    @State private var foreground = false
    @State private var mounting: Task<Void, Never>?
    @State private var previousRoot: Task<Void, any Error>?
    private struct RootKey: Equatable {
        let sceneID: String
        let windowID: ObjectIdentifier
        let managerID: ObjectIdentifier
        let workspaceOwnerID: ObjectIdentifier?
    }
    private var mountedRoot: MaayanotNativeRoutingMount? {
        guard let rootOwner, let rootRequest, rootOwner.isCurrent(rootRequest) else { return nil }
        return rootOwner.owner
    }
    private var session: MaayanotNativeSceneSession? { mountedRoot?.session }
    private var hanlinChat: OtzariaHanlinChatOwner? { mountedRoot?.chat }
    private var guidedTour: UIGuideRun? { mountedRoot?.guidedTour }
    // Both layouts expose their original scene-lived workspace owner. Wait
    // for that actual adapter before mounting content-capable navigation.
    private var ready: Bool {
        (!ChavrusaTextReaderUI.isEnabled || workspace?.attached == true)
            && !sceneID.isEmpty && visible && windowID != nil
    }
    private var bindings: MaayanotNativeSceneBindings {
        .init(manager: manager, selectedTab: $selectedTab, columnVisibility: $columnVisibility,
              showSettings: $showSettings, sidebar: sidebar, rootPublications: rootPublications)
    }
    private var projection: MaayanotNativeSceneProjection {
        .init(manager: manager, selectedTab: selectedTab, columnVisibility: columnVisibility,
              settingsPresented: showSettings, sidebar: sidebar, workspace: workspace)
    }
    func body(content: Content) -> some View {
        content
            .environment(\.maayanotNativeRoutingSession, session)
            .modifier(MaayanotNativeSefariaSurfacePresentation(binding: session?.sefariaSurfaceBinding, session: session))
            .modifier(OtzariaHanlinChatPresentationHost(owner: hanlinChat,
                openSettings: { showSettings = true }))
            .modifier(AnnotationOriginalEditorReplayHost())
            .environment(\.otzariaGuidedTour, guidedTour)
            .environment(\.otzariaGuidedReadingDestination, guideReadingDestination)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let guidedTour, guidedTour.step.destination.destination.rawValue != "native.reader.inspector"
                    || session?.guideInspectorIsVisible != true {
                    OtzariaGuidedTourPanel(run: guidedTour)
                }
            }
            .background {
                ReaderSceneIdentityReader(observeWindow: { source, window in
                    if windowSource.observe(window, from: source) {
                        session?.nativeWindowDidChange(windowSource)
                        retireRoot()
                        windowID = window.map(ObjectIdentifier.init)
                        if let window { rootOwner = MaayanotNativeRoutingWindows.owners.owner(for: window) }
                        mountIfReady()
                    }
                }) { sceneID = $0 }
                    .frame(width: 0, height: 0).accessibilityHidden(true)
            }
            .onChange(of: ready, initial: true) { _, current in
                if current { mountIfReady() } else { retireRoot() }
            }
            .onAppear { visible = true; foreground = phase == .active; mountIfReady() }
            .onChange(of: sceneID) { _, current in
                if let requestedKey, requestedKey.sceneID != current { retireRoot() }
                mountIfReady()
            }
            .onChange(of: ObjectIdentifier(manager)) { _, _ in retireRoot(); mountIfReady() }
            .onChange(of: workspaceOwner.map(ObjectIdentifier.init)) { _, _ in retireRoot(); mountIfReady() }
            .onChange(of: phase) { _, new in
                foreground = new == .active
                guard let session else { mountIfReady(); return }
                if new != .active, let guidedTour { Task { await guidedTour.stop() } }
                do { try MaayanotNativeRoutingComposition.shared.setForeground(new == .active, session: session) }
                catch { session.presentation.revoke() }
            }
            .onChange(of: workspace?.selection) { _, _ in
                refreshProjection()
            }
            // Cold restoration can publish the original live mapping after
            // attachment without changing the saved selection. Install its
            // existing binding on that publication as well; readiness never
            // substitutes for the producer's ownership and authority checks.
            .onChange(of: workspace?.mappingOwnershipSource.event) { _, event in
                guard event?.phase == .available else { return }
                refreshProjection()
            }
            // Bindings captured at mount can retain their render-time value
            // during a later SwiftUI graph evaluation. Refresh the projection
            // used by the actual destination marker after native UI changes.
            // The route's own mutation must not revoke its admitted authority.
            .onChange(of: selectedTab) { _, _ in refreshProjection(workspaceChanged: false) }
            .onChange(of: showSettings) { _, _ in refreshProjection(workspaceChanged: false) }
            .onChange(of: columnVisibility) { _, _ in refreshProjection(workspaceChanged: false) }
            .onChange(of: sidebar?.page) { _, _ in refreshProjection(workspaceChanged: false) }
            .onChange(of: sidebar?.overview) { _, _ in refreshProjection(workspaceChanged: false) }
            .onDisappear {
                visible = false; foreground = false
                retireRoot()
            }
    }
    /// The study journey retains the actual mounted reader's public destination.
    /// Menu visibility never guesses a book or grants content authority.
    private var guideReadingDestination: PublicNavigationSpecV2? {
        guard let content = try? projection.surface(.reader)?.content else { return nil }
        let current = ActionReaderDestination(sectionLocator: content.sectionLocator,
            focusLocator: content.focusLocator, presentationMode: .sameTab)
        return .init(destination: UIDestinationID(rawValue: "native.reader")!, content: current)
    }

    private func refreshProjection(workspaceChanged: Bool = true) {
        guard let session else { mountIfReady(); return }
        let bindings = bindings
        let source = session.workspaceProjectionSource.flatMap { $0.isAuthoritative ? $0 : nil }
            ?? MaayanotNativeWorkspaceProjectionSource(owner: nil, legacyWorkspace: workspace)
        session.updateProjection(source.projection { workspace in
            .init(manager: bindings.manager, selectedTab: bindings.selectedTab.wrappedValue,
                  columnVisibility: bindings.columnVisibility.wrappedValue, settingsPresented: bindings.showSettings.wrappedValue,
                  sidebar: bindings.sidebar, workspace: workspace)
        })
        if workspaceChanged {
            try? MaayanotNativeRoutingComposition.shared.workspaceProjectionDidUpdate(session, workspace: workspace)
        } else {
            try? session.nativeStateChanged()
        }
        try? MaayanotNativeRoutingComposition.shared.installPublicBindingIfReady(
            session: session, manager: manager, workspace: workspace, owner: workspaceOwner)
        guidedTour?.revalidateCoaching()
    }
    private func retireRoot() {
        mounting?.cancel(); mounting = nil
        if let rootRequest, let closing = rootOwner?.retire(rootRequest) { previousRoot = closing }
        rootRequest = nil; requestedKey = nil
    }
    private func mountIfReady() {
        guard ready, let windowID, let rootOwner, let id = UIStableID(rawValue: sceneID) else { return }
        let key = RootKey(sceneID: sceneID, windowID: windowID, managerID: ObjectIdentifier(manager),
                          workspaceOwnerID: workspaceOwner.map(ObjectIdentifier.init))
        if rootRequest != nil {
            // A superseded old root cannot reclaim its window on a later
            // projection callback. Only its real attachment/identity changes
            // start another request.
            if requestedKey == key { return }
            retireRoot()
        }
        do {
            let request = try rootOwner.replace(after: previousRoot)
            rootRequest = request; requestedKey = key
            let originalWindow: MaayanotNativeWindowObservation
            do {
                originalWindow = try windowSource.retainOriginalWindow(in: id) {
                    ready && self.rootOwner === rootOwner && rootRequest == request && requestedKey == key
                }
            } catch {
                if let closing = rootOwner.retire(request) { previousRoot = closing }
                rootRequest = nil; requestedKey = nil
                throw error
            }
            let bindings = bindings
            let source = MaayanotNativeWorkspaceProjectionSource(owner: workspaceOwner, legacyWorkspace: workspace)
            mounting = Task { @MainActor in
                defer { if rootRequest == request { mounting = nil } }
                do {
                    _ = try await rootOwner.mount(request, makeOwner: {
                        try rootOwner.validate(request)
                        let window = try originalWindow.validate()
                        guard ready, requestedKey == key, ObjectIdentifier(window) == key.windowID else {
                            throw NativeRoutingRootRetirement<MaayanotNativeRoutingMount>.Failure.superseded
                        }
                        let composition = MaayanotNativeRoutingComposition.shared
                        let value = try composition.mount(sceneID: id, manager: manager, bindings: bindings,
                            foreground: foreground && window.windowScene?.activationState == .foregroundActive,
                            workspaceSource: source, project: source.projection { workspace in
                            .init(manager: bindings.manager, selectedTab: bindings.selectedTab.wrappedValue,
                                  columnVisibility: bindings.columnVisibility.wrappedValue,
                                  settingsPresented: bindings.showSettings.wrappedValue,
                                  sidebar: bindings.sidebar, workspace: workspace)
                        })
                        do {
                            value.attachWindowSource(windowSource)
                            if let workspaceOwner { try value.forwardRouting(to: workspaceOwner) }
                            try composition.installPublicBindingIfReady(
                                session: value, manager: manager, workspace: workspace, owner: workspaceOwner)
                            composition.installIntentDependency()
                            // Original native callbacks may synchronously replace
                            // this root. Check before constructing its ChatOwner.
                            _ = try originalWindow.validate()
                            try rootOwner.validate(request)
                            guard ready, requestedKey == key else {
                                throw NativeRoutingRootRetirement<MaayanotNativeRoutingMount>.Failure.superseded
                            }
                            let chat = OtzariaHanlinChatOwner(manager: manager, session: value, composition: composition)
                            let tour = (try? OtzariaGuidedTourPanel.appTour()).map {
                                composition.makeGuide($0, session: value, manager: manager)
                            }
                            return MaayanotNativeRoutingMount(session: value, chat: chat,
                                guidedTour: tour, composition: composition)
                        } catch {
                            composition.unmount(value)
                            throw error
                        }
                    }, retireOwner: { $0.retire() })
                } catch {
                    guard visible, self.rootOwner === rootOwner, rootRequest == request else { return }
                    do { try rootOwner.validate(request) } catch { return }
                    manager.alertMessage = .init(title: "Navigation unavailable",
                        message: "This window is not ready for navigation. Try again.")
                }
            }
        } catch {
            manager.alertMessage = .init(title: "Navigation unavailable", message: "This window is not ready for navigation. Try again.")
        }
    }
}

private struct OtzariaGuidedTourKey: EnvironmentKey {
    static let defaultValue: UIGuideRun? = nil
}

private struct OtzariaGuidedReadingDestinationKey: EnvironmentKey {
    static let defaultValue: PublicNavigationSpecV2? = nil
}

fileprivate extension EnvironmentValues {
    var otzariaGuidedReadingDestination: PublicNavigationSpecV2? {
        get { self[OtzariaGuidedReadingDestinationKey.self] }
        set { self[OtzariaGuidedReadingDestinationKey.self] = newValue }
    }
    var otzariaGuidedTour: UIGuideRun? {
        get { self[OtzariaGuidedTourKey.self] }
        set { self[OtzariaGuidedTourKey.self] = newValue }
    }
}

struct OtzariaGuidedTourButton: View {
    @Environment(\.otzariaGuidedTour) private var run
    @Environment(\.otzariaGuidedReadingDestination) private var readingDestination
    @Environment(\.locale) private var locale
    var body: some View {
        if let run {
            let language = locale.language.languageCode?.identifier ?? "en"
            let title = guideText("Guided tour", "סיור מודרך", language: language)
            Menu {
                if run.phase == .exploring {
                    Button(guideText("Resume", "המשך", language: language), icon: .resume) { run.resume() }
                    Button(guideText("Stop", "סיום", language: language), icon: .stop) { Task { await run.stop() } }
                } else {
                    if run.phase == .completed || run.phase == .stopped {
                        Button(guideText("Replay", "הפעלה מחדש", language: language), icon: .replay) { run.replay() }
                    }
                    Button(guideText("Automatic", "אוטומטי", language: language), icon: .playTour) {
                        if let definition = try? OtzariaGuidedTourPanel.appTour() { run.start(.automatic, definition: definition) }
                    }
                    Button(guideText("Practice", "תרגול", language: language), icon: .practice) {
                        if let definition = try? OtzariaGuidedTourPanel.appTour() { run.start(.manual, definition: definition) }
                    }
                    Menu(guideText("Find a text", "מציאת טקסט", language: language), icon: .search) {
                        Button(guideText("Automatic", "אוטומטי", language: language), icon: .playTour) {
                            if let definition = try? OtzariaGuidedTourPanel.searchTour() { run.start(.automatic, definition: definition) }
                        }
                        Button(guideText("Practice", "תרגול", language: language), icon: .practice) {
                            if let definition = try? OtzariaGuidedTourPanel.searchTour() { run.start(.manual, definition: definition) }
                        }
                    }
                    Menu(guideText("Study the current text", "לימוד הטקסט הנוכחי", language: language), icon: .continueReading) {
                        Button(guideText("Automatic", "אוטומטי", language: language), icon: .playTour) {
                            if let readingDestination, let definition = try? OtzariaGuidedTourPanel.studyTour(readingDestination) {
                                run.start(.automatic, definition: definition)
                            }
                        }
                        Button(guideText("Practice", "תרגול", language: language), icon: .practice) {
                            if let readingDestination, let definition = try? OtzariaGuidedTourPanel.studyTour(readingDestination) {
                                run.start(.manual, definition: definition)
                            }
                        }
                    }.disabled(readingDestination == nil)
                }
            } label: {
                Image(icon: .help)
            }
            .accessibilityLabel(title)
            .accessibilityIdentifier("otzaria-guided-tour")
            .disabled(![.ready, .completed, .stopped, .exploring].contains(run.phase))
        }
    }
}

private struct OtzariaGuidedTourPanel: View {
    let run: UIGuideRun
    @Environment(\.locale) private var locale
    @AccessibilityFocusState(for: .voiceOver) private var focusedInstruction: InstructionFocus?
    private struct InstructionFocus: Hashable, Sendable {
        let step: Int
        let text: String
    }
    private var language: String { locale.language.languageCode?.identifier ?? "en" }
    private func text(_ english: String, _ hebrew: String) -> String { guideText(english, hebrew, language: language) }
    private var instruction: InstructionFocus {
        let message: String
        if case .blocked = run.phase {
            message = text("This step is unavailable.", "השלב הזה אינו זמין.")
        } else {
            message = run.step.coachingText(language: language)
        }
        return .init(step: run.stepIndex, text: message)
    }

    var body: some View {
        switch run.phase {
        case .ready, .exploring, .completed, .stopped: EmptyView()
        default:
            VStack(alignment: .leading, spacing: 10) {
                if run.phase == .navigating {
                    ProgressView(text("Opening…", "פותח…"))
                } else {
                    let message = instruction
                    Text(message.text)
                        .accessibilityIdentifier("otzaria-guided-tour-instruction")
                        .accessibilityFocused($focusedInstruction, equals: message)
                        .task(id: message) {
                            // Let the actual instruction enter the accessibility
                            // tree. Removal/replacement cancels this view task.
                            await Task.yield()
                            guard !Task.isCancelled else { return }
                            // VoiceOver has its own focus; the original search
                            // field keeps its native keyboard first responder.
                            focusedInstruction = message
                        }
                }
                ViewThatFits(in: .horizontal) {
                    HStack { controls }
                    VStack(alignment: .leading) { controls }
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial)
            .accessibilityIdentifier("otzaria-guided-tour-panel")
        }
    }

    @ViewBuilder private var controls: some View {
        if run.phase == .awaitingUser {
            Button(text("Open", "פתיחה"), icon: .forward) { run.performManualNavigation() }
                .accessibilityIdentifier("otzaria-guided-tour-open")
        }
        if run.phase == .coaching {
            if run.stepIndex > 0 {
                Button(text("Back", "חזרה"), icon: .back) { run.back() }
                    .accessibilityIdentifier("otzaria-guided-tour-back")
            }
            Button(run.isLastStep ? text("Finish", "סיום הסיור") : text("Next", "הבא"),
                   icon: run.isLastStep ? .done : .forward) { run.next() }
                .accessibilityIdentifier("otzaria-guided-tour-advance")
        }
        if run.phase != .navigating {
            Button(text("Explore", "שיטוט חופשי"), icon: .explore) { Task { await run.explore() } }
                .accessibilityIdentifier("otzaria-guided-tour-explore")
        }
        Button(text("Stop", "סיום"), icon: .stop) { Task { await run.stop() } }
            .accessibilityIdentifier("otzaria-guided-tour-stop")
    }

    static func searchTour() throws -> UIGuideDefinition {
        try .init(steps: [
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.library")!),
                  english: "Start with a topic or collection in the library.", hebrew: "מתחילים בנושא או באוסף מתוך הספרייה."),
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.search")!,
                                     component: MaayanotNativeSearchEntryBinding.anchor),
                  english: "The search field is focused. Enter a title or phrase; Explore lets you try it.",
                  hebrew: "שדה החיפוש ממוקד. אפשר להזין כותר או ביטוי; שיטוט חופשי מאפשר לנסות."),
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.history")!),
                  english: "History keeps the texts you opened, so you can return to them.",
                  hebrew: "ההיסטוריה שומרת את הטקסטים שנפתחו כדי שאפשר יהיה לחזור אליהם.")
        ])
    }

    static func studyTour(_ reader: PublicNavigationSpecV2) throws -> UIGuideDefinition {
        try .init(steps: [
            .init(destination: reader, english: "Continue from the current text and position.",
                  hebrew: "ממשיכים מתוך הטקסט והמיקום הנוכחיים."),
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.reader.inspector")!, presentation: .inspector),
                  english: "The original study tools show sources and commentary for this text.",
                  hebrew: "כלי הלימוד מציגים מקורות ופירושים לטקסט הזה."),
            .init(destination: reader, english: "Return to the same text after reviewing its study tools.",
                  hebrew: "חוזרים לאותו הטקסט לאחר העיון בכלי הלימוד.")
        ])
    }

    static func appTour() throws -> UIGuideDefinition {
        try .init(steps: [
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.library")!),
                  english: "Browse the library by topic or collection.", hebrew: "אפשר לעיין בספרייה לפי נושא או אוסף."),
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.search")!),
                  english: "Search for a title or words within a text.", hebrew: "אפשר לחפש כותר או מילים בתוך הטקסט."),
            .init(destination: .init(destination: UIDestinationID(rawValue: "native.history")!),
                  english: "Return to recently opened texts from the history.", hebrew: "בהיסטוריה אפשר לחזור לטקסטים שנפתחו לאחרונה.")
        ])
    }
}

private func guideText(_ english: String, _ hebrew: String, language: String) -> String {
    language == "he" || language == "iw" ? hebrew : english
}

extension View {
    /// An invisible marker of a screen whose list is a UIKit view. Behind such a list, any UIKit view hides
    /// it from the navigation bar: the bar then never follows the scrolling, and rows run under the title
    /// and the search field (LibraryListBarTests). In front, the bar finds the list as in the original.
    func markerInFrontOfList(@ViewBuilder _ marker: () -> some View) -> some View {
        overlay { marker().allowsHitTesting(false).accessibilityHidden(true) }
    }
}

/// Attach to the actual existing screen. The marker occupies its background
/// (or, over the UIKit lists of the library and the notes, its front), and derives visibility from the real foreground UIKit session after layout.
struct MaayanotNativeRoutingSurface: ViewModifier {
    let kind: MaayanotNativeSceneProjection.Surface
    var inspectorReader: ReaderViewModel? = nil
    @Environment(\.otzariaGuidedTour) private var guidedTour
    private var listIsUIKit: Bool { kind == .library || kind == .annotations }

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            // On compact layouts the original inspector is a sheet. Keep its
            // guide controls in that actual presentation, not behind the sheet.
            if kind == .inspector, let guidedTour,
               guidedTour.step.destination.destination.rawValue == "native.reader.inspector" {
                OtzariaGuidedTourPanel(run: guidedTour)
            }
        }.background {
            if !listIsUIKit { MaayanotNativeRoutingWitness(kind: kind, inspectorReader: inspectorReader) }
        }.markerInFrontOfList {
            if listIsUIKit { MaayanotNativeRoutingWitness(kind: kind, inspectorReader: inspectorReader) }
        }
    }
}

struct MaayanotNativeRoutingWitness: View {
    let kind: MaayanotNativeSceneProjection.Surface
    var inspectorReader: ReaderViewModel? = nil
    @Environment(\.maayanotNativeRoutingSession) private var session
    @Environment(\.maayanotReaderHasLanded) private var readerHasLanded

    var body: some View {
        // Read so that the witness measures itself again once the book has landed.
        let _ = readerHasLanded
        if let session,
           kind != .inspector || inspectorReader.map({ session.ownsInspectorReader($0) }) == true,
           let state = try? session.surface(kind) {
            NativeSurfaceWitness(surface: state, submissionID: session.submissionID,
                observeVisibility: { session.observeVisibility(for: state.destination, check: $0) },
                diagnose: { flags in
                    #if DEBUG
                    OtzariaFileLogger.shared.log("[NativeSurfaceWitness] destination=\(state.destination.rawValue) \(flags)")
                    #endif
                }) { evidence in
                    session.observe(evidence)
                    // A real original surface lifecycle publication may resume
                    // the retained entry command; polling never invokes this hook.
                    if kind == .search, evidence.isVisible { session.renderSearchEntryFromOriginalView() }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
#endif
