import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Supply only admitted peers from the canonical room roster.
public struct MeetingChatPeer: Identifiable, Equatable, Sendable {
    public let identity: String
    public let displayName: String
    public var id: String { identity }
    public init(identity: String, displayName: String) {
        self.identity = identity; self.displayName = displayName
    }
}

/// Explicit context for a host-selected file or source.
public struct MeetingChatAudience: Equatable, Sendable {
    public let roomID: String
    public let recipientIdentity: String?
    public init(roomID: String, recipientIdentity: String? = nil) {
        self.roomID = roomID; self.recipientIdentity = recipientIdentity
    }
    var isValid: Bool {
        StudyShareContract.isBoundedID(roomID) &&
            recipientIdentity.map({ StudyShareContract.isBoundedID($0) }) != false
    }
}

/// Return from the original host's authorized picker. This contains no URL or credentials.
/// It is a UI selection, not a replacement for canonical server authorization.
public struct MeetingChatFileSelection: Equatable, Identifiable, Sendable {
    public let fileID: String
    public let title: String
    public let audience: MeetingChatAudience
    public let expiresAt: Date
    public var id: String { fileID }
    public init(fileID: String, title: String, audience: MeetingChatAudience, expiresAt: Date) {
        self.fileID = fileID; self.title = title; self.audience = audience; self.expiresAt = expiresAt
    }
}

/// The host resolves the actual chosen source, content rights and canonical expiry.
public struct MeetingChatSourceSelection: Equatable, Sendable {
    public let source: MeetingChatSource
    public let title: String
    public let audience: MeetingChatAudience
    public let expiresAt: Date
    public init(source: MeetingChatSource, title: String, audience: MeetingChatAudience, expiresAt: Date) {
        self.source = source; self.title = title; self.audience = audience; self.expiresAt = expiresAt
    }
}

public enum MeetingChatSelectionFailure: Error, Equatable, Sendable {
    case invalidReference, wrongRoom, wrongRecipient, expired, tooManyFiles, duplicateFile
}

/// Rechecked at send time, including after an asynchronous picker. A private selection never
/// silently becomes a room-wide attachment. Every send is also authorized by the existing API.
public enum MeetingChatSelectionPolicy {
    public static func fileIDs(_ files: [MeetingChatFileSelection], for audience: MeetingChatAudience,
                               now: Date = Date()) throws -> [String] {
        guard audience.isValid else { throw MeetingChatSelectionFailure.invalidReference }
        guard files.count <= 8 else { throw MeetingChatSelectionFailure.tooManyFiles }
        guard Set(files.map(\.fileID)).count == files.count else { throw MeetingChatSelectionFailure.duplicateFile }
        for file in files {
            try validate(file.audience, expected: audience, expiresAt: file.expiresAt, now: now)
            guard StudyShareContract.isBoundedID(file.fileID), validTitle(file.title) else {
                throw MeetingChatSelectionFailure.invalidReference
            }
        }
        return files.map(\.fileID)
    }
    public static func source(_ selection: MeetingChatSourceSelection?, for audience: MeetingChatAudience,
                              now: Date = Date()) throws -> MeetingChatSource? {
        guard audience.isValid else { throw MeetingChatSelectionFailure.invalidReference }
        guard let selection else { return nil }
        try validate(selection.audience, expected: audience, expiresAt: selection.expiresAt, now: now)
        guard selection.source.isValid, validTitle(selection.title) else {
            throw MeetingChatSelectionFailure.invalidReference
        }
        return selection.source
    }
    private static func validate(_ actual: MeetingChatAudience, expected: MeetingChatAudience,
                                 expiresAt: Date, now: Date) throws {
        guard actual.isValid, expected.isValid, now.timeIntervalSince1970.isFinite,
              expiresAt.timeIntervalSince1970.isFinite else { throw MeetingChatSelectionFailure.invalidReference }
        guard actual.roomID == expected.roomID else { throw MeetingChatSelectionFailure.wrongRoom }
        guard actual.recipientIdentity == expected.recipientIdentity else { throw MeetingChatSelectionFailure.wrongRecipient }
        guard expiresAt > now else { throw MeetingChatSelectionFailure.expired }
    }
    private static func validTitle(_ title: String) -> Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.utf8.count <= 1000 &&
            !title.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}

