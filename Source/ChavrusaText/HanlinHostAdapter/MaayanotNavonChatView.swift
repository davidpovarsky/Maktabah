#if os(iOS)
import AI_Hanlin
import HanlinChatCore
import HanlinChatPresentation
import HanlinHostContracts
import SwiftUI

/// The SDK's full chat in the app's window. The app adds only its colours, the list of
/// saved chats and a new chat; the composer, the model and connecting one are the SDK's.
struct MaayanotNavonChatView: View {
    @Bindable var chat: MaayanotNavonChat
    let coversReader: Bool
    /// The buttons that move the chat to the side column and back; none on iPhone.
    @Environment(\.hanlinChatPresentationControls) private var placement
    @State private var showsHistory = false
    @State private var longChat: MaayanotNavonChatImport.LongChat?

    private var offersNewChat: Binding<Bool> {
        Binding(get: { chat.unplacedDraft != nil }, set: { if !$0 { chat.unplacedDraft = nil } })
    }

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarLeading) {
                        Button { showsHistory = true } label: {
                            Label(String(localized: "Conversations"), icon: .conversationHistory)
                        }
                        .accessibilityIdentifier("navon-history")
                        Button { chat.startNewChat() } label: {
                            Label(String(localized: "New chat"), icon: .add)
                        }
                        .accessibilityIdentifier("navon-new-chat")
                    }
                    if let placement {
                        ToolbarItem(placement: .topBarTrailing) { placement }
                    }
                }
                .navigationDestination(isPresented: $showsHistory) {
                    history.navigationDestination(item: $longChat) { old in
                        MaayanotNavonLongChatView(messages: chat.messages(ofLongChat: old.id), title: old.title)
                    }
                }
        }
        .alert(String(localized: "There is already text in this chat"), isPresented: offersNewChat,
               presenting: chat.unplacedDraft) { draft in
            Button(String(localized: "New chat")) { chat.startNewChat(draft: draft) }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "The quotation can open in a new chat."))
        }
        // The window's only bar is this one, so it carries the name. The side column has two
        // more buttons in the same width, so there the options share the "…" menu.
        .hanlinConversationBar(assistantName: MaayanotName.hanlin.text, combinesOptions: !coversReader)
        .maayanotHanlinColors()
        .accessibilityIdentifier("navon-chat")
    }

    @ViewBuilder private var content: some View {
        if let conversation = chat.conversation {
            HanlinConversationView(hostedConversation: conversation)
                .hanlinOpenSource { chat.openSource($0.url, coversReader: coversReader) }
                .onAppear { chat.screenAppeared(conversation.session.id) }
                .onDisappear { chat.screenDisappeared(conversation.session.id) }
        } else if chat.isUnavailable {
            ContentUnavailableView(String(localized: "\(MaayanotName.hanlin.text) unavailable"), icon: .assistant,
                description: Text(String(localized: "The original study window is not ready. Try again from the reader.")))
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func longChats(in namespace: HanlinConversationNamespace) -> some View {
        if let long = chat.longChats[namespace] {
            Menu(String(localized: "Long chats, for reading only")) {
                ForEach(long) { old in Button(old.title) { longChat = old } }
            }
            .padding()
            // The list scrolls under this row, so without a background two texts lie on each other.
            // The bar material is almost white here, a pale band under a beige list.
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .appBackground))
            .accessibilityIdentifier("navon-long-chats")
        }
    }

    @ViewBuilder private var history: some View {
        if let namespace = chat.historyNamespace {
            HanlinHostedConversationListView(context: chat.application, namespace: namespace,
                selectedID: chat.conversation?.session.conversationID,
                onOpen: { id in showsHistory = false; chat.open(conversationID: id) },
                onDelete: { id in chat.deleted(id) })
                .safeAreaInset(edge: .bottom) { longChats(in: namespace) }
                .navigationTitle(String(localized: "Conversations"))
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// An old chat over the SDK's size limit, from its own file. Reading only.
private struct MaayanotNavonLongChatView: View {
    let messages: [HanlinChatMessage]
    let title: String

    var body: some View {
        List(messages) { message in
            VStack(alignment: .leading, spacing: 4) {
                if message.role == "assistant" { Text(MaayanotName.hanlin.text).font(.caption).foregroundStyle(.secondary) }
                Text(message.content).textSelection(.enabled)
            }
            .listRowBackground(Color(uiColor: .appCellBackground))
        }
        // This screen is the app's own, so the SDK does not colour it: it was white beside the beige chat.
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .appBackground))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What the old connection form held and the SDK's screen has no place for: book access,
/// and turning off a connection saved for Shortcuts. Saving a new one needs an address, a
/// model and a key, which the SDK keeps to itself, so that still needs the old screen.
struct MaayanotNavonSettingsRows: View {
    @AppStorage(OtzariaHanlinBookAccess.key) private var readsOpenBook = OtzariaHanlinBookAccess.defaultValue
    @State private var saved: [MaktabahHanlinConnectionScope: String] = [:]
    @State private var errorMessage: String?

    var body: some View {
        Toggle(String(localized: "Let the assistant read and search the open book"), isOn: $readsOpenBook)
            .accessibilityIdentifier("settings-navon-book-access")
            .task { load() }
        ForEach(saved.sorted { $0.value < $1.value }, id: \.key) { scope, title in
            LabeledContent {
                Button(String(localized: "Disable background use", table: "SystemIntegration"), role: .destructive) {
                    do { try MaktabahHanlinConnections.disable(scope); load() }
                    catch { errorMessage = MaktabahHanlinFailure.message(error) }
                }
            } label: {
                Text(title)
                Text(String(localized: "Shortcuts and extensions", table: "SystemIntegration"))
            }
        }
        if let errorMessage { Text(errorMessage).font(.footnote).foregroundStyle(.red) }
    }

    private func load() {
        do {
            // A connection that no longer loads must still be possible to turn off.
            saved = try Dictionary(uniqueKeysWithValues: MaktabahHanlinConnections.savedScopes().map {
                ($0, (try? MaktabahHanlinConnections.load($0).title)
                    ?? String(localized: "Shortcuts and extensions", table: "SystemIntegration"))
            })
            errorMessage = nil
        } catch { errorMessage = MaktabahHanlinFailure.message(error) }
    }
}
#endif
