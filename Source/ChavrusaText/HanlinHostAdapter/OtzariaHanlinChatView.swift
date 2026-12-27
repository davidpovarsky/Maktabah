#if os(iOS)
import SwiftUI
import UIKit
import ITorahSharedAccountAdapter
import HanlinChatCore
import HanlinChatUI
import HanlinLocalization
import HanlinScriptUI
import HanlinHostContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinPlatformContracts
import HanlinExternalBridgeUI
import AI_Hanlin

/// The actual native reader/global toolbar shares this scene's original owner.
struct OtzariaHanlinChatLaunchButton: View {
    let identifier: String
    @Environment(\.otzariaHanlinChatOwner) private var owner
    var body: some View {
        if let owner {
            Button { owner.open() } label: {
                Label(MaayanotName.studyChat.text, icon: .studyChat)
            }
            .accessibilityIdentifier(identifier)
        }
    }
}

struct OtzariaHanlinChatPresentationHost: ViewModifier {
    private struct DeploymentObservation: Hashable {
        let owner: ObjectIdentifier?
        let deployment: ObjectIdentifier?
        let active: Bool
    }
    private struct BridgeAvailability: Hashable {
        let scene: ObjectIdentifier
        let isActive: Bool
    }
    let owner: OtzariaHanlinChatOwner?
    let openSettings: @MainActor () -> Void
    @Environment(\.otzariaHanlinExternalDeployment) private var deployment
    @Environment(\.scenePhase) private var phase
    @State private var unavailableBridge = HanlinBridgeHostScene(
        appDisplayName: (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? MaayanotName.appName.english), deviceDisplayName: UIDevice.current.name)
    func body(content: Content) -> some View {
        let scene = owner?.bridgeScene ?? unavailableBridge
        return content
            .environment(\.otzariaHanlinChatOwner, owner)
            .environment(\.otzariaHanlinBridgeScene, scene)
            // One scene-lived P3 model stays ABOVE every original chat/Inspector
            // sheet. Closing a local chat cannot destroy its external factory.
            .safeAreaInset(edge: .top, spacing: 0) {
                // The original strip owns live-lease visibility and expiry.
                HanlinBridgeStatusStrip(snapshot: scene.snapshot, openSettings: openSettings)
                    .maayanotHanlinColors()
            }
            .task(id: ObjectIdentifier(scene)) { await scene.observe() }
            .task(id: BridgeAvailability(scene: ObjectIdentifier(scene), isActive: phase == .active)) {
                await scene.setAvailability(phase == .active ? .visible : .background)
            }
            .onDisappear { _ = scene.suspend() }
            .task(id: DeploymentObservation(owner: owner.map(ObjectIdentifier.init),
                                           deployment: deployment.map(ObjectIdentifier.init), active: phase == .active)) {
                guard phase == .active else { return }
                await owner?.configureExternalDeployment(deployment)
            }
            .modifier(MaayanotHanlinPresentationOverlay(owner: owner))
    }
}

/// Composition of the canonical SDK layout, Markdown/OpenUI, tool activity,
/// Morph composer and native editor. There is no host renderer or agent loop.
struct OtzariaHanlinChatView: View {
    @Bindable var session: OtzariaHanlinChatSession
    let owner: OtzariaHanlinChatOwner
    /// False in the SDK's window, whose own header already has a close button.
    var showsClose = true
    @State private var showsConnection = false
    @State private var showsCapabilities = false
    @State private var showsMCPSelection = false
    @State private var editingCapabilityID: UUID?
    @State private var expanded = false
    @State private var activePage: String?
    @State private var editorHeight: CGFloat = 38
    @State private var inputHeight: CGFloat = 52
    @State private var toolbarHeight: CGFloat = 0
    @State private var composerHeight: CGFloat = 70

