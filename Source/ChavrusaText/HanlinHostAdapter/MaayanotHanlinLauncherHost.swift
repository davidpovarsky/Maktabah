#if os(iOS)
import SwiftUI
import HanlinChatPresentation
import HanlinLocalization

enum MaayanotHanlinLauncherDefaults {
    static let styleKey = "maayanot.hanlin.launcherStyle"
    static let visibleKey = "maayanot.hanlin.showLauncher"
}

/// Gives the SDK the names its own screens insert. Without it they say "Hanlin".
enum MaayanotHanlinNames {
    /// "Ask Navon", for the launcher and the reader's selection menus alike.
    static func ask(_ text: StudyWorkspaceText) -> String {
        text("Ask \(MaayanotName.hanlin.english)", "שאל את \(MaayanotName.hanlin.hebrew)")
    }

    static func giveToSDK() {
        HanlinHostNames.current = .init(
            assistant: MaayanotName.hanlin.text,
            // iOS Settings lists the app by this name, in each app language.
            application: Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? MaayanotName.appName.text)
    }

    /// The main chat's whole system prompt. Without the first sentence the model
    /// introduces itself by its own name. An agent the user configured already has
    /// a name in its prompt, so it is not given a second one.
    static func chatInstructions(agentPrompt: String?, hostRules: String) -> String {
        (agentPrompt ?? identityRule) + "\n\n" + hostRules
    }

    static var identityRule: String {
        "In this app your name is \(MaayanotName.hanlin.english) (in Hebrew: \(MaayanotName.hanlin.hebrew)); give it when asked who you are, but never deny being an AI, and if asked which model or provider you run on, answer truthfully or say you do not know."
    }
}

extension HanlinLauncherLabels {
    /// `title` heads the panel; `ask` is the toolbar button and the reader's menu row.
    static func maayanot(_ text: StudyWorkspaceText) -> Self {
        .init(
            title: text(.hanlin),
            ask: MaayanotHanlinNames.ask(text),
            placeholder: text("Ask about this passage…", "שאל על הסוגיה…"),
            send: text("Send", "שליחה"),
            close: text("Close", "סגירה"),
            sheet: text("Open in sheet", "פתיחה בחלון צף"),
            inspector: text("Open in inspector", "פתיחה בחלונית צד")
        )
    }
}

/// Lets each screen place the assistant button in its own system toolbar.
/// The SDK leaves placement and drawing to the host; the chat keeps one owner.
/// Comparable, so that rebuilding the same title does not refresh every screen.
@MainActor
struct MaayanotHanlinLaunchAction: @MainActor Equatable {
    let title: String
    let controller: HanlinChatPresentationController

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title == rhs.title && lhs.controller === rhs.controller
    }
}

private struct MaayanotHanlinLaunchActionKey: EnvironmentKey {
    static var defaultValue: MaayanotHanlinLaunchAction? { nil }
}

extension EnvironmentValues {
    var maayanotHanlinLaunch: MaayanotHanlinLaunchAction? {
        get { self[MaayanotHanlinLaunchActionKey.self] }
        set { self[MaayanotHanlinLaunchActionKey.self] = newValue }
    }
}

/// An ordinary toolbar button, so the system draws it like its neighbours.
struct MaayanotHanlinToolbarButton: View {
    @Environment(\.maayanotHanlinLaunch) private var launch

    var body: some View {
        if let launch {
            Button { launch.controller.present() } label: {
                Image(icon: .assistant)
            }
            .accessibilityLabel(launch.title)
            .help(launch.title)
            .accessibilityIdentifier("hanlin-launcher-toolbar")
        }
    }
}

/// The same button as the last row of the iPhone reader's menu, whose bottom bar has no room for it.
struct MaayanotHanlinReaderMenuRow: View {
    @Environment(\.maayanotHanlinLaunch) private var launch

    var body: some View {
        if UIDevice.current.userInterfaceIdiom == .phone, let launch {
            Divider()
            Button {
                // Like the menu's other rows: the chat opens once the menu is on its way out.
                DispatchQueue.main.async { launch.controller.present() }
            } label: {
                Label(launch.title, icon: .assistant)
            }
            .accessibilityIdentifier("hanlin-launcher-reader-menu")
        }
    }
}

/// Official Hanlin SDK launcher and presentation host (same pattern as LorvexMobileApp).
/// Connects `HanlinLauncher` + `.hanlinChatPresentation(controller:labels:)` to the
/// existing scene-owned `OtzariaHanlinChatOwner` without replacing its session or bridge logic.
struct MaayanotHanlinPresentationOverlay: ViewModifier {
    let owner: OtzariaHanlinChatOwner?
    @AppStorage(MaayanotHanlinLauncherDefaults.styleKey)
    private var launcherStyleRaw: String = HanlinLauncherStyle.toolbarCapsule.rawValue
    @AppStorage(MaayanotHanlinLauncherDefaults.visibleKey)
    private var showLauncher: Bool = true
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale
    @State private var controller = HanlinChatPresentationController(
        // The full screen has its own bar with the name; the old chat still needs the window's.
        configuration: .init(showsHeader: !MaayanotNavonScreen.isOn))
    @State private var quickDraft: String = ""
    @State private var pendingQuickPrompt: String?
    @State private var activeSessionID: UUID?

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var launcherStyle: HanlinLauncherStyle {
        HanlinLauncherStyle(rawValue: launcherStyleRaw) ?? .toolbarCapsule
    }

