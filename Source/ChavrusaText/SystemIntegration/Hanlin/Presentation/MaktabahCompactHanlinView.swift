#if os(iOS)
import SwiftUI
import HanlinChatUI
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinScriptUI

/// Compact composition of Hanlin's original chat shell, Morph composer, native
/// input and Markdown view. No alternate editor or Markdown implementation.
struct MaktabahCompactHanlinView: View {
    @Bindable var model: MaktabahCompactHanlinModel
    @Environment(\.dismiss) private var dismiss
    @State private var expanded = true
    @State private var activePage: String?
    @State private var editorHeight: CGFloat = 38
    @State private var inputHeight: CGFloat = 52
    @State private var toolbarHeight: CGFloat = 44
    @State private var composerHeight: CGFloat = 180

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                HanlinChatView(shell: .init(id: "hanlin.standard",
                    title: String(localized: "Ask about a passage", table: "SystemIntegration"))) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(model.response?.source.title ?? model.passageTitle).font(.headline)
                            Text(String(localized: "Only your question and this passage are sent to the selected saved model. No tools or conversation history are included.", table: "SystemIntegration"))
                                .font(.footnote).hanlinSecondaryForeground()
                            if let error = model.errorMessage {
                                HanlinChatErrorBanner(errorMessage: error)
                                    .accessibilityIdentifier("system-hanlin-error")
                            }
                            if model.isRunning {
                                ProgressView(model.progressText)
                                    .accessibilityIdentifier("system-hanlin-progress")
                            }
                            if let response = model.response {
                                Text(response.question).font(.headline)
                                HanlinMarkdownView(text: response.text)
                                    .accessibilityIdentifier("system-hanlin-response")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .safeAreaPadding(.bottom, composerHeight)
                    }
                } composer: {
                    composer(availableHeight: geometry.size.height)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { composerHeight = $0 }
                }
            }
            .navigationTitle(String(localized: "Ask about a passage", table: "SystemIntegration"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Close", table: "SystemIntegration")) {
                        model.cancel()
                        dismiss()
                    }
                    .accessibilityIdentifier("system-hanlin-close")
                }
            }
        }
        .onAppear { model.loadConnections() }
        .onDisappear { model.cancel() }
        .accessibilityIdentifier("system-hanlin-compact")
    }

    private func composer(availableHeight: CGFloat) -> some View {
        let budget = max(38, HanlinMorphGeometry.editorBudget(availableHeight: availableHeight,
            accessoryHeight: 0, inputHeight: inputHeight, editorHeight: editorHeight,
            toolbarHeight: toolbarHeight, isExpanded: expanded))
        return HanlinMorphComposer(isExpanded: $expanded, activePage: $activePage,
            availableHeight: availableHeight, accessoryHeight: 0, inputHeight: inputHeight,
            title: { _ in String(localized: "Question", table: "SystemIntegration") },
            subtitle: { _ in String(localized: "Saved model connection", table: "SystemIntegration") },
            backIdentifier: { _ in "system-hanlin-composer-back" },
            onOpen: { expanded = true }, onBackgroundTap: { expanded = false },
            onToolbarHeightChange: { toolbarHeight = $0 },
            home: {
                Picker(String(localized: "Saved model connection", table: "SystemIntegration"), selection: $model.connectionID) {
                    Text(String(localized: "Choose a connection", table: "SystemIntegration")).tag("")
                    ForEach(model.connections) { item in
                        Text(item.title + " · " + item.configuration.modelID).tag(item.id)
                    }
                }
                .disabled(model.isRunning)
                .accessibilityIdentifier("system-hanlin-connection")
                if model.connections.isEmpty {
                    Button(String(localized: "Reload connections", table: "SystemIntegration")) { model.loadConnections() }
                        .disabled(model.isRunning)
                }
            }, detail: { _ in EmptyView() }, input: {
                HStack(alignment: .bottom, spacing: 10) {
                    NativeMultilineTextEditor(text: Binding(get: { model.question }, set: model.updateQuestion), textHeight: $editorHeight,
                        placeholderText: String(localized: "Question", table: "SystemIntegration"),
                        maxHeight: budget, usesAutomaticLineLimits: true, onSendMessage: model.send,
                        readCurrentTextState: model.currentDraft)
                        .frame(height: min(editorHeight, budget))
                        .disabled(model.isRunning)
                        .accessibilityIdentifier("system-hanlin-question")
                    if model.isRunning {
                        Button(action: model.cancel) { Image(systemName: "stop.circle.fill").font(.title) }
                            .accessibilityLabel(String(localized: "Stop", table: "SystemIntegration"))
                            .accessibilityIdentifier("system-hanlin-stop")
                    } else {
                        Button(action: model.send) { Image(systemName: "arrow.up.circle.fill").font(.title) }
                            .disabled(!model.canSend)
                            .accessibilityLabel(String(localized: "Send question", table: "SystemIntegration"))
                            .accessibilityIdentifier("system-hanlin-send")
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
#endif