    var body: some View {
        let catalogPresentationID = session.miniAppsCatalog?.id
        return NavigationStack {
            VStack(spacing: 0) {
                if let scope = session.currentWorkReadScope {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(scope.title).font(.subheadline)
                        Button(String(localized: "End book access"), icon: .endAccess) { owner.endCurrentWorkReadAccess(sessionID: session.id) }
                            .accessibilityIdentifier("otzaria-hanlin-end-book-access")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal).padding(.vertical, 8)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("otzaria-hanlin-book-access")
                }
                if let error = session.errorMessage { HanlinChatErrorBanner(errorMessage: error) }
                if let recovery = session.setupRecovery {
                    OtzariaHanlinSetupRecoveryView(choices: recovery.choices(hasOpenBook: session.currentWorkReadOffer != nil),
                        choose: session.recoverSetup)
                }
                if session.structuredAnswerRequiresReopen {
                    Text(String(localized: "Close and reopen this conversation to continue sending messages."))
                        .font(.footnote).hanlinSecondaryForeground()
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal).padding(.vertical, 8)
                        .accessibilityIdentifier("otzaria-hanlin-structured-reopen")
                }
                if session.isConfigured && !session.supportsModelTools {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "This model supports text only. Book access, tools, skills and MCP are unavailable for this connection."))
                        if !session.draftCapabilities.isEmpty {
                            Text(String(localized: "Remove the attached tools or skills to send with this model."))
                        }
                    }
                    .font(.footnote).hanlinSecondaryForeground()
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal).padding(.vertical, 8)
                    .accessibilityIdentifier("otzaria-hanlin-text-only-model")
                }
                if let request = session.assistantConsent.pending {
                    HanlinInlineToolApproval(requestID: request.id.uuidString, toolName: request.tool,
                        reviewText: String(decoding: request.originalArgumentsJSON ?? Data(), as: UTF8.self),
                        remembersDecision: request.remembersDecision) { allowed in
                            session.answerToolConsent(id: request.id, allowed: allowed)
                        }
                        .padding(.horizontal)
                        .accessibilityIdentifier("otzaria-hanlin-original-tool-approval")
                }
                if session.isConfigured || !session.messages.isEmpty || !session.draft.isEmpty {
                    GeometryReader { geometry in
                        HanlinChatView(shell: session.profile?.shell ?? .init(id: "hanlin.research", title: MaayanotName.studyChat.text)) {
                            transcript
                        } composer: {
                            composer(availableHeight: geometry.size.height)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { composerHeight = $0 }
                        }
                    }
                } else {
                    OtzariaHanlinConnectionView(session: session)
                }
            }
            .navigationTitle(MaayanotName.studyChat.text)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let services = session.assistantServices {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button(action: session.openMiniAppsCatalog) {
                                Label(MaayanotName.addOns.text, icon: .addOns)
                            }
                            .disabled(!session.canOpenMiniAppsCatalog)
                            .accessibilityIdentifier("otzaria-hanlin-miniapps-catalog")
                            Button {
                                if session.refreshCapabilityCatalog() {
                                    editingCapabilityID = nil; showsCapabilities = true
                                }
                            } label: {
                                Label(String(localized: "Tools and skills"), icon: .assistantSkills)
                            }
                            .disabled(!session.supportsModelTools)
                            .accessibilityIdentifier("otzaria-hanlin-choose-capabilities")
                            Button { showsMCPSelection = true } label: {
                                Label(String(localized: "MCP servers for this chat"), icon: .servers)
                            }
                            .disabled(!session.supportsModelTools)
                            .accessibilityIdentifier("otzaria-hanlin-mcp-selection")
                            NavigationLink {
                                HanlinAssistantSettingsView(service: services)
                                    .onDisappear { session.refreshCapabilityCatalog() }
                            } label: {
                                Label(String(localized: "Assistant settings"), icon: .settings)
                            }
                            .accessibilityIdentifier("otzaria-hanlin-assistant-settings")
                        } label: {
                            Label(String(localized: "Capabilities"), icon: .assistantTools)
                        }
                        .disabled(session.isStreaming || session.isConnecting)
                        .accessibilityIdentifier("otzaria-hanlin-capabilities-menu")
                    }
                }
                if !session.isConfigured && (!session.messages.isEmpty || !session.draft.isEmpty) {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(localized: "Connect")) { showsConnection = true }
                            .accessibilityIdentifier("otzaria-hanlin-reconnect")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        OtzariaHanlinHistoryView(owner: owner,
                            currentID: session.identity.conversationID, showsClose: showsClose, close: session.close)
                    } label: {
                        Label(String(localized: "Conversations"), icon: .conversationHistory)
                    }
                    .accessibilityIdentifier("otzaria-hanlin-history")
                }
                if showsClose {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Close"), action: session.close)
                            .accessibilityIdentifier("otzaria-hanlin-close")
                    }
                }
            }
        }
        .sheet(isPresented: $showsConnection) {
            NavigationStack {
                VStack(spacing: 0) {
                    if let error = session.errorMessage { HanlinChatErrorBanner(errorMessage: error) }
                    OtzariaHanlinConnectionView(session: session)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Close")) { showsConnection = false }
                    }
                }
            }
            // The sheet inherits the reader's font from hanlinHostSurfaceStyle below.
            // This is a settings form, so it uses the system font like the app's Settings.
            .environment(\.font, nil)
        }
        .sheet(isPresented: $showsCapabilities, onDismiss: { editingCapabilityID = nil }) {
            capabilitySelection
        }
        .sheet(isPresented: $showsMCPSelection, onDismiss: { session.refreshCapabilityCatalog() }) {
            if let services = session.assistantServices {
                MCPChatServerSheet(service: services.mcp, conversationID: session.identity.conversationID) { _ in
                    session.refreshCapabilityCatalog()
                }
            }
        }
        .sheet(item: Binding(
            get: { session.miniAppsCatalog?.id == catalogPresentationID ? session.miniAppsCatalog : nil },
            set: { [catalogPresentationID] value in
                if value == nil, let catalogPresentationID { session.dismissMiniAppsCatalog(catalogPresentationID) }
            }), onDismiss: { [catalogPresentationID] in
                if let catalogPresentationID { session.dismissMiniAppsCatalog(catalogPresentationID) }
            }) { catalog in
                OtzariaMiniAppsCatalogView(session: catalog)
            }
        .onChange(of: session.isConfigured) { _, value in if value { showsConnection = false } }
        .background {
            ReaderSceneIdentityReader { sceneID in owner.didMount(sceneID: sceneID, sessionID: session.id) }
                .frame(width: 0, height: 0).accessibilityHidden(true)
        }
        .environment(\.openURL, OpenURLAction { url in
            if ["maayanot", "maktabah"].contains(url.scheme?.lowercased() ?? "") {
                // Native destinations require the exact source row below.
                return .discarded
            }
            return ["https", "http"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
        })
        .hanlinHostSurfaceStyle(hostSurfaceDescriptor)
        // Outside the reader's surface, so the reader's paper stays the conversation's background.
        // Here and not at each mount: the inspector hosts this view in UIKit, which passes no environment.
        .maayanotHanlinColors()
        .accessibilityIdentifier("otzaria-hanlin-chat")
    }


    /// Read the original observable Reader preferences on every render. These
    /// current host tokens never replace a saved message profile or catalog.
    private var hostSurfaceDescriptor: HostSurfaceDescriptor {
        let reader = TextViewState.shared
        let nativeFont = reader.currentFont
        let installedFont = HostInstalledFont(postScriptName: nativeFont.fontName,
                                              basePointSize: Double(nativeFont.pointSize))
        let textToken: HostTypographyToken? = installedFont.isValid
            ? .init(.body, installedFont: installedFont) : nil
        let background = reader.backgroundColor
        func palette(dark: Bool, contrast: UIAccessibilityContrast) -> HostSurfacePalette {
            // A global chat in the opposite system scheme keeps the original
            // semantic colors; Reader-hosted chat inherits the Reader's scheme.
            guard background.isDark == dark else { return .init() }
            let traits = UITraitCollection(traitsFrom: [
                UITraitCollection(userInterfaceStyle: dark ? .dark : .light),
                UITraitCollection(accessibilityContrast: contrast)
            ])
            let color = background.nsColor.resolvedColor(with: traits)
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha),
                  [red, green, blue, alpha].allSatisfy(\.isFinite) else { return .init() }
            func byte(_ component: CGFloat) -> UInt8 {
                UInt8((min(1, max(0, component)) * 255).rounded())
            }
            return .init(background: .init(red: byte(red), green: byte(green),
                                          blue: byte(blue), alpha: byte(alpha)))
        }
        return .init(title: (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? MaayanotName.appName.english), systemImageName: MaayanotIcon.library.systemName,
                     palettes: .init(light: palette(dark: false, contrast: .normal),
                                     dark: palette(dark: true, contrast: .normal),
                                     increasedContrastLight: palette(dark: false, contrast: .high),
                                     increasedContrastDark: palette(dark: true, contrast: .high)),
                     typography: .init(body: textToken, source: textToken))
    }

    private var capabilitySelection: some View {
        NavigationStack {
            ScrollView {
                if let id = editingCapabilityID,
                   let attachment = session.draftCapabilities.first(where: { $0.id == id }),
                   let descriptor = session.capabilityCatalog.first(where: { $0.id == attachment.reference.id }) {
                    HanlinCapabilityConfigurationView(capability: descriptor,
                        attachment: Binding(
                            get: { session.draftCapabilities.first(where: { $0.id == id }) ?? attachment },
                            set: { session.updateCapability($0) }),
                        onDone: { showsCapabilities = false })
                } else {
                    HanlinCapabilityPicker(capabilities: session.capabilityCatalog,
                        attachments: session.draftCapabilities) { descriptor, actionID in
                        session.attachCapability(descriptor, actionID: actionID)
                        let selected = descriptor.makeAttachment(actionID: actionID)
                        if descriptor.configuration != nil || !descriptor.actions.isEmpty {
                            editingCapabilityID = session.draftCapabilities.first {
                                $0.selectionKey == selected.selectionKey
                            }?.id
                        } else { showsCapabilities = false }
                    }
                }
            }
            .padding()
            .hanlinHostScreen()
            .navigationTitle(String(localized: "Tools and skills"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Close")) { showsCapabilities = false }
                }
                if editingCapabilityID != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button(String(localized: "Choose capability")) { editingCapabilityID = nil }
                    }
                }
            }
        }
        .accessibilityIdentifier("otzaria-hanlin-capability-selection")
    }

    private var transcript: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(session.messages) { message in
                        VStack(alignment: .leading, spacing: 10) {
                            transcriptContent(message)
                                .environment(\.openURL, OpenURLAction { url in
                                    if ["maayanot", "maktabah"].contains(url.scheme?.lowercased() ?? "") {
                                        return session.requestNavigation(url, messageID: message.id) ? .handled : .discarded
                                    }
                                    return ["https", "http"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
                                })
                        }
                        .id(message.id)
                    }
                }
                .padding()
            }
            // Auto-follow must place the final message above the floating input.
            // Stack padding alone leaves source actions under the native editor.
            .safeAreaPadding(.bottom, composerHeight)
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("otzaria-hanlin-transcript")
            .onChange(of: session.messages.last?.content) { _, _ in
                if let last = session.messages.last { reader.scrollTo(last.id, anchor: .bottom) }
            }
            .onChange(of: session.structuredDisplayRevision) { _, _ in
                guard let last = session.messages.last, session.structuredRuns[last.id] != nil else { return }
                reader.scrollTo(last.id, anchor: .bottom)
            }
            .onChange(of: session.isStreaming) { _, isStreaming in
                guard !isStreaming, let last = session.messages.last,
                      session.sources.contains(where: { $0.messageID == last.id })
                        || session.structuredRuns[last.id] != nil else { return }
                reader.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func transcriptContent(_ message: HanlinChatMessage) -> some View {
        if message.role == "user" {
            HanlinChatMessageBubble(message: message, presentationMode: .full)
            if let selected = session.messageCapabilities[message.id] {
                HanlinCapabilityAttachmentChips(attachments: selected)
            }
        } else if let state = session.messageStates[message.id] {
            if let reasoning = session.reasoning[message.id], !reasoning.isEmpty {
                DisclosureGroup(String(localized: "Thinking"), isExpanded: Binding(
                    get: { state.expandedActivityIDs.contains("reasoning") },
                    set: { state.setExpanded($0, activityID: "reasoning") })) {
                    HanlinMarkdownView(text: reasoning)
                }
                .disclosureGroupStyle(HanlinMotionDisclosureStyle())
            }
            ForEach(session.activities.filter { $0.messageID == message.id }) { activity in
                DisclosureGroup(isExpanded: Binding(
                    get: { state.expandedActivityIDs.contains(activity.id) },
                    set: { state.setExpanded($0, activityID: activity.id) })) {
                    Text(activity.arguments).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                    if let result = activity.result { HanlinMarkdownView(text: result) }
                } label: {
                    HanlinToolActivityHeader(title: activity.name, status: activity.status,
                        symbol: MaayanotIcon.assistantTools.systemName, isActive: activity.isActive)
                }
                .disclosureGroupStyle(HanlinMotionDisclosureStyle())
            }
            if message.content.isEmpty && session.isStreaming && message.id == session.messages.last?.id
                && !session.visibleStructuredMessages.contains(message.id) {
                ProgressView().accessibilityLabel(String(localized: "Thinking"))
            }
            if session.structuredRuns[message.id] != nil {
                structuredAnswer(message)
            } else {
                ForEach(OpenUIInlineParts.split(message.content, identity: state.identity,
                    catalogs: state.profile.catalogs.map(\.reference),
                    isStreaming: session.isStreaming && message.id == session.messages.last?.id)) { part in
                    switch part.payload {
                    case .markdown(let text):
                        HanlinMarkdownView(text: text)
                        if session.canPrepareNoteDraft(messageID: message.id, partID: part.id) {
                            Button {
                                session.requestNoteDraft(messageID: message.id, partID: part.id)
                            } label: {
                                Label(String(localized: "Prepare note draft"), icon: .noteDraft)
                            }
                            .accessibilityIdentifier("otzaria-hanlin-note-draft-" + part.id)
                        }
                    case .openUI:
                        OpenUIBlock(part: part, state: state) { action in
                            try await session.performPresentationAction(action)
                        }
                    }
                }
            }
            sourceButtons(for: message.id)
        }
    }

    private func sourceButtons(for messageID: UUID) -> some View {
        let title = String(localized: "Open source")
        return ForEach(session.sources.filter { $0.messageID == messageID }) { source in
            Button {
                session.requestNavigation(source)
            } label: {
                Label(title, icon: .openBook)
            }
            .disabled(!session.canOpenSource(source))
            .accessibilityIdentifier("otzaria-hanlin-source-" + source.id.uuidString)
        }
    }

    @ViewBuilder
    private func structuredAnswer(_ message: HanlinChatMessage) -> some View {
        if let projection = session.structuredProjection(for: message) {
            ForEach(projection.parts) { part in
                switch part.content {
                case .markdown(let text):
                    HanlinMarkdownView(text: text)
                case .surface:
                    if let surface = projection.surface(for: part) {
                        HanlinA2UIProjectedResultView(projection: surface)
                            .disabled(!surface.isReadOnly && !session.canUseStructuredAnswer(messageID: message.id))
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("otzaria-hanlin-structured-" + part.id.uuidString)
                    } else { structuredUnavailable }
                case .unavailable:
                    structuredUnavailable
                }
            }
        } else {
            // A bounded historical renderer may omit older surfaces. Retain the
            // original text and say that its interactive content is unavailable.
            if !message.content.isEmpty { HanlinMarkdownView(text: message.content) }
            structuredUnavailable
        }
    }

    private var structuredUnavailable: some View {
        ContentUnavailableView(
            String(localized: "Content unavailable", bundle: HanlinLocalization.bundle),
            icon: .contentUnavailable,
            description: Text("This content could not be displayed.", bundle: HanlinLocalization.bundle)
        )
        .accessibilityIdentifier("otzaria-hanlin-structured-unavailable")
    }

    private func composer(availableHeight: CGFloat) -> some View {
        let budget = max(38, HanlinMorphGeometry.editorBudget(availableHeight: availableHeight,
            accessoryHeight: 0, inputHeight: inputHeight, editorHeight: editorHeight,
            toolbarHeight: toolbarHeight, isExpanded: expanded))
        return HanlinMorphComposer(
            isExpanded: $expanded, activePage: $activePage, availableHeight: availableHeight, accessoryHeight: 0,
            inputHeight: inputHeight,
            title: { _ in MaayanotName.studyChat.text },
            subtitle: { _ in String(localized: "Conversation appearance") },
            backIdentifier: { _ in "otzaria-hanlin-composer-back" },
            onOpen: { expanded = true },
            onBackgroundTap: { expanded = false },
            onToolbarHeightChange: { toolbarHeight = $0 },
            home: {
                Picker(String(localized: "Appearance"), icon: .appearance, selection: $session.selectedProfile) {
                    ForEach(session.presentationDescriptor.availableProfiles, id: \.reference) { profile in
                        Text(profile.shellID == "hanlin.research" ? String(localized: "Research") : String(localized: "Standard"))
                            .tag(profile.reference)
                    }
                }
                .disabled(session.isStreaming)
                .accessibilityIdentifier("otzaria-hanlin-profile-picker")
            }, detail: { _ in
                EmptyView()
            }, input: {
                VStack(spacing: 8) {
                    HanlinCapabilityAttachmentChips(attachments: session.draftCapabilities,
                        capabilities: session.capabilityCatalog,
                        onEdit: { attachment in
                            if session.refreshCapabilityCatalog() {
                                editingCapabilityID = attachment.id; showsCapabilities = true
                            }
                        },
                        onRemove: session.removeCapability)
                        .disabled(session.isStreaming)
                    HStack(alignment: .bottom, spacing: 10) {
                        NativeMultilineTextEditor(
                            text: Binding(
                                get: { [session] in session.draft },
                                set: { [session] in session.updateDraftFromEditor($0) }),
                            textHeight: $editorHeight,
                            placeholderText: String(localized: "Message"), maxHeight: budget,
                            usesAutomaticLineLimits: true, onSendMessage: session.send,
                            readCurrentTextState: { [session] in session.readCurrentDraftTextState() })
                            .frame(height: min(editorHeight, budget))
                            .accessibilityIdentifier("otzaria-hanlin-composer")
                        if session.isStreaming {
                            Button(action: session.stop) {
                                Image(icon: .stopAnswer).font(.title)
                            }
                            .accessibilityLabel(String(localized: "Stop"))
                            .accessibilityIdentifier("otzaria-hanlin-stop")
                        } else {
                            HanlinChatSendButton(canSend: session.canSend, isStreaming: false,
                                presentationMode: .full, action: session.send)
                                .accessibilityIdentifier("otzaria-hanlin-send")
                        }
                    }
                }
                .padding(10)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    guard height.isFinite, height > 1, abs(height - inputHeight) > 0.5 else { return }
                    inputHeight = height
                }
            })
            .padding(12)
    }
}

