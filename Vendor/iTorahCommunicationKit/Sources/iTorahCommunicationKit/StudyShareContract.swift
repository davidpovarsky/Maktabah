import Foundation

/// Additive v2 wire contract. Existing StudyAnchor v1 and its topic remain unchanged.
public enum StudyShareContract {
    public static let protocolVersion = 2
    public static let topic = "itorah.study.anchor.v2"
    public static let maximumEventBytes = 16_384
    public static let maximumAnchorBytes = 8_192

    public static func isUInt64Decimal(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf8.count <= 20,
              value.utf8.allSatisfy({ (48...57).contains($0) }),
              let number = UInt64(value) else { return false }
        return String(number) == value
    }
    public static func isBoundedID(_ value: String, maxBytes: Int = 128) -> Bool {
        !value.isEmpty && value.utf8.count <= maxBytes &&
        !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
    }
    public static func isContentHash(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }
    public static func encode(_ event: StudyShareEvent) -> Data? {
        guard event.isValid, let bytes = try? encoder().encode(event),
              bytes.count <= maximumEventBytes else { return nil }
        return bytes
    }
    public static func decodeEvent(_ data: Data) -> StudyShareEvent? {
        guard data.count <= maximumEventBytes,
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any],
              allowed(dictionary, ["protocolVersion", "eventID", "roomID", "presenterID",
                                   "presenterEpoch", "sequence", "kind", "anchor"]),
              let anchor = dictionary["anchor"] as? [String: Any],
              anchorShape(anchor),
              let event = try? JSONDecoder().decode(StudyShareEvent.self, from: data),
              event.isValid else { return nil }
        return event
    }
    public static func decodeCapabilityRequest(_ data: Data) -> StudyShareCapabilityRequest? {
        guard data.count <= 2048,
              let dictionary = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              allowed(dictionary, ["protocolVersion", "requestID", "source", "locationID"]),
              let source = dictionary["source"] as? [String: Any],
              allowed(source, ["contentEngineID", "bookID", "editionID", "sourceVersion", "contentHash"]),
              let request = try? JSONDecoder().decode(StudyShareCapabilityRequest.self, from: data),
              request.isValid else { return nil }
        return request
    }
    public static func decodeCapabilityResponse(_ data: Data, requestID: String) -> StudyShareCapabilityResponse? {
        guard data.count <= 2048,
              let dictionary = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              allowed(dictionary, ["protocolVersion", "requestID", "status", "contentTypes", "maxTransferBytes"]),
              let response = try? JSONDecoder().decode(StudyShareCapabilityResponse.self, from: data),
              response.isValid, response.requestID == requestID else { return nil }
        return response
    }
    fileprivate static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
    private static func allowed(_ object: [String: Any], _ keys: Set<String>) -> Bool {
        object.allSatisfy { keys.contains($0.key) && !($0.value is NSNull) }
    }
    private static func anchorShape(_ object: [String: Any]) -> Bool {
        guard allowed(object, ["contentEngineID", "bookID", "editionID", "sourceVersion", "contentHash",
                               "locationID", "contentType", "documentID", "fileID", "page", "selection",
                               "commentaryIDs", "layoutID", "tabID", "scroll", "pointer"]) else { return false }
        for (key, fields) in [
            ("selection", Set(["startUTF16", "endUTF16", "quoteHash"])),
            ("scroll", Set(["elementID", "fraction"])),
            ("pointer", Set(["elementID", "x", "y"]))
        ] {
            if let value = object[key] {
                guard let nested = value as? [String: Any], allowed(nested, fields) else { return false }
            }
        }
        return true
    }
}

