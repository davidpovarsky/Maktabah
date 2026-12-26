#if os(iOS)
import AI_Hanlin
import ChavrusaUIRoutingHost
import Foundation
import HanlinChatCore
import HanlinHostContracts
import Observation
import OtzariaActionCore
import OtzariaUIRouting

/// The one switch between the app's own chat and Navon's full screen from the SDK.
enum MaayanotNavonScreen {
    /// Off until the owner has seen the new screen and approved it.
    static let isOnByDefault = false
    static let key = "maayanot.navon.fullScreen"

    /// Read once: both screens hold sessions, so a change in the middle would leave half of each.
    static let isOn = isOn(in: .standard)

    static func isOn(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) == nil ? isOnByDefault : defaults.bool(forKey: key)
    }
}

/// What a session is issued for: the active library and the book open in the reader, if any.
struct MaayanotNavonPlace: Equatable {
    let backend: ActionBackendSnapshot
    let book: OtzariaHanlinCurrentWorkReadScope?

    /// The reader's current tab moves only inside its own book: the routing layer refuses
    /// another book there, so a source from another book needs its own tab.
    func holds(_ source: ActionTextRef) -> Bool {
        book?.workRef.backend == source.backend && book?.workRef.workKey == source.workKey
    }
}

/// What waits unsent in the composer: a passage to ask about, or a question from the launcher.
struct MaayanotNavonDraft: Equatable {
    var quotation: HanlinQuotation?
    var text: String?
}

/// The window's authority over its library, implemented by the native routing owner.
@MainActor
protocol MaayanotNavonAuthority: AnyObject {
    /// Throws while the window cannot serve a chat, for example in the background.
    func place() throws -> MaayanotNavonPlace
    func namespace() throws -> HanlinConversationNamespace
    func issue(conversationID: UUID, namespace: HanlinConversationNamespace, for place: MaayanotNavonPlace) throws
        -> (session: HanlinHostSession, library: any HanlinHostIntegration)
    func validate(_ session: HanlinHostSession) throws
    func close(_ session: HanlinHostSession)
    func open(_ source: URL) async throws
}

/// One window's Navon chat. The SDK owns the screen, the messages and the model;
/// this owns which book the chat may read, and reopens the same chat for the next book.
@MainActor @Observable
final class MaayanotNavonChat {
    private(set) var isPresented = false
    private(set) var conversation: HanlinHostedConversation?
    /// The chat could not be opened. The window says so instead of loading for ever.
    private(set) var isUnavailable = false
    /// A draft that found another one in the composer, which the SDK kept.
    var unplacedDraft: MaayanotNavonDraft?

    @ObservationIgnored let application: HanlinApplicationContext
    @ObservationIgnored private let authority: any MaayanotNavonAuthority
    @ObservationIgnored private let onSourceUnavailable: @MainActor () -> Void
    @ObservationIgnored private var place: MaayanotNavonPlace?
    @ObservationIgnored private var draft: MaayanotNavonDraft?
    /// The draft the open chat was given, until the composer has it.
    @ObservationIgnored private var lastDraft: MaayanotNavonDraft?
    /// Kept after the window closes, so pulling it down does not lose the chat.
    @ObservationIgnored private var lastConversationID: UUID?
    /// The study profile, group and library the open chat belongs to. It stays when the
    /// reader opens a book of another library: a chat cannot move to another owner.
    @ObservationIgnored private var chatNamespace: HanlinConversationNamespace?
    @ObservationIgnored private let oldChats: OtzariaHanlinConversationStore?
    @ObservationIgnored private var importedNamespaces: Set<HanlinConversationNamespace> = []
    private(set) var longChats: [HanlinConversationNamespace: [MaayanotNavonChatImport.LongChat]] = [:]
    @ObservationIgnored private var sourceAfterClosing: URL?
    @ObservationIgnored private var transition: Task<Void, Never>?
    @ObservationIgnored private var watching = UUID()
    @ObservationIgnored private var retired = false
    /// The session whose screen is in the window now.
    @ObservationIgnored private var visibleScreen: UUID?

    init(application: HanlinApplicationContext, authority: any MaayanotNavonAuthority,
         oldChats: OtzariaHanlinConversationStore? = nil, onSourceUnavailable: @escaping @MainActor () -> Void) {
        self.application = application
        self.authority = authority
        self.oldChats = oldChats
        self.onSourceUnavailable = onSourceUnavailable
    }

    var historyNamespace: HanlinConversationNamespace? { chatNamespace ?? (try? authority.namespace()) }