private struct OtzariaHanlinSetupRecoveryView: View {
    let choices: [OtzariaHanlinSetupRecovery.Choice]
    let choose: (OtzariaHanlinSetupRecovery.Choice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "The chat could not be connected with access to the open book."))
                .font(.subheadline)
            if choices.contains(.retryWithBook) {
                Button(String(localized: "Retry"), icon: .retry) { choose(.retryWithBook) }
                    .accessibilityIdentifier("otzaria-hanlin-setup-retry")
            }
            Button(String(localized: "Continue without book access"), icon: .noChoice) { choose(.continueWithoutBook) }
                .accessibilityIdentifier("otzaria-hanlin-setup-without-book")
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal).padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("otzaria-hanlin-setup-failed")
    }
}

/// An address or a key reads left to right in every language. While the field is
/// empty it shows only its placeholder, which belongs on the interface's side.
struct OtzariaHanlinLatinField: ViewModifier {
    let text: String
    @Environment(\.layoutDirection) private var interface

    static func direction(of text: String, interface: LayoutDirection) -> LayoutDirection {
        text.isEmpty ? interface : .leftToRight
    }

    func body(content: Content) -> some View {
        content.environment(\.layoutDirection, Self.direction(of: text, interface: interface))
    }
}

private struct OtzariaHanlinConnectionView: View {
    @Bindable var session: OtzariaHanlinChatSession
    @State private var endpoint = "https://api.openai.com/v1"
    @State private var model = ""
    @State private var credential = ""
    // On unless the user turned it off; see OtzariaHanlinBookAccess.
    @AppStorage(OtzariaHanlinBookAccess.key) private var readsOpenBook = OtzariaHanlinBookAccess.defaultValue
    @State private var allowBackgroundUse = false
    @State private var hasBackgroundConnection = false
    @State private var backgroundConnectionError: String?
    @State private var usesSavedModel = false
    @State private var usesSharedAccount = false
    @State private var sharedConnection = OtzariaHanlinSharedAccountConnection()
    @State private var catalogModel: HanlinApplicationModel?
    @State private var catalogModelID: UUID?
    @State private var catalogSurface: CatalogSurface?