public enum StudyShareContentType: String, Codable, Equatable, Sendable {
    case text, pdf, image, document
}
public struct StudySharedSource: Codable, Equatable, Sendable {
    public let contentEngineID: String
    public let bookID: String
    public let editionID: String
    public let sourceVersion: String
    public let contentHash: String
    public init(contentEngineID: String, bookID: String, editionID: String,
                sourceVersion: String, contentHash: String) {
        self.contentEngineID = contentEngineID
        self.bookID = bookID
        self.editionID = editionID
        self.sourceVersion = sourceVersion
        self.contentHash = contentHash
    }
    public var isValid: Bool {
        StudyShareContract.isBoundedID(contentEngineID, maxBytes: 64) &&
        StudyShareContract.isBoundedID(bookID, maxBytes: 256) &&
        StudyShareContract.isBoundedID(editionID) &&
        StudyShareContract.isBoundedID(sourceVersion) &&
        StudyShareContract.isContentHash(contentHash)
    }
}
public struct StudyShareSelection: Codable, Equatable, Sendable {
    /// UTF-16 offsets refer to exact contentHash bytes, never another edition.
    public let startUTF16: Int
    public let endUTF16: Int
    public let quoteHash: String?
    public init(startUTF16: Int, endUTF16: Int, quoteHash: String? = nil) {
        self.startUTF16 = startUTF16; self.endUTF16 = endUTF16; self.quoteHash = quoteHash
    }
    public var isValid: Bool {
        startUTF16 >= 0 && endUTF16 >= startUTF16 && endUTF16 <= 10_000_000 &&
        quoteHash.map(StudyShareContract.isContentHash) != false
    }
}
public struct StudyShareScroll: Codable, Equatable, Sendable {
    public let elementID: String
    public let fraction: Double
    public init(elementID: String, fraction: Double) { self.elementID = elementID; self.fraction = fraction }
    public var isValid: Bool {
        StudyShareContract.isBoundedID(elementID, maxBytes: 512) &&
        fraction.isFinite && (0...1).contains(fraction)
    }
}
public struct StudySharePointer: Codable, Equatable, Sendable {
    public let elementID: String
    public let x: Double
    public let y: Double
    public init(elementID: String, x: Double, y: Double) { self.elementID = elementID; self.x = x; self.y = y }
    public var isValid: Bool {
        StudyShareContract.isBoundedID(elementID, maxBytes: 512) &&
        x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y)
    }
}
public struct StudyShareAnchor: Codable, Equatable, Sendable {
    public let contentEngineID: String
    public let bookID: String
    public let editionID: String
    public let sourceVersion: String
    public let contentHash: String
    public let locationID: String
    public let contentType: StudyShareContentType
    public let documentID: String?
    public let fileID: String?
    public let page: Int?
    public let selection: StudyShareSelection?
    public let commentaryIDs: [String]?
    public let layoutID: String?
    public let tabID: String?
    public let scroll: StudyShareScroll?
    public let pointer: StudySharePointer?