    /// Once for each profile, group and library, beside the chat that is opening.
    private func importOldChats() {
        guard let oldChats, let namespace = historyNamespace, importedNamespaces.insert(namespace).inserted else { return }
        Task { [weak self, application] in
            let long = await MaayanotNavonChatImport.run(from: oldChats, namespace: namespace, into: application)
            if !long.isEmpty { self?.longChats[namespace] = long }
        }
    }

    /// The text of a chat that is too long for the SDK, from its own old file.
    func messages(ofLongChat id: UUID) -> [HanlinChatMessage] {
        guard let namespace = historyNamespace else { return [] }
        return (try? oldChats?.saved(id, namespace: namespace))?.history.messages ?? []
    }

    // MARK: Opening and closing

    /// A draft goes into the chat on screen, or into a new one, as "Ask" always did.
    /// It waits in the composer; nothing is sent.
    func open(draft: MaayanotNavonDraft? = nil) {
        guard !retired else { return }
        if isPresented, draft == nil, conversation != nil { return }
        let isHere = isPresented || (draft == nil && (try? authority.namespace()) == chatNamespace)
        isPresented = true
        if isHere, let lastConversationID { mount(lastConversationID, draft: draft) }
        else { startNewChat(draft: draft) }
        importOldChats()
        watch()
    }

    func open(conversationID: UUID) {
        guard !retired, isPresented else { return }
        guard conversation?.session.conversationID != conversationID else { return }
        mount(conversationID, draft: nil)
    }

    func startNewChat(draft: MaayanotNavonDraft? = nil) {
        guard !retired, isPresented else { return }
        unplacedDraft = nil
        chatNamespace = nil
        mount(UUID(), draft: draft)
    }

    /// The history list has already closed the chat it deleted.
    func deleted(_ conversationID: UUID) {
        if lastConversationID == conversationID { lastConversationID = nil }
        if isPresented, conversation?.session.conversationID == conversationID { startNewChat() }
    }

    /// Also called when the window is gone after `openSource` asked for that.
    func close() {
        isPresented = false; unplacedDraft = nil; watching = UUID()
        enqueue { [weak self] in
            guard let self, !self.isPresented else { return }
            await self.release()
            if let source = self.sourceAfterClosing {
                self.sourceAfterClosing = nil
                await self.show(source)
            }
        }
    }

    func retire() -> Task<Void, Never> {
        retired = true
        sourceAfterClosing = nil
        close()
        return Task { [transition] in await transition?.value }
    }

    // MARK: Sources

    /// - Parameter coversReader: the sheet lies over the text, so it closes first; the side column stays.
    /// - Returns: false for an address that is not a place in the library, which the SDK then opens.
    func openSource(_ url: URL?, coversReader: Bool) -> Bool {
        guard let url, MaayanotNavonSource.isSource(url) else { return false }
        guard MaayanotNavonSource.isWellFormed(url) else { onSourceUnavailable(); return true }
        if coversReader {
            sourceAfterClosing = url
            isPresented = false // The window closes and calls `close()`, which shows the source.
        } else {
            Task { await show(url) }
        }
        return true
    }

    private func show(_ source: URL) async {
        do { try await authority.open(source) } catch {
            // A fixed code only: the link and an error's own text may hold private words.
            let code = (error as? UIRouteError)?.code ?? (error as? NativeIntentOutcome)?.code ?? "navon_source_refused"
            OtzariaFileLogger.shared.log("[NavonSource] code=\(code)")
            if !retired { onSourceUnavailable() }
        }
    }

    // MARK: Sessions

    func screenAppeared(_ session: UUID) { visibleScreen = session }
    func screenDisappeared(_ session: UUID) { if visibleScreen == session { visibleScreen = nil } }

