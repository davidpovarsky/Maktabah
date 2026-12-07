import Foundation
import XCTest
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
@testable import OtzariaStructuredAnswerBoundary
@testable import OriginalStructuredInteractionBoundary

/// Complete app persistence owner and exact input projector, using original
/// pinned SDK data/contracts. This is not a Session, renderer or native UI test.
@MainActor
final class OtzariaHanlinStructuredAnswerTests: XCTestCase {
    private func fixture() throws -> (URL, HanlinHostSession, OtzariaHanlinHistory, HanlinChatMessage) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("otzaria-structured-" + UUID().uuidString)
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
            workspace: UUID().uuidString, space: "sefariaEmbedded")
        let identity = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let reference = PresentationReference("test.structured.original-profile")
        let descriptor = HostPresentationDescriptor(appID: "otzaria", defaultProfile: reference,
            availableProfiles: [.init(id: reference.id, shellID: "test.shell", catalogIDs: [.init("test.catalog")])],
            catalogProviders: [.init(reference: .init("test.catalog"), renderTargets: [.react, .swiftui],
                componentNames: ["Text", "Input"], modelInstructions: "Explicit test catalog")],
            shells: [.init(id: "test.shell", title: "Test")], hostCapabilities: [])
        let profile = try ProfileResolver.resolve(host: descriptor, conversationID: identity.conversationID)
        let user = HanlinChatMessage.user("השאלה המקורית")
        let answer = HanlinChatMessage.assistant("אב")
        let snapshot = MessagePresentationSnapshot(identity: .init(appID: "otzaria",
            conversationID: identity.conversationID, messageID: answer.id), profile: profile, values: [:])
        let history = OtzariaHanlinHistory(draft: "טיוטה שלא נשלחה\n", selectedProfile: reference,
            messages: [user, answer], presentations: [answer.id: snapshot], activities: [], reasoning: [:])
        return (root, identity, history, answer)
    }

    private func file(_ root: URL, _ identity: HanlinHostSession) -> URL {
        let n = identity.context.namespace
        return root.appendingPathComponent(n.account).appendingPathComponent(n.workspace)
            .appendingPathComponent(n.space).appendingPathComponent(identity.conversationID.uuidString + ".json")
    }

    private func record(_ identity: HanlinHostSession, run: UUID, message: UUID,
                        text: [String] = ["אב", "גד"], revision: UInt64 = 0) throws -> HanlinConversationRecord {
        let part = UUID()
        let entries = try text.enumerated().map { index, value in
            HanlinTranscriptEntry(runID: run, step: 0, sequence: UInt64(index),
                payload: .structuredPart(try .init(messageID: message, partID: part,
                    sequence: UInt64(index), payload: .textDelta(value)), context: identity.context))
        }
        return .init(namespace: identity.context.namespace, conversationID: identity.conversationID,
                     revision: revision, model: .init(provider: "fixture", modelID: "fixture"), entries: entries)
    }

    private func addresses(_ history: OtzariaHanlinHistory, _ record: HanlinConversationRecord,
                           _ identity: HanlinHostSession) throws -> [UUID: UUID] {
        try history.recoveredStructuredRuns(from: record,
            namespace: identity.context.namespace, conversationID: identity.conversationID)
    }

    func testLegacyHistoryWithoutStructuredFieldStillDecodes() async throws {
        let (_, identity, original, _) = try fixture()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        object.removeValue(forKey: "structuredRuns")
        let decoded = try JSONDecoder().decode(OtzariaHanlinHistory.self,
            from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(decoded.structuredRuns)
        XCTAssertEqual(decoded, original)
        try decoded.validate(namespace: identity.context.namespace, conversationID: identity.conversationID)
    }

    func testStructuredAddressAndOriginalSDKRecordSurviveIndependentDiskReopen() async throws {
        let (root, identity, original, answer) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let run = UUID()
        var history = original; history.structuredRuns = [answer.id: run]
        let metadata = try record(identity, run: run, message: answer.id)
        let store = OtzariaHanlinConversationStore(rootURL: root)
        let scoped = OtzariaHanlinScopedConversationStore(identity: identity, store: store, validateOwner: {})
        XCTAssertEqual(try scoped.saveHistory(history, replacing: nil), 0)
        let port: any HanlinConversationStore = scoped
        try await port.save(metadata, replacing: nil)
        let reopened = OtzariaHanlinConversationStore(rootURL: root)
        XCTAssertEqual(try reopened.history(identity.conversationID, namespace: identity.context.namespace)?.0, history)
        XCTAssertEqual(try reopened.loadMetadata(identity.conversationID, namespace: identity.context.namespace), metadata)
        XCTAssertEqual(try addresses(history, metadata, identity), [answer.id: run])
        XCTAssertEqual(history.draft, original.draft)
        XCTAssertEqual(metadata.draft, "")
    }

    func testProducerAheadOfHostCheckpointRecoversWithoutRewritingTheFile() async throws {
        let (root, identity, history, answer) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let run = UUID(), store = OtzariaHanlinConversationStore(rootURL: root)
        _ = try store.saveHistory(history, id: identity.conversationID, namespace: identity.context.namespace, replacing: nil)
        let metadata = try record(identity, run: run, message: answer.id)
        try store.saveMetadata(metadata, replacing: nil)
        let before = try Data(contentsOf: file(root, identity))
        let reopened = OtzariaHanlinConversationStore(rootURL: root)
        let saved = try XCTUnwrap(reopened.history(identity.conversationID, namespace: identity.context.namespace)?.0)
        let canonical = try XCTUnwrap(reopened.loadMetadata(identity.conversationID, namespace: identity.context.namespace))
        XCTAssertNil(saved.structuredRuns, "The producer has saved before the first host address checkpoint.")
        XCTAssertEqual(try addresses(saved, canonical, identity), [answer.id: run])
        let text = try canonical.structuredEntries(runID: run, messageID: answer.id).compactMap { entry -> String? in
            guard case .structuredPart(let part, _) = entry.payload, case .textDelta(let text) = part.payload else { return nil }
            return text
        }.joined()
        XCTAssertEqual(text, "אבגד")
        XCTAssertEqual(try OtzariaHanlinHistory.recoveredStructuredText(saved: answer.content, canonical: text), text)
        XCTAssertEqual(try Data(contentsOf: file(root, identity)), before, "Reading recovery data never commits a new authority or history.")
    }

    func testRecoveryDoesNotInventRowsForUnknownOrUserMessageIDs() async throws {
        let (_, identity, history, _) = try fixture()
        for message in [UUID(), try XCTUnwrap(history.messages.first?.id)] {
            let metadata = try record(identity, run: UUID(), message: message)
            XCTAssertTrue(try addresses(history, metadata, identity).isEmpty)
            XCTAssertEqual(history.messages.count, 2)
        }
    }

    func testSavedAddressRejectsAChangedCanonicalRun() async throws {
        let (_, identity, original, answer) = try fixture()
        var history = original; history.structuredRuns = [answer.id: UUID()]
        let metadata = try record(identity, run: UUID(), message: answer.id)
        try metadata.validate()
        XCTAssertThrowsError(try addresses(history, metadata, identity))
    }

    func testRunCannotAliasTwoAssistantRows() async throws {
        let (_, identity, original, answer) = try fixture()
        var history = original
        let second = HanlinChatMessage.assistant("עוד תשובה")
        history.messages.append(second)
        let profile = try XCTUnwrap(history.presentations[answer.id]).profile
        history.presentations[second.id] = MessagePresentationSnapshot(
            identity: .init(appID: "otzaria", conversationID: identity.conversationID, messageID: second.id),
            profile: profile, values: [:])
        let run = UUID()
        let first = try record(identity, run: run, message: answer.id, text: ["אב"])
        let other = try HanlinTranscriptEntry(runID: run, step: 0, sequence: 1,
            payload: .structuredPart(.init(messageID: second.id, partID: UUID(), sequence: 0,
                payload: .textDelta("עוד")), context: identity.context))
        let metadata = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: identity.conversationID, revision: 0, entries: first.entries + [other])
        try metadata.validate()
        XCTAssertThrowsError(try addresses(history, metadata, identity))
        history.structuredRuns = [answer.id: run, second.id: run]
        XCTAssertThrowsError(try history.validate(namespace: identity.context.namespace, conversationID: identity.conversationID))
    }

    func testAddressKeysMustBeKnownAssistantRows() async throws {
        let (_, identity, original, _) = try fixture()
        for message in [UUID(), try XCTUnwrap(original.messages.first?.id)] {
            var history = original; history.structuredRuns = [message: UUID()]
            XCTAssertThrowsError(try history.validate(namespace: identity.context.namespace,
                                                       conversationID: identity.conversationID))
        }
    }

    func testRecoveryRejectsForeignNamespaceConversationAndMalformedOrder() async throws {
        let (_, identity, history, answer) = try fixture()
        let metadata = try record(identity, run: UUID(), message: answer.id)
        let foreign = try HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
            workspace: identity.context.namespace.workspace, space: identity.context.namespace.space)
        let wrongNamespace = HanlinConversationRecord(namespace: foreign,
            conversationID: identity.conversationID, revision: 0, entries: [])
        let wrongConversation = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: UUID(), revision: 0, entries: [])
        let badOrder = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: identity.conversationID, revision: 0, entries: [metadata.entries[1], metadata.entries[0]])
        for invalid in [wrongNamespace, wrongConversation, badOrder] {
            XCTAssertThrowsError(try addresses(history, invalid, identity))
        }
        XCTAssertEqual(try addresses(history, metadata, identity).count, 1)
    }

    func testSDKMetadataDeletionKeepsStructuredHistoryAndExactText() async throws {
        let (root, identity, original, answer) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let run = UUID(), store = OtzariaHanlinConversationStore(rootURL: root)
        var history = original; history.structuredRuns = [answer.id: run]
        _ = try store.saveHistory(history, id: identity.conversationID,
                                 namespace: identity.context.namespace, replacing: nil)
        try store.saveMetadata(record(identity, run: run, message: answer.id), replacing: nil)
        try store.deleteMetadata(identity.conversationID, namespace: identity.context.namespace, replacing: 0)
        let reopened = OtzariaHanlinConversationStore(rootURL: root)
        XCTAssertNil(try reopened.loadMetadata(identity.conversationID, namespace: identity.context.namespace))
        XCTAssertEqual(try reopened.history(identity.conversationID, namespace: identity.context.namespace)?.0, history)
        let emptyMetadata = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: identity.conversationID, revision: 0)
        XCTAssertEqual(try addresses(history, emptyMetadata, identity), [answer.id: run],
                       "Missing metadata preserves the saved row address for the unavailable-content fallback.")
    }

    func testRecoveryTextRequiresExactUTF8PrefixAndKeepsTheOriginalLimit() async throws {
        for (saved, canonical) in [("", "תשובה"), ("אב", "אבגד"), ("same", "same"), ("", "")] {
            XCTAssertEqual(try OtzariaHanlinHistory.recoveredStructuredText(saved: saved, canonical: canonical), canonical)
        }
        for (saved, canonical) in [("אבגד", "אב"), ("אב", "אג"), ("x", "")] {
            XCTAssertThrowsError(try OtzariaHanlinHistory.recoveredStructuredText(saved: saved, canonical: canonical))
        }
        let composed = "\u{00e9}", decomposed = "e\u{0301}"
        XCTAssertEqual(composed, decomposed, "Swift semantic equality is insufficient for canonical byte provenance.")
        XCTAssertThrowsError(try OtzariaHanlinHistory.recoveredStructuredText(saved: composed, canonical: decomposed))
        let limit = String(repeating: "א", count: 131_072)
        XCTAssertEqual(limit.utf8.count, 262_144)
        XCTAssertEqual(try OtzariaHanlinHistory.recoveredStructuredText(saved: "", canonical: limit), limit)
        XCTAssertThrowsError(try OtzariaHanlinHistory.recoveredStructuredText(saved: "", canonical: limit + "a"))
    }

    func testRejectedStructuredAddressWritePreservesTheCommittedEnvelope() async throws {
        let (root, identity, history, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OtzariaHanlinConversationStore(rootURL: root)
        _ = try store.saveHistory(history, id: identity.conversationID,
                                 namespace: identity.context.namespace, replacing: nil)
        let before = try Data(contentsOf: file(root, identity))
        var bad = history; bad.structuredRuns = [history.messages[0].id: UUID()]
        XCTAssertThrowsError(try store.saveHistory(bad, id: identity.conversationID,
            namespace: identity.context.namespace, replacing: 0))
        XCTAssertEqual(try Data(contentsOf: file(root, identity)), before)
        XCTAssertEqual(try store.history(identity.conversationID, namespace: identity.context.namespace)?.1, 0)
    }

    func testRawStructuredFramesStayOnlyInTheOriginalSDKMetadata() async throws {
        let (root, identity, original, answer) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let run = UUID(), part = UUID()
        // Exact official-shaped frame from the pinned original public consumer fixture.
        // This test checks durable byte storage, not catalog or renderer admission.
        let raw = Data(#"{"version":"1.0","createSurface":{"surfaceId":"host-form","catalogId":"https://example.test/a2ui/host-fields/v1"}}"#.utf8)
        let entry = try HanlinTranscriptEntry(runID: run, step: 0, sequence: 0,
            payload: .structuredPart(.init(messageID: answer.id, partID: part, sequence: 0,
                payload: .a2uiMessage(protocolVersion: "1.0", json: raw)), context: identity.context))
        let metadata = HanlinConversationRecord(namespace: identity.context.namespace,
            conversationID: identity.conversationID, revision: 0, entries: [entry])
        var history = original; history.structuredRuns = [answer.id: run]
        let store = OtzariaHanlinConversationStore(rootURL: root)
        _ = try store.saveHistory(history, id: identity.conversationID,
                                 namespace: identity.context.namespace, replacing: nil)
        try store.saveMetadata(metadata, replacing: nil)
        let reopened = OtzariaHanlinConversationStore(rootURL: root)
        let loaded = try XCTUnwrap(reopened.loadMetadata(identity.conversationID, namespace: identity.context.namespace))
        XCTAssertEqual(loaded, metadata)
        let entries = try loaded.structuredEntries(runID: run, messageID: answer.id)
        guard case .structuredPart(let saved, _) = try XCTUnwrap(entries.first).payload,
              case .a2uiMessage(let version, let bytes) = saved.payload else {
            XCTFail("The original canonical payload must remain typed."); return
        }
        XCTAssertEqual(version, "1.0"); XCTAssertEqual(bytes, raw)
        let historyObject = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(history)) as? [String: Any])
        XCTAssertNotNil(historyObject["structuredRuns"])
        XCTAssertNil(historyObject["entries"])
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(history), as: UTF8.self).contains("createSurface"))
    }

    private func request(_ values: [String: HanlinJSONValue],
                         action: String = "continue_conversation") throws -> HanlinHostInteractionRequest {
        let (_, identity, _, answer) = try fixture()
        return .init(origin: .init(session: identity, runID: UUID(), messageID: answer.id, partID: UUID()),
                     actionID: action, arguments: .object(values))
    }

    private func action(_ message: String = "  הסבר עוד\n") -> [String: HanlinJSONValue] {
        ["name": .string("continue_conversation"), "surfaceId": .string("surface-1"),
         "sourceComponentId": .string("follow-up"), "timestamp": .string("2026-12-07T00:00:00Z"),
         "context": .object(["message": .string(message)])]
    }

    private func projected(_ values: [String: HanlinJSONValue],
                           action: String = "continue_conversation") throws -> String {
        try OtzariaStructuredAnswerBoundary.OtzariaHanlinConversationInteractionSource
            .userMessage(for: request(values, action: action))
    }

    func testOriginalRendererEnvelopeNowProjectsTheResolvedUserMessage() async throws {
        var values = action(); values["userMessage"] = .string("A descriptive label must not replace the resolved message")
        values["metadata"] = .object(["client": .string("original-renderer")])
        let wire = try HanlinJSONValue.object(values).canonicalJSONData()
        let decoded = try HanlinJSONValue.decodeCanonicalJSON(wire)
        guard case .object(let originalValues) = decoded else { return XCTFail("Original canonical JSON lost its object.") }
        let input = try request(originalValues)
        let source: any HanlinHostInteractionSource = OtzariaStructuredAnswerBoundary.OtzariaHanlinConversationInteractionSource()
        let result = try await source.prepareInteraction(input)
        XCTAssertEqual(result.userMessage, "  הסבר עוד\n")
        XCTAssertEqual(try projected(originalValues), result.userMessage)
    }

    func testAuthenticBaselineRefusesTheSameRendererEnvelope() async throws {
        let input = try request(action())
        XCTAssertThrowsError(try OriginalStructuredInteractionBoundary.OtzariaHanlinConversationInteractionSource.userMessage(for: input))
        XCTAssertEqual(try OtzariaStructuredAnswerBoundary.OtzariaHanlinConversationInteractionSource.userMessage(for: input), "  הסבר עוד\n")
    }

    func testRendererEnvelopeRequiresEveryOriginalFieldAndRejectsUnknownRootKeys() async throws {
        for key in ["name", "surfaceId", "sourceComponentId", "timestamp", "context"] {
            var values = action(); values.removeValue(forKey: key)
            XCTAssertThrowsError(try projected(values), "Missing \(key)")
        }
        for key in ["name", "surfaceId", "sourceComponentId", "timestamp"] {
            var values = action(); values[key] = .number(1)
            XCTAssertThrowsError(try projected(values), "Wrong type \(key)")
        }
        for key in ["version", "grant", "tools", "url", "message"] {
            var values = action(); values[key] = .string("unexpected")
            XCTAssertThrowsError(try projected(values), "Extra root \(key)")
        }
        for invalid in [HanlinJSONValue.null, .array([]), .string("not an object")] {
            var values = action(); values["context"] = invalid
            XCTAssertThrowsError(try projected(values))
        }
    }

    func testResolvedContextCannotCarryToolsSourcesOrExecutionAuthority() async throws {
        for key in ["grant", "tools", "url", "resultID", "capabilities", "operation"] {
            var values = action()
            values["context"] = .object(["message": .string("A follow-up"), key: .string("not authority")])
            XCTAssertThrowsError(try projected(values), key)
        }
        var empty = action(); empty["context"] = .object([:])
        XCTAssertThrowsError(try projected(empty))
        var wrong = action(); wrong["context"] = .object(["message": .null])
        XCTAssertThrowsError(try projected(wrong))
    }

    func testActionAndEnvelopeNamesMustBothBeConversationContinuation() async throws {
        for name in ["", "open_source", "open_url", "notes.prepareDraft", "continueConversation"] {
            XCTAssertThrowsError(try projected(action(), action: name))
            var values = action(); values["name"] = .string(name)
            XCTAssertThrowsError(try projected(values))
        }
    }

    func testResolvedMessageBoundsUseUTF8AndPreserveWhitespace() async throws {
        let exact = String(repeating: "א", count: 16_384)
        XCTAssertEqual(exact.utf8.count, 32_768)
        XCTAssertEqual(try projected(action(exact)), exact)
        for message in ["", " \n\t ", exact + "a", String(repeating: "x", count: 32_769)] {
            XCTAssertThrowsError(try projected(action(message)))
        }
        let text = "\n  שאלה מדויקת  \n"
        XCTAssertEqual(try projected(action(text)), text)
    }

    func testRendererAddressFieldsRemainBoundedAndOptionalFieldsKeepOriginalTypes() async throws {
        for key in ["surfaceId", "sourceComponentId"] {
            for value in ["", String(repeating: "a", count: 513)] {
                var values = action(); values[key] = .string(value)
                XCTAssertThrowsError(try projected(values))
            }
            var values = action(); values[key] = .string(String(repeating: "a", count: 512))
            XCTAssertEqual(try projected(values), "  הסבר עוד\n")
        }
        for value in ["", String(repeating: "a", count: 129)] {
            var values = action(); values["timestamp"] = .string(value)
            XCTAssertThrowsError(try projected(values))
        }
        for wrong in [HanlinJSONValue.null, .number(1), .array([]), .object([:])] {
            var values = action(); values["userMessage"] = wrong
            XCTAssertThrowsError(try projected(values))
        }
        for wrong in [HanlinJSONValue.null, .number(1), .array([]), .string("wrong")] {
            var values = action(); values["metadata"] = wrong
            XCTAssertThrowsError(try projected(values))
        }
        var values = action(); values["userMessage"] = .string(""); values["metadata"] = .object([:])
        XCTAssertEqual(try projected(values), "  הסבר עוד\n")
    }

    func testOptionalDescriptionNeverSuppliesTheConversationPrompt() async throws {
        var values = action("The resolved follow-up")
        values["userMessage"] = .string("An unrelated renderer description")
        values["metadata"] = .object(["message": .string("Not the user's resolved context")])
        XCTAssertEqual(try projected(values), "The resolved follow-up")
        values["context"] = .object([:])
        XCTAssertThrowsError(try projected(values))
    }

    func testExistingOpenUIInputKeepsItsExactCompatibleBranch() async throws {
        let message = "  שאלה קיימת\n"
        XCTAssertEqual(try projected(["message": .string(message)]), message)
        XCTAssertThrowsError(try projected(["message": .string(message), "grant": .string("not allowed")]))
    }
    func testOriginal64RunLimitRefusesTheNextTurnWithoutGrowingState() {
        var admission = OtzariaHanlinStructuredPresentationAdmission()
        XCTAssertEqual(HanlinA2UIContentLimits.maximumRuns, 64)
        for _ in 0..<HanlinA2UIContentLimits.maximumRuns {
            XCTAssertTrue(admission.canBeginTurn)
            admission.observeOriginalRun(UUID())
        }
        XCTAssertFalse(admission.canBeginTurn)
        XCTAssertFalse(admission.hasFailed, "A reached limit preserves the completed presentation.")
        let accepted = admission.runIDs
        admission.observeOriginalRun(UUID())
        XCTAssertFalse(admission.canBeginTurn)
        XCTAssertTrue(admission.hasFailed)
        XCTAssertEqual(admission.runIDs, accepted, "Unexpected overflow cannot grow the retained set.")
    }

    func testRepeatedFramesAndCompletionCountTheOriginalRunOnlyOnce() {
        var admission = OtzariaHanlinStructuredPresentationAdmission()
        let run = UUID()
        for _ in 0..<512 { admission.observeOriginalRun(run) }
        XCTAssertEqual(admission.runIDs, Set([run]))
        XCTAssertTrue(admission.canBeginTurn)
        for _ in 1..<HanlinA2UIContentLimits.maximumRuns { admission.observeOriginalRun(UUID()) }
        XCTAssertFalse(admission.canBeginTurn)
        XCTAssertEqual(admission.runIDs.count, HanlinA2UIContentLimits.maximumRuns)
        XCTAssertFalse(admission.hasFailed)
        admission.observeOriginalRun(run)
        XCTAssertFalse(admission.hasFailed, "The same completion is idempotent even at the limit.")
    }

    func testOriginalConsumerFailureBlocksAdmissionBeforeTheRunLimit() {
        var admission = OtzariaHanlinStructuredPresentationAdmission()
        let run = UUID()
        admission.observeOriginalRun(run)
        XCTAssertTrue(admission.canBeginTurn)
        admission.originalConsumerFailed()
        XCTAssertTrue(admission.hasFailed)
        XCTAssertFalse(admission.canBeginTurn)
        let accepted = admission.runIDs
        for _ in 0..<128 {
            admission.observeOriginalRun(run)
            admission.observeOriginalRun(UUID())
        }
        XCTAssertEqual(admission.runIDs, accepted)
        XCTAssertFalse(admission.canBeginTurn, "Neither old completions nor later identities revive a failed consumer.")
    }

    func testCompletionOnlyRunsAndAnEarlyFailureStayBoundToTheirOwner() {
        var owner = OtzariaHanlinStructuredPresentationAdmission()
        // No frame or persisted structured address is needed to consume an
        // original completion's lifetime slot.
        for _ in 0..<17 { owner.observeOriginalRun(UUID()) }
        XCTAssertEqual(owner.runIDs.count, 17)
        owner.originalConsumerFailed()
        let freshOwner = OtzariaHanlinStructuredPresentationAdmission()
        XCTAssertTrue(freshOwner.canBeginTurn)
        XCTAssertTrue(freshOwner.runIDs.isEmpty)
        XCTAssertFalse(owner.canBeginTurn, "A separate owner cannot reset this consumer's admission.")
        XCTAssertEqual(owner.runIDs.count, 17)
    }

}
