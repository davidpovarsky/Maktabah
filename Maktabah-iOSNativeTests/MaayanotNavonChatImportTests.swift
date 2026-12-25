import AI_Hanlin
import HanlinChatCore
import HanlinHostContracts
import HanlinPresentationKit
import XCTest
@testable import Maktabah

/// The old screen's chats in Navon's list. The files here are written by the old store itself.
@MainActor
final class MaayanotNavonChatImportTests: XCTestCase {
    private var root: URL!
    private var store: OtzariaHanlinConversationStore!
    private var application: HanlinApplicationContext!
    private let namespace = try! HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
        workspace: UUID().uuidString, space: "sefaria")
    private var folder: URL {
        root.appendingPathComponent(namespace.account).appendingPathComponent(namespace.workspace)
            .appendingPathComponent(namespace.space)
    }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("navon-import-" + UUID().uuidString)
        store = .init(rootURL: root)
        application = try OtzariaHanlinApplicationCatalog.context()
    }

    override func tearDown() async throws {
        for row in try application.hostedConversationSummaries(in: namespace) {
            try await application.deleteHostedConversation(row.id, in: namespace)
        }
        try? FileManager.default.removeItem(at: root)
    }

    private func history(_ id: UUID, draft: String = "", messages: [HanlinChatMessage],
                         activities: [OtzariaHanlinToolActivity] = [], reasoning: [UUID: String] = [:],
                         sources: [OtzariaHanlinSourceLink] = [], runs: [UUID: UUID]? = nil) throws -> OtzariaHanlinHistory {
        let reference = PresentationReference("test.original-profile")
        let descriptor = HostPresentationDescriptor(appID: "otzaria", defaultProfile: reference,
            availableProfiles: [.init(id: reference.id, shellID: "test.shell", catalogIDs: [.init("test.catalog")])],
            catalogProviders: [.init(reference: .init("test.catalog"), renderTargets: [.react, .swiftui],
                componentNames: ["Text"], modelInstructions: "Test catalog")],
            shells: [.init(id: "test.shell", title: "Test")], hostCapabilities: [])
        let profile = try ProfileResolver.resolve(host: descriptor, conversationID: id)
        let answers = messages.filter { $0.role == "assistant" }
        return .init(draft: draft, selectedProfile: reference, messages: messages,
            presentations: Dictionary(uniqueKeysWithValues: answers.map {
                ($0.id, MessagePresentationSnapshot(identity: .init(appID: "otzaria", conversationID: id, messageID: $0.id),
                    profile: profile))
            }), activities: activities, reasoning: reasoning, sources: sources, structuredRuns: runs)
    }

    private func save(_ messages: [HanlinChatMessage], draft: String = "") throws -> UUID {
        let id = UUID()
        _ = try store.saveHistory(history(id, draft: draft, messages: messages), id: id, namespace: namespace, replacing: nil)
        return id
    }

    func testOneBrokenFileDoesNotStopTheOthersAndNoFileChanges() async throws {
        let first = try save([.user("First question"), .assistant("Answer")])
        let draftOnly = try save([], draft: "Unsent")
        let deleted = try save([.user("Deleted")])
        let summary = try XCTUnwrap(store.summaries(namespace: namespace).first { $0.id == deleted })
        try store.deleteConversation(summary, namespace: namespace)
        try Data("{ broken".utf8).write(to: folder.appendingPathComponent(UUID().uuidString + ".json"))
        XCTAssertThrowsError(try store.summaries(namespace: namespace), "The old list fails as a whole")
        func contents() throws -> [String: Data] {
            try Dictionary(uniqueKeysWithValues: FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .map { ($0.lastPathComponent, try Data(contentsOf: $0)) })
        }
        let before = try contents()

        for _ in 0..<2 { // Every later launch repeats it.
            let long = await MaayanotNavonChatImport.run(from: store, namespace: namespace, into: application)
            XCTAssertTrue(long.isEmpty)
            let rows = try application.hostedConversationSummaries(in: namespace)
            XCTAssertEqual(Set(rows.map(\.id)), [first, draftOnly])
        }
        XCTAssertEqual(try contents(), before)

        try await application.deleteHostedConversation(first, in: namespace)
        _ = await MaayanotNavonChatImport.run(from: store, namespace: namespace, into: application)
        XCTAssertEqual(try application.hostedConversationSummaries(in: namespace).map(\.id), [draftOnly],
                       "A chat deleted in the new list must not return")
    }

    func testAChatOverTheLimitIsListedForReadingAndNotImported() async throws {
        let text = String(repeating: "x", count: 260_000)
        let id = try save([.user("Long")] + (0..<18).map { _ in .assistant(text) })
        let long = await MaayanotNavonChatImport.run(from: store, namespace: namespace, into: application)
        XCTAssertEqual(long, [.init(id: id, title: "Long")])
        XCTAssertTrue(try application.hostedConversationSummaries(in: namespace).isEmpty)
        XCTAssertEqual(try store.saved(id, namespace: namespace)?.history.messages.count, 19)
    }

    func testEveryPartOfAChatIsCarriedOver() throws {
        let id = UUID(), edited = Date(timeIntervalSince1970: 1_000)
        let question = HanlinChatMessage.user(String(repeating: "q", count: 150))
        let whole = HanlinChatMessage.assistant("Whole"), stopped = HanlinChatMessage.assistant("Stopped")
        let empty = HanlinChatMessage.assistant(""), unfinishedRun = HanlinChatMessage.assistant("Part")
        let finishedRun = HanlinChatMessage.assistant("Done"), done = UUID(), open = UUID()
        func activity(_ message: HanlinChatMessage, _ status: String, active: Bool = false) -> OtzariaHanlinToolActivity {
            .init(id: UUID().uuidString, messageID: message.id, name: "search", status: status, arguments: "{}",
                  result: "result", isActive: active)
        }
        let link = try XCTUnwrap(URL(string: "maktabah://action/v2/native.reader?route=x"))
        let old = try history(id, draft: "Unsent", messages: [question, whole, stopped, empty, unfinishedRun, finishedRun],
            activities: [activity(whole, "Completed"), activity(whole, "נכשל"), activity(whole, "נדחה"),
                         activity(stopped, "נעצר")],
            reasoning: [whole.id: "Because"], sources: [.init(id: UUID(), messageID: whole.id, destination: link)],
            runs: [unfinishedRun.id: open, finishedRun.id: done])
        let metadata = HanlinConversationRecord(namespace: namespace, conversationID: id, revision: 0,
            model: .init(provider: "test", modelID: "test-model"),
            entries: [.init(runID: done, step: 0, sequence: 0, payload: .finished(reason: "stop"))])
        let chat = MaayanotNavonChatImport.conversation(id, updatedAt: edited, history: old, metadata: metadata)

        XCTAssertEqual(chat.conversationID, id)
        XCTAssertEqual(chat.lastEdited, edited)
        XCTAssertEqual(chat.title, String(repeating: "q", count: 100))
        XCTAssertEqual(chat.draft, "Unsent")
        XCTAssertEqual(chat.messages.map(\.id), old.messages.map(\.id))
        XCTAssertEqual(chat.messages.map(\.isUnfinished), [false, false, true, true, true, false])
        let answer = chat.messages[1]
        XCTAssertEqual(answer.modelName, "test-model")
        XCTAssertEqual(answer.reasoning, "Because")
        XCTAssertEqual(answer.sources.map(\.url), [link])
        XCTAssertEqual(answer.toolResults.map(\.status), [.completed, .failed, .interrupted])
        XCTAssertEqual(answer.toolResults.first?.output, "result")
        XCTAssertNil(chat.messages[0].modelName)
    }
}
