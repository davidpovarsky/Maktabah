#if os(iOS)
import SwiftUI
import HanlinChatPresentation

enum MaayanotHanlinLauncherDefaults {
    static let styleKey = "maayanot.hanlin.launcherStyle"
    static let visibleKey = "maayanot.hanlin.showLauncher"
}

/// Official Hanlin SDK launcher and presentation host (same pattern as LorvexMobileApp).
/// Connects `HanlinLauncher` + `.hanlinChatPresentation(controller:labels:)` to the
/// existing scene-owned `OtzariaHanlinChatOwner` without replacing its session or bridge logic.
struct MaayanotHanlinPresentationOverlay: ViewModifier {
    let owner: OtzariaHanlinChatOwner?
    @AppStorage(MaayanotHanlinLauncherDefaults.styleKey)
    private var launcherStyleRaw: String = HanlinLauncherStyle.floatingCapsule.rawValue
    @AppStorage(MaayanotHanlinLauncherDefaults.visibleKey)
    private var showLauncher: Bool = true
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale
    @State private var controller = HanlinChatPresentationController()
    @State private var quickDraft: String = ""
    @State private var pendingQuickPrompt: String?
    @State private var activeSessionID: UUID?

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var launcherStyle: HanlinLauncherStyle {
        let resolved = HanlinLauncherStyle(rawValue: launcherStyleRaw) ?? .floatingCapsule
        return resolved == .toolbarCapsule ? .floatingCapsule : resolved
    }

    private var labels: HanlinLauncherLabels {
        HanlinLauncherLabels(
            title: "Hanlin",
            ask: text("Ask Hanlin", "שאל את Hanlin"),
            placeholder: text("Ask about this passage…", "שאל על הסוגיה…"),
            send: text("Send", "שליחה"),
            close: text("Close", "סגירה"),
            sheet: text("Open in sheet", "פתיחה בחלון צף"),
            inspector: text("Open in inspector", "פתיחה בחלונית צד")
        )
    }

    private var bottomClearance: CGFloat {
        horizontalSizeClass == .compact ? 74 : 78
    }

    func body(content: Content) -> some View {
        let isOwnerPresented = owner?.isModalPresented == true
        return content
            .overlay(alignment: .bottomTrailing) {
                if owner != nil, showLauncher {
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
                    .padding(.trailing, 18)
                    .padding(.bottom, bottomClearance)
                }
            }
            .hanlinChatPresentation(controller: controller, labels: labels) { _ in
                if let owner, let session = owner.presentation {
                    OtzariaHanlinChatView(session: session, owner: owner)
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
                } else if controller.isPresented, owner?.presentation == nil {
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

/// Native Settings section for configuring the Hanlin SDK launcher (like Lorvex).
struct MaayanotHanlinLauncherSettingsSection: View {
    @AppStorage(MaayanotHanlinLauncherDefaults.styleKey)
    private var launcherStyleRaw: String = HanlinLauncherStyle.floatingCapsule.rawValue
    @AppStorage(MaayanotHanlinLauncherDefaults.visibleKey)
    private var showLauncher: Bool = true
    @Environment(\.locale) private var locale

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        Section(text("Hanlin Assistant", "עוזר Hanlin")) {
            Toggle(text("Show Floating Launcher", "הצג כפתור Hanlin צף"), isOn: $showLauncher)
            if showLauncher {
                Picker(text("Launcher Style", "סגנון כפתור"), selection: $launcherStyleRaw) {
                    Text(text("Floating Capsule", "קפסולה צפה"))
                        .tag(HanlinLauncherStyle.floatingCapsule.rawValue)
                    Text(text("Quick Composer", "שורת שאלה מהירה"))
                        .tag(HanlinLauncherStyle.quickComposer.rawValue)
                }
            }
        }
    }
}
#endif
