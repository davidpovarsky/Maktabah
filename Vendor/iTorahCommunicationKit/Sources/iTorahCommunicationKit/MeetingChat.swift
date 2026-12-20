import Combine
import CryptoKit
import Foundation
@preconcurrency import LiveKit

/// Additive native chat; canonical REST owns history, identities and permissions.
/// The original Room is used only for bounded, content-free refresh hints.
public enum MeetingChatFailure: Error, Equatable, Sendable {
    case invalidConfiguration, invalidInput, invalidResponse, serviceUnavailable
    case notStarted, alreadyStarted, operationInProgress, historyWindowLimit, draftLimit
    case server(code: String, status: Int)

    public var safeCode: String {
        switch self {
        case .invalidConfiguration: return "invalid_configuration"
        case .invalidInput: return "invalid_request"
        case .invalidResponse: return "invalid_response"
        case .serviceUnavailable: return "service_unavailable"
        case .notStarted: return "chat_not_started"
        case .alreadyStarted: return "chat_already_started"
        case .operationInProgress: return "operation_in_progress"
        case .historyWindowLimit: return "history_window_limit"
        case .draftLimit: return "draft_limit"
        case let .server(code, _):
            return !code.isEmpty && code.utf8.count <= 80 &&
                code.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 95 })
                ? code : "request_failed"
        }
    }
    public var status: Int? {
        if case let .server(_, status) = self { return status }
        return nil
    }
    public var terminalSession: Bool {
        guard let status, [401, 403, 410].contains(status) else { return false }
        return ["session_required", "session_expired", "room_forbidden", "membership_revoked",
                "room_ended", "room_expired", "admission_required"].contains(safeCode)
    }
}
private enum ChatBounds {
    static let safeInteger: Int64 = 9_007_199_254_740_991
    static let responseBytes = 4 * 1024 * 1024
    static func id(_ value: String) -> Bool { StudyShareContract.isBoundedID(value) }
    static func text(_ value: String, bytes: Int, empty: Bool = false) -> Bool {
        (empty || !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) &&
            value.utf8.count <= bytes &&
            !value.unicodeScalars.contains { $0.value < 32 && $0.value != 9 && $0.value != 10 }
    }
    static func counter(_ value: Int64, zero: Bool = false) -> Bool {
        value >= (zero ? 0 : 1) && value <= safeInteger
    }
    static func cursor(_ value: String) -> Bool {
        guard let number = Int64(value), counter(number) else { return false }
        return String(number) == value
    }
}
public struct MeetingChatSource: Codable, Equatable, Sendable {
    public let shareID: String
    public let anchor: StudyShareAnchor
    public init(shareID: String, anchor: StudyShareAnchor) { self.shareID = shareID; self.anchor = anchor }
    public var isValid: Bool {
        ChatBounds.id(shareID) && anchor.isValid &&
            ((try? JSONEncoder().encode(anchor).count).map { $0 <= StudyShareContract.maximumAnchorBytes } ?? false)
    }
}
public struct MeetingChatReaction: Codable, Equatable, Sendable {
    public let emoji: String
    public let identities: [String]
    public init(emoji: String, identities: [String]) { self.emoji = emoji; self.identities = identities }
}
public struct MeetingChatMessage: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let clientID: String
    public let roomID: String
    public let senderIdentity: String
    public let recipientIdentity: String?
    public let text: String
    public let replyTo: String?
    /// Canonical upload file IDs, never URLs. The host resolves selected handles.
    public let attachments: [String]
    public let source: MeetingChatSource?
    public let sequence: Int64
    public let revision: Int64
    /// Unix milliseconds, exactly as returned by the existing service.
    public let createdAt: Double
    public let updatedAt: Double
    public let deleted: Bool
    public let pinned: Bool
    public let reactions: [MeetingChatReaction]

    public init(id: String, clientID: String, roomID: String, senderIdentity: String,
                recipientIdentity: String? = nil, text: String, replyTo: String? = nil,
                attachments: [String] = [], source: MeetingChatSource? = nil,
                sequence: Int64, revision: Int64, createdAt: Double, updatedAt: Double,
                deleted: Bool = false, pinned: Bool = false, reactions: [MeetingChatReaction] = []) {
        self.id = id; self.clientID = clientID; self.roomID = roomID; self.senderIdentity = senderIdentity
        self.recipientIdentity = recipientIdentity; self.text = text; self.replyTo = replyTo
        self.attachments = attachments; self.source = source; self.sequence = sequence; self.revision = revision
        self.createdAt = createdAt; self.updatedAt = updatedAt; self.deleted = deleted
        self.pinned = pinned; self.reactions = reactions
    }
    public func isValid(roomID: String, viewer: String) -> Bool {
        guard self.roomID == roomID, [id, clientID, roomID, senderIdentity].allSatisfy(ChatBounds.id),
              recipientIdentity.map(ChatBounds.id) != false, replyTo.map(ChatBounds.id) != false,
              recipientIdentity == nil || recipientIdentity == viewer || senderIdentity == viewer,
              recipientIdentity != senderIdentity, ChatBounds.text(text, bytes: 8000, empty: true),
              attachments.count <= 8, attachments.allSatisfy(ChatBounds.id), source?.isValid != false,
              ChatBounds.counter(sequence), ChatBounds.counter(revision),
              createdAt.isFinite, updatedAt.isFinite, createdAt >= 0, updatedAt >= createdAt,
              createdAt <= Double(ChatBounds.safeInteger), updatedAt <= Double(ChatBounds.safeInteger),
              reactions.count <= 128, Set(reactions.map(\.emoji)).count == reactions.count else { return false }
        for reaction in reactions {
            guard ChatBounds.text(reaction.emoji, bytes: 32), reaction.identities.count <= 1000,
                  reaction.identities.allSatisfy(ChatBounds.id),
                  Set(reaction.identities).count == reaction.identities.count else { return false }
        }
        if deleted { return text.isEmpty && attachments.isEmpty && source == nil && !pinned && reactions.isEmpty }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty || source != nil
    }
}
public struct MeetingChatOutgoing: Codable, Equatable, Sendable {
    public let clientID: String
    public let text: String
    public let recipientIdentity: String?
    public let replyTo: String?
    public let attachments: [String]
    public let source: MeetingChatSource?
    public init(clientID: String = UUID().uuidString, text: String, recipientIdentity: String? = nil,
                replyTo: String? = nil, attachments: [String] = [], source: MeetingChatSource? = nil) {
        self.clientID = clientID; self.text = text; self.recipientIdentity = recipientIdentity
        self.replyTo = replyTo; self.attachments = attachments; self.source = source
    }
    public var isValid: Bool {
        ChatBounds.id(clientID) && ChatBounds.text(text, bytes: 8000, empty: true) &&
            recipientIdentity.map(ChatBounds.id) != false && replyTo.map(ChatBounds.id) != false &&
            attachments.count <= 8 && attachments.allSatisfy(ChatBounds.id) && source?.isValid != false &&
            (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty || source != nil)
    }
}
public struct MeetingChatPending: Equatable, Identifiable, Sendable {
    public let payload: MeetingChatOutgoing
    public var failed: Bool
    public var id: String { payload.clientID }
    public var clientID: String { payload.clientID }
    public var text: String { payload.text }
    public var recipientIdentity: String? { payload.recipientIdentity }
    public init(payload: MeetingChatOutgoing, failed: Bool = false) { self.payload = payload; self.failed = failed }
}
public struct MeetingChatPage: Codable, Equatable, Sendable {
    public let messages: [MeetingChatMessage]
    public let nextCursor: String?
    public let unread: Int
    public let revisionCursor: Int64?
    public let nextRevision: Int64?
    public let hasMore: Bool?
    public init(messages: [MeetingChatMessage], nextCursor: String? = nil, unread: Int = 0,
                revisionCursor: Int64? = nil, nextRevision: Int64? = nil, hasMore: Bool? = nil) {
        self.messages = messages; self.nextCursor = nextCursor; self.unread = unread
        self.revisionCursor = revisionCursor; self.nextRevision = nextRevision; self.hasMore = hasMore
    }
}
public enum MeetingChatQuery: Equatable, Sendable {
    case history(before: String? = nil, limit: Int = 50, query: String? = nil)
    case changes(afterRevision: Int64, limit: Int = 100)
}
public enum MeetingChatAction: Equatable, Sendable {
    case edit(text: String, expectedRevision: Int64)
    case delete
    case reaction(emoji: String, active: Bool)
    case pin(pinned: Bool)
}
/// Protocol injection provides controlled XCTest adapters, never an account fallback.
public protocol MeetingChatService: Sendable {
    func roomState(roomID: String) async throws -> StudyCanonicalRoomState
    func page(roomID: String, query: MeetingChatQuery) async throws -> MeetingChatPage
    func send(roomID: String, message: MeetingChatOutgoing) async throws -> MeetingChatMessage
    func action(roomID: String, messageID: String, action: MeetingChatAction) async throws -> MeetingChatMessage
    func typing(roomID: String, active: Bool?) async throws -> [String]
    func markRead(roomID: String, messageID: String) async throws -> Int64
}
protocol MeetingChatHTTPTransport: Sendable {
    func send(_ request: URLRequest, maximumBytes: Int) async throws -> (Data, HTTPURLResponse)
}
private final class MeetingChatNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
private final class MeetingChatURLTransport: MeetingChatHTTPTransport, @unchecked Sendable {
    private let session: URLSession
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false; config.httpCookieStorage = nil; config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 15; config.timeoutIntervalForResource = 20
        session = URLSession(configuration: config, delegate: MeetingChatNoRedirect(), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }
    func send(_ request: URLRequest, maximumBytes: Int) async throws -> (Data, HTTPURLResponse) {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse,
              response.expectedContentLength <= Int64(maximumBytes) else { throw MeetingChatFailure.invalidResponse }
        var data = Data()
        for try await byte in bytes {
            if data.count % 4096 == 0 { try Task.checkCancellation() }
            guard data.count < maximumBytes else { throw MeetingChatFailure.invalidResponse }
            data.append(byte)
        }
        return (data, http)
    }
}
public actor MeetingChatAPIClient: MeetingChatService {
    public typealias SessionProvider = @Sendable () async throws -> String
    private let brokerURL: URL
    private let sessionProvider: SessionProvider
    private let transport: any MeetingChatHTTPTransport

    public init(brokerURL: URL, sessionProvider: @escaping SessionProvider) throws {
        try Self.validateOrigin(brokerURL)
        self.brokerURL = brokerURL; self.sessionProvider = sessionProvider
        self.transport = MeetingChatURLTransport()
    }
    /// Test-only transport injection keeps the identical production origin checks.
    init(brokerURL: URL, sessionProvider: @escaping SessionProvider,
         transport: any MeetingChatHTTPTransport) throws {
        try Self.validateOrigin(brokerURL)
        self.brokerURL = brokerURL; self.sessionProvider = sessionProvider; self.transport = transport
    }
    private static func validateOrigin(_ url: URL) throws {
        guard let p = URLComponents(url: url, resolvingAgainstBaseURL: false),
              p.scheme == "https", p.host?.lowercased() == "api.itorah.pp.ua",
              p.port == nil || p.port == 443, p.percentEncodedPath == "/meetings",
              p.user == nil, p.password == nil, p.query == nil, p.fragment == nil else {
            throw MeetingChatFailure.invalidConfiguration
        }
    }
    private func body<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        guard data.count <= 65_536 else { throw MeetingChatFailure.invalidInput }
        return data
    }
    func request<T: Decodable & Sendable>(roomID: String, segments: [String], query: [URLQueryItem] = [],
                                                  body: Data? = nil, as type: T.Type) async throws -> T {
        guard ChatBounds.id(roomID), segments.allSatisfy(ChatBounds.id) else { throw MeetingChatFailure.invalidInput }
        try Task.checkCancellation()
        let bearer = try await sessionProvider()
        try Task.checkCancellation()
        // Existing canonical API sessions are opaque 43-byte credentials, not media JWTs.
        guard bearer.utf8.count == 43, bearer.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }) else { throw MeetingChatFailure.server(code: "session_required", status: 401) }
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let path = ["v2", "rooms", roomID] + segments
        guard var parts = URLComponents(url: brokerURL, resolvingAgainstBaseURL: false) else {
            throw MeetingChatFailure.invalidConfiguration
        }
        let encoded = try path.map { segment -> String in
            guard let result = segment.addingPercentEncoding(withAllowedCharacters: unreserved) else {
                throw MeetingChatFailure.invalidInput
            }
            return result
        }
        parts.percentEncodedPath += "/" + encoded.joined(separator: "/")
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw MeetingChatFailure.invalidInput }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = body == nil ? "GET" : "POST"; request.httpBody = body
        request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await transport.send(request, maximumBytes: ChatBounds.responseBytes)
        try Task.checkCancellation()
        guard data.count <= ChatBounds.responseBytes,
              response.url == url,
              response.mimeType?.lowercased() == "application/json" else { throw MeetingChatFailure.invalidResponse }
        guard response.statusCode == 200 else {
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let nested = object?["error"] as? [String: Any]
            let code = object?["error"] as? String ?? nested?["code"] as? String ?? "request_failed"
            throw MeetingChatFailure.server(code: code, status: response.statusCode)
        }
        guard let value = try? JSONDecoder().decode(type, from: data) else { throw MeetingChatFailure.invalidResponse }
        return value
    }
    public func roomState(roomID: String) async throws -> StudyCanonicalRoomState {
        try await request(roomID: roomID, segments: ["state"], as: StudyCanonicalRoomState.self)
    }
    public func page(roomID: String, query: MeetingChatQuery) async throws -> MeetingChatPage {
        var items: [URLQueryItem] = []
        switch query {
        case let .history(before, limit, search):
            guard (1...100).contains(limit), before.map(ChatBounds.cursor) != false,
                  search.map({ ChatBounds.text($0, bytes: 256) }) != false else { throw MeetingChatFailure.invalidInput }
            items.append(URLQueryItem(name: "limit", value: String(limit)))
            if let before { items.append(URLQueryItem(name: "before", value: before)) }
            if let search { items.append(URLQueryItem(name: "query", value: search)) }
        case let .changes(after, limit):
            guard (1...100).contains(limit), ChatBounds.counter(after, zero: true) else { throw MeetingChatFailure.invalidInput }
            items = [URLQueryItem(name: "limit", value: String(limit)), URLQueryItem(name: "afterRevision", value: String(after))]
        }
        return try await request(roomID: roomID, segments: ["chat"], query: items, as: MeetingChatPage.self)
    }
    public func send(roomID: String, message: MeetingChatOutgoing) async throws -> MeetingChatMessage {
        guard message.isValid else { throw MeetingChatFailure.invalidInput }
        return try await request(roomID: roomID, segments: ["chat"], body: body(message), as: MeetingChatMessage.self)
    }
    public func action(roomID: String, messageID: String, action: MeetingChatAction) async throws -> MeetingChatMessage {
        let operation: String
        let data: Data
        switch action {
        case let .edit(text, revision):
            guard ChatBounds.text(text, bytes: 8000), ChatBounds.counter(revision) else { throw MeetingChatFailure.invalidInput }
            struct Edit: Encodable { let text: String; let expectedRevision: Int64 }
            operation = "edit"; data = try body(Edit(text: text, expectedRevision: revision))
        case .delete: operation = "delete"; data = Data("{}".utf8)
        case let .reaction(emoji, active):
            guard ChatBounds.text(emoji, bytes: 32) else { throw MeetingChatFailure.invalidInput }
            struct Reaction: Encodable { let emoji: String; let active: Bool }
            operation = "reaction"; data = try body(Reaction(emoji: emoji, active: active))
        case let .pin(pinned):
            struct Pin: Encodable { let pinned: Bool }
            operation = "pin"; data = try body(Pin(pinned: pinned))
        }
        return try await request(roomID: roomID, segments: ["chat", messageID, operation], body: data, as: MeetingChatMessage.self)
    }
    public func typing(roomID: String, active: Bool?) async throws -> [String] {
        struct Typing: Decodable, Sendable { let identities: [String] }
        struct Active: Encodable { let active: Bool }
        let data = try active.map { try body(Active(active: $0)) }
        let value = try await request(roomID: roomID, segments: ["typing"], body: data, as: Typing.self)
        guard value.identities.count <= 1000, value.identities.allSatisfy(ChatBounds.id),
              Set(value.identities).count == value.identities.count else { throw MeetingChatFailure.invalidResponse }
        return value.identities
    }
    public func markRead(roomID: String, messageID: String) async throws -> Int64 {
        guard ChatBounds.id(messageID) else { throw MeetingChatFailure.invalidInput }
        struct Read: Encodable { let messageID: String }
        struct Receipt: Decodable, Sendable { let readThrough: Int64 }
        let result = try await request(roomID: roomID, segments: ["chat", "read"],
                                       body: body(Read(messageID: messageID)), as: Receipt.self)
        guard ChatBounds.counter(result.readThrough, zero: true) else { throw MeetingChatFailure.invalidResponse }
        return result.readThrough
    }
}

