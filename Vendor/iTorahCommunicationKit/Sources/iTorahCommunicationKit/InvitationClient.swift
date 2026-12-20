import Foundation

public struct InvitationConfiguration: Sendable {
    public let brokerURL: URL
    public let signalingURL: URL
    public init(brokerURL: URL, signalingURL: URL) {
        self.brokerURL = brokerURL
        self.signalingURL = signalingURL
    }
    public var isValid: Bool {
        guard brokerURL.scheme == "https", signalingURL.scheme == "wss" else { return false }
        for (isBroker, url) in [(true, brokerURL), (false, signalingURL)] {
            guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let host = parts.host, !host.isEmpty,
                  parts.user == nil, parts.password == nil,
                  parts.query == nil, parts.fragment == nil else { return false }
            if parts.percentEncodedPath.isEmpty || parts.percentEncodedPath == "/" { continue }
            // Only the canonical iTorah broker may use the deployed path prefix.
            guard isBroker, host.lowercased() == "api.itorah.pp.ua",
                  parts.port == nil || parts.port == 443,
                  parts.percentEncodedPath == "/meetings" else { return false }
        }
        return true
    }
}

public enum InvitationRole: String, Sendable {
    case host, guest
}

public enum InvitationError: Error {
    case invalidConfiguration, invalidCode, refused, invalidResponse
}

public struct MeetingDetails: Equatable, Sendable {
    public let roomID: String
    public let identity: String
    public let hostIdentity: String
    public let inviteCode: String?
    public let role: InvitationRole
}

struct InvitationGrant: Decodable {
    let serverURL: URL
    let token: String
    let roomID: String
    let identity: String
    let hostIdentity: String
    let inviteCode: String?
    let expiresIn: Int
    func details(role: InvitationRole) -> MeetingDetails {
        MeetingDetails(roomID: roomID, identity: identity, hostIdentity: hostIdentity,
                       inviteCode: inviteCode, role: role)
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public struct InvitationClient: Sendable {
    public let configuration: InvitationConfiguration
    public init(configuration: InvitationConfiguration) { self.configuration = configuration }

    public static func isValidCode(_ code: String) -> Bool {
        let chars = Array(code.utf8)
        return chars.count == 43 && chars.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) ||
            (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    func redeem(code: String, role: InvitationRole) async throws -> InvitationGrant {
        guard configuration.isValid else { throw InvitationError.invalidConfiguration }
        guard Self.isValidCode(code) else { throw InvitationError.invalidCode }
        let path = role == .host ? "rooms" : "join"
        let url = configuration.brokerURL.appendingPathComponent("v1").appendingPathComponent(path)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["code": code])
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let session = URLSession(configuration: config, delegate: NoRedirectDelegate(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw InvitationError.refused
        }
        guard data.count <= 8192,
              let grant = try? JSONDecoder().decode(InvitationGrant.self, from: data) else {
            throw InvitationError.invalidResponse
        }
        guard grant.serverURL == configuration.signalingURL,
              !grant.token.isEmpty, grant.token.utf8.count <= 4096,
              !grant.roomID.isEmpty, !grant.identity.isEmpty, !grant.hostIdentity.isEmpty,
              (1...900).contains(grant.expiresIn) else { throw InvitationError.invalidResponse }
        switch role {
        case .host:
            guard grant.identity == grant.hostIdentity,
                  let invite = grant.inviteCode, Self.isValidCode(invite) else {
                throw InvitationError.invalidResponse
            }
        case .guest:
            guard grant.identity != grant.hostIdentity, grant.inviteCode == nil else {
                throw InvitationError.invalidResponse
            }
        }
        return grant
    }
}