    private var labels: HanlinLauncherLabels { .maayanot(text) }

    private var bottomClearance: CGFloat {
        horizontalSizeClass == .compact ? 74 : 78
    }

    func body(content: Content) -> some View {
        let isOwnerPresented = owner?.isModalPresented == true
        let usesToolbar = launcherStyle == .toolbarCapsule
        return content
            .environment(\.maayanotHanlinLaunch, owner != nil && showLauncher && usesToolbar
                ? MaayanotHanlinLaunchAction(title: labels.ask, controller: controller) : nil)
            .overlay(alignment: .bottomTrailing) {
                if owner != nil, showLauncher, !usesToolbar {
                    HanlinLauncher(
                        style: launcherStyle,
                        controller: controller,
                        draft: $quickDraft,
                        labels: labels,
                        onQuickSubmit: { submitted in
                            let trimmed = submitted.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                pendingQuickPrompt = trimmed
                                quickDraft = ""
                            }
                            if !controller.isPresented {
                                controller.present()
                            }
                        }
                    )
                    .maayanotHanlinColors()
                    .padding(.trailing, 18)
                    .padding(.bottom, bottomClearance)
                }
            }
            .hanlinChatPresentation(controller: controller, labels: labels) { mode in
                if let navon = owner?.navon {
                    MaayanotNavonChatView(chat: navon, coversReader: mode == .sheet)
                } else if let owner, let session = owner.presentation {
                    OtzariaHanlinChatView(session: session, owner: owner, showsClose: false)
                        .onAppear {
                            applyPendingQuickPrompt(to: session)
                        }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onChange(of: controller.isPresented) { _, presented in
                guard let owner else { return }
                if let navon = owner.navon {
                    if !presented { navon.close() }
                    // A question typed in the launcher waits in the composer, unsent.
                    else if let prompt = pendingQuickPrompt { pendingQuickPrompt = nil; navon.open(draft: .init(text: prompt)) }
                    else if !navon.isPresented { navon.open() }
                    return
                }
                if presented {
                    if owner.presentation == nil {
                        owner.open()
                    }
                    activeSessionID = owner.presentation?.id
                    if let session = owner.presentation {
                        applyPendingQuickPrompt(to: session)
                    }
                } else {
                    let closingID = activeSessionID ?? owner.presentation?.id
                    owner.presentationBindingChanged(false, sessionID: closingID)
                    owner.didDismiss(sessionID: closingID)
                    activeSessionID = nil
                }
            }
            .onChange(of: isOwnerPresented) { _, ownerOpen in
                if ownerOpen {
                    activeSessionID = owner?.presentation?.id
                    if !controller.isPresented {
                        controller.present()
                    }
                } else if controller.isPresented {
                    // The owner lets go of its session only once this window is gone. Waiting
                    // for that here left the window open with a chat that no longer worked.
                    controller.dismiss()
                }
            }
    }

    private func applyPendingQuickPrompt(to session: OtzariaHanlinChatSession) {
        guard let prompt = pendingQuickPrompt, !prompt.isEmpty else { return }
        pendingQuickPrompt = nil
        if session.draft.isEmpty {
            session.updateDraftFromEditor(prompt)
        }
    }
}

/// One choice for the assistant button: whether it shows, and where.
struct MaayanotHanlinLauncherSettingsRow: View {
    @AppStorage(MaayanotHanlinLauncherDefaults.styleKey)
    private var launcherStyleRaw: String = HanlinLauncherStyle.toolbarCapsule.rawValue
    @AppStorage(MaayanotHanlinLauncherDefaults.visibleKey)
    private var showLauncher: Bool = true
    @Environment(\.locale) private var locale

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    /// Both saved values keep their meaning, so hiding remembers the place.
    private var choice: Binding<HanlinLauncherStyle?> {
        Binding(get: {
            showLauncher ? HanlinLauncherStyle(rawValue: launcherStyleRaw) ?? .toolbarCapsule : nil
        }, set: { style in
            if let style { launcherStyleRaw = style.rawValue }
            showLauncher = style != nil
        })
    }

    var body: some View {
        Picker(text("\(MaayanotName.hanlin.english) Button", "הכפתור של \(MaayanotName.hanlin.hebrew)"), selection: choice) {
            Text(text("In the Toolbar", "בסרגל הכלים")).tag(HanlinLauncherStyle?.some(.toolbarCapsule))
            Text(text("Floating", "צף")).tag(HanlinLauncherStyle?.some(.floatingCapsule))
            Text(text("Question Field", "שורת שאלה")).tag(HanlinLauncherStyle?.some(.quickComposer))
            Text(text("Hidden", "מוסתר")).tag(HanlinLauncherStyle?.none)
        }
        .accessibilityIdentifier("settings-assistant-button")
    }
}
#endif