    public init(source: StudySharedSource, locationID: String, contentType: StudyShareContentType,
                documentID: String? = nil, fileID: String? = nil, page: Int? = nil,
                selection: StudyShareSelection? = nil, commentaryIDs: [String]? = nil,
                layoutID: String? = nil, tabID: String? = nil, scroll: StudyShareScroll? = nil,
                pointer: StudySharePointer? = nil) {
        self.contentEngineID = source.contentEngineID; self.bookID = source.bookID
        self.editionID = source.editionID; self.sourceVersion = source.sourceVersion
        self.contentHash = source.contentHash; self.locationID = locationID; self.contentType = contentType
        self.documentID = documentID; self.fileID = fileID; self.page = page; self.selection = selection
        self.commentaryIDs = commentaryIDs; self.layoutID = layoutID; self.tabID = tabID
        self.scroll = scroll; self.pointer = pointer
    }
    public var source: StudySharedSource {
        StudySharedSource(contentEngineID: contentEngineID, bookID: bookID, editionID: editionID,
                          sourceVersion: sourceVersion, contentHash: contentHash)
    }
    public var isValid: Bool {
        guard source.isValid, StudyShareContract.isBoundedID(locationID, maxBytes: 512),
              [documentID, fileID, layoutID, tabID].compactMap({ $0 }).allSatisfy({
                  StudyShareContract.isBoundedID($0, maxBytes: 256)
              }), page.map({ (1...1_000_000).contains($0) }) != false,
              selection?.isValid != false, scroll?.isValid != false, pointer?.isValid != false else { return false }
        if let ids = commentaryIDs {
            guard ids.count <= 16, Set(ids).count == ids.count,
                  ids.allSatisfy({ StudyShareContract.isBoundedID($0, maxBytes: 256) }) else { return false }
        }
        guard let bytes = try? StudyShareContract.encoder().encode(self) else { return false }
        return bytes.count <= StudyShareContract.maximumAnchorBytes
    }
}
public enum StudyShareEventKind: String, Codable, Equatable, Sendable {
    case anchor, snapshot
}
public struct StudyShareEvent: Codable, Equatable, Sendable {
    public let protocolVersion: Int
    public let eventID: String
    public let roomID: String
    public let presenterID: String
    /// Canonical decimal strings retain all UInt64 values in JavaScript.
    public let presenterEpoch: String
    public let sequence: String
    public let kind: StudyShareEventKind
    public let anchor: StudyShareAnchor
    public init(eventID: String, roomID: String, presenterID: String, presenterEpoch: String,
                sequence: String, kind: StudyShareEventKind = .anchor, anchor: StudyShareAnchor) {
        self.protocolVersion = 2; self.eventID = eventID; self.roomID = roomID
        self.presenterID = presenterID; self.presenterEpoch = presenterEpoch
        self.sequence = sequence; self.kind = kind; self.anchor = anchor
    }
    public var isValid: Bool {
        protocolVersion == 2 &&
        [eventID, roomID, presenterID].allSatisfy({ StudyShareContract.isBoundedID($0) }) &&
        StudyShareContract.isUInt64Decimal(presenterEpoch) &&
        StudyShareContract.isUInt64Decimal(sequence) && anchor.isValid
    }
}
public struct StudyShareCapabilityRequest: Codable, Equatable, Sendable {
    public let protocolVersion: Int
    public let requestID: String
    public let source: StudySharedSource
    public let locationID: String
    public init(requestID: String, anchor: StudyShareAnchor) {
        self.protocolVersion = 2; self.requestID = requestID; self.source = anchor.source; self.locationID = anchor.locationID
    }
    public var isValid: Bool {
        protocolVersion == 2 && StudyShareContract.isBoundedID(requestID) &&
        source.isValid && StudyShareContract.isBoundedID(locationID, maxBytes: 512)
    }
}
public enum StudyShareAvailability: String, Codable, Equatable, Sendable {
    case exact, mapped, missing, declined
}
public struct StudyShareCapabilityResponse: Codable, Equatable, Sendable {
    public let protocolVersion: Int
    public let requestID: String
    public let status: StudyShareAvailability
    public let contentTypes: [StudyShareContentType]
    public let maxTransferBytes: Int
    public init(requestID: String, status: StudyShareAvailability,
                contentTypes: [StudyShareContentType] = [], maxTransferBytes: Int = 0) {
        self.protocolVersion = 2; self.requestID = requestID; self.status = status
        self.contentTypes = contentTypes; self.maxTransferBytes = maxTransferBytes
    }
    public var isValid: Bool {
        protocolVersion == 2 && StudyShareContract.isBoundedID(requestID) &&
        contentTypes.count <= 4 && Set(contentTypes.map(\.rawValue)).count == contentTypes.count &&
        (0...(128 * 1024 * 1024)).contains(maxTransferBytes) &&
        (status != .declined || (contentTypes.isEmpty && maxTransferBytes == 0))
    }
}
public struct StudyShareReceiveResult: Equatable, Sendable {
    public let accepted: Bool
    public let applied: Bool
    public let reason: String
}
/// Portable reducer. The application retains this independently of the visible call panel.
public struct StudyShareSyncState: Sendable {
    public let roomID: String
    public let localIdentity: String
    public private(set) var presenterID: String
    public private(set) var presenterEpoch: String
    public private(set) var following: Bool
    public private(set) var lastSequence: String?
    public private(set) var sharedAnchor: StudyShareAnchor?
    public private(set) var visibleAnchor: StudyShareAnchor?
    private var seenEventIDs: [String] = []

