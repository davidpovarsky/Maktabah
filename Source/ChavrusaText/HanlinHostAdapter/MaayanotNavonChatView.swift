#if os(iOS)
import AI_Hanlin
import SwiftUI

/// The SDK's full chat in the app's window. The app adds only its colours, the list of
/// saved chats and a new chat; the composer, the model and connecting one are the SDK's.
struct MaayanotNavonChatView: View {
    @Bindable var chat: MaayanotNavonChat
    let coversReader: Bool
    @State private var showsHistory = false

    private var offersNewChat: Binding<Bool> {
        Binding(get: { chat.unplacedQuotation != nil }, set: { if !$0 { chat.unplacedQuotation = nil } })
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
                }
                .navigationDestination(isPresented: $showsHistory) { history }
        }
        .alert(String(localized: "There is already text in this chat"), isPresented: offersNewChat,
               presenting: chat.unplacedQuotation) { quotation in
            Button(String(localized: "New chat")) { chat.startNewChat(quotation: quotation) }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "The quotation can open in a new chat."))
        }
        .maayanotHanlinColors()
        .accessibilityIdentifier("navon-chat")
    }

    @ViewBuilder private var content: some View {
        if let conversation = chat.conversation {
            HanlinConversationView(hostedConversation: conversation)
                .hanlinOpenSource { chat.openSource($0.url, coversReader: coversReader) }
        } else if chat.isUnavailable {
            ContentUnavailableView(String(localized: "\(MaayanotName.hanlin.text) unavailable"), icon: .assistant,
                description: Text(String(localized: "The original study window is not ready. Try again from the reader.")))
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private var history: some View {
        if let namespace = chat.historyNamespace {
            HanlinHostedConversationListView(context: chat.application, namespace: namespace,
                selectedID: chat.conversation?.session.conversationID,
                onOpen: { id in showsHistory = false; chat.open(conversationID: id) },
                onDelete: { id in chat.deleted(id) })
                .navigationTitle(String(localized: "Conversations"))
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}
#endif