/// The host rechecks the chosen file's canonical grant, expiry and integrity before opening.
public struct MeetingChatFileOpenRequest: Equatable, Sendable {
    public let roomID: String
    public let messageID: String
    public let fileID: String
    public let senderIdentity: String
    public let recipientIdentity: String?
}
/// Resolve exact source identity through the original content adapter and native reader.
public struct MeetingChatSourceOpenRequest: Equatable, Sendable {
    public let roomID: String
    public let messageID: String
    public let source: MeetingChatSource
    public let senderIdentity: String
    public let recipientIdentity: String?
}

private struct ChatPanelText {
    let hebrew: Bool
    init(locale: Locale) { hebrew = locale.language.languageCode?.identifier == "he" }
    func callAsFunction(_ en: String, _ he: String) -> String { hebrew ? he : en }
}
private struct ChatBottomPreference: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Optional UI for the canonical controller. The host owns it above navigation and explicitly
/// revokes it when room access ends. Panel collapse never disconnects LiveKit or replaces a reader.
@MainActor
public struct MeetingChatPanel: View {
    public typealias FilePicker = @MainActor (MeetingChatAudience) async throws -> [MeetingChatFileSelection]
    public typealias SourcePicker = @MainActor (MeetingChatAudience) async throws -> MeetingChatSourceSelection?
    public typealias FileOpener = @MainActor (MeetingChatFileOpenRequest) async throws -> Void
    public typealias SourceOpener = @MainActor (MeetingChatSourceOpenRequest) async throws -> Void

    @ObservedObject private var controller: MeetingChatController
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var composerFocused: Bool
    @State private var searchText: String
    @State private var pinnedOnly = false
    @State private var reply: MeetingChatMessage?
    @State private var editing: MeetingChatMessage?
    @State private var editText = ""
    @State private var files: [MeetingChatFileSelection] = []
    @State private var selectedSource: MeetingChatSourceSelection?
    @State private var pendingDeletion: MeetingChatMessage?
    @State private var localFailure = false
    @State private var dismissedFailure: MeetingChatFailure?
    @State private var atBottom = true
    @State private var lastReadSequence: Int64 = 0
    @State private var selectionGeneration = UUID()
    @State private var operationID: UUID?
    @State private var operation: Task<Void, Never>?
    @State private var readID: UUID?
    @State private var readOperation: Task<Void, Never>?
    @State private var typingOperation: Task<Void, Never>?
    @State private var present = false

    private let peers: [MeetingChatPeer]
    private let automaticallyStart: Bool
    private let chooseFiles: FilePicker?
    private let chooseSource: SourcePicker?
    private let openFile: FileOpener?
    private let openSource: SourceOpener?
    private let fileTitle: (String) -> String?
    private let sourceTitle: (MeetingChatSource) -> String?
    private let mayCopy: (MeetingChatMessage) -> Bool
    private let bottomID = "meeting-chat-bottom"
    private let scrollSpace = "meeting-chat-scroll"

    public init(controller: MeetingChatController, peers: [MeetingChatPeer] = [],
                automaticallyStart: Bool = true,
                chooseFiles: FilePicker? = nil, chooseSource: SourcePicker? = nil,
                openFile: FileOpener? = nil, openSource: SourceOpener? = nil,
                fileTitle: @escaping (String) -> String? = { _ in nil },
                sourceTitle: @escaping (MeetingChatSource) -> String? = { _ in nil },
                mayCopy: @escaping (MeetingChatMessage) -> Bool = { $0.source == nil && $0.attachments.isEmpty }) {
        self.controller = controller; self.peers = peers; self.automaticallyStart = automaticallyStart
        self.chooseFiles = chooseFiles; self.chooseSource = chooseSource
        self.openFile = openFile; self.openSource = openSource
        self.fileTitle = fileTitle; self.sourceTitle = sourceTitle; self.mayCopy = mayCopy
        _searchText = State(initialValue: controller.query)
    }

