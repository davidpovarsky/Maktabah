import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

typealias NotesSyncTransport = @Sendable (URLRequest) async throws -> (Data, Int)

/// Where what opens the account is kept: the keychain in the app.
protocol NotesSyncSecretStore: Sendable {
    func load() -> Data?
    func save(_ data: Data?) throws
}

/// The sign-in of the learner, approved in the browser with a code. No password passes through the app.
actor NotesSyncAccount {
    struct Request: Sendable {
        let address: URL
        let code: String
        fileprivate let client: String
        fileprivate let device: String
        fileprivate let interval: Double
        fileprivate let end: Date
    }

    private struct Tokens: Codable { let client: String; let refresh: String }
    private struct Answer: Decodable { let access_token: String; let refresh_token: String; let expires_in: Double }
    private struct Registration: Decodable { let client_id: String }
    private struct Authorization: Decodable {
        let device_code: String, user_code: String, verification_uri_complete: URL
        let interval: Double, expires_in: Double
    }

    private static let deviceGrant = "urn:ietf:params:oauth:grant-type:device_code"

    private let base: URL
    private let secrets: any NotesSyncSecretStore
    private let transport: NotesSyncTransport
    private var access: (token: String, end: Date)?
    /// Each refresh replaces the token, so two at once would end the connection.
    private var refreshing: Task<String, any Error>?

    /// Each service of the account has its own sign-in, at its own path.
    init(server: URL, path: String = "oauth/sync", secrets: any NotesSyncSecretStore, transport: @escaping NotesSyncTransport) {
        base = server.appendingPathComponent(path)
        self.secrets = secrets
        self.transport = transport
    }

    var isSignedIn: Bool { tokens != nil }

    private var tokens: Tokens? {
        secrets.load().flatMap { try? JSONDecoder().decode(Tokens.self, from: $0) }
    }

    /// Asks for a code. The learner approves it at the address.
    func start(name: String) async throws -> Request {
        var request = URLRequest(url: base.appendingPathComponent("register"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "client_name": name, "grant_types": [Self.deviceGrant, "refresh_token"],
        ] as [String: Any])
        let client = try await send(request, Registration.self).client_id
        let answer = try await ask("device_authorization", ["client_id": client], Authorization.self)
        return Request(address: answer.verification_uri_complete, code: answer.user_code, client: client,
                       device: answer.device_code, interval: answer.interval, end: Date().addingTimeInterval(answer.expires_in))
    }

    /// Waits for the approval, until the task is cancelled or the code ends.
    func finish(_ request: Request, pause: @Sendable (Double) async throws -> Void = {
        try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000))
    }) async throws {
        var interval = request.interval
        while true {
            try await pause(interval)
            guard Date() < request.end else { throw NotesSyncError.server(code: "expired_token", status: 400) }
            do {
                let answer = try await ask("token", ["grant_type": Self.deviceGrant, "client_id": request.client,
                                                     "device_code": request.device], Answer.self)
                try keep(answer, client: request.client)
                return
            } catch let NotesSyncError.server(code, _) where code == "authorization_pending" {
                continue
            } catch let NotesSyncError.server(code, _) where code == "slow_down" {
                interval += 5
            } catch is URLError {
                // The network may fall while the learner is in the browser.
                try Task.checkCancellation()
            }
        }
    }

    func accessToken(isRefused: Bool = false) async throws -> String {
        if !isRefused, let access, Date() < access.end { return access.token }
        if let refreshing { return try await refreshing.value }
        let task = Task { try await refresh() }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    private func refresh() async throws -> String {
        guard let tokens else { throw NotesSyncError.signedOut }
        do {
            let answer = try await ask("token", ["grant_type": "refresh_token", "client_id": tokens.client,
                                                 "refresh_token": tokens.refresh], Answer.self)
            // The learner disconnected while it was asked.
            guard self.tokens != nil else { throw NotesSyncError.signedOut }
            try keep(answer, client: tokens.client)
            return answer.access_token
        } catch let NotesSyncError.server(_, status) where status == 400 || status == 401 {
            try? forget()
            throw NotesSyncError.signedOut
        }
    }

    /// Ends the connection in the server too. Without network it is only forgotten here.
    func signOut() async {
        let old = tokens
        try? forget()
        guard let old else { return }
        var request = form("revoke", ["token": old.refresh, "client_id": old.client])
        request.timeoutInterval = 10
        _ = try? await transport(request)
    }

    private func forget() throws {
        access = nil
        try secrets.save(nil)
    }

    private func keep(_ answer: Answer, client: String) throws {
        try secrets.save(JSONEncoder().encode(Tokens(client: client, refresh: answer.refresh_token)))
        // A little before the end, for the time of the request.
        access = (answer.access_token, Date().addingTimeInterval(answer.expires_in - 60))
    }

    private func form(_ operation: String, _ values: [String: String]) -> URLRequest {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var request = URLRequest(url: base.appendingPathComponent(operation))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(values.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&").utf8)
        return request
    }

    private func ask<Value: Decodable>(_ operation: String, _ values: [String: String], _: Value.Type) async throws -> Value {
        try await send(form(operation, values), Value.self)
    }

    private func send<Value: Decodable>(_ request: URLRequest, _: Value.Type) async throws -> Value {
        let (data, status) = try await transport(request)
        guard status < 300 else { throw NotesSyncClient.failure(data, status) }
        return try JSONDecoder().decode(Value.self, from: data)
    }
}

struct NotesSyncClient: NotesSyncServer {
    let base: URL
    let account: NotesSyncAccount
    let transport: NotesSyncTransport

    init(server: URL, account: NotesSyncAccount, transport: @escaping NotesSyncTransport) {
        base = server.appendingPathComponent("sync/v1/apps/maayanot")
        self.account = account
        self.transport = transport
    }

    static func failure(_ data: Data, _ status: Int) -> NotesSyncError {
        let answer = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let code = answer?["error"] as? String ?? ""
        return code == "cursor_expired" ? .cursorExpired : .server(code: code, status: status)
    }

    func changes(after cursor: String) async throws -> NotesSyncPage {
        var parts = URLComponents(url: base.appendingPathComponent("changes"), resolvingAgainstBaseURL: false)!
        parts.queryItems = [URLQueryItem(name: "cursor", value: cursor)]
        let answer = try await ask(URLRequest(url: parts.url!))
        guard let records = answer["records"] as? [[String: Any]], let cursor = answer["cursor"] as? String,
              let more = answer["more"] as? Bool else { throw NotesSyncError.server(code: "invalid_answer", status: 200) }
        return NotesSyncPage(records: records.compactMap(Self.record), cursor: cursor, hasMore: more)
    }

    func push(_ records: [NotesSyncRecord]) async throws -> [NotesSyncRecord?] {
        var request = URLRequest(url: base.appendingPathComponent("push"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["records": records.map(Self.object)])
        guard let results = try await ask(request)["results"] as? [[String: Any]], results.count == records.count else {
            throw NotesSyncError.server(code: "invalid_answer", status: 200)
        }
        return results.map { ($0["record"] as? [String: Any]).flatMap(Self.record) }
    }

    private func ask(_ request: URLRequest) async throws -> [String: Any] {
        for isRefused in [false, true] {
            var request = request
            request.setValue("Bearer " + (try await account.accessToken(isRefused: isRefused)), forHTTPHeaderField: "Authorization")
            let (data, status) = try await transport(request)
            if status == 401, !isRefused { continue }
            guard status < 300 else { throw Self.failure(data, status) }
            return (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        }
        throw NotesSyncError.signedOut
    }

    private static func record(_ object: [String: Any]) -> NotesSyncRecord? {
        guard object["type"] as? String == "note", let id = object["id"] as? String,
              let modified = (object["modified"] as? NSNumber)?.int64Value else { return nil }
        if object["deleted"] as? Bool == true { return NotesSyncRecord(id: id, modified: modified, content: .deleted) }
        guard let data = object["data"] as? [String: Any] else { return nil }
        return NotesSyncRecord(id: id, modified: modified, content: .written(
            AnnotationJsonSerializer.annotation(from: data), bookTitle: AnnotationJsonSerializer.bookTitle(from: data)))
    }

    private static func object(_ record: NotesSyncRecord) -> [String: Any] {
        var object: [String: Any] = ["type": "note", "id": record.id, "modified": record.modified]
        switch record.content {
        case .deleted: object["deleted"] = true
        case let .written(annotation, title): object["data"] = AnnotationJsonSerializer.object(for: annotation, bookTitle: title)
        }
        return object
    }
}
