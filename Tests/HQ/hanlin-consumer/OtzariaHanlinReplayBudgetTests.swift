import Foundation
import XCTest
import HanlinA2UI
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
@testable import AI_Hanlin
@testable import HanlinChatCore
@testable import OtzariaReplayBoundary

/// Whole original read-only text adapter, projection, public consumer and decoder;
/// renderer/Surface/Session ports trap if called. No UI/network acceptance.
@MainActor
final class HanlinReplayBudgetTests: XCTestCase {
    struct Fixture {
        let identity: HanlinHostSession
        var history: OtzariaHanlinHistory
        var record: HanlinConversationRecord
        let assistants: [HanlinChatMessage]
        let runs: [UUID]
    }

    private func fixture(runs count: Int, frames: Int = 1, text: String = "x", saved: String = "x") throws -> Fixture {
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
            workspace: UUID().uuidString, space: "sefariaEmbedded")
        let identity = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
        let reference = PresentationReference("test.replay.original-profile")
        let descriptor = HostPresentationDescriptor(appID: "otzaria", defaultProfile: reference,
            availableProfiles: [.init(id: reference.id, shellID: "test.shell", catalogIDs: [.init("test.catalog")])],
            catalogProviders: [.init(reference: .init("test.catalog"), renderTargets: [.react, .swiftui],
                componentNames: ["Text"], modelInstructions: "Explicit test profile")],
            shells: [.init(id: "test.shell", title: "Test")], hostCapabilities: [])
        let profile = try ProfileResolver.resolve(host: descriptor, conversationID: identity.conversationID)
        var messages: [HanlinChatMessage] = [], assistants: [HanlinChatMessage] = []
        var snapshots: [UUID: MessagePresentationSnapshot] = [:], entries: [HanlinTranscriptEntry] = []
        var runs: [UUID] = []
        for _ in 0..<count {
            messages.append(.user("Original question"))
            let answer = HanlinChatMessage.assistant(saved), run = UUID()
            messages.append(answer); assistants.append(answer); runs.append(run)
            snapshots[answer.id] = .init(identity: .init(appID: "otzaria",
                conversationID: identity.conversationID, messageID: answer.id), profile: profile, values: [:])
            for frame in 0..<frames {
                let part = try HanlinChatStructuredPart(messageID: answer.id, partID: UUID(),
                    sequence: UInt64(frame), payload: .textDelta(text))
                entries.append(.init(runID: run, step: 0, sequence: UInt64(entries.count),
                    payload: .structuredPart(part, context: identity.context)))
            }
        }
        let history = OtzariaHanlinHistory(draft: "Original unsent draft\n", selectedProfile: reference,
            messages: messages, presentations: snapshots, activities: [], reasoning: [:])
        let record = HanlinConversationRecord(namespace: namespace, conversationID: identity.conversationID,
            revision: 0, entries: entries)
        try history.validate(namespace: namespace, conversationID: identity.conversationID)
        try record.validate()
        return Fixture(identity: identity, history: history, record: record, assistants: assistants, runs: runs)
    }

    private func plan(_ fixture: Fixture) throws -> OtzariaHanlinStructuredReplayPlan {
        try .make(fixture.history, from: fixture.record,
            namespace: fixture.identity.context.namespace, conversationID: fixture.identity.conversationID)
    }
    private func restored(_ fixture: Fixture) throws -> RepairedRestore {
        try RepairedRestore(history: fixture.history, record: fixture.record, identity: fixture.identity)
    }
    private func replacingEntries(_ original: HanlinConversationRecord, _ entries: [HanlinTranscriptEntry]) -> HanlinConversationRecord {
        .init(namespace: original.namespace, conversationID: original.conversationID, revision: original.revision, entries: entries)
    }
    private func wire(_ texts: [String]) throws -> String {
        let parts: [[String: Any]] = texts.enumerated().map { index, text in
            ["part": "text\(index)", "kind": "text", "text": text, "a2uiJSON": NSNull()]
        }
        return try XCTUnwrap(String(data: JSONSerialization.data(withJSONObject: ["parts": parts]), encoding: .utf8))
    }
    private func response(_ message: UUID, hostBound: Bool) -> HanlinNativeStructuredResponse {
        .init(messageID: message) { parts in
            try HanlinA2UIPresentationConsumer.validateCompleteParts(parts)
            if hostBound { try OtzariaHanlinStructuredReplayPlan.validateCompleteHostText(parts, messageID: message) }
        }
    }

    func testOriginal4096FrameFailureAndWholeRecentSuffixThroughActualRestore() async throws {
        let f = try fixture(runs: 33, frames: 128)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("otz-replay-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = OtzariaHanlinConversationStore(rootURL: root)
        _ = try store.saveHistory(f.history, id: f.identity.conversationID, namespace: f.identity.context.namespace, replacing: nil)
        try store.saveMetadata(f.record, replacing: nil)
        let ns = f.identity.context.namespace
        let path = root.appendingPathComponent(ns.account).appendingPathComponent(ns.workspace)
            .appendingPathComponent(ns.space).appendingPathComponent(f.identity.conversationID.uuidString + ".json")
        let before = try Data(contentsOf: path)
        XCTAssertLessThan(before.count, OtzariaHanlinConversationStore.maximumBytes)
        XCTAssertThrowsError(try OriginalBaselineRestore(history: f.history, record: f.record, identity: f.identity)) { error in
            XCTAssertEqual(error as? HanlinA2UIAgentPresentationAdapter.AdmissionError, .resourceLimit)
        }
        let result = try restored(f)
        let rendered = result.messages.filter { result.structuredProjection(for: $0) != nil }
        XCTAssertEqual(rendered.map(\.id), f.assistants.suffix(32).map(\.id))
        XCTAssertEqual(result.structuredRuns.count, 33)
        XCTAssertEqual(result.messages.first(where: { $0.id == f.assistants[0].id })?.content, "x")
        XCTAssertNil(result.structuredProjection(for: f.assistants[0]), "Existing unavailable UI receives the complete excluded row.")
        XCTAssertEqual(result.messages.count, f.history.messages.count)
        XCTAssertEqual(try Data(contentsOf: path), before, "Rendering must not rewrite canonical metadata or saved history.")
        XCTAssertEqual(try store.loadMetadata(f.identity.conversationID, namespace: ns), f.record)
        XCTAssertEqual(try store.history(f.identity.conversationID, namespace: ns)?.0, f.history)
    }

    func testOriginalRunAndMessageLimitRetainsNewest64CompleteAnswers() async throws {
        let f = try fixture(runs: 65)
        let result = try restored(f)
        XCTAssertEqual(try plan(f).messages.map(\.id), f.assistants.suffix(HanlinA2UIContentLimits.maximumRuns).map(\.id))
        XCTAssertEqual(result.messages.filter { result.structuredProjection(for: $0) != nil }.count, 64)
        XCTAssertEqual(result.structuredRuns.count, 65)
    }

    func testOriginalPerMessagePartLimitLeavesWholeAnswerUnavailable() async throws {
        let f = try fixture(runs: 1, frames: HanlinA2UIContentLimits.maximumPartsPerMessage + 1)
        XCTAssertThrowsError(try OriginalBaselineRestore(history: f.history, record: f.record, identity: f.identity))
        let result = try restored(f)
        XCTAssertTrue(try plan(f).messages.isEmpty)
        XCTAssertEqual(result.messages, f.history.messages)
        XCTAssertNil(result.structuredProjection(for: f.assistants[0]))
        XCTAssertEqual(result.structuredRuns[f.assistants[0].id], f.runs[0])
    }

    func testExistingOversizedCanonicalTextPreservesSavedPrefixAndReopensUnavailable() async throws {
        let f = try fixture(runs: 1, text: String(repeating: "x", count: 300_000), saved: "")
        XCTAssertThrowsError(try OriginalBaselineRestore(history: f.history, record: f.record, identity: f.identity)) { error in
            XCTAssertEqual(error as? HanlinHostError, .invalidRecord)
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let before = try encoder.encode(f.record)
        let result = try restored(f)
        XCTAssertTrue(try plan(f).messages.isEmpty)
        XCTAssertEqual(result.messages, f.history.messages)
        XCTAssertEqual(result.structuredRuns[f.assistants[0].id], f.runs[0])
        XCTAssertNil(result.structuredProjection(for: f.assistants[0]))
        XCTAssertEqual(try encoder.encode(f.record), before)
    }

    func testOriginalPerMessageTextLimitRemainsAWholeRowBoundary() async throws {
        let f = try fixture(runs: 1, frames: 3,
            text: String(repeating: "x", count: HanlinA2UIContentLimits.maximumTextBytesPerMessage / 2))
        XCTAssertTrue(try plan(f).messages.isEmpty)
        XCTAssertEqual(try restored(f).messages, f.history.messages)
    }

    func testOriginalAggregateWireBudgetAdmitsWholeSuffixUsingTypedRecord() async throws {
        // Typed-record budget control only: this large aggregate is not saved
        // through the smaller app envelope gate.
        let f = try fixture(runs: 33, text: String(repeating: "x", count: 262_144))
        let selected = try plan(f)
        XCTAssertEqual(selected.messages.map(\.id), f.assistants.suffix(32).map(\.id))
        XCTAssertEqual(selected.messages.count * 262_144, HanlinA2UIContentLimits.maximumWireBytes)
    }

    func testCapacityWindowNeverSkipsAnOversizedMiddleRunOrReplaysItPartially() async throws {
        var f = try fixture(runs: 3)
        let original = f.record.entries
        let oversized = try HanlinChatStructuredPart(messageID: f.assistants[1].id, partID: UUID(),
            sequence: 0, payload: .textDelta(String(repeating: "x", count: 300_000)))
        let replaced = HanlinTranscriptEntry(runID: f.runs[1], step: 0, sequence: 1,
            payload: .structuredPart(oversized, context: f.identity.context))
        f.record = replacingEntries(f.record, [original[0], replaced, original[2]])
        let result = try restored(f)
        XCTAssertEqual(try plan(f).messages.map(\.id), [f.assistants[2].id])
        XCTAssertEqual(result.messages, f.history.messages)
        XCTAssertNil(result.structuredProjection(for: f.assistants[0]))
        XCTAssertNil(result.structuredProjection(for: f.assistants[1]))
    }

    func testMissingCanonicalFramesDoNotConsumeTheOriginalRunBudget() async throws {
        var f = try fixture(runs: 65)
        f.history.structuredRuns = Dictionary(uniqueKeysWithValues: zip(f.assistants.map(\.id), f.runs))
        f.record = replacingEntries(f.record, Array(f.record.entries.dropLast()))
        let result = try restored(f)
        XCTAssertEqual(try plan(f).messages.map(\.id), f.assistants.prefix(64).map(\.id))
        XCTAssertEqual(result.structuredRuns.count, 65)
        XCTAssertEqual(result.messages.last?.content, f.history.messages.last?.content)
    }

    func testOriginalIdempotentCanonicalReplayCountsOnce() async throws {
        var f = try fixture(runs: 2)
        let first = f.record.entries[0], last = f.record.entries[1]
        var entries: [HanlinTranscriptEntry] = []
        for i in 0..<4096 {
            entries.append(.init(runID: first.runID, step: 0, sequence: UInt64(i), payload: first.payload))
        }
        entries.append(.init(runID: last.runID, step: 0, sequence: UInt64(entries.count), payload: last.payload))
        f.record = replacingEntries(f.record, entries)
        XCTAssertEqual(try plan(f).messages.count, 2)
        let result = try restored(f)
        XCTAssertEqual(result.messages.filter { $0.role == "assistant" }.map(\.content), ["x", "x"])
    }

    func testMalformedOrderFailsBeforeCapacityFallback() async throws {
        var f = try fixture(runs: 2, text: String(repeating: "x", count: 300_000), saved: "")
        f.record = replacingEntries(f.record, Array(f.record.entries.reversed()))
        XCTAssertThrowsError(try plan(f))
        XCTAssertThrowsError(try restored(f))
    }

    func testForeignNamespaceAndConversationFailBeforeCapacityFallback() async throws {
        var f = try fixture(runs: 1, text: String(repeating: "x", count: 300_000), saved: "")
        let original = f.record
        let other = try HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
            workspace: f.identity.context.namespace.workspace, space: f.identity.context.namespace.space)
        f.record = .init(namespace: other, conversationID: original.conversationID, revision: 0, entries: [])
        XCTAssertThrowsError(try plan(f))
        f.record = .init(namespace: original.namespace, conversationID: UUID(), revision: 0, entries: [])
        XCTAssertThrowsError(try plan(f))
    }

    func testChangedRunAddressFailsEvenWhenItsRowWouldExceedCapacity() async throws {
        var f = try fixture(runs: 1, text: String(repeating: "x", count: 300_000), saved: "")
        f.history.structuredRuns = [f.assistants[0].id: UUID()]
        XCTAssertThrowsError(try plan(f))
    }

    func testSelectedCanonicalPrefixMismatchStillFailsClosed() async throws {
        let f = try fixture(runs: 1, text: "canonical", saved: "divergent")
        XCTAssertThrowsError(try restored(f)) { error in
            XCTAssertEqual(error as? HanlinHostError, .invalidRecord)
        }
    }

    func testOriginalCompleteDecoderNowRefusesOversizeBeforeReturningAnyCanonicalPart() async throws {
        let message = UUID(), input = try wire([String(repeating: "x", count: 300_000)])
        let baseline = try await response(message, hostBound: false).decodeComplete(input)
        XCTAssertEqual(baseline.count, 1, "Original SDK alone accepts a valid batch beyond the existing host history bound.")
        var delivered: [HanlinChatStructuredPart] = []
        do {
            delivered = try await response(message, hostBound: true).decodeComplete(input)
            XCTFail("Host-sized complete answer must be rejected before original Session can receive a part.")
        } catch {
            XCTAssertEqual(error as? HanlinNativeStructuredResponseError, .invalidResponse)
        }
        XCTAssertTrue(delivered.isEmpty)
    }

    func testCompleteDecoderCountsAllSegmentsAgainstHostBudget() async throws {
        let message = UUID(), segment = String(repeating: "x", count: 131_073)
        let input = try wire([segment, segment])
        let baseline = try await response(message, hostBound: false).decodeComplete(input)
        XCTAssertEqual(baseline.count, 2)
        do {
            _ = try await response(message, hostBound: true).decodeComplete(input)
            XCTFail("Each segment fits separately but the complete host answer does not.")
        } catch { XCTAssertEqual(error as? HanlinNativeStructuredResponseError, .invalidResponse) }
    }

    func testCompleteDecoderPreservesExactHostUTF8Boundary() async throws {
        let message = UUID(), exact = String(repeating: "א", count: 131_072)
        let parts = try await response(message, hostBound: true).decodeComplete(wire([exact]))
        XCTAssertEqual(parts.count, 1)
        guard case .textDelta(let value) = parts[0].payload else { return XCTFail("Original text part required") }
        XCTAssertTrue(value.utf8.elementsEqual(exact.utf8))
        do {
            _ = try await response(message, hostBound: true).decodeComplete(wire([exact + "א"]))
            XCTFail("Character count cannot replace the existing UTF-8 bound.")
        } catch { XCTAssertEqual(error as? HanlinNativeStructuredResponseError, .invalidResponse) }
    }

    func testHostCompleteValidationUsesOriginalIdempotenceAndMessageIdentity() async throws {
        let message = UUID(), part = try HanlinChatStructuredPart(messageID: message, partID: UUID(),
            sequence: 0, payload: .textDelta(String(repeating: "x", count: 200_000)))
        try OtzariaHanlinStructuredReplayPlan.validateCompleteHostText([part, part], messageID: message)
        XCTAssertThrowsError(try OtzariaHanlinStructuredReplayPlan.validateCompleteHostText([part], messageID: UUID())) { error in
            XCTAssertEqual(error as? HanlinHostError, .resultMismatch)
        }
    }
}