    private var t: ChatPanelText { ChatPanelText(locale: locale) }
    private var audience: MeetingChatAudience {
        .init(roomID: controller.roomID, recipientIdentity: controller.recipientIdentity)
    }
    private var busy: Bool { operationID != nil }
    private var terminal: Bool { controller.failure?.terminalSession == true }
    private var usablePeers: [MeetingChatPeer] {
        var seen = Set<String>()
        return peers.filter {
            $0.identity != controller.identity && StudyShareContract.isBoundedID($0.identity) &&
                seen.insert($0.identity).inserted
        }
    }
    private var recipientAvailable: Bool {
        controller.recipientIdentity.map { selected in usablePeers.contains { $0.identity == selected } } ?? true
    }
    private var rows: [MeetingChatMessage] {
        controller.visibleMessages.filter { !pinnedOnly || $0.pinned }
    }
    private var canCompose: Bool { controller.active && !terminal && recipientAvailable && !busy }
    private var canSend: Bool {
        guard canCompose else { return false }
        if editing != nil { return !editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !controller.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !files.isEmpty || selectedSource != nil
    }
    private var composeText: Binding<String> {
        Binding(get: { editing == nil ? controller.draft : editText }, set: { value in
            if editing != nil {
                guard value.utf8.count <= 8000 else { localFailure = true; return }
                editText = value
            } else {
                do { try controller.updateDraft(value); localFailure = false; announceTyping(!value.isEmpty) }
                catch { localFailure = true }
            }
        })
    }
    private var recipientBinding: Binding<String> {
        Binding(get: { controller.recipientIdentity ?? "" }, set: { value in
            do {
                try controller.setRecipient(value.isEmpty ? nil : value)
                clearSelection(); searchText = ""; pinnedOnly = false; resetRead()
            } catch { localFailure = true }
        })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            #if canImport(iTorahBoardApple) && (os(iOS) || os(macOS))
            if #available(iOS 27, macOS 27, *), controller.active, !terminal,
               let api = controller.boardClient {
                MeetingBoardEntry(api: api, roomID: controller.roomID, identity: controller.identity,
                                  room: controller.boardRoom)
                #if canImport(iTorah3DApple)
                MeetingSceneEntry(api: api, roomID: controller.roomID, identity: controller.identity,
                                  room: controller.boardRoom)
                #endif
            }
            #endif
            Divider()
            status
            GeometryReader { geometry in
                ScrollViewReader { proxy in
                    history(proxy: proxy, height: geometry.size.height)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(t("Meeting chat", "צ׳אט הלימוד"))
        .onAppear { present = true }
        .task {
            guard automaticallyStart, !controller.active, !controller.loading else { return }
            do { try await controller.start() }
            catch is CancellationError {}
            catch { if present { localFailure = true } }
        }
        .task(id: controller.active ? searchText : nil) {
            guard controller.active else { return }
            do {
                try await Task.sleep(nanoseconds: 250_000_000)
                try Task.checkCancellation()
                try await controller.search(searchText)
            } catch is CancellationError {}
            catch { if present { localFailure = true } }
        }
        .onChange(of: controller.recipientIdentity) { _ in
            clearSelection(); resetRead()
        }
        .onChange(of: controller.failure) { failure in
            if failure == nil { dismissedFailure = nil }
        }
        .onChange(of: controller.active) { active in
            if !active {
                clearSelection(); searchText = ""; pinnedOnly = false
                operation?.cancel(); operation = nil; operationID = nil; resetRead()
            }
        }
        .onDisappear {
            present = false
            operation?.cancel(); operation = nil; operationID = nil; resetRead()
            typingOperation?.cancel(); typingOperation = nil; clearSelection()
            // Canonical controller and the original call remain host-owned.
            Task { @MainActor in try? await controller.setTyping(false) }
        }
        .confirmationDialog(t("Delete this message?", "למחוק את ההודעה?"),
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible) {
                if let message = pendingDeletion {
                    Button(t("Delete message", "מחק הודעה"), role: .destructive) {
                        pendingDeletion = nil; run { try await controller.delete(message) }
                    }
                }
                Button(t("Cancel", "ביטול"), role: .cancel) { pendingDeletion = nil }
            }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(t("Chat", "צ׳אט"), systemImage: "bubble.left.and.bubble.right").font(.headline)
                Spacer(minLength: 8)
                if controller.loading { ProgressView().controlSize(.small) }
                Button {
                    run {
                        if controller.active { try await controller.refresh() }
                        else { try await controller.start() }
                    }
                } label: { Image(systemName: "arrow.clockwise").frame(minWidth: 44, minHeight: 44) }
                .disabled(busy || controller.loading || terminal)
                .accessibilityLabel(t("Refresh messages", "רענן הודעות"))
                .accessibilityIdentifier("meetingChat.refresh")
            }
            HStack(spacing: 8) {
                TextField(t("Search messages", "חיפוש בהודעות"), text: Binding(
                    get: { searchText }, set: { value in
                        if value.utf8.count <= 256 { searchText = value } else { localFailure = true }
                    }))
                    .textFieldStyle(.roundedBorder).disabled(!controller.active)
                    .accessibilityIdentifier("meetingChat.search")
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .accessibilityLabel(t("Clear search", "נקה חיפוש"))
                }
                Button { pinnedOnly.toggle() } label: {
                    Image(systemName: pinnedOnly ? "pin.fill" : "pin").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(t("Pinned messages", "הודעות נעוצות"))
                .accessibilityValue(pinnedOnly ? t("On", "פעיל") : t("Off", "כבוי"))
                .accessibilityIdentifier("meetingChat.pinned")
            }
            Picker(t("Send to", "שליחה אל"), selection: recipientBinding) {
                Text(t("Everyone in this room", "כולם בחדר")).tag("")
                ForEach(usablePeers) { peer in
                    Text(t("Private: ", "פרטי: ") + displayName(peer.identity)).tag(peer.identity)
                }
                if let selected = controller.recipientIdentity, !recipientAvailable {
                    Text(t("Unavailable participant", "משתתף שאינו זמין")).tag(selected)
                }
            }
            .pickerStyle(.menu).disabled(!controller.active || busy)
            .accessibilityIdentifier("meetingChat.recipient")
            if controller.recipientIdentity != nil {
                Label(t("Private conversation", "שיחה פרטית"), systemImage: "lock.fill")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }

    @ViewBuilder private var status: some View {
        if terminal {
            Label(t("Your access to this room has ended.", "הגישה שלך לחדר הסתיימה."), systemImage: "lock.slash")
                .font(.callout).padding(12).accessibilityIdentifier("meetingChat.revoked")
        } else if localFailure || (controller.failure != nil && controller.failure != dismissedFailure) {
            HStack(alignment: .top) {
                Label(t("The action could not finish. Try again.", "הפעולה לא הושלמה. אפשר לנסות שוב."),
                      systemImage: "exclamationmark.circle").font(.callout)
                Spacer(minLength: 4)
                Button { localFailure = false; dismissedFailure = controller.failure } label: { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel(t("Dismiss notice", "סגור הודעה"))
            }.padding(12).accessibilityIdentifier("meetingChat.error")
        }
        if !recipientAvailable {
            Text(t("This participant is unavailable. Choose a recipient before sending.",
                   "המשתתף אינו זמין. יש לבחור נמען לפני השליחה."))
                .font(.footnote).foregroundStyle(.secondary).padding(12)
        }
    }

    private func history(proxy: ScrollViewProxy, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if controller.hasEarlier {
                        Button {
                            let firstID = rows.first?.id
                            run {
                                try await controller.loadEarlier()
                                if let firstID { proxy.scrollTo(firstID, anchor: .top) }
                            }
                        } label: {
                            Label(t("Load earlier messages", "טען הודעות קודמות"), systemImage: "clock.arrow.circlepath")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .disabled(busy || controller.loading)
                        .accessibilityIdentifier("meetingChat.earlier")
                    }
                    if rows.isEmpty && controller.visiblePending.isEmpty && !controller.loading {
                        VStack(spacing: 8) {
                            Image(systemName: pinnedOnly ? "pin" : "bubble.left.and.bubble.right").font(.title)
                            Text(searchText.isEmpty
                                 ? (pinnedOnly ? t("No pinned messages", "אין הודעות נעוצות") : t("Start a conversation", "אפשר להתחיל שיחה"))
                                 : t("No matching messages", "לא נמצאו הודעות")).font(.headline)
                            Text(t("Share a thought, a question or a source.", "שתפו מחשבה, שאלה או מקור."))
                                .font(.footnote).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 30)
                    }
                    ForEach(rows) { message in messageRow(message, proxy: proxy).id(message.id) }
                    if searchText.isEmpty && !pinnedOnly {
                        ForEach(controller.visiblePending) { item in
                            ChatPendingRow(item: item, t: t, busy: busy || !controller.active) {
                                run { _ = try await controller.retry(clientID: item.clientID) }
                            }.id(item.id)
                        }
                    }
                    Color.clear.frame(height: 1).id(bottomID)
                        .background(GeometryReader { inner in
                            Color.clear.preference(key: ChatBottomPreference.self,
                                value: inner.frame(in: .named(scrollSpace)).maxY)
                        })
                }.padding(12)
            }
            .coordinateSpace(name: scrollSpace)
            .onPreferenceChange(ChatBottomPreference.self) { bottom in
                atBottom = bottom.isFinite && bottom >= 0 && bottom <= height + 20
                if atBottom { markVisibleRead() }
            }
            .onChange(of: rows.last?.id) { _ in
                if atBottom && searchText.isEmpty && !pinnedOnly {
                    scrollToBottom(proxy); markVisibleRead()
                }
            }
            .onChange(of: controller.visiblePending.last?.id) { _ in
                if atBottom && searchText.isEmpty && !pinnedOnly { scrollToBottom(proxy) }
            }
            .onChange(of: controller.recipientIdentity) { _ in scrollToBottom(proxy) }
            .onAppear { scrollToBottom(proxy) }
            if controller.unread > 0 && (!atBottom || !searchText.isEmpty || pinnedOnly) {
                Button {
                    searchText = ""; pinnedOnly = false
                    run {
                        try await controller.search("")
                        scrollToBottom(proxy); markVisibleRead()
                    }
                } label: {
                    Label(t("Unread messages: ", "הודעות שלא נקראו: ") + String(controller.unread), systemImage: "arrow.down")
                        .font(.callout).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered).padding(.horizontal, 12)
                .accessibilityIdentifier("meetingChat.unread")
            }
        }
    }

    private func messageRow(_ message: MeetingChatMessage, proxy: ScrollViewProxy) -> some View {
        let quote = controller.visibleMessages.first { $0.id == message.replyTo }
        return ChatMessageRow(
            message: message, quote: quote, name: displayName(message.senderIdentity),
            own: controller.isAuthor(message), viewer: controller.identity, t: t,
            busy: busy || !controller.active, copyAllowed: !message.deleted && mayCopy(message),
            canEdit: controller.active && controller.isAuthor(message) && !message.deleted,
            canDelete: controller.canDelete(message), canPin: controller.canPin(message),
            fileTitle: fileTitle, sourceTitle: sourceTitle,
            canOpenFile: openFile != nil, canOpenSource: openSource != nil,
            onReply: { editing = nil; editText = ""; reply = message; composerFocused = true },
            onEdit: { clearSelection(); editing = message; editText = message.text; composerFocused = true },
            onDelete: { pendingDeletion = message },
            onCopy: { copyText(message.text) },
            onReact: { emoji, active in run { try await controller.react(message, emoji: emoji, active: active) } },
            onPin: { run { try await controller.pin(message, pinned: !message.pinned) } },
            onQuote: {
                if let quote, rows.contains(where: { $0.id == quote.id }) { proxy.scrollTo(quote.id, anchor: .center) }
            },
            onSource: {
                guard let source = message.source, let openSource else { return }
                let request = MeetingChatSourceOpenRequest(roomID: controller.roomID, messageID: message.id,
                    source: source, senderIdentity: message.senderIdentity, recipientIdentity: message.recipientIdentity)
                run { try await openSource(request) }
            },
            onFile: { id in
                guard let openFile else { return }
                let request = MeetingChatFileOpenRequest(roomID: controller.roomID, messageID: message.id,
                    fileID: id, senderIdentity: message.senderIdentity, recipientIdentity: message.recipientIdentity)
                run { try await openFile(request) }
            })
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            if let editing {
                contextRow(title: t("Editing your message", "עריכת ההודעה שלך"), preview: editing.text)
            } else if let reply {
                contextRow(title: t("Replying to ", "מענה ל־") + displayName(reply.senderIdentity), preview: reply.text)
            }
            if !files.isEmpty || selectedSource != nil {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(files) { file in
                        pickedRow(title: file.title, icon: "paperclip") { files.removeAll { $0.fileID == file.fileID } }
                    }
                    if let selectedSource {
                        pickedRow(title: selectedSource.title, icon: "book") { self.selectedSource = nil }
                    }
                }.padding(.horizontal, 12)
            }
            if controller.recipientIdentity == nil && !controller.typingIdentities.isEmpty {
                Text(controller.typingIdentities.prefix(3).map { displayName($0) }.joined(separator: ", ") +
                     t(" is typing…", " מקלידים…"))
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12)
                    .accessibilityIdentifier("meetingChat.typing")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(editing == nil ? t("Message", "הודעה") : t("Edit message", "עריכת הודעה"))
                    .font(.caption).foregroundStyle(.secondary)
                TextField(t("Write a message", "כתבו הודעה"), text: composeText, axis: .vertical)
                    .lineLimit(2...5).textFieldStyle(.roundedBorder)
                    .focused($composerFocused).disabled(!canCompose)
                    .accessibilityIdentifier("meetingChat.composer")
                HStack(spacing: 8) {
                    if chooseFiles != nil && editing == nil {
                        Button { selectFiles() } label: {
                            Label(t("Files", "קבצים"), systemImage: "paperclip").frame(minHeight: 44)
                        }
                        .disabled(!canCompose || files.count >= 8).accessibilityIdentifier("meetingChat.attach")
                    }
                    if chooseSource != nil && editing == nil {
                        Button { selectSource() } label: {
                            Label(t("Source", "מקור"), systemImage: "book").frame(minHeight: 44)
                        }
                        .disabled(!canCompose).accessibilityIdentifier("meetingChat.source")
                    }
                    Spacer(minLength: 4)
                    Button { submit() } label: {
                        Label(editing == nil ? t("Send", "שליחה") : t("Save", "שמירה"),
                              systemImage: editing == nil ? "arrow.up" : "checkmark").frame(minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent).disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("meetingChat.send")
                }.buttonStyle(.bordered)
            }.padding(.horizontal, 12).padding(.bottom, 12)
        }.background(.background)
    }