    public init?(roomID: String, localIdentity: String, presenterID: String,
                 presenterEpoch: String, following: Bool = false) {
        guard [roomID, localIdentity, presenterID].allSatisfy({ StudyShareContract.isBoundedID($0) }),
              StudyShareContract.isUInt64Decimal(presenterEpoch) else { return nil }
        self.roomID = roomID; self.localIdentity = localIdentity; self.presenterID = presenterID
        self.presenterEpoch = presenterEpoch; self.following = following
    }
    public mutating func receive(_ event: StudyShareEvent, authenticatedSenderID: String) -> StudyShareReceiveResult {
        apply(event, authenticatedSenderID: authenticatedSenderID, local: false)
    }
    public mutating func recordLocal(_ event: StudyShareEvent) -> StudyShareReceiveResult {
        apply(event, authenticatedSenderID: localIdentity, local: true)
    }
    /// Apply only an authenticated canonical server snapshot. A refresh respects
    /// follow opt-out even when the local participant is the presenter.
    public mutating func receiveCanonical(_ event: StudyShareEvent, authenticatedSenderID: String) -> StudyShareReceiveResult {
        apply(event, authenticatedSenderID: authenticatedSenderID,
              local: authenticatedSenderID == localIdentity, navigateLocal: false)
    }
    public mutating func setFollowing(_ following: Bool) {
        self.following = following
        if following, let sharedAnchor { visibleAnchor = sharedAnchor }
    }
    /// Invoke only for authenticated canonical study=nil. Shared-content caches are
    /// cleared by the adapter; replay barriers and an independent private anchor survive.
    public mutating func clearSharedStatePreservingPrivateAnchor() {
        sharedAnchor = nil
        if following { visibleAnchor = nil }
    }
    @discardableResult
    public mutating func setPrivateAnchor(_ anchor: StudyShareAnchor) -> Bool {
        guard anchor.isValid else { return false }
        following = false; visibleAnchor = anchor; return true
    }
    /// Only an authenticated canonical server response may invoke this method.
    /// Larger epochs in participant RTC messages never change the presenter.
    @discardableResult
    public mutating func applyPresenterGrant(roomID: String, presenterID: String, presenterEpoch: String) -> Bool {
        guard roomID == self.roomID, StudyShareContract.isBoundedID(presenterID),
              StudyShareContract.isUInt64Decimal(presenterEpoch),
              let incoming = UInt64(presenterEpoch), let current = UInt64(self.presenterEpoch),
              incoming > current else { return false }
        self.presenterID = presenterID; self.presenterEpoch = presenterEpoch
        lastSequence = nil; seenEventIDs.removeAll(); sharedAnchor = nil
        return true
    }
    private mutating func apply(_ event: StudyShareEvent, authenticatedSenderID: String,
                                local: Bool, navigateLocal: Bool = true) -> StudyShareReceiveResult {
        func refused(_ reason: String) -> StudyShareReceiveResult {
            StudyShareReceiveResult(accepted: false, applied: false, reason: reason)
        }
        guard event.isValid else { return refused("invalid-event") }
        guard event.roomID == roomID else { return refused("wrong-room") }
        guard authenticatedSenderID == event.presenterID, event.presenterID == presenterID else { return refused("unauthorized-presenter") }
        guard event.presenterEpoch == presenterEpoch else { return refused("wrong-epoch") }
        if !local && authenticatedSenderID == localIdentity { return refused("local-echo") }
        if local && authenticatedSenderID != localIdentity { return refused("not-local-presenter") }
        guard !seenEventIDs.contains(event.eventID) else { return refused("duplicate-event") }
        if let previous = lastSequence, let previousNumber = UInt64(previous),
           let incoming = UInt64(event.sequence), incoming <= previousNumber { return refused("stale-sequence") }
        lastSequence = event.sequence; sharedAnchor = event.anchor
        seenEventIDs = Array(seenEventIDs.suffix(255)); seenEventIDs.append(event.eventID)
        let navigate = (local && navigateLocal) || following
        if navigate { visibleAnchor = event.anchor }
        return StudyShareReceiveResult(accepted: true, applied: navigate, reason: navigate ? "applied" : "following-paused")
    }
}