@MainActor
public protocol MeetingChatDraftStore: AnyObject {
    func load(roomID: String, identity: String, recipientIdentity: String?) -> String
    func save(_ text: String, roomID: String, identity: String, recipientIdentity: String?) throws
    func clear(roomID: String, identity: String)
}
@MainActor
public final class MeetingChatDefaultsDraftStore: MeetingChatDraftStore {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    private func key(_ room: String, _ identity: String) -> String {
        let bytes = Data((String(room.utf8.count) + ":" + room + identity).utf8)
        return "itorah.meetings.chat.draft.v1." + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
    private func audience(_ recipient: String?) -> String { recipient.map { "private:" + $0 } ?? "room" }
    public func load(roomID: String, identity: String, recipientIdentity: String?) -> String {
        let value = defaults.dictionary(forKey: key(roomID, identity))?[audience(recipientIdentity)] as? String ?? ""
        return ChatBounds.text(value, bytes: 8000, empty: true) ? value : ""
    }
    public func save(_ text: String, roomID: String, identity: String, recipientIdentity: String?) throws {
        guard ChatBounds.text(text, bytes: 8000, empty: true), ChatBounds.id(roomID), ChatBounds.id(identity),
              recipientIdentity.map(ChatBounds.id) != false else { throw MeetingChatFailure.invalidInput }
        let key = key(roomID, identity), scope = audience(recipientIdentity)
        var values = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        guard values[scope] != nil || values.count < 64 || text.isEmpty else { throw MeetingChatFailure.draftLimit }
        if text.isEmpty { values.removeValue(forKey: scope) } else { values[scope] = text }
        if values.isEmpty { defaults.removeObject(forKey: key) } else { defaults.set(values, forKey: key) }
    }
    public func clear(roomID: String, identity: String) { defaults.removeObject(forKey: key(roomID, identity)) }
}
@MainActor
public final class MeetingChatMemoryDraftStore: MeetingChatDraftStore {
    private var values: [String: [String: String]] = [:]
    public init() {}
    private func key(_ room: String, _ identity: String) -> String { String(room.utf8.count) + ":" + room + identity }
    public func load(roomID: String, identity: String, recipientIdentity: String?) -> String {
        values[key(roomID, identity)]?[recipientIdentity ?? ""] ?? ""
    }
    public func save(_ text: String, roomID: String, identity: String, recipientIdentity: String?) throws {
        guard ChatBounds.text(text, bytes: 8000, empty: true) else { throw MeetingChatFailure.invalidInput }
        values[key(roomID, identity), default: [:]][recipientIdentity ?? ""] = text
    }
    public func clear(roomID: String, identity: String) { values.removeValue(forKey: key(roomID, identity)) }
}

/// NEW shared protocol: never a message transport or history store.
public enum MeetingChatHint {
    public static let topic = "itorah.meetings.chat.changed.v1"
    public static let maximumBytes = 256
    public static func encode(roomID: String) -> Data? {
        guard ChatBounds.id(roomID),
              let data = try? JSONSerialization.data(withJSONObject: ["protocolVersion": 1, "roomID": roomID], options: [.sortedKeys]),
              data.count <= maximumBytes else { return nil }
        return data
    }
    public static func valid(_ data: Data, roomID: String) -> Bool {
        guard data.count <= maximumBytes,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              Set(object.keys) == Set(["protocolVersion", "roomID"]),
              let version = object["protocolVersion"] as? NSNumber,
              String(cString: version.objCType) != "c", version.doubleValue == 1,
              object["roomID"] as? String == roomID, ChatBounds.id(roomID) else { return false }
        return true
    }
    fileprivate static func read(_ reader: TextStreamReader) async throws -> Data {
        guard reader.info.topic == topic, let length = reader.info.totalLength, (1...maximumBytes).contains(length) else {
            throw MeetingChatFailure.invalidInput
        }
        return try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask {
                var data = Data()
                for try await chunk in reader {
                    try Task.checkCancellation()
                    guard data.count + chunk.utf8.count <= maximumBytes else { throw MeetingChatFailure.invalidInput }
                    data.append(contentsOf: chunk.utf8)
                }
                guard data.count == length else { throw MeetingChatFailure.invalidInput }
                return data
            }
            group.addTask {
                try await Task.sleep(nanoseconds: 2_000_000_000)
                throw MeetingChatFailure.serviceUnavailable
            }
            defer { group.cancelAll() }
            guard let data = try await group.next() else { throw MeetingChatFailure.invalidResponse }
            return data
        }
    }
}
private final class MeetingChatRoomRelay: NSObject, RoomDelegate, @unchecked Sendable {
    let continuation: AsyncStream<Void>.Continuation
    init(_ continuation: AsyncStream<Void>.Continuation) { self.continuation = continuation }
    func roomDidConnect(_ room: Room) { continuation.yield(()) }
    func room(_ room: Room, didCompleteReconnectWithMode reconnectMode: ReconnectMode) { continuation.yield(()) }
    func room(_ room: Room, didDisconnectWithError error: LiveKitError?) { continuation.yield(()) }
}