    private func contextRow(title: String, preview: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold))
                Text(preview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            Button { clearSelection() } label: { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44) }
                .accessibilityLabel(t("Cancel reply or edit", "בטל מענה או עריכה"))
        }.padding(.horizontal, 12)
    }
    private func pickedRow(title: String, icon: String, remove: @escaping () -> Void) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.caption).lineLimit(2)
            Spacer(minLength: 4)
            Button(action: remove) { Image(systemName: "xmark.circle.fill").frame(minWidth: 44, minHeight: 44) }
                .disabled(busy).accessibilityLabel(t("Remove selection: ", "הסר בחירה: ") + title)
        }
    }
    private func displayName(_ identity: String) -> String {
        if identity == controller.identity { return t("You", "אני") }
        guard let name = peers.first(where: { $0.identity == identity })?.displayName,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return t("Participant", "משתתף") }
        return String(name.prefix(120))
    }
    private func clearSelection() {
        selectionGeneration = UUID(); reply = nil; editing = nil; editText = ""
        files = []; selectedSource = nil; pendingDeletion = nil
    }
    private func resetRead() {
        readOperation?.cancel(); readOperation = nil; readID = nil; lastReadSequence = 0
    }
    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        let id = UUID(); operationID = id; localFailure = false
        operation = Task { @MainActor in
            defer { if operationID == id { operationID = nil; operation = nil } }
            do { try Task.checkCancellation(); try await work(); try Task.checkCancellation() }
            catch is CancellationError {}
            catch { if present && operationID == id { localFailure = true } }
        }
    }
    private func selectFiles() {
        guard let chooseFiles else { return }
        let selectedAudience = audience, generation = selectionGeneration
        run {
            let additions = try await chooseFiles(selectedAudience)
            try Task.checkCancellation()
            guard present, audience == selectedAudience, selectionGeneration == generation else { return }
            let combined = files + additions
            _ = try MeetingChatSelectionPolicy.fileIDs(combined, for: selectedAudience)
            files = combined
        }
    }
    private func selectSource() {
        guard let chooseSource else { return }
        let selectedAudience = audience, generation = selectionGeneration
        run {
            let selection = try await chooseSource(selectedAudience)
            try Task.checkCancellation()
            guard present, audience == selectedAudience, selectionGeneration == generation else { return }
            _ = try MeetingChatSelectionPolicy.source(selection, for: selectedAudience)
            selectedSource = selection
        }
    }
    private func submit() {
        guard canSend else { return }
        let selectedAudience = audience, generation = selectionGeneration
        if let editing {
            let text = editText
            run {
                try await controller.edit(editing, text: text)
                if selectionGeneration == generation { clearSelection() }
            }
        } else {
            do {
                let ids = try MeetingChatSelectionPolicy.fileIDs(files, for: selectedAudience)
                let source = try MeetingChatSelectionPolicy.source(selectedSource, for: selectedAudience)
                let replyID = reply?.id
                run {
                    guard audience == selectedAudience else { throw CancellationError() }
                    do {
                        _ = try await controller.send(replyTo: replyID, attachments: ids, source: source)
                        if selectionGeneration == generation { clearSelection() }
                        announceTyping(false)
                    } catch {
                        // Controller retains failed sends with the same client ID for an idempotent retry.
                        if controller.draft.isEmpty && selectionGeneration == generation { clearSelection() }
                        throw error
                    }
                }
            } catch { localFailure = true }
        }
    }
    private func announceTyping(_ active: Bool) {
        typingOperation?.cancel()
        typingOperation = Task { @MainActor in
            try? await controller.setTyping(active)
            guard active else { return }
            do {
                try await Task.sleep(nanoseconds: 3_000_000_000)
                try Task.checkCancellation()
                try await controller.setTyping(false)
            } catch {}
        }
    }
    private func markVisibleRead() {
        guard present, controller.active, searchText.isEmpty, !pinnedOnly, atBottom,
              readOperation == nil, let last = controller.visibleMessages.last,
              last.sequence > lastReadSequence else { return }
        let id = UUID(), selectedAudience = audience
        readID = id
        readOperation = Task { @MainActor in
            defer { if readID == id { readOperation = nil; readID = nil } }
            do {
                try await controller.markRead(last)
                try Task.checkCancellation()
                if present && audience == selectedAudience && readID == id { lastReadSequence = last.sequence }
            } catch {}
        }
    }
    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        if reduceMotion { proxy.scrollTo(bottomID, anchor: .bottom) }
        else { withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(bottomID, anchor: .bottom) } }
    }
    private func copyText(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

@MainActor
private struct ChatPendingRow: View {
    let item: MeetingChatPending
    let t: ChatPanelText
    let busy: Bool
    let retry: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !item.text.isEmpty { Text(item.text).font(.body) }
            if item.payload.source != nil { Label(t("Shared source", "מקור משותף"), systemImage: "book") }
            if !item.payload.attachments.isEmpty {
                Label(t("Files: ", "קבצים: ") + String(item.payload.attachments.count), systemImage: "paperclip")
            }
            if item.failed {
                Button(action: retry) {
                    Label(t("Sending failed — retry", "השליחה נכשלה — נסה שוב"), systemImage: "arrow.clockwise")
                        .frame(minHeight: 44)
                }
                .disabled(busy).accessibilityIdentifier("meetingChat.retry")
            } else {
                HStack { ProgressView().controlSize(.small); Text(t("Sending…", "נשלח…")) }
            }
        }
        .font(.caption).padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }
}

