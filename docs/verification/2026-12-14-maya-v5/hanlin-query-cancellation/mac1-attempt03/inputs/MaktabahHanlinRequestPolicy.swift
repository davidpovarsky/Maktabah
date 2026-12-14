import Foundation

/// Host admission limits around the original Hanlin SDK. These do not replace
/// its provider, token accounting, parser, retry or cancellation implementation.
enum MaktabahHanlinRequestPolicy {
    static let maximumQuestionBytes = 2_048
    static let maximumPassageBytes = 16_384
    static let maximumReferenceBytes = 4_096
    static let maximumAnswerBytes = 24_576
    static let maximumReasoningBytes = 8_192
    static let maximumEvents = 4_096
    static let maximumTransportBytes = 1_048_576
    static let maximumOutputTokens = 1_024
    // Product request bound, not an OS execution guarantee. The ordinary
    // background route does not request or assume extended-runtime admission.
    static let deadlineSeconds = 25

    static func validate(question: String, passage: String) throws {
        guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              question.utf8.count <= maximumQuestionBytes else { throw MaktabahHanlinFailure.questionLimit }
        guard !passage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              passage.utf8.count <= maximumPassageBytes else { throw MaktabahHanlinFailure.passageLimit }
    }

    struct Output: Sendable {
        private(set) var text = ""
        private(set) var reasoningBytes = 0
        private(set) var events = 0
        private(set) var completed = false

        mutating func observeEvent() throws {
            guard !completed, events < maximumEvents else { throw MaktabahHanlinFailure.outputLimit }
            events += 1
        }

        mutating func append(_ delta: String) throws {
            guard !completed, delta.utf8.count <= maximumAnswerBytes - text.utf8.count else {
                throw MaktabahHanlinFailure.outputLimit
            }
            text += delta
        }

        mutating func observeReasoning(_ delta: String) throws {
            guard delta.utf8.count <= maximumReasoningBytes - reasoningBytes else {
                throw MaktabahHanlinFailure.outputLimit
            }
            reasoningBytes += delta.utf8.count
        }

        mutating func finish(reason: String) throws {
            // The original connection form selects OpenAI chat/completions or
            // its compatible protocol. Only its explicit successful stop is a
            // complete answer. EOF, length, filtering and tool calls are errors.
            guard reason == "stop" else {
                throw reason == "length" ? MaktabahHanlinFailure.outputLimit : .incomplete
            }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MaktabahHanlinFailure.incomplete
            }
            completed = true
        }

        func requireComplete() throws -> String {
            guard completed else { throw MaktabahHanlinFailure.incomplete }
            return text
        }
    }
}

enum MaktabahHanlinFailure: String, Error, LocalizedError, Sendable {
    case questionLimit, passageLimit, outputLimit, incomplete, cancelled, deadline
    case busy, unavailable, invalidScope, changedConfiguration, changedPassage, providerFailure

    var errorDescription: String? {
        let key: String
        switch self {
        case .questionLimit: key = "Enter a brief question."
        case .passageLimit: key = "Choose a shorter passage or select part of the text."
        case .outputLimit: key = "The response reached its limit. Ask a more focused question."
        case .incomplete: key = "The model did not finish a complete answer. You can try again."
        case .cancelled: key = "The response was cancelled."
        case .deadline: key = "The response took too long and was stopped."
        case .busy: key = "A response is already running. Stop it or wait for it to finish."
        case .unavailable: key = "Enable background use in the model connection form and unlock this device."
        case .invalidScope: key = "Choose a saved connection for this study profile, group and library."
        case .changedConfiguration: key = "The saved connection changed or was disabled. Choose it again."
        case .changedPassage: key = "The passage changed. Open it again before asking."
        case .providerFailure: key = "The model service could not complete this response. Check the connection and try again."
        }
        return NSLocalizedString(key, tableName: "SystemIntegration", comment: "")
    }

    static func message(_ error: any Error) -> String {
        if let failure = error as? Self { return failure.errorDescription ?? "" }
        if error is CancellationError { return Self.cancelled.errorDescription ?? "" }
        // Original provider errors may contain response bodies, URLs or account
        // information. They are never forwarded into system UI or test logs.
        return Self.providerFailure.errorDescription ?? ""
    }
}
