#if os(iOS)
import AI_Hanlin
import Foundation
import HanlinChatCore
import HanlinHostContracts

/// Brings the chats of the app's own old screen into Navon's list. It only reads the old
/// files: the old screen still uses them while the switch is off.
@MainActor
enum MaayanotNavonChatImport {
    /// A chat over the SDK's size limit. It stays in its file and is shown to read only.
    struct LongChat: Identifiable, Equatable {
        let id: UUID
        let title: String
    }

    /// Safe to repeat: the SDK remembers what it took in and what the reader then deleted.
    /// A file that cannot be read is skipped and tried again next time.
    static func run(from store: OtzariaHanlinConversationStore, namespace: HanlinConversationNamespace,
                    into application: HanlinApplicationContext) async -> [LongChat] {
        var long: [LongChat] = []
        for id in (try? store.savedIDs(namespace: namespace)) ?? [] {
            // Reading happens on the main actor, so the screen gets its turn between files.
            await Task.yield()
            guard !Task.isCancelled else { break }
            guard let saved = try? store.saved(id, namespace: namespace) else { continue }
            let chat = conversation(id, updatedAt: saved.updatedAt, history: saved.history, metadata: saved.metadata)
            if case .tooLarge = application.importHostedConversation(chat, in: namespace) {
                long.append(.init(id: id, title: chat.title ?? ""))
            }
        }
        return long
    }

    static func conversation(_ id: UUID, updatedAt: Date, history: OtzariaHanlinHistory,
                             metadata: HanlinConversationRecord?) -> HanlinHostedConversationImport {
        let finishedRuns = Set((metadata?.entries ?? []).compactMap { entry -> UUID? in
            if case .finished = entry.payload { entry.runID } else { nil }
        })
        let messages = history.messages.map { message -> HanlinHostedConversationImport.Message in
            guard message.role == "assistant" else {
                return .init(id: message.id, role: .user, text: message.content, date: message.timestamp)
            }
            let activities = history.activities.filter { $0.messageID == message.id }
            let cutOff = activities.contains {
                $0.isActive || status($0, is: "Interrupted") || status($0, is: "Stopped")
            }
            let run = history.structuredRuns?[message.id]
            return .init(id: message.id, role: .assistant, text: message.content, date: message.timestamp,
                modelName: metadata?.model?.modelID, reasoning: history.reasoning[message.id],
                sources: history.sources.filter { $0.messageID == message.id }.map {
                    .init(url: $0.destination, title: String(localized: "Open source"))
                },
                toolResults: activities.map { activity in
                    .init(title: activity.name, input: activity.arguments, output: activity.result, status: outcome(activity))
                },
                isUnfinished: message.content.isEmpty || cutOff || run.map { !finishedRuns.contains($0) } ?? false)
        }
        let title = history.messages.first { $0.role == "user" }?.content ?? history.draft
        return .init(conversationID: id, title: String(title.prefix(100)), lastEdited: updatedAt,
                     messages: messages, draft: history.draft)
    }

    private static func outcome(_ activity: OtzariaHanlinToolActivity) -> HanlinHostedConversationImport.ToolResult.Status {
        if activity.isActive || ["Interrupted", "Stopped", "Denied"].contains(where: { status(activity, is: $0) }) {
            return .interrupted
        }
        return status(activity, is: "Failed") ? .failed : .completed
    }

    /// The old chat saved the words on screen, in the language of that day.
    private static func status(_ activity: OtzariaHanlinToolActivity, is key: String) -> Bool {
        translations[key, default: [key]].contains(activity.status)
    }

    private static let translations: [String: Set<String>] = {
        let bundles = Bundle.main.localizations.compactMap {
            Bundle.main.path(forResource: $0, ofType: "lproj").flatMap(Bundle.init(path:))
        }
        return Dictionary(uniqueKeysWithValues: ["Interrupted", "Stopped", "Denied", "Failed"].map { key in
            (key, Set(bundles.map { $0.localizedString(forKey: key, value: key, table: nil) } + [key]))
        })
    }()
}
#endif