@MainActor
private struct ChatMessageRow: View {
    let message: MeetingChatMessage
    let quote: MeetingChatMessage?
    let name: String
    let own: Bool
    let viewer: String
    let t: ChatPanelText
    let busy: Bool
    let copyAllowed: Bool
    let canEdit: Bool
    let canDelete: Bool
    let canPin: Bool
    let fileTitle: (String) -> String?
    let sourceTitle: (MeetingChatSource) -> String?
    let canOpenFile: Bool
    let canOpenSource: Bool
    let onReply: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onCopy: () -> Void
    let onReact: (String, Bool) -> Void
    let onPin: () -> Void
    let onQuote: () -> Void
    let onSource: () -> Void
    let onFile: (String) -> Void
    private let quickReactions = ["👍", "❤️", "🙏", "😊", "💡", "❓"]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).font(.caption.weight(.semibold))
                if message.recipientIdentity != nil {
                    Image(systemName: "lock.fill").accessibilityLabel(t("Private", "פרטי"))
                }
                if message.pinned {
                    Image(systemName: "pin.fill").accessibilityLabel(t("Pinned", "נעוץ"))
                }
                Spacer(minLength: 6)
                Text(Date(timeIntervalSince1970: message.createdAt / 1000), style: .time)
                    .font(.caption2).foregroundStyle(.secondary)
            }.font(.caption)
            VStack(alignment: .leading, spacing: 8) {
                if let quote {
                    Button(action: onQuote) {
                        Label(quote.deleted ? t("Message deleted", "ההודעה נמחקה") : quote.text,
                              systemImage: "arrowshape.turn.up.left")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t("Quoted message: ", "הודעה מצוטטת: ") +
                        (quote.deleted ? t("Message deleted", "ההודעה נמחקה") : quote.text))
                } else if message.replyTo != nil {
                    Label(t("Reply to an earlier message", "מענה להודעה קודמת"),
                          systemImage: "arrowshape.turn.up.left")
                        .font(.caption).foregroundStyle(.secondary)
                }
                messageText
                if !message.deleted {
                    if let source = message.source {
                        Button(action: onSource) {
                            Label(sourceTitle(source) ?? t("Open shared source", "פתח מקור משותף"), systemImage: "book")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.bordered).disabled(!canOpenSource || busy)
                        .accessibilityHint(t("Opens the exact shared source in the original reader.",
                                             "פותח את המקור המדויק בקורא המקורי."))
                        .accessibilityIdentifier("meetingChat.openSource")
                    }
                    ForEach(Array(message.attachments.enumerated()), id: \.offset) { entry in
                        Button { onFile(entry.element) } label: {
                            Label(fileTitle(entry.element) ?? t("Open shared file", "פתח קובץ משותף"), systemImage: "paperclip")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.bordered).disabled(!canOpenFile || busy)
                        .accessibilityIdentifier("meetingChat.openFile")
                    }
                    if !message.reactions.isEmpty { reactions }
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(own ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12))
            if !message.deleted { actions }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    @ViewBuilder private var messageText: some View {
        if message.deleted {
            Text(t("Message deleted", "ההודעה נמחקה")).font(.body).italic().foregroundStyle(.secondary)
        } else if !message.text.isEmpty {
            if copyAllowed { Text(message.text).font(.body).textSelection(.enabled) }
            else { Text(message.text).font(.body) }
        }
    }
    private var reactions: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 65), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(message.reactions, id: \.emoji) { reaction in
                let selected = reaction.identities.contains(viewer)
                Button { onReact(reaction.emoji, !selected) } label: {
                    Text(reaction.emoji + " " + String(reaction.identities.count)).font(.callout).frame(minHeight: 44)
                }
                .buttonStyle(.bordered).tint(selected ? Color.accentColor : Color.secondary).disabled(busy)
                .accessibilityLabel((selected ? t("Remove reaction ", "הסר תגובה ") : t("React ", "הגב ")) +
                    reaction.emoji + ", " + String(reaction.identities.count))
                .accessibilityValue(selected ? t("Selected", "נבחר") : t("Not selected", "לא נבחר"))
            }
        }
    }
    private var actions: some View {
        HStack(spacing: 12) {
            Button(action: onReply) {
                Label(t("Reply", "מענה"), systemImage: "arrowshape.turn.up.left").frame(minHeight: 44)
            }
            Menu {
                ForEach(quickReactions, id: \.self) { emoji in
                    Button(emoji) {
                        let selected = message.reactions.first { $0.emoji == emoji }?.identities.contains(viewer) ?? false
                        onReact(emoji, !selected)
                    }
                }
            } label: {
                Label(t("React", "תגובה"), systemImage: "face.smiling").frame(minHeight: 44)
            }
            Spacer(minLength: 4)
            if copyAllowed || canEdit || canPin || canDelete {
                Menu {
                    if copyAllowed {
                        Button(action: onCopy) { Label(t("Copy", "העתקה"), systemImage: "doc.on.doc") }
                    }
                    if canEdit {
                        Button(action: onEdit) { Label(t("Edit", "עריכה"), systemImage: "pencil") }
                    }
                    if canPin {
                        Button(action: onPin) {
                            Label(message.pinned ? t("Unpin", "הסר נעיצה") : t("Pin", "נעץ"),
                                  systemImage: message.pinned ? "pin.slash" : "pin")
                        }
                    }
                    if canDelete {
                        Button(role: .destructive, action: onDelete) {
                            Label(t("Delete", "מחיקה"), systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(t("Message actions", "פעולות הודעה"))
            }
        }.font(.caption).disabled(busy)
    }
}
