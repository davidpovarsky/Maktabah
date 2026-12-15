import Foundation

/// Engine adapters answer only about the explicitly chosen source.
/// Implementations must not enumerate or export private library inventories.
/// Return currently revalidated reader observations; the original reader still
/// authorizes handle use. Source/location identity is exact UTF-8, without normalization.
public protocol StudyContentEngineLookup: Sendable {
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability
}
public struct StudyLocalContent: Equatable, Sendable {
    public let source: StudySharedSource
    public let locationID: String
    public let readable: Bool
    /// Opaque handle understood only by the original native reader adapter.
    public let handle: String
    public init(source: StudySharedSource, locationID: String, readable: Bool, handle: String) {
        self.source = source; self.locationID = locationID; self.readable = readable; self.handle = handle
    }
}
public struct StudyExactEditionMapping: Equatable, Sendable {
    public let from: StudySharedSource
    public let fromLocationID: String
    public let to: StudyLocalContent
    public let mappingID: String
    public let verifiedExact: Bool
    public let fromSelection: StudyShareSelection?
    public let mappedSelection: StudyShareSelection?
    public init(from: StudySharedSource, fromLocationID: String, to: StudyLocalContent,
                mappingID: String, verifiedExact: Bool,
                fromSelection: StudyShareSelection? = nil, mappedSelection: StudyShareSelection? = nil) {
        self.from = from; self.fromLocationID = fromLocationID; self.to = to
        self.mappingID = mappingID; self.verifiedExact = verifiedExact
        self.fromSelection = fromSelection; self.mappedSelection = mappedSelection
    }
}
public struct StudyAuthorizedRemoteContent: Equatable, Sendable {
    public let source: StudySharedSource
    public let locationID: String
    public let url: URL
    public let authorized: Bool
    public let expiresAt: Date
    public init(source: StudySharedSource, locationID: String, url: URL, authorized: Bool, expiresAt: Date) {
        self.source = source; self.locationID = locationID; self.url = url
        self.authorized = authorized; self.expiresAt = expiresAt
    }
}
public enum StudyTransferScope: String, Codable, Equatable, Sendable { case selection, pages, file }
public struct StudyConsentedContentTransfer: Equatable, Sendable {
    public let source: StudySharedSource
    public let locationID: String
    public let transferID: String
    public let byteLength: Int
    public let expiresAt: Date
    public let senderConsented: Bool
    public let receiverConsented: Bool
    public let licenseAllowsTransfer: Bool
    public let scope: StudyTransferScope
    public init(source: StudySharedSource, locationID: String, transferID: String, byteLength: Int,
                expiresAt: Date, senderConsented: Bool, receiverConsented: Bool,
                licenseAllowsTransfer: Bool, scope: StudyTransferScope) {
        self.source = source; self.locationID = locationID; self.transferID = transferID
        self.byteLength = byteLength; self.expiresAt = expiresAt; self.senderConsented = senderConsented
        self.receiverConsented = receiverConsented; self.licenseAllowsTransfer = licenseAllowsTransfer; self.scope = scope
    }
}
public struct StudySourceAvailability: Equatable, Sendable {
    public let local: StudyLocalContent?
    public let editionMapping: StudyExactEditionMapping?
    public let remote: StudyAuthorizedRemoteContent?
    public let transfer: StudyConsentedContentTransfer?
    public init(local: StudyLocalContent? = nil, editionMapping: StudyExactEditionMapping? = nil,
                remote: StudyAuthorizedRemoteContent? = nil, transfer: StudyConsentedContentTransfer? = nil) {
        self.local = local; self.editionMapping = editionMapping; self.remote = remote; self.transfer = transfer
    }
}
public struct StudyContentResolutionPolicy: Equatable, Sendable {
    public let maxTransferBytes: Int
    public let allowedRemoteOrigins: Set<String>
    public init(maxTransferBytes: Int, allowedRemoteOrigins: Set<String>) {
        self.maxTransferBytes = maxTransferBytes; self.allowedRemoteOrigins = allowedRemoteOrigins
    }
}
public enum StudyContentUnavailableReason: String, Sendable { case invalidAnchor, invalidPolicy, noAuthorizedMatchingSource }
public enum StudyContentResolution: Equatable, Sendable {
    case local(StudyLocalContent)
    /// The reader must disclose this edition change and use only mappedSelection.
    case mapped(StudyLocalContent, mappingID: String, mappedSelection: StudyShareSelection?)
    case remote(StudyAuthorizedRemoteContent)
    case transfer(StudyConsentedContentTransfer)
    case unavailable(StudyContentUnavailableReason)

