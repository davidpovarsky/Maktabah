import XCTest
import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinOriginalChatData
@testable import OtzariaHanlinConversationBoundary

/// Original contract/data declarations and exact downstream input/state
/// methods only. Full Session, provider and native UI acceptance are separate.
final class OtzariaHanlinConversationInteractionTests: XCTestCase, @unchecked Sendable {
    private func request(_ message: String, actionID: String = "continue_conversation",
                         arguments: HanlinJSONValue? = nil) throws -> HanlinHostInteractionRequest {
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: "interaction-fixture",
            workspace: "original-workspace", space: "otzaria")
        let session = HanlinHostSession(conversationID: UUID(), context: .init(namespace: namespace,
            sceneID: UUID(), generation: UUID(), objectReference: "original-reader"))
        return .init(origin: .init(session: session, runID: UUID(), messageID: UUID(), partID: UUID()),
            actionID: actionID, arguments: arguments ?? .object(["message": .string(message)]))
    }

    func testInteractionOriginalProtocolProjectsExactHebrewInput() async throws {
        let text = "  הסבר את המפרש הזה\nבלי לשנות את הטיוטה.  "
        let input = try request(text)
        let source: any HanlinHostInteractionSource = OtzariaHanlinConversationInteractionSource()
        let projected = try await source.prepareInteraction(input)
        XCTAssertEqual(projected.userMessage, text)
        XCTAssertEqual(try OtzariaHanlinConversationInteractionSource.userMessage(for: input), text)
    }

    func testInteractionRejectsToolNavigationAndNoteActionIDs() throws {
        for action in ["", "continueConversation", "open_source", "open_url", "notes.prepareDraft", "reader.getSection"] {
            XCTAssertThrowsError(try OtzariaHanlinConversationInteractionSource.userMessage(for: request("A question", actionID: action))) {
                XCTAssertEqual($0 as? HanlinHostError, .invalidArguments)
            }
        }
    }

    func testInteractionRejectsExtraAuthorityFieldsAndWrongShapes() throws {
        let values: [HanlinJSONValue] = [
            .null, .string("question"), .array([.string("question")]), .object([:]),
            .object(["message": .null]),
            .object(["message": .string("question"), "url": .string("maktabah://action/forged")]),
            .object(["message": .string("question"), "tools": .array([.string("notes.prepareDraft")])]),
            .object(["message": .string("question"), "grant": .string("contentRead")]),
        ]
        for arguments in values {
            XCTAssertThrowsError(try OtzariaHanlinConversationInteractionSource.userMessage(for: request("ignored", arguments: arguments)))
        }
    }

    func testInteractionBoundsUnicodeBytesWithoutChangingTheMessage() throws {
        for text in ["", " \n\t ", String(repeating: "א", count: 16_385), String(repeating: "x", count: 32_769)] {
            XCTAssertThrowsError(try OtzariaHanlinConversationInteractionSource.userMessage(for: request(text)))
        }
        let exact = String(repeating: "א", count: 16_384)
        XCTAssertEqual(exact.utf8.count, 32_768)
        XCTAssertEqual(try OtzariaHanlinConversationInteractionSource.userMessage(for: request(exact)), exact)
    }

    func testInteractionFollowupPreservesUnsentDraftAndCapabilities() throws {
        let boundary = ExtractedConversationTurnBoundary()
        let original = [HanlinChatMessage.user("Original question"), .assistant("Original answer")]
        let attachment = HanlinCapabilityAttachment(reference: .init(kind: .mcp, sourceID: "fixture.unused",
            capabilityID: "not-attached-to-followup"), title: "Unsent choice")
        boundary.messages = original
        boundary.draft = "טיוטה שלא נשלחה\n"
        boundary.draftCapabilities = [attachment]
        let input = try request("הסבר עוד")
        let prompt = try OtzariaHanlinConversationInteractionSource.userMessage(for: input)
        let modelHistory = boundary.prepare(prompt: prompt, selectedCapabilities: [], interaction: input)
        XCTAssertEqual(boundary.draft, "טיוטה שלא נשלחה\n")
        XCTAssertEqual(boundary.draftCapabilities, [attachment])
        XCTAssertTrue(boundary.messageCapabilities.isEmpty)
        XCTAssertEqual(Array(boundary.messages.dropLast()), original)
        XCTAssertEqual(boundary.messages.last?.content, prompt)
        XCTAssertEqual(boundary.messages.last?.role, "user")
        // The original SDK continueInteraction appends the projected input.
        // The downstream caller must pass only the prior model history.
        XCTAssertEqual(modelHistory, [.init(role: .user, text: "Original question"), .init(role: .assistant, text: "Original answer")])
        XCTAssertFalse(boundary.isMutatingHistory)
    }

    func testInteractionComposerSendKeepsOriginalSingleMessageAndAttachmentBehavior() {
        let boundary = ExtractedConversationTurnBoundary()
        let attachment = HanlinCapabilityAttachment(reference: .init(kind: .skill, sourceID: "fixture.original",
            capabilityID: "selected-skill"), title: "Explicit choice")
        boundary.messages = [.assistant("Prior answer")]
        boundary.draft = "Question from the composer"
        boundary.draftCapabilities = [attachment]
        let history = boundary.prepare(prompt: boundary.draft, selectedCapabilities: boundary.draftCapabilities, interaction: nil)
        XCTAssertEqual(boundary.draft, "")
        XCTAssertTrue(boundary.draftCapabilities.isEmpty)
        XCTAssertEqual(history, [.init(role: .assistant, text: "Prior answer"), .init(role: .user, text: "Question from the composer")])
        XCTAssertEqual(boundary.messages.count, 2)
        XCTAssertEqual(boundary.messageCapabilities[boundary.messages.last!.id], [attachment])
        XCTAssertFalse(boundary.isMutatingHistory)
    }

    func testInteractionExistingBusyAndRevokedOwnerGatesPreventAnotherTurn() {
        let boundary = ExtractedConversationTurnBoundary()
        XCTAssertFalse(boundary.mayBegin)
        boundary.isConfigured = true; XCTAssertTrue(boundary.mayBegin)
        boundary.closed = true; XCTAssertFalse(boundary.mayBegin); boundary.closed = false
        boundary.storageFailed = true; XCTAssertFalse(boundary.mayBegin); boundary.storageFailed = false
        boundary.isStreaming = true; XCTAssertFalse(boundary.mayBegin); boundary.isStreaming = false
        boundary.isConnecting = true; XCTAssertFalse(boundary.mayBegin); boundary.isConnecting = false
        boundary.isNavigating = true; XCTAssertFalse(boundary.mayBegin); boundary.isNavigating = false
        boundary.operation = Task {}; XCTAssertFalse(boundary.mayBegin); boundary.operation = nil
        boundary.sourceNavigation = Task {}; XCTAssertFalse(boundary.mayBegin); boundary.sourceNavigation = nil
        boundary.messages = (0..<254).map { .user("\($0)") }; XCTAssertTrue(boundary.mayBegin)
        boundary.messages.append(.assistant("Limit")); XCTAssertFalse(boundary.mayBegin)
    }
}
