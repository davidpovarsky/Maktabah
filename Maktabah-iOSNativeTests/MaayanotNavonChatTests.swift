import AI_Hanlin
import HanlinHostContracts
import HanlinPlatformContracts
import OtzariaActionCore
import XCTest
@testable import Maktabah

/// Navon's full screen: the chat outlives the book, its permission does not.
@MainActor
final class MaayanotNavonChatTests: XCTestCase {
    private var library: Library!
    private var chat: MaayanotNavonChat!
    private var unavailable = 0

    /// Stands for the window. The SDK side is the real one, on the app's own store.
    @MainActor private final class Library: MaayanotNavonAuthority {
        var backend = ActionBackendSnapshot(backend: .sefaria, generation: 1)
        var work: String? = "Genesis"
        var issued: [HanlinHostSession] = []
        var open: Set<UUID> = []
        var shown: [URL] = []
        let chats = try! HanlinConversationNamespace(app: "test-" + UUID().uuidString, account: "a", workspace: "w", space: "s")

        func place() throws -> MaayanotNavonPlace {
            .init(backend: backend, book: try work.map {
                try .init(workRef: .init(backend: backend.backend, workKey: $0), title: $0)
            })
        }
        func namespace() throws -> HanlinConversationNamespace { chats }
        func issue(conversationID: UUID, namespace: HanlinConversationNamespace, for place: MaayanotNavonPlace) throws
            -> (session: HanlinHostSession, library: any HanlinHostIntegration) {
            let session = HanlinHostSession(conversationID: conversationID, context: .init(namespace: namespace,
                sceneID: UUID(), generation: UUID(), objectReference: place.book?.workRef.workKey))
            issued.append(session); open.insert(session.id)
            return (session, Tools())
        }
        func validate(_ session: HanlinHostSession) throws {
            guard open.contains(session.id) else { throw HanlinHostError.staleContext }
        }
        func close(_ session: HanlinHostSession) { open.remove(session.id) }
        func open(_ source: URL) async throws { shown.append(source) }
    }

