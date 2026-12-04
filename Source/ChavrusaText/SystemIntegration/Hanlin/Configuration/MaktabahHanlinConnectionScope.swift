#if os(iOS)
import Foundation
import HanlinHostContracts

/// An explicit saved scope, issued from the original native chat namespace.
/// Background execution never invents a scene or guesses a foreground group.
struct MaktabahHanlinConnectionScope: Codable, Hashable, Sendable {
    let version: Int
    let dataProfile: String
    let dataProfileVersion: Int
    let namespace: HanlinConversationNamespace
    // The original DEBUG workspace owner already uses this exact launch
    // namespace. Keep its grants away from ordinary installed workspace data.
    let workspaceTestingNamespace: String?

    init(namespace: HanlinConversationNamespace) throws {
        let profile = try Self.activeDataProfile()
        version = 1
        dataProfile = profile.id
        dataProfileVersion = profile.version
        self.namespace = namespace
        workspaceTestingNamespace = try Self.currentWorkspaceTestingNamespace()
        try validate()
    }

    var backend: BackendID { get throws {
        guard let value = BackendID(rawValue: namespace.space) else { throw MaktabahHanlinFailure.invalidScope }
        return value
    } }

    func validate() throws {
        guard version == 1, namespace.app == "otzaria",
              let account = UUID(uuidString: namespace.account), account.uuidString == namespace.account,
              let group = UUID(uuidString: namespace.workspace), group.uuidString == namespace.workspace,
              BackendID(rawValue: namespace.space) != nil,
              !dataProfile.isEmpty, dataProfile.utf8.count <= 64,
              dataProfile.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0)
                  || (48...57).contains($0) || $0 == 45 || $0 == 95 }),
              dataProfileVersion > 0 else { throw MaktabahHanlinFailure.invalidScope }
        let active = try Self.activeDataProfile()
        guard dataProfile == active.id, dataProfileVersion == active.version else {
            throw MaktabahHanlinFailure.invalidScope
        }
        if let workspaceTestingNamespace {
            #if DEBUG
            try Self.validateWorkspaceTestingNamespace(workspaceTestingNamespace)
            #else
            throw MaktabahHanlinFailure.invalidScope
            #endif
        }
    }

    static func activeDataProfile() throws -> (id: String, version: Int) {
        let value = OtzariaDataProfileRegistry.activeIdentity
        guard !value.id.isEmpty, value.id.utf8.count <= 64, value.version > 0,
              value.id.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0)
                  || (48...57).contains($0) || $0 == 45 || $0 == 95 }) else {
            throw MaktabahHanlinFailure.invalidScope
        }
        if value.id != OtzariaDataProfileRegistry.productionID {
            _ = try OtzariaDataProfileRegistry.requireActiveProfile()
        }
        return value
    }

    static func currentWorkspaceTestingNamespace() throws -> String? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-studyWorkspaceTestingNamespace") {
            guard arguments.indices.contains(index + 1) else { throw MaktabahHanlinFailure.invalidScope }
            let value = arguments[index + 1]
            try validateWorkspaceTestingNamespace(value)
            return value
        }
        #endif
        return nil
    }

    #if DEBUG
    private static func validateWorkspaceTestingNamespace(_ value: String) throws {
        guard value.utf8.count == 36, UUID(uuidString: value) != nil,
              value.utf8.allSatisfy({ (65...70).contains($0) || (97...102).contains($0)
                  || (48...57).contains($0) || $0 == 45 }) else {
            throw MaktabahHanlinFailure.invalidScope
        }
    }
    #endif

    var id: String { get throws {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    } }

    static func decode(_ id: String) throws -> Self {
        guard !id.isEmpty, id.utf8.count <= 1_024,
              id.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0)
                  || (48...57).contains($0) || $0 == 45 || $0 == 95 }) else {
            throw MaktabahHanlinFailure.invalidScope
        }
        var token = id.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        token += String(repeating: "=", count: (4 - token.count % 4) % 4)
        guard let data = Data(base64Encoded: token) else { throw MaktabahHanlinFailure.invalidScope }
        let value = try JSONDecoder().decode(Self.self, from: data)
        try value.validate()
        guard try value.id == id else { throw MaktabahHanlinFailure.invalidScope }
        return value
    }
}
#endif
