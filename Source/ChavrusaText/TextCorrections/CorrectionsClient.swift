import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A correction that this learner sent, and what became of it.
struct SentCorrection: Codable, Identifiable, Equatable, Sendable {
    enum Outcome: String, Codable, Sendable {
        case pending, approved, rejected, variant, superseded, withdrawn
        /// The mistake was accepted, with other words than the learner's.
        case wording
    }

    let id: String
    let title: String
    let edition: String
    let reference: String
    let old: String
    let before: String
    let after: String
    let kind: CorrectionKind
    /// How many other learners sent the same.
    let others: Int
    let proposed: String
    let publication: String
    let outcome: Outcome
    let reason: String?
    let accepted: String?
    let credits: Int

    var proposal: CorrectionProposal { CorrectionProposal(old: old, new: proposed, before: before, after: after) }
}

/// What the learner has done in this library. The amounts are the library's own, so the app keeps none.
struct CorrectionsProfile: Decodable, Equatable, Sendable {
    enum Role: String, Decodable, Sendable { case learner, reviewer, senior, editor }

    let role: Role
    let approved: Int
    let rejected: Int
    let frozen: Bool
    let balance: Int
    let nextRole: Role?
    let needed: Int
    let requiredPercent: Int
    let credits: Bool
    let redemption: Bool
    let weekCost: Int
}

struct CorrectionsClient: Sendable {
    struct Receipt: Decodable, Sendable {
        let id: String
        let others: Int
    }

    private struct Report: Encodable {
        let title: String, reference: String, old: String, new: String, before: String, after: String
        let hint: Int
        let version: String?
        let variant: Bool?
        let note: String?
        let photo: Data?
    }

    private struct Selection: Encodable { let selected: String, before: String, after: String }
    private struct Suggestion: Decodable { let suggestion: String? }
    private struct Items: Decodable { let items: [SentCorrection] }

    /// The account's path at the server, for `NotesSyncAccount`.
    static let accountPath = "oauth/corrections"

    private let base: URL
    private let account: NotesSyncAccount
    private let transport: NotesSyncTransport

    init(server: URL, account: NotesSyncAccount, transport: @escaping NotesSyncTransport) {
        base = server.appendingPathComponent("corrections/v1/libraries/itorah")
        self.account = account
        self.transport = transport
    }

    /// `key` stays the same when the same proposal is sent again, so a lost answer doesn't make two.
    /// `version` is the edition the learner read, and is left out when it isn't known.
    func send(_ proposal: CorrectionProposal, title: String, version: String?, at place: CorrectionPlace, isVariant: Bool, note: String,
              photo: Data?, key: String) async throws -> Receipt {
        let report = Report(title: title, reference: CorrectionPlace.reference(place.reference, in: title), old: proposal.old, new: proposal.new,
                            before: proposal.before, after: proposal.after, hint: place.lineNumber,
                            version: version, variant: isVariant ? true : nil, note: note.isEmpty ? nil : note, photo: photo)
        return try await ask("POST", "corrections", body: report, key: key)
    }

    func withdraw(_ id: String) async throws {
        let _: Receipt = try await ask("POST", "corrections/\(id)/withdraw")
    }

    /// The one clear correction of the chosen words: other words, "" to delete them, or nil when there is no such one.
    func suggestion(for place: CorrectionPlace) async throws -> String? {
        let around = place.surroundings
        let answer: Suggestion = try await ask("POST", "suggest", body: Selection(
            selected: place.selected, before: around.before, after: around.after))
        return answer.suggestion
    }

    func sent() async throws -> [SentCorrection] {
        let answer: Items = try await ask("GET", "me/corrections")
        return answer.items
    }

    func profile() async throws -> CorrectionsProfile { try await ask("GET", "me") }

    private func ask<Value: Decodable>(_ method: String, _ path: String, key: String? = nil) async throws -> Value {
        try await ask(method, path, data: nil, key: key)
    }

    private func ask<Value: Decodable>(_ method: String, _ path: String, body: some Encodable, key: String? = nil) async throws -> Value {
        try await ask(method, path, data: JSONEncoder().encode(body), key: key)
    }

    private func ask<Value: Decodable>(_ method: String, _ path: String, data: Data?, key: String?) async throws -> Value {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = method
        request.httpBody = data
        if data != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let key { request.setValue(key, forHTTPHeaderField: "Idempotency-Key") }
        for isRefused in [false, true] {
            request.setValue("Bearer " + (try await account.accessToken(isRefused: isRefused)), forHTTPHeaderField: "Authorization")
            let (answer, status) = try await transport(request)
            if status == 401, !isRefused { continue }
            guard status < 300 else { throw NotesSyncClient.failure(answer, status) }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return try decoder.decode(Value.self, from: answer)
        }
        throw NotesSyncError.signedOut
    }
}
