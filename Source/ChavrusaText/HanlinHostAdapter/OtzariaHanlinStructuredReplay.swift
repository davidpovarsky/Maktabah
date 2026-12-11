#if os(iOS)
import Foundation
import Observation
import HanlinAgentCore
import HanlinChatCore
import HanlinChatUI
import HanlinHostContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinPlatformContracts
import AI_Hanlin

/// Mirrors only the original consumer's lifetime admission. It grants no run,
/// renderer, persistence or interaction authority and never resets that consumer.
struct OtzariaHanlinStructuredPresentationAdmission {
    private(set) var runIDs = Set<UUID>()
    private(set) var hasFailed = false

    var canBeginTurn: Bool {
        !hasFailed && runIDs.count < HanlinA2UIContentLimits.maximumRuns
    }

    /// Completion-only, cancelled and failed original runs consume the same
    /// SDK budget; repeated frames and completion for one run consume it once.
    mutating func observeOriginalRun(_ runID: UUID) {
        guard !hasFailed, !runIDs.contains(runID) else { return }
        guard runIDs.count < HanlinA2UIContentLimits.maximumRuns else {
            hasFailed = true
            return
        }
        runIDs.insert(runID)
    }

    /// The public original consumer exposes failure through receive/drain,
    /// not a remaining-budget API. Never infer health from an empty source.
    mutating func originalConsumerFailed() { hasFailed = true }
}

/// Select complete canonical answers for one bounded original history consumer.
/// Capacity only removes a row from transient rendering; its saved text, address
/// and SDK record remain intact. Original identity/order validation runs first.
struct OtzariaHanlinStructuredReplayPlan {
    let structuredRuns: [UUID: UUID]
    let messages: [HanlinChatMessage]

    static func make(_ history: OtzariaHanlinHistory, from record: HanlinConversationRecord,
                     namespace: HanlinConversationNamespace, conversationID: UUID) throws -> Self {
        let runs = try history.recoveredStructuredRuns(from: record,
            namespace: namespace, conversationID: conversationID)
        var recent: [HanlinChatMessage] = []
        var frameCount = 0
        var wireBytes = 0
        for message in history.messages.reversed() {
            guard let runID = runs[message.id] else { continue }
            // This original API validates the record and deduplicates identical
            // canonical replay. Never count raw entries or invent an order.
            let entries = try record.structuredEntries(runID: runID, messageID: message.id)
            guard !entries.isEmpty else { continue }
            guard recent.count < HanlinA2UIContentLimits.maximumRuns,
                  recent.count < HanlinA2UIContentLimits.maximumMessages,
                  entries.count <= HanlinA2UIContentLimits.maximumFrames - frameCount,
                  let bytes = replayWireBytes(entries) else { break }
            guard bytes <= HanlinA2UIContentLimits.maximumWireBytes - wireBytes else { break }
            recent.append(message)
            frameCount += entries.count
            wireBytes += bytes
        }
        return Self(structuredRuns: runs, messages: Array(recent.reversed()))
    }

    /// The original native producer invokes its complete-batch callback before
    /// any canonical part is persisted or emitted. Check the whole answer there,
    /// including all text segments, against the existing history owner's bound.
    static func validateCompleteHostText(_ parts: [HanlinChatStructuredPart], messageID: UUID) throws {
        var sequence = HanlinChatStructuredPartSequence()
        var budgetText = ""
        for part in parts {
            guard part.messageID == messageID else { throw HanlinHostError.resultMismatch }
            guard try sequence.admit(part) else { continue }
            if case .textDelta(let delta) = part.payload { budgetText += delta }
        }
        guard hostCanRetainText(budgetText) else { throw HanlinHostError.outputLimitExceeded }
    }

    /// Only budget arithmetic lives here. Projection text and A2UI semantics
    /// still come from the original consumer when the complete answer replays.
    private static func replayWireBytes(_ entries: [HanlinTranscriptEntry]) -> Int? {
        var partIDs = Set<UUID>()
        var wireBytes = 0
        var textBytes = 0
        var budgetText = ""
        for entry in entries {
            guard case .structuredPart(let part, _) = entry.payload else { return nil }
            partIDs.insert(part.partID)
            guard partIDs.count <= HanlinA2UIContentLimits.maximumPartsPerMessage else { return nil }
            let bytes: Int
            switch part.payload {
            case .textDelta(let delta):
                bytes = delta.utf8.count
                guard bytes <= HanlinA2UIContentLimits.maximumTextBytesPerMessage - textBytes else { return nil }
                textBytes += bytes
                budgetText += delta
            case .a2uiMessage(_, let data):
                bytes = data.count
            }
            guard bytes <= HanlinA2UIContentLimits.maximumWireBytes - wireBytes else { return nil }
            wireBytes += bytes
        }
        guard hostCanRetainText(budgetText) else { return nil }
        return wireBytes
    }

    private static func hostCanRetainText(_ budgetText: String) -> Bool {
        // Empty is always an exact prefix. The existing history method is the
        // authority for its text capacity; do not introduce another numeric cap.
        // This temporary value is never shown, persisted or used as projection.
        (try? OtzariaHanlinHistory.recoveredStructuredText(saved: "", canonical: budgetText)) != nil
    }
}

#endif