@MainActor
public final class MeetingChatController: ObservableObject {
    public let roomID: String
    public let identity: String
    @Published public private(set) var messages: [MeetingChatMessage] = []
    @Published public private(set) var searchMessages: [MeetingChatMessage] = []
    @Published public private(set) var pending: [MeetingChatPending] = []
    @Published public private(set) var draft = ""
    @Published public private(set) var recipientIdentity: String?
    @Published public private(set) var query = ""
    @Published public private(set) var unread = 0
    @Published public private(set) var typingIdentities: [String] = []
    @Published public private(set) var active = false
    @Published public private(set) var loading = false
    @Published public private(set) var failure: MeetingChatFailure?
    @Published public private(set) var hasEarlier = false
    @Published public private(set) var hintsAttached = false
    public var visibleMessages: [MeetingChatMessage] {
        (query.isEmpty ? messages : searchMessages).filter { visible($0.senderIdentity, $0.recipientIdentity) }
    }
    public var visiblePending: [MeetingChatPending] { pending.filter { $0.recipientIdentity == recipientIdentity } }
    public var canModerate: Bool { active && ["host", "cohost"].contains(canonical?.member.role ?? "") }
    public func isAuthor(_ message: MeetingChatMessage) -> Bool { message.senderIdentity == identity }
    public func canDelete(_ message: MeetingChatMessage) -> Bool {
        active && !message.deleted && (isAuthor(message) || (canModerate && message.recipientIdentity == nil))
    }
    public func canPin(_ message: MeetingChatMessage) -> Bool {
        canModerate && !message.deleted && message.recipientIdentity == nil
    }