    private var allowCurrentWorkRead: Bool {
        OtzariaHanlinBookAccess.shouldRequest(isOn: readsOpenBook,
            hasOpenBook: session.currentWorkReadOffer != nil,
            supportsTools: !usesSavedModel || catalogModel?.supportsTools == true)
    }

    private enum CatalogSurface: String, Identifiable {
        case picker, models, providers
        var id: String { rawValue }
    }

    var body: some View {
        HanlinHostForm {
            Section {
                Picker(String(localized: "Model connection"), selection: $usesSavedModel) {
                    Text(String(localized: "Temporary connection")).tag(false)
                    Text(String(localized: "Saved model")).tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(session.isConnecting || session.currentWorkReadScope != nil)
                .accessibilityIdentifier("otzaria-hanlin-connection-kind")
            }
            if usesSavedModel {
                Section {
                    Button {
                        if session.prepareModelCatalog() { catalogSurface = .picker }
                    } label: {
                        HStack {
                            Label { Text("Models", bundle: HanlinLocalization.bundle) } icon: {
                                Image(icon: .model)
                            }
                            Spacer()
                            if let catalogModel { Text(catalogModel.displayName).hanlinSecondaryForeground() }
                        }
                    }
                    .accessibilityIdentifier("otzaria-hanlin-original-model-picker")
                    if let catalogModel {
                        Text(catalogModel.provider + " · " + catalogModel.baseModelID)
                            .font(.caption).hanlinSecondaryForeground()
                        if !catalogModel.supportsTools {
                            Text(String(localized: "This model supports text only. Book access, tools, skills and MCP are unavailable for this connection."))
                                .font(.footnote).hanlinSecondaryForeground()
                                .accessibilityIdentifier("otzaria-hanlin-selected-text-only-model")
                        }
                        Button(String(localized: "Connect"), icon: .connect) {
                            session.configureCatalogModel(catalogModel.id, allowCurrentWorkRead: allowCurrentWorkRead)
                        }
                        .disabled(session.isConnecting || session.currentWorkReadScope != nil)
                        .accessibilityIdentifier("otzaria-hanlin-original-model-connect")
                    }
                    HStack {
                        Button {
                            if session.prepareModelCatalog() { catalogSurface = .models }
                        } label: {
                            Label { Text("Models", bundle: HanlinLocalization.bundle) } icon: { Image(icon: .model) }
                        }
                        .accessibilityIdentifier("otzaria-hanlin-original-models")
                        Spacer()
                        Button {
                            if session.prepareModelCatalog() { catalogSurface = .providers }
                        } label: { Label(String(localized: "Providers"), icon: .provider) }
                        .accessibilityIdentifier("otzaria-hanlin-original-providers")
                    }
                    .buttonStyle(.borderless)
                    Text(String(localized: "Saved models and provider keys use \(MaayanotName.hanlin.text)’s original settings for this app. Selecting a model does not send a message."))
                        .font(.footnote)
                } header: {
                    Text("Models", bundle: HanlinLocalization.bundle).hanlinHostSecondaryText()
                }
                .disabled(session.isConnecting || session.currentWorkReadScope != nil)
            } else {
                Section(header: Text(String(localized: "Model connection")).hanlinHostSecondaryText()) {
                    Toggle(OtzariaHanlinSharedAccountConnection.text("Use a shared iTorah account"), icon: .sharedAccount, isOn: $usesSharedAccount)
                        .disabled(session.isConnecting || session.currentWorkReadScope != nil)
                        .accessibilityIdentifier("otzaria-hanlin-use-shared-account")
                    if usesSharedAccount {
                        OtzariaHanlinSharedAccountFields(connection: sharedConnection) {}
                        .disabled(session.isConnecting || session.currentWorkReadScope != nil)
                    } else {
                        TextField(String(localized: "Service address"), text: $endpoint)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .modifier(OtzariaHanlinLatinField(text: endpoint))
                            .accessibilityIdentifier("otzaria-hanlin-service-address")
                    }
                    TextField(String(localized: "Model"), text: $model)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("otzaria-hanlin-model")
                    if !usesSharedAccount {
                        SecureField(String(localized: "API key"), text: $credential)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .modifier(OtzariaHanlinLatinField(text: credential))
                            .accessibilityIdentifier("otzaria-hanlin-api-key")
                    }
                    Button(String(localized: "Connect"), icon: .connect) {
                        if usesSharedAccount {
                            sharedConnection.connect(modelID: model) { connection in
                                connection.withAPIKey { key in
                                    session.configure(endpoint: connection.endpoint.absoluteString,
                                        modelID: connection.modelID, credential: key,
                                        allowCurrentWorkRead: allowCurrentWorkRead, allowBackgroundUse: false)
                                }
                            }
                        } else {
                            session.configure(endpoint: endpoint, modelID: model, credential: credential,
                                allowCurrentWorkRead: allowCurrentWorkRead, allowBackgroundUse: allowBackgroundUse)
                        }
                        credential = ""
                    }
                    .disabled(session.isConnecting || session.currentWorkReadScope != nil
                        || (usesSharedAccount && sharedConnection.selectedAccount == nil))
                    .accessibilityIdentifier("otzaria-hanlin-connect")
                }
            }
            if (!usesSavedModel && !usesSharedAccount) || hasBackgroundConnection || backgroundConnectionError != nil
                || MaayanotHanlinConnectionLifecycle.shared.errorMessage != nil {
                Section(header: Text(String(localized: "Shortcuts and extensions", table: "SystemIntegration")).hanlinHostSecondaryText()) {
                    if !usesSavedModel && !usesSharedAccount {
                        Toggle(String(localized: "Save this connection for Shortcuts and extensions", table: "SystemIntegration"), icon: .save,
                            isOn: $allowBackgroundUse)
                            .disabled(session.isConnecting)
                            .accessibilityIdentifier("system-hanlin-allow-background")
                        Text(String(localized: "When enabled, your question and chosen passage can be sent to this model while the app is closed. The key is saved on this device for this study profile, group and library, and is available only while the device is unlocked.", table: "SystemIntegration"))
                            .font(.footnote)
                    }
                    if hasBackgroundConnection {
                        Button(String(localized: "Disable background use", table: "SystemIntegration"), icon: .disconnect, role: .destructive) {
                            do {
                                try session.disableBackgroundConnection()
                                hasBackgroundConnection = false
                                allowBackgroundUse = false
                                backgroundConnectionError = nil
                            } catch { backgroundConnectionError = MaayanotHanlinFailure.message(error) }
                        }
                        .disabled(session.isConnecting)
                        .accessibilityIdentifier("system-hanlin-disable-background")
                        Text(String(localized: "Disabling prevents further background requests with this connection. The saved key remains protected on this device.", table: "SystemIntegration"))
                            .font(.footnote)
                    }
                    if let backgroundConnectionError { Text(backgroundConnectionError).font(.footnote).foregroundStyle(.red) }
                    if let error = MaayanotHanlinConnectionLifecycle.shared.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(.red)
                        Button(String(localized: "Retry updating saved connections", table: "SystemIntegration"), icon: .retry) {
                            MaayanotHanlinConnectionLifecycle.shared.retry()
                        }
                        .accessibilityIdentifier("system-hanlin-retry-connections")
                    }
                }
            }
            if let scope = session.currentWorkReadOffer, session.currentWorkReadScope == nil {
                Section {
                    Text(scope.title).font(.headline)
                        .accessibilityIdentifier("otzaria-hanlin-consent-book-title")
                    Text(ActionAppIdentityBridge.appBackend(scope.workRef.backend).maayanotName.text).hanlinSecondaryForeground()
                    Toggle(String(localized: "Let the assistant read and search the open book"), icon: .openBook, isOn: $readsOpenBook)
                        .disabled(session.isConnecting)
                        .accessibilityIdentifier("otzaria-hanlin-allow-current-book")
                } header: {
                    Text(String(localized: "Book access"))
                        .accessibilityIdentifier("otzaria-hanlin-current-book-consent").hanlinHostSecondaryText()
                }
            } else if session.currentWorkReadScope == nil {
                Section(header: Text(String(localized: "Book access")).hanlinHostSecondaryText()) {
                    // No switch here: it would be on and do nothing.
                    if let title = session.openBookTitle {
                        Text(title).font(.headline)
                        Text(String(localized: "The assistant can’t read this book."))
                            .accessibilityIdentifier("otzaria-hanlin-book-unreadable")
                    } else {
                        Text(String(localized: "No book is open."))
                    }
                }
            }
            Section {
                Text(String(localized: "This conversation uses your messages and permitted catalog metadata. Book selections are not shared."))
                if usesSavedModel {
                    Text(String(localized: "Conversations are saved for this study profile, group and library."))
                } else if usesSharedAccount {
                    Text(OtzariaHanlinSharedAccountConnection.text("This chat uses the selected shared account until it closes. Changes in iTorah Settings apply when you connect again."))
                } else if allowBackgroundUse || hasBackgroundConnection {
                    Text(String(localized: "The chat stays in this study profile, group and library. Background access uses only the connection you explicitly save here.", table: "SystemIntegration"))
                } else {
                    Text(String(localized: "Conversations are saved for this study profile, group and library. Your API key lasts only until you close this chat."))
                }
            }
        }
        .accessibilityIdentifier("otzaria-hanlin-connection-form")
        .onChange(of: usesSavedModel) { _, _ in
            allowBackgroundUse = false
        }
        .onChange(of: usesSharedAccount) { _, isShared in
            allowBackgroundUse = false
            credential = ""
            if isShared { sharedConnection.refresh() }
            else { sharedConnection.selectProvider(nil) }
        }
        .sheet(item: $catalogSurface) { surface in
            if let context = session.modelCatalog {
                NavigationStack {
                    Group {
                        switch surface {
                        case .picker:
                            HanlinModelPickerView(context: context, selection: $catalogModelID) { model in
                                guard !session.isConnecting, session.prepareModelCatalog() else { return }
                                catalogModel = model
                                catalogSurface = nil
                            }
                        case .models:
                            HanlinApplicationPanelView(context: context, panel: .models)
                        case .providers:
                            HanlinApplicationPanelView(context: context, panel: .providers)
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(String(localized: "Close")) { catalogSurface = nil }
                        }
                    }
                }
                .accessibilityIdentifier("otzaria-hanlin-original-catalog-" + surface.rawValue)
            }
        }
        .onAppear {
            hasBackgroundConnection = session.hasBackgroundConnection()
#if DEBUG && targetEnvironment(simulator)
            prefillLiveAcceptanceConnectionIfRequested()
#endif
        }
        .onDisappear { credential = ""; catalogSurface = nil }
    }

#if DEBUG && targetEnvironment(simulator)
    /// Uses the same one-use private-input pattern as the pinned Hanlin app.
    /// This only fills the existing form; Connect, consent and Send stay native.
    private func prefillLiveAcceptanceConnectionIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["OTZARIA_HANLIN_LIVE_PROVIDER_CASE"] == "1",
              let nonce = environment["OTZARIA_HANLIN_LIVE_NONCE"], UUID(uuidString: nonce) != nil else { return }
        let manager = FileManager.default
        do {
            let support = try manager.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: false)
            let file = support.appendingPathComponent("OtzariaHanlinLiveProviderAcceptance/provider.json")
            // Reopening the original form never restores a consumed credential.
            guard manager.fileExists(atPath: file.path) else { return }
            let attributes = try manager.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= 8192,
                  ((attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0) == 0o600,
                  let input = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: String],
                  Set(input.keys) == ["nonce", "apiKey", "model", "endpoint"],
                  input["nonce"] == nonce,
                  input["endpoint"] == "https://generativelanguage.googleapis.com/v1beta/openai/",
                  let configuredModel = input["model"], configuredModel.utf8.count <= 128,
                  configuredModel.range(of: #"\Agemini-[a-z0-9][a-z0-9._-]*\z"#, options: .regularExpression) != nil,
                  let key = input["apiKey"], !key.isEmpty, key.utf8.count <= 4096 else {
                fatalError("The private live-acceptance input is unavailable")
            }
            try manager.removeItem(at: file)
            endpoint = "https://generativelanguage.googleapis.com/v1beta/openai/"
            model = configuredModel
            credential = key
            OtzariaHanlinConnectionDiagnostic.beginOwnedLiveInput(nonce: nonce)
        } catch {
            // Do not print parser errors, input bytes or account fields.
            fatalError("The private live-acceptance input could not be consumed")
        }
    }