    private struct Tools: HanlinHostIntegration {
        var answer = "{}"
        let apiVersion = HanlinAPIVersion(major: 1, minor: 1)
        func context(for session: HanlinHostSession) async throws -> HanlinHostContext { session.context }
        func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog { throw HanlinHostError.unknownTool }
        func execute(_ invocation: HanlinHostInvocation, progress: @escaping HanlinHostProgressHandler) async throws
            -> HanlinHostExecutionResult {
            .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
                    outcome: .completed([.text(answer)]), completedAt: Date()),
                effectState: .confirmedNoEffect, context: invocation.session.context)
        }
        func cancel(_ invocation: HanlinToolInvocationID) async {}
        func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult { throw HanlinHostError.denied }
    }

    override func setUp() async throws {
        library = Library()
        chat = MaayanotNavonChat(application: try OtzariaHanlinApplicationCatalog.context(), authority: library) { [weak self] in
            self?.unavailable += 1
        }
    }

    override func tearDown() async throws {
        await chat.retire().value
        for row in try chat.application.hostedConversationSummaries(in: library.chats) {
            try await chat.application.deleteHostedConversation(row.id, in: library.chats)
        }
    }

    private func eventually(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(condition(), what)
    }

    func testTheScreenIsOffUntilApproved() throws {
        let suite = "MaayanotNavonChatTests", defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertFalse(MaayanotNavonScreen.isOn(in: defaults))
        defaults.set(true, forKey: MaayanotNavonScreen.key)
        XCTAssertTrue(MaayanotNavonScreen.isOn(in: defaults))
    }

    func testAnotherBookKeepsTheChatAndEndsTheFirstPermission() async throws {
        chat.open()
        try await eventually("opened") { self.chat.conversation != nil }
        let first = try XCTUnwrap(chat.conversation?.session)
        library.work = "Exodus"
        // The same path that a change in the reader takes.
        chat.followReader()
        try await eventually("reopened") { self.chat.conversation.map { $0.session.id != first.id } ?? false }
        let second = try XCTUnwrap(chat.conversation?.session)
        XCTAssertEqual(second.conversationID, first.conversationID)
        XCTAssertEqual(second.context.objectReference, "Exodus")
        XCTAssertEqual(second.context.namespace, first.context.namespace)
        XCTAssertThrowsError(try library.validate(first))
        XCTAssertNoThrow(try library.validate(second))
        chat.followReader()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(library.issued.count, 2, "The same book must not reopen the chat")
    }

    func testTheOldScreenLeavesBeforeTheChatOpensAgain() async throws {
        chat.open()
        try await eventually("opened") { self.chat.conversation != nil }
        let first = try XCTUnwrap(chat.conversation?.session)
        chat.screenAppeared(first.id)
        library.work = "Exodus"
        chat.followReader()
        try await eventually("closed") { self.chat.conversation == nil }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(library.issued.count, 1, "The old screen has not saved its unsent text yet")
        chat.screenDisappeared(first.id)
        try await eventually("reopened") { self.library.issued.count == 2 && self.chat.conversation != nil }
    }

    private func quotation(_ text: String) throws -> MaayanotNavonDraft {
        .init(quotation: try XCTUnwrap(HanlinQuotation(text: text, source: "Genesis 1:1")))
    }

    func testAQuotationWaitsUnsentInANewChat() async throws {
        chat.open(draft: try quotation("In the beginning"))
        try await eventually("opened") { self.chat.conversation != nil }
        let open = try XCTUnwrap(chat.conversation)
        XCTAssertEqual(open.initialQuotationPlacement, .placed)
        XCTAssertEqual(open.initialDraftPlacement, .noDraft, "It is not the text of the question")
        XCTAssertFalse(open.isActive, "Nothing was sent")
    }

    /// The SDK keeps the first one, also when the chat follows the reader to another book.
    func testAnotherQuotationIsOfferedInANewChat() async throws {
        chat.open(draft: try quotation("First"))
        try await eventually("opened") { self.chat.conversation != nil }
        let first = try XCTUnwrap(chat.conversation?.session)
        library.work = "Exodus"
        chat.followReader()
        try await eventually("reopened") { self.chat.conversation.map { $0.session.id != first.id } ?? false }
        XCTAssertNil(chat.unplacedDraft)
        let second = try quotation("Second")
        chat.open(draft: second)
        try await eventually("offered") { self.chat.unplacedDraft == second }
        XCTAssertEqual(chat.conversation?.session.conversationID, first.conversationID)
        chat.startNewChat(draft: second)
        try await eventually("new chat") { self.chat.conversation.map { $0.session.conversationID != first.conversationID } ?? false }
        XCTAssertEqual(chat.conversation?.initialQuotationPlacement, .placed)
        XCTAssertNil(chat.unplacedDraft)
    }

    /// The screen of a new window may appear twice. The app once opened the chat again for
    /// that; now the SDK keeps the draft, and a second opening would only blink.
    func testAScreenThatAppearsTwiceOpensOnce() async throws {
        chat.open(draft: .init(text: "A question"))
        try await eventually("opened") { self.chat.conversation != nil }
        let first = try XCTUnwrap(chat.conversation?.session)
        chat.screenAppeared(first.id)
        chat.screenAppeared(first.id)
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(library.issued.count, 1)
    }

    func testClosingEndsPermissionAndReopeningReturnsToTheChat() async throws {
        chat.open()
        try await eventually("opened") { self.chat.conversation != nil }
        let first = try XCTUnwrap(chat.conversation?.session)
        chat.close()
        try await eventually("closed") { self.chat.conversation == nil }
        XCTAssertThrowsError(try library.validate(first))
        chat.open()
        try await eventually("opened again") { self.chat.conversation != nil }
        XCTAssertEqual(chat.conversation?.session.conversationID, first.conversationID)
    }

    func testClosingAndOpeningAtOnceOpensTheChat() async throws {
        chat.open()
        try await eventually("opened") { self.chat.conversation != nil }
        chat.close(); chat.open(draft: try quotation("Quotation"))
        try await eventually("opened again") { self.library.issued.count == 2 && self.chat.conversation?.isOpen == true }
        XCTAssertTrue(chat.isPresented)
    }

    private func invocation(_ guarantee: HanlinHostWriteGuarantee) throws -> HanlinHostInvocation {
        let tool = HanlinLogicalToolID(providerInstanceID: try .init(validating: "otzaria.actioncore.sefaria"),
                                       localToolID: try .init(validating: "reader.get-section"))
        return .init(request: .init(id: try .init(validating: "test-call"), logicalToolID: tool, aliasUsed: "read", descriptorRevision: try .init(1),
                routingTableRevision: .init(1), arguments: .null, origin: .assistantModel, limits: try .init()),
            session: .init(conversationID: UUID(), context: .init(namespace: library.chats, sceneID: UUID(), generation: UUID())),
            runID: UUID(), step: 0, providerCallID: "call", writeGuarantee: guarantee)
    }

    func testChangesAreRefused() async throws {
        let host = MaayanotNavonBookHost(library: Tools())
        for guarantee in [HanlinHostWriteGuarantee.independentObjectCreation, .atomicRevisionMutation] {
            let call = try invocation(guarantee)
            do { _ = try await host.execute(call) { _ in }; XCTFail("A change was accepted") }
            catch { XCTAssertEqual(error as? HanlinHostError, .denied) }
        }
        _ = try await host.execute(try invocation(.readOnly)) { _ in }
    }

    func testTheRealLibraryRefusesAClosedSession() async throws {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(namespace: library.chats, sceneID: UUID(), generation: UUID()))
        XCTAssertThrowsError(try MaktabahNativeRoutingComposition.shared.validateNavonSession(session))
        do { _ = try await MaktabahNativeRoutingComposition.shared.current(for: session); XCTFail("Access without a session") }
        catch { XCTAssertEqual(error as? HanlinHostError, .staleContext) }
    }

    func testASourceLinkReturnsToTheSamePlace() throws {
        let places = [ActionTextRef(backend: .sefaria, workKey: "Rashi on Genesis (new)", position: .canonicalRef("Rashi on Genesis 1:1:2")),
                      .init(backend: .sefariaEmbedded, workKey: "בראשית & שמות", position: .canonicalRef("בראשית א, א")),
                      .init(backend: .otzaria, workKey: "book:7", position: .legacyLine(120))]
        for place in places {
            let url = try XCTUnwrap(MaayanotNavonSource.url(for: place))
            XCTAssertEqual(MaayanotNavonSource.place(from: url), place)
            XCTAssertNil(url.absoluteString.rangeOfCharacter(from: CharacterSet(charactersIn: "() ")), "Breaks a Markdown link")
        }
        XCTAssertFalse(chat.openSource(URL(string: "https://example.com/sefaria?work=a&ref=b"), coversReader: false),
                       "Not ours, so the SDK opens it")
        XCTAssertTrue(MaayanotNavonSource.isWellFormed(try XCTUnwrap(URL(string: "maktabah://action/v2/native.reader?route=x"))),
                      "The sources of an imported chat")
        for bad in ["maktabah://book/other?work=a&ref=b", "maktabah://book/sefaria?work=a", "maktabah://book/otzaria?work=book:7&line=-1"] {
            XCTAssertNil(MaayanotNavonSource.place(from: try XCTUnwrap(URL(string: bad))))
            XCTAssertTrue(chat.openSource(URL(string: bad), coversReader: false))
        }
        XCTAssertEqual(unavailable, 3)
    }

    /// Otzaria shows a verse inside its chapter. Demanding the same section called every such source unavailable.
    func testAVerseShownInsideItsChapterCountsAsOpened() {
        func shown(_ section: Int64, _ line: Int64?, _ work: String = "book:1") -> ActionReaderDestination {
            func place(_ line: Int64) -> ActionTextRef { .init(backend: .otzaria, workKey: work, position: .legacyLine(line)) }
            return .init(sectionLocator: place(section), focusLocator: line.map(place), presentationMode: .sameTab)
        }
        XCTAssertTrue(shown(3, 3).isShown(by: shown(0, 3)))
        XCTAssertFalse(shown(3, 3).isShown(by: shown(0, 1)), "Another verse")
        XCTAssertFalse(shown(3, 3).isShown(by: shown(0, nil)), "The chapter alone")
        XCTAssertFalse(shown(3, 3).isShown(by: shown(0, 3, "book:27")), "Another book")
        XCTAssertFalse(shown(3, nil).isShown(by: shown(3, nil)), "Without a line nothing is proven")
    }

    /// The routing layer refuses another book in the current tab, so such a source must ask for its own.
    func testOnlyASourceInTheOpenBookStaysInItsTab() throws {
        func source(_ backend: ActionBackendID, _ work: String) -> ActionTextRef {
            .init(backend: backend, workKey: work, position: .canonicalRef("Genesis 1:3"))
        }
        XCTAssertTrue(try library.place().holds(source(.sefaria, "Genesis")))
        XCTAssertFalse(try library.place().holds(source(.sefaria, "Exodus")))
        XCTAssertFalse(try library.place().holds(source(.sefariaEmbedded, "Genesis")), "Another library")
        library.work = nil
        XCTAssertFalse(try library.place().holds(source(.sefaria, "Genesis")), "No open book")
    }

    func testATappedSourceClosesTheSheetFirst() async throws {
        chat.open()
        try await eventually("opened") { self.chat.conversation != nil }
        let place = ActionTextRef(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:3"))
        let url = try XCTUnwrap(MaayanotNavonSource.url(for: place))
        XCTAssertTrue(chat.openSource(url, coversReader: true))
        XCTAssertFalse(chat.isPresented)
        XCTAssertTrue(library.shown.isEmpty)
        chat.close()
        try await eventually("shown") { self.library.shown == [url] }
    }

    func testToolAnswersCarryLinksBesideThePlace() async throws {
        let answer = #"{"data":{"sectionLocator":{"backend":"sefaria","position":{"kind":"canonicalRef","value":"Genesis 1"},"workKey":"Genesis"}},"n":9007199254740993}"#
        let result = try await MaayanotNavonBookHost(library: Tools(answer: answer)).execute(try invocation(.readOnly)) { _ in }
        guard case .completed(let contents) = result.result.outcome, case .text(let text) = contents[0] else { return XCTFail() }
        XCTAssertTrue(text.contains(#""sectionLocatorLink":"maktabah://book/sefaria?work=Genesis&ref=Genesis%201""#), text)
        XCTAssertTrue(text.contains(#""workKey":"Genesis"}"#), "The place itself must stay as the tools' schema expects")
        XCTAssertTrue(text.contains("9007199254740993"))
        XCTAssertEqual(MaayanotNavonSource.addingLinks(to: result, limit: 10), result)
    }

    func testTheModelIsToldTheBookAndTheNameButNotGivenAnAgent() throws {
        let book = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .sefaria, workKey: "Genesis"), title: "בראשית")
        let text = try MaayanotNavonInstructions.text(for: book).joined(separator: "\n")
        XCTAssertTrue(text.contains(MaayanotName.hanlin.hebrew))
        XCTAssertTrue(text.contains("בראשית"))
        XCTAssertFalse(try MaayanotNavonInstructions.text(for: nil).joined().contains("open book"))
    }
}