    private let service: any MeetingChatService
    #if canImport(iTorahBoardKit)
    var boardClient: MeetingChatAPIClient? { service as? MeetingChatAPIClient }
    var boardRoom: Room? { room }
    #endif
    private let drafts: any MeetingChatDraftStore
    private let room: Room?
    private var canonical: StudyCanonicalRoomState?
    private var generation: UUID?
    private var revisionCursor: Int64?
    private var historyCursor: String?
    private var searchCursor: String?
    private var searchGeneration = UUID()
    private var refreshID: UUID?
    private var refreshTask: Task<Void, Error>?
    private var pollTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var roomTask: Task<Void, Never>?
    private var relay: MeetingChatRoomRelay?
    private var ownsHintHandler = false
    private var stopping = false
    private var earlierLoading = false
    private var pageReaders: Set<UUID> = []
    private var work: Set<UUID> = []
    private var sending: Set<String> = []
    private var requests: [UUID: Task<MeetingChatMessage, Error>] = [:]
    private var lastHintAccepted = Date.distantPast
    private var lastRefresh = Date.distantPast
    private var lastTyping = Date.distantPast
    private var publicTyping = false
    private let maximumMessages = 2000

    public init(roomID: String, identity: String, service: any MeetingChatService,
                draftStore: (any MeetingChatDraftStore)? = nil, room: Room? = nil) {
        self.roomID = roomID; self.identity = identity; self.service = service
        self.drafts = draftStore ?? MeetingChatDefaultsDraftStore(); self.room = room
    }
    deinit {
        pollTask?.cancel(); hintTask?.cancel(); refreshTask?.cancel(); roomTask?.cancel()
        for request in requests.values { request.cancel() }
        if let relay { relay.continuation.finish(); room?.remove(delegate: relay) }
        if ownsHintHandler, let room {
            Task { await room.unregisterTextStreamHandler(for: MeetingChatHint.topic) }
        }
    }

