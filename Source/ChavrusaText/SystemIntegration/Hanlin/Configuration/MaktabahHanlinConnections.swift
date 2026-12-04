#if os(iOS)
import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinScriptExtensions

/// Location/admission only. The original SDK owns both configuration encoding
/// and immutable credential generations; there is no additional config store.
enum MaktabahHanlinConnections {
    static let appGroup = "group.com.davidpovarsky.chavrusatext"
    private static let service = "com.davidpovarsky.chavrusatext.hanlin.background"
    private static var credentials: HanlinKeychainCredentialStore {
        .init(service: service, accessGroup: appGroup, synchronizable: false, accessibility: .whenUnlocked)
    }

    struct Saved: Identifiable, Sendable {
        let id: String
        let scope: MaktabahHanlinConnectionScope
        let configuration: HanlinCompactAgentConfiguration
        let revision: Data
        var title: String { configuration.displayName ?? configuration.modelID }
    }

    static func load(_ scope: MaktabahHanlinConnectionScope) throws -> Saved {
        try scope.validate()
        let url = try location(scope)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue > 0, size.intValue <= 32_768,
              let config = try HanlinCompactAgentConfigStore(customURL: url).load(),
              config.apiKey.isEmpty, let handle = config.credentialReference,
              HanlinKeychainCredentialStore.isReference(handle), !config.supportsToolUse,
              config.maxTokens == MaktabahHanlinRequestPolicy.maximumOutputTokens,
              config.company == "OPENAI", config.apiType == "OpenAI" else {
            throw MaktabahHanlinFailure.unavailable
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try .init(id: scope.id, scope: scope, configuration: config, revision: encoder.encode(config))
    }

    static func requireCurrent(_ saved: Saved) throws {
        guard try load(saved.scope).revision == saved.revision else { throw MaktabahHanlinFailure.changedConfiguration }
    }

    static func modelConfiguration(_ saved: Saved) throws -> HanlinChatModelConfiguration {
        try requireCurrent(saved)
        let model = try saved.configuration.resolvedChatModelConfiguration { handle in
            guard let secret = try credentials.resolve(handle, kind: .model) else {
                throw MaktabahHanlinFailure.unavailable
            }
            return secret
        }
        // Apply the exact original form's validator again after Keychain read.
        _ = try OtzariaHanlinModelConnectionPolicy.configuration(endpoint: model.endpoint.absoluteString,
            modelID: model.modelID, credential: model.apiKey)
        return model
    }

    @MainActor static func enable(namespace: HanlinConversationNamespace, title: String,
                                  configuration: HanlinChatModelConfiguration) throws {
        guard !title.isEmpty, title.utf8.count <= 2_048 else { throw MaktabahHanlinFailure.invalidScope }
        let scope = try MaktabahHanlinConnectionScope(namespace: namespace)
        let url = try location(scope)
        let store = HanlinCompactAgentConfigStore(customURL: url)
        let previous = try store.load()?.credentialReference
        _ = try OtzariaHanlinModelConnectionPolicy.configuration(endpoint: configuration.endpoint.absoluteString,
            modelID: configuration.modelID, credential: configuration.apiKey)
        let reference = try credentials.stage(configuration.apiKey, kind: .model, previousStoredValue: previous)
        let saved = HanlinCompactAgentConfiguration(endpoint: configuration.endpoint, apiKey: "",
            credentialReference: reference, modelID: configuration.modelID, company: configuration.company,
            displayName: title, apiType: configuration.apiType,
            temperature: configuration.temperature, topP: configuration.topP,
            maxTokens: MaktabahHanlinRequestPolicy.maximumOutputTokens, supportsToolUse: false)
        try store.save(saved)
    }

    @MainActor static func disable(namespace: HanlinConversationNamespace) throws {
        let scope = try MaktabahHanlinConnectionScope(namespace: namespace)
        try disable(scope)
    }

    @MainActor static func disable(_ scope: MaktabahHanlinConnectionScope) throws {
        try HanlinCompactAgentConfigStore(customURL: location(scope)).clear()
        // The SDK intentionally retains immutable Keychain generations. Clearing
        // this config revokes future use; it does not claim credential deletion.
    }

    static func available(for backend: BackendID? = nil) throws -> [Saved] {
        try savedScopes(for: backend).map(load).sorted {
            $0.title == $1.title ? $0.id < $1.id : $0.title < $1.title
        }
    }

    /// Enumerates only the SDK-owned configuration locations. It does not
    /// project or persist original workspace membership.
    static func savedScopes(for backend: BackendID? = nil) throws -> [MaktabahHanlinConnectionScope] {
        let profile = try MaktabahHanlinConnectionScope.activeDataProfile()
        let testing = try MaktabahHanlinConnectionScope.currentWorkspaceTestingNamespace()
        let root = try rootURL(profile: profile, workspaceTestingNamespace: testing)
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        var result: [MaktabahHanlinConnectionScope] = []
        var visited = 0
        guard let enumerator = FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]) else { throw MaktabahHanlinFailure.unavailable }
        for case let url as URL in enumerator {
            visited += 1
            guard visited <= 1_024 else { throw MaktabahHanlinFailure.unavailable }
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { enumerator.skipDescendants(); continue }
            let parts = Array(url.pathComponents.dropFirst(root.pathComponents.count))
            if parts.count == 1, UUID(uuidString: parts[0]) == nil {
                // In particular, ordinary workspace enumeration never descends
                // into the original DEBUG workspace namespace's UITests folder.
                enumerator.skipDescendants()
                continue
            }
            guard url.lastPathComponent == "compact-agent-config.json" else { continue }
            guard parts.count == 4, let source = BackendID(rawValue: parts[2]),
                  backend == nil || backend == source else { continue }
            let namespace = try HanlinConversationNamespace(app: "otzaria", account: parts[0],
                workspace: parts[1], space: source.rawValue)
            let scope = try MaktabahHanlinConnectionScope(namespace: namespace)
            result.append(scope)
            guard result.count <= 64 else { throw MaktabahHanlinFailure.unavailable }
        }
        return result
    }

    private static func location(_ scope: MaktabahHanlinConnectionScope) throws -> URL {
        try scope.validate()
        return try rootURL(profile: (scope.dataProfile, scope.dataProfileVersion),
                           workspaceTestingNamespace: scope.workspaceTestingNamespace)
            .appendingPathComponent(scope.namespace.account, isDirectory: true)
            .appendingPathComponent(scope.namespace.workspace, isDirectory: true)
            .appendingPathComponent(scope.namespace.space, isDirectory: true)
            .appendingPathComponent("compact-agent-config.json")
    }

    private static func rootURL(profile: (id: String, version: Int), workspaceTestingNamespace: String?) throws -> URL {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
            throw MaktabahHanlinFailure.unavailable
        }
        let root = group.appendingPathComponent("ChavrusaText/HanlinBackground/v1", isDirectory: true)
            .appendingPathComponent(profile.id, isDirectory: true)
            .appendingPathComponent(String(profile.version), isDirectory: true)
        if let workspaceTestingNamespace {
            return root.appendingPathComponent("UITests", isDirectory: true)
                .appendingPathComponent(workspaceTestingNamespace, isDirectory: true)
        }
        return root
    }
}
#endif