    public var transferBytes: Int? {
        switch self {
        case .local, .mapped: return 0
        case let .transfer(plan): return plan.byteLength
        case .remote, .unavailable: return nil
        }
    }
}
public struct StudyContentAvailabilityResolver: Sendable {
    public let lookup: any StudyContentEngineLookup
    public let policy: StudyContentResolutionPolicy
    public init(lookup: any StudyContentEngineLookup, policy: StudyContentResolutionPolicy) {
        self.lookup = lookup; self.policy = policy
    }
    public func resolve(_ anchor: StudyShareAnchor, now: Date? = nil) async throws -> StudyContentResolution {
        guard anchor.isValid else { return .unavailable(.invalidAnchor) }
        try Task.checkCancellation()
        let facts = try await lookup.availability(for: anchor)
        try Task.checkCancellation()
        return Self.resolve(anchor, availability: facts, policy: policy, now: now ?? Date())
    }
    public static func resolve(_ anchor: StudyShareAnchor, availability: StudySourceAvailability,
                               policy: StudyContentResolutionPolicy, now: Date = Date()) -> StudyContentResolution {
        guard anchor.isValid else { return .unavailable(.invalidAnchor) }
        guard (0...(128 * 1024 * 1024)).contains(policy.maxTransferBytes),
              now.timeIntervalSince1970.isFinite else { return .unavailable(.invalidPolicy) }
        if let local = availability.local, local.readable, validHandle(local.handle),
           matches(local.source, local.locationID, anchor) { return .local(local) }
        if let map = availability.editionMapping, map.verifiedExact,
           matches(map.from, map.fromLocationID, anchor), validHandle(map.mappingID),
           map.to.readable, map.to.source.isValid, validHandle(map.to.handle),
           StudyShareContract.isBoundedID(map.to.locationID, maxBytes: 512),
           sameUTF8(map.to.source.contentEngineID, anchor.contentEngineID),
           sameUTF8(map.to.source.bookID, anchor.bookID), !sameUTF8(map.to.source.editionID, anchor.editionID),
           map.fromSelection == anchor.selection,
           (anchor.selection == nil ? map.mappedSelection == nil : map.mappedSelection?.isValid == true) {
            return .mapped(map.to, mappingID: map.mappingID, mappedSelection: map.mappedSelection)
        }
        if let remote = availability.remote, remote.authorized, remote.expiresAt > now,
           remote.expiresAt.timeIntervalSince1970.isFinite,
           matches(remote.source, remote.locationID, anchor), allowed(remote.url, policy.allowedRemoteOrigins) {
            return .remote(remote)
        }
        if let transfer = availability.transfer,
           matches(transfer.source, transfer.locationID, anchor), validHandle(transfer.transferID),
           transfer.expiresAt > now, transfer.expiresAt.timeIntervalSince1970.isFinite,
           transfer.byteLength > 0, transfer.byteLength <= policy.maxTransferBytes,
           transfer.senderConsented, transfer.receiverConsented, transfer.licenseAllowsTransfer {
            return .transfer(transfer)
        }
        return .unavailable(.noAuthorizedMatchingSource)
    }
    private static func matches(_ source: StudySharedSource, _ location: String, _ anchor: StudyShareAnchor) -> Bool {
        source.isValid && sameUTF8(source.contentEngineID, anchor.contentEngineID) &&
            sameUTF8(source.bookID, anchor.bookID) && sameUTF8(source.editionID, anchor.editionID) &&
            sameUTF8(source.sourceVersion, anchor.sourceVersion) && sameUTF8(source.contentHash, anchor.contentHash) &&
            sameUTF8(location, anchor.locationID)
    }
    private static func sameUTF8(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }
    private static func validHandle(_ value: String) -> Bool {
        StudyShareContract.isBoundedID(value, maxBytes: 2048)
    }
    private static func allowed(_ url: URL, _ origins: Set<String>) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", let host = parts.host?.lowercased(),
              parts.user == nil, parts.password == nil, parts.fragment == nil else { return false }
        let port = parts.port.map { $0 == 443 ? "" : ":\($0)" } ?? ""
        return origins.contains("https://\(host)\(port)")
    }
}