    public func start() async throws {
        guard generation == nil, !stopping else { throw MeetingChatFailure.alreadyStarted }
        guard ChatBounds.id(roomID), ChatBounds.id(identity) else { throw MeetingChatFailure.invalidInput }
        let id = UUID(); generation = id; failure = nil
        let job = beginWork(); defer { endWork(job) }
        do {
            let state = try await service.roomState(roomID: roomID)
            try ensure(id); try validate(state); canonical = state
            let page = try await service.page(roomID: roomID, query: .history())
            try ensure(id); try validate(page, changesAfter: nil)
            merge(page.messages); historyCursor = page.nextCursor
            revisionCursor = page.revisionCursor; unread = page.unread; active = true
            draft = drafts.load(roomID: roomID, identity: identity, recipientIdentity: recipientIdentity)
            updateEarlier()
            await attachHints(generation: id)
            try ensure(id)
            pollTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
                    guard let value = self, value.active else { return }
                    try? await value.refresh()
                }
            }
        } catch {
            if generation == id {
                let result = safeFailure(error)
                await stop(clearDrafts: result.terminalSession)
                if !(error is CancellationError) { failure = result }
            }
            throw error
        }
    }
    /// A panel collapse need not stop the host-owned controller. Explicit stop
    /// detaches only this controller and never disconnects the original Room.
    public func stop(clearDrafts: Bool = false) async {
        if clearDrafts { drafts.clear(roomID: roomID, identity: identity) }
        guard !stopping else { return }
        stopping = true; defer { stopping = false }
        generation = nil; active = false
        pollTask?.cancel(); pollTask = nil
        hintTask?.cancel(); hintTask = nil
        refreshTask?.cancel(); refreshTask = nil; refreshID = nil
        roomTask?.cancel(); roomTask = nil
        for request in requests.values { request.cancel() }
        requests.removeAll(); sending.removeAll()
        if let relay { relay.continuation.finish(); room?.remove(delegate: relay); self.relay = nil }
        let unregister = ownsHintHandler; ownsHintHandler = false; hintsAttached = false
        messages = []; searchMessages = []; pending = []; draft = ""; query = ""
        recipientIdentity = nil; typingIdentities = []; unread = 0; hasEarlier = false
        canonical = nil; revisionCursor = nil; historyCursor = nil; searchCursor = nil
        searchGeneration = UUID(); work.removeAll(); pageReaders.removeAll(); loading = false; earlierLoading = false; failure = nil
        publicTyping = false
        if unregister, let room { await room.unregisterTextStreamHandler(for: MeetingChatHint.topic) }
    }
    public func revoke() async { await stop(clearDrafts: true) }

    public func refresh() async throws {
        let id = try await checkedActive()
        guard pageReaders.isEmpty else { throw MeetingChatFailure.operationInProgress }
        if let refreshTask { return try await refreshTask.value }
        let refresh = UUID(); refreshID = refresh
        let task = Task { @MainActor [weak self] in
            guard let self else { throw CancellationError() }
            let state = try await service.roomState(roomID: roomID)
            try ensure(id); try validate(state); canonical = state
            guard var cursor = revisionCursor else { throw MeetingChatFailure.invalidResponse }
            for _ in 0..<10 {
                let page = try await service.page(roomID: roomID, query: .changes(afterRevision: cursor))
                try ensure(id); try validate(page, changesAfter: cursor)
                merge(page.messages, delta: true)
                // Cursor advances only after the complete validated page applies.
                revisionCursor = page.nextRevision; unread = page.unread
                guard let next = page.nextRevision else { throw MeetingChatFailure.invalidResponse }
                if page.hasMore != true || next == cursor { break }
                cursor = next
            }
            let typing = try await service.typing(roomID: roomID, active: nil)
            try ensure(id)
            guard typing.count <= 1000, typing.allSatisfy(ChatBounds.id) else { throw MeetingChatFailure.invalidResponse }
            typingIdentities = recipientIdentity == nil ? typing.filter { $0 != self.identity } : []
            lastRefresh = Date(); failure = nil
        }
        refreshTask = task
        defer {
            if refreshID == refresh { refreshTask = nil; refreshID = nil }
        }
        do { try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() } }
        catch { if generation == id { await record(error) }; throw error }
    }

    public func setRecipient(_ recipient: String?) throws {
        _ = try requireActive()
        guard recipient.map(ChatBounds.id) != false, recipient != identity else { throw MeetingChatFailure.invalidInput }
        if recipientIdentity == recipient { return }
        let hadPublicTyping = publicTyping
        recipientIdentity = recipient; typingIdentities = []
        draft = drafts.load(roomID: roomID, identity: identity, recipientIdentity: recipient)
        if hadPublicTyping { Task { @MainActor [weak self] in try? await self?.setTyping(false) } }
    }
    public func updateDraft(_ text: String) throws {
        _ = try requireActive()
        guard ChatBounds.text(text, bytes: 8000, empty: true) else { throw MeetingChatFailure.invalidInput }
        try drafts.save(text, roomID: roomID, identity: identity, recipientIdentity: recipientIdentity)
        draft = text
    }
    public func search(_ text: String) async throws {
        let id = try await checkedActive()
        if let refreshTask { try await refreshTask.value; try ensure(id) }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ChatBounds.text(value, bytes: 256, empty: true) else { throw MeetingChatFailure.invalidInput }
        let searchID = UUID(); searchGeneration = searchID; query = value
        searchMessages = []; searchCursor = nil; updateEarlier()
        if value.isEmpty { return }
        let readID = UUID(); pageReaders.insert(readID)
        let job = beginWork(); defer { pageReaders.remove(readID); endWork(job) }
        do {
            let page = try await service.page(roomID: roomID, query: .history(query: value))
            try ensure(id)
            guard searchGeneration == searchID else { return }
            try validate(page, changesAfter: nil)
            searchMessages = page.messages; searchCursor = page.nextCursor; updateEarlier(); failure = nil
            // Search never moves the live history revision cursor.
        } catch { if generation == id && searchGeneration == searchID { await record(error) }; throw error }
    }
    public func loadEarlier() async throws {
        let id = try await checkedActive()
        if let refreshTask { try await refreshTask.value; try ensure(id) }
        guard !earlierLoading else { throw MeetingChatFailure.operationInProgress }
        let searching = !query.isEmpty, searchID = searchGeneration, searchText = query
        guard let cursor = searching ? searchCursor : historyCursor else { return }
        guard (searching ? searchMessages.count : messages.count) < maximumMessages else {
            throw MeetingChatFailure.historyWindowLimit
        }
        earlierLoading = true
        let readID = UUID(); pageReaders.insert(readID)
        let job = beginWork()
        defer { if generation == id { earlierLoading = false }; pageReaders.remove(readID); endWork(job) }
        do {
            let page = try await service.page(roomID: roomID,
                query: .history(before: cursor, query: searching ? searchText : nil))
            try ensure(id); try validate(page, changesAfter: nil)
            if searching {
                guard searchGeneration == searchID else { return }
                searchMessages = merged(searchMessages, page.messages); searchCursor = page.nextCursor
            } else {
                merge(page.messages); historyCursor = page.nextCursor
            }
            updateEarlier(); failure = nil
            // Older history pages never advance the live mutation cursor.
        } catch { if generation == id { await record(error) }; throw error }
    }

    @discardableResult
    public func send(replyTo: String? = nil, attachments: [String] = [],
                     source: MeetingChatSource? = nil) async throws -> MeetingChatMessage {
        _ = try await checkedActive()
        let value = MeetingChatOutgoing(text: draft.trimmingCharacters(in: .whitespacesAndNewlines),
            recipientIdentity: recipientIdentity, replyTo: replyTo, attachments: attachments, source: source)
        guard value.isValid else { throw MeetingChatFailure.invalidInput }
        if let replyTo, let parent = (messages + searchMessages).first(where: { $0.id == replyTo }),
           let target = parent.recipientIdentity {
            guard Set([parent.senderIdentity, target]) == Set([identity, recipientIdentity ?? ""]) else {
                throw MeetingChatFailure.server(code: "reply_audience_mismatch", status: 403)
            }
        }
        guard pending.count < 64 else { throw MeetingChatFailure.operationInProgress }
        try updateDraft("")
        pending.append(MeetingChatPending(payload: value))
        return try await dispatch(value)
    }
    @discardableResult
    public func retry(clientID: String) async throws -> MeetingChatMessage {
        _ = try await checkedActive()
        guard let item = pending.first(where: { $0.clientID == clientID }), item.failed else {
            throw MeetingChatFailure.invalidInput
        }
        return try await dispatch(item.payload)
    }
    private func dispatch(_ payload: MeetingChatOutgoing) async throws -> MeetingChatMessage {
        let id = try await checkedActive()
        guard !sending.contains(payload.clientID) else { throw MeetingChatFailure.operationInProgress }
        sending.insert(payload.clientID)
        pending = pending.map { $0.clientID == payload.clientID ? MeetingChatPending(payload: payload) : $0 }
        defer { sending.remove(payload.clientID) }
        do {
            let service = service, roomID = roomID
            let row = try await tracked { try await service.send(roomID: roomID, message: payload) }
            try ensure(id)
            guard row.isValid(roomID: roomID, viewer: identity), row.clientID == payload.clientID,
                  row.senderIdentity == identity, row.recipientIdentity == payload.recipientIdentity else {
                throw MeetingChatFailure.invalidResponse
            }
            merge([row]); pending.removeAll { $0.clientID == payload.clientID }; failure = nil
            await broadcastHint(for: row, generation: id)
            return row
        } catch {
            if generation == id {
                pending = pending.map {
                    $0.clientID == payload.clientID ? MeetingChatPending(payload: payload, failed: true) : $0
                }
                await record(error)
            }
            throw error
        }
    }
    public func edit(_ message: MeetingChatMessage, text: String) async throws {
        try await mutate(message, .edit(text: text, expectedRevision: message.revision))
    }
    public func delete(_ message: MeetingChatMessage) async throws { try await mutate(message, .delete) }
    public func react(_ message: MeetingChatMessage, emoji: String, active: Bool) async throws {
        try await mutate(message, .reaction(emoji: emoji, active: active))
    }
    public func pin(_ message: MeetingChatMessage, pinned: Bool) async throws {
        try await mutate(message, .pin(pinned: pinned))
    }
    private func mutate(_ message: MeetingChatMessage, _ action: MeetingChatAction) async throws {
        let id = try await checkedActive()
        guard message.isValid(roomID: roomID, viewer: identity) else { throw MeetingChatFailure.invalidInput }
        do {
            let service = service, roomID = roomID
            let row = try await tracked {
                try await service.action(roomID: roomID, messageID: message.id, action: action)
            }
            try ensure(id)
            guard row.id == message.id, row.isValid(roomID: roomID, viewer: identity),
                  row.recipientIdentity == message.recipientIdentity, row.senderIdentity == message.senderIdentity,
                  row.clientID == message.clientID else { throw MeetingChatFailure.invalidResponse }
            merge([row])
            if !query.isEmpty {
                // A changed/deleted search row must not retain its old text.
                searchMessages = merged(searchMessages, [row]).filter { !$0.deleted }
            }
            failure = nil; await broadcastHint(for: row, generation: id)
        } catch { if generation == id { await record(error) }; throw error }
    }
    public func markRead(_ message: MeetingChatMessage) async throws {
        let id = try await checkedActive()
        guard message.isValid(roomID: roomID, viewer: identity) else { throw MeetingChatFailure.invalidInput }
        do {
            _ = try await service.markRead(roomID: roomID, messageID: message.id)
            try ensure(id)
            if pageReaders.isEmpty { try await refresh() }
        } catch { if generation == id { await record(error) }; throw error }
    }
    public func setTyping(_ active: Bool) async throws {
        let id = try await checkedActive()
        // Canonical typing is group-wide; private composition never emits it.
        if active && recipientIdentity != nil { return }
        if active && Date().timeIntervalSince(lastTyping) < 2 { return }
        if !active && !publicTyping { return }
        lastTyping = Date()
        do {
            let identities = try await service.typing(roomID: roomID, active: active)
            try ensure(id)
            guard identities.count <= 1000, identities.allSatisfy(ChatBounds.id) else { throw MeetingChatFailure.invalidResponse }
            publicTyping = active
            typingIdentities = recipientIdentity == nil ? identities.filter { $0 != identity } : []
        } catch { if generation == id { await record(error) }; throw error }
    }

    private func visible(_ sender: String, _ recipient: String?) -> Bool {
        guard let selected = recipientIdentity else { return recipient == nil }
        return (sender == identity && recipient == selected) || (sender == selected && recipient == identity)
    }
    private func requireActive() throws -> UUID {
        guard active, let id = generation else { throw MeetingChatFailure.notStarted }
        guard let canonical, canonical.expiresAt > Date().timeIntervalSince1970 * 1000 else {
            throw MeetingChatFailure.server(code: "room_expired", status: 410)
        }
        return id
    }
    private func checkedActive() async throws -> UUID {
        do { return try requireActive() }
        catch { await record(error); throw error }
    }
    private func ensure(_ id: UUID) throws {
        try Task.checkCancellation()
        guard generation == id else { throw CancellationError() }
        if let canonical, canonical.expiresAt <= Date().timeIntervalSince1970 * 1000 {
            throw MeetingChatFailure.server(code: "room_expired", status: 410)
        }
    }
    private func validate(_ state: StudyCanonicalRoomState) throws {
        guard state.roomID == roomID, state.member.identity == identity else {
            throw MeetingChatFailure.server(code: "room_forbidden", status: 403)
        }
        guard state.member.admission == "admitted" else {
            throw MeetingChatFailure.server(code: "admission_required", status: 403)
        }
        guard !state.ended else { throw MeetingChatFailure.server(code: "room_ended", status: 410) }
        guard state.expiresAt.isFinite, state.expiresAt > Date().timeIntervalSince1970 * 1000 else {
            throw MeetingChatFailure.server(code: "room_expired", status: 410)
        }
        guard state.permits(roomID: roomID, identity: identity) else { throw MeetingChatFailure.invalidResponse }
    }
    private func validate(_ page: MeetingChatPage, changesAfter cursor: Int64?) throws {
        guard page.messages.count <= 100, page.unread >= 0, page.unread <= Int(Int32.max),
              Set(page.messages.map(\.id)).count == page.messages.count,
              page.messages.allSatisfy({ $0.isValid(roomID: roomID, viewer: identity) }),
              page.nextCursor.map(ChatBounds.cursor) != false else { throw MeetingChatFailure.invalidResponse }
        if let cursor {
            guard let next = page.nextRevision, let more = page.hasMore, page.nextCursor == nil,
                  page.revisionCursor == nil, ChatBounds.counter(next, zero: true), next >= cursor else {
                throw MeetingChatFailure.invalidResponse
            }
            var previous = cursor
            for row in page.messages {
                guard row.revision > previous else { throw MeetingChatFailure.invalidResponse }
                previous = row.revision
            }
            guard next == previous, !more || (!page.messages.isEmpty && next > cursor) else {
                throw MeetingChatFailure.invalidResponse
            }
        } else {
            guard let cursor = page.revisionCursor, ChatBounds.counter(cursor, zero: true),
                  page.nextRevision == nil, page.hasMore == nil,
                  page.messages.allSatisfy({ $0.revision <= cursor }) else { throw MeetingChatFailure.invalidResponse }
            var previous: Int64 = 0
            for row in page.messages {
                guard row.sequence > previous else { throw MeetingChatFailure.invalidResponse }
                previous = row.sequence
            }
            if let next = page.nextCursor {
                guard let first = page.messages.first, next == String(first.sequence) else {
                    throw MeetingChatFailure.invalidResponse
                }
            }
        }
    }
    private func merged(_ old: [MeetingChatMessage], _ rows: [MeetingChatMessage]) -> [MeetingChatMessage] {
        var values = Dictionary(uniqueKeysWithValues: old.map { ($0.id, $0) })
        for row in rows where values[row.id] == nil || row.revision >= values[row.id]!.revision { values[row.id] = row }
        return values.values.sorted { $0.sequence < $1.sequence }.suffix(maximumMessages).map { $0 }
    }
    private func merge(_ rows: [MeetingChatMessage], delta: Bool = false) {
        let earliest = messages.first?.sequence ?? 0, known = Set(messages.map(\.id))
        let applicable = delta ? rows.filter { known.contains($0.id) || $0.sequence >= earliest } : rows
        messages = merged(messages, applicable)
        if !searchMessages.isEmpty {
            let existing = Set(searchMessages.map(\.id))
            searchMessages = merged(searchMessages, rows.filter { existing.contains($0.id) }).filter { !$0.deleted }
        }
        let confirmed = Set(rows.filter { $0.senderIdentity == identity }.map(\.clientID))
        pending.removeAll { confirmed.contains($0.clientID) }
    }
    private func updateEarlier() { hasEarlier = query.isEmpty ? historyCursor != nil : searchCursor != nil }
    private func beginWork() -> UUID { let id = UUID(); work.insert(id); loading = true; return id }
    private func endWork(_ id: UUID) { work.remove(id); loading = !work.isEmpty }
    private func safeFailure(_ error: Error) -> MeetingChatFailure { error as? MeetingChatFailure ?? .serviceUnavailable }
    private func record(_ error: Error) async {
        if error is CancellationError { return }
        let value = safeFailure(error), current = generation
        if value.terminalSession {
            await revoke()
            if generation == nil { failure = value }
        } else if generation == current { failure = value }
    }
    private func tracked(_ operation: @escaping @Sendable () async throws -> MeetingChatMessage) async throws -> MeetingChatMessage {
        let id = UUID(), task = Task { try await operation() }
        requests[id] = task
        defer { requests.removeValue(forKey: id) }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func attachHints(generation id: UUID) async {
        guard let room else { return }
        let stream = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let relay = MeetingChatRoomRelay(stream.continuation)
        self.relay = relay; room.add(delegate: relay)
        roomTask = Task { @MainActor [weak self] in
            for await _ in stream.stream {
                guard let value = self, !Task.isCancelled, value.generation == id else { return }
                try? await value.refresh()
            }
        }
        do {
            try await room.registerTextStreamHandler(for: MeetingChatHint.topic) { [weak self] reader, sender in
                guard let self, await self.acceptHint(sender: sender.stringValue) else { return }
                do {
                    let data = try await MeetingChatHint.read(reader)
                    await self.receiveHint(data, sender: sender.stringValue)
                } catch { /* Invalid, oversized or expired hints never become chat content. */ }
            }
            guard generation == id else {
                await room.unregisterTextStreamHandler(for: MeetingChatHint.topic); return
            }
            ownsHintHandler = true; hintsAttached = true
        } catch {
            // Do not remove another controller's handler. REST/polling remains authoritative.
            if generation == id { hintsAttached = false }
        }
    }
    private func acceptHint(sender: String) -> Bool {
        guard active, let room, room.connectionState == .connected, room.name == roomID,
              room.localParticipant.identity?.stringValue == identity,
              room.remoteParticipants.values.contains(where: { $0.identity?.stringValue == sender }),
              Date().timeIntervalSince(lastHintAccepted) >= 0.5 else { return false }
        lastHintAccepted = Date(); return true
    }
    private func receiveHint(_ data: Data, sender: String) {
        guard active, let room, room.connectionState == .connected, room.name == roomID,
              room.remoteParticipants.values.contains(where: { $0.identity?.stringValue == sender }),
              MeetingChatHint.valid(data, roomID: roomID), hintTask == nil else { return }
        hintTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
            guard let value = self, value.active else { return }
            let remaining = 1 - Date().timeIntervalSince(value.lastRefresh)
            if remaining > 0 {
                do { try await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000)) } catch { return }
            }
            defer { value.hintTask = nil }
            try? await value.refresh()
        }
    }
    private func broadcastHint(for message: MeetingChatMessage, generation id: UUID) async {
        // Private mutations deliberately use REST only; no room-wide private activity hint.
        guard message.recipientIdentity == nil, generation == id, active,
              let room, room.connectionState == .connected, room.name == roomID,
              room.localParticipant.identity?.stringValue == identity,
              let data = MeetingChatHint.encode(roomID: roomID), let text = String(data: data, encoding: .utf8) else { return }
        try? await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { _ = try await room.localParticipant.sendText(text, for: MeetingChatHint.topic) }
            group.addTask {
                try await Task.sleep(nanoseconds: 2_000_000_000)
                throw MeetingChatFailure.serviceUnavailable
            }
            defer { group.cancelAll() }
            _ = try await group.next()
        }
        // A failed hint never retries or rolls back an already committed message.
    }
}