    /// One change at a time: the SDK refuses a chat that is still closing.
    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = transition
        transition = Task { await previous?.value; await work() }
    }

    private func mount(_ id: UUID, draft: MaayanotNavonDraft?) {
        isUnavailable = false
        if let draft { self.draft = draft }
        lastConversationID = id
        enqueue { [weak self] in
            guard let self, self.isPresented, !self.retired, self.lastConversationID == id else { return }
            // Two changes in the reader at once ask twice; the first already opened the right place.
            if self.draft == nil, let current = self.conversation, current.isOpen,
               current.session.conversationID == id, let now = try? self.authority.place(), now == self.place { return }
            // A question still waiting in a composer that never appeared must not be lost with it.
            if self.draft == nil, let current = self.conversation, current.session.conversationID == id,
               current.initialDraftPlacement == .waiting { self.draft = self.lastDraft }
            await self.release()
            guard self.isPresented, !self.retired, self.lastConversationID == id else { return }
            do { try self.issue(id) }
            catch { self.isUnavailable = true }
        }
    }

    private func issue(_ id: UUID) throws {
        let place = try authority.place()
        let namespace = try chatNamespace ?? authority.namespace()
        let (session, library) = try authority.issue(conversationID: id, namespace: namespace, for: place)
        chatNamespace = namespace
        do {
            conversation = try application.openHostedConversation(session: session, initialDraft: draft?.text,
                initialQuotation: draft?.quotation, validate: { [weak self] in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.authority.validate(session)
                }, services: { session, original in
                    try MaayanotNavonInstructions.services(original, library: library, session: session, book: place.book)
                })
        } catch { authority.close(session); throw error }
        self.place = place
        lastDraft = draft
        draft = nil
        // Known at once, unlike the text, which waits for the composer's screen.
        if conversation?.initialQuotationPlacement == .keptExistingDraft { offerNewChat() }
    }

    private func release() async {
        guard let current = conversation else { return }
        // Access ends before the wait, so the closing chat cannot read one more page.
        authority.close(current.session)
        // A failed last write still releases the chat; the SDK keeps what was saved.
        try? await current.revokeAndDrain()
        if conversation === current { conversation = nil; place = nil }
        // The SDK's screen saves unsent text as it leaves, and the next screen of the same
        // chat reads it as it appears. Opened in one step, the text would be lost. Bounded,
        // so a screen that never reports leaving cannot keep the chat closed.
        for _ in 0..<50 where visibleScreen == current.session.id { try? await Task.sleep(for: .milliseconds(20)) }
    }

    /// The reader moved to another book: the same chat opens again with the new permission.
    /// An answer in progress finishes first; until then the old book is already refused.
    func followReader() {
        guard isPresented, !retired, let now = try? authority.place() else { return }
        guard let current = conversation else {
            // The window was not ready when the chat was asked for, and now it is.
            if isUnavailable, let lastConversationID { mount(lastConversationID, draft: nil) }
            return
        }
        guard current.isOpen else { return }
        if current.initialDraftPlacement == .keptExistingDraft { offerNewChat() }
        guard now != place, !current.isActive else { return }
        mount(current.session.conversationID, draft: nil)
    }

    /// Once for each draft, or closing the question would bring it back.
    private func offerNewChat() {
        guard let lastDraft else { return }
        self.lastDraft = nil
        unplacedDraft = lastDraft
    }

    private func watch() {
        let ticket = UUID()
        watching = ticket
        observe(ticket)
    }

    private func observe(_ ticket: UUID) {
        guard watching == ticket, !retired else { return }
        withObservationTracking {
            _ = try? authority.place()
            _ = conversation?.isActive
            _ = conversation?.initialDraftPlacement
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.followReader()
                self?.observe(ticket)
            }
        }
    }
}

/// The scene's library for Navon's screen. The routing owner checks every call.
@MainActor
final class MaayanotNavonLibrary: MaayanotNavonAuthority {
    private let composition: MaktabahNativeRoutingComposition
    private weak var manager: iOSNavigationManager?

    init(composition: MaktabahNativeRoutingComposition, manager: iOSNavigationManager) {
        self.composition = composition
        self.manager = manager
    }

    private func current() throws -> iOSNavigationManager {
        guard let manager else { throw HanlinHostError.staleContext }
        return manager
    }

    func place() throws -> MaayanotNavonPlace {
        let place = try composition.navonPlace(manager: current())
        // Someone who turned book access off in the old screen's form keeps that choice.
        let isOn = UserDefaults.standard.object(forKey: OtzariaHanlinBookAccess.key) as? Bool
            ?? OtzariaHanlinBookAccess.defaultValue
        return isOn ? place : .init(backend: place.backend, book: nil)
    }
    func namespace() throws -> HanlinConversationNamespace { try composition.navonNamespace(manager: current()) }

    func issue(conversationID: UUID, namespace: HanlinConversationNamespace, for place: MaayanotNavonPlace) throws
        -> (session: HanlinHostSession, library: any HanlinHostIntegration) {
        try composition.issueNavonSession(manager: current(), conversationID: conversationID,
                                          namespace: namespace, for: place)
    }

    func validate(_ session: HanlinHostSession) throws { try composition.validateNavonSession(session) }
    func close(_ session: HanlinHostSession) { composition.closeNavonSession(session) }
    func open(_ source: URL) async throws { try await composition.openNavonSource(source, manager: current()) }
}
#endif