#endif
}
private struct OtzariaHanlinHistoryView: View {
    let owner: OtzariaHanlinChatOwner
    let currentID: UUID
    let showsClose: Bool
    let close: () -> Void
    @State private var rows: [OtzariaHanlinConversationSummary] = []
    @State private var error: String?
    @State private var pendingDelete: OtzariaHanlinConversationSummary?
    var body: some View {
        HanlinHostList {
            if let error { Text(error).foregroundStyle(.red) }
            if rows.isEmpty && error == nil {
                ContentUnavailableView(String(localized: "No saved conversations"), icon: .conversations)
            }
            ForEach(rows) { row in
                Button {
                    do { try owner.selectHistory(row.id) }
                    catch { self.error = String(localized: "This conversation could not be opened in the current study group.") }
                } label: {
                    VStack(alignment: .leading) {
                        Text(row.title.isEmpty ? String(localized: "Untitled conversation") : row.title).lineLimit(2)
                        Text(row.updatedAt, style: .date).font(.caption).hanlinSecondaryForeground()
                    }
                }
                .accessibilityIdentifier("otzaria-hanlin-saved-" + row.id.uuidString)
                .swipeActions {
                    if row.id != currentID {
                        Button(String(localized: "Delete"), icon: .delete, role: .destructive) { pendingDelete = row }
                    }
                }
            }
        }
        .navigationTitle(String(localized: "Conversations"))
        .toolbar {
            if showsClose {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "Close"), action: close)
                        .accessibilityIdentifier("otzaria-hanlin-close")
                }
            }
        }
        .accessibilityIdentifier("otzaria-hanlin-history-list")
        .onAppear(perform: reload)
        .confirmationDialog(String(localized: "Delete this conversation?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible) {
                if let row = pendingDelete {
                    Button(String(localized: "Delete"), role: .destructive) {
                        do { try owner.deleteHistory(row); pendingDelete = nil; reload() }
                        catch { self.error = String(localized: "The conversation changed or could not be deleted. Reload the list before retrying.") }
                    }
                }
            }
    }
    private func reload() {
        do { rows = try owner.history(); error = nil }
        catch { self.error = String(localized: "Saved conversations are unavailable. Existing data has been preserved.") }
    }
}
#endif
