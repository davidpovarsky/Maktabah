#if os(iOS)
import AI_Hanlin
import Foundation
import SharedSettingsKit

/// The accounts all iTorah apps share, as Navon's screens expect them. The key is read from
/// the shared Keychain at each request; everything else comes from the shared App Group.
/// This only translates: which account is used is decided by the person and the SDK.
struct MaayanotNavonSharedAccounts: HanlinExternalCredentialSource {
    private let store: SharedAccountStore
    private let registry: ProviderRegistry
    private let appID: String

    init(store: SharedAccountStore = .shared, appID: String) {
        self.store = store
        self.appID = appID
        registry = ProviderRegistry(preferences: store.preferences)
    }

    // MARK: Provider identifiers

    /// The providers both sides know. The right side is `company` in the SDK's `getKeyList()`;
    /// `MaayanotNavonSharedAccountsTests` checks each one against the SDK's own list.
    static let builtInProviders: [(shared: ProviderIdentifier, sdk: String)] = [
        (.openAI, "OPENAI"), (.gemini, "GOOGLE"), (.anthropic, "ANTHROPIC"), (.deepSeek, "DEEPSEEK"),
        (.zhipuAI, "ZHIPUAI"), (.qwen, "QWEN"), (.siliconCloud, "SILICONCLOUD")
    ]

    /// For the SDK's other providers, such as OpenRouter. The shared store has no name for
    /// them, so they are kept as shared custom providers: every app can then list them.
    /// The SDK's identifier is kept as it is, and here the account returns to its own row.
    private static let sdkPrefix = "ai.custom.sdk."

    static func sdkProvider(_ id: ProviderIdentifier) -> String {
        if let known = builtInProviders.first(where: { $0.shared == id }) { return known.sdk }
        guard id.rawValue.hasPrefix(sdkPrefix) else { return id.rawValue }
        return String(id.rawValue.dropFirst(sdkPrefix.count))
    }

    static func sharedProvider(_ sdk: String) -> ProviderIdentifier {
        if let known = builtInProviders.first(where: { $0.sdk == sdk }) { return known.shared }
        // A provider that came from the shared store already carries its shared identifier.
        return ProviderIdentifier(rawValue: sdk.hasPrefix("ai.") ? sdk : sdkPrefix + sdk)
    }

    private static func sdkAPI(_ api: ProviderAPI?) -> HanlinApplicationProviderAPI? {
        switch api {
        case nil, .openAIChat?: .openAI
        case .openAIResponses?: .openAIResponses
        case .gemini?: .gemini
        case .anthropic?: .anthropic
        default: nil
        }
    }

    private static func sharedAPI(_ api: HanlinApplicationProviderAPI) -> ProviderAPI {
        switch api {
        case .openAI: .openAIChat
        case .openAIResponses: .openAIResponses
        case .gemini: .gemini
        case .anthropic: .anthropic
        }
    }

    /// The SDK sends to the exact address, but the account app saves a base such as
    /// `https://example.com/v1`. Only a path that looks like a base is completed.
    static func requestAddress(_ endpoint: URL, api: HanlinApplicationProviderAPI) -> URL {
        let operation: String
        switch api {
        case .openAI: operation = "chat/completions"
        case .openAIResponses: operation = "responses"
        case .gemini, .anthropic: return endpoint
        }
        let last = endpoint.pathComponents.last { $0 != "/" }
        guard let last else { return endpoint.appendingPathComponent("v1/" + operation) }
        let isBase = ["openai", "api"].contains(last.lowercased())
            || last.range(of: "^v[0-9]+[a-z0-9]*$", options: .regularExpression) != nil
        return isBase ? endpoint.appendingPathComponent(operation) : endpoint
    }

    // MARK: Accounts

    func accounts() async throws -> [HanlinExternalAccount] {
        try reading {
            var providers = Self.builtInProviders.compactMap { registry.descriptor(for: $0.shared) }
            // The SDK has no row of its own for these two.
            providers += [ProviderIdentifier.groq, .ollama].compactMap { registry.descriptor(for: $0) }
            providers += try registry.customProviders()
            return try providers.flatMap(accounts(of:))
        }
    }

    private func accounts(of provider: ProviderDescriptor) throws -> [HanlinExternalAccount] {
        // A request format this version does not know cannot be guessed.
        guard let api = Self.sdkAPI(provider.api) else { return [] }
        let chosen = try store.chosenDefaultAccount(for: provider.id)
        return try store.accounts(for: provider.id).compactMap { account in
            // Without an approved server, or with a sign-in token that belongs to another
            // app's client, there is no key this app may send.
            guard !account.requiresEndpointConfirmation,
                  try store.record(for: account.reference)?.kind == .apiKey else { return nil }
            return HanlinExternalAccount(reference: account.reference.id, provider: Self.sdkProvider(provider.id),
                providerName: provider.displayName, displayName: account.displayName,
                endpoint: Self.requestAddress(account.endpoint, api: api), api: api,
                // Not `account.isDefault`, which falls back to the first account by itself.
                isDefault: account.reference == chosen,
                models: try store.modelList(for: account.reference)?.models.map {
                    HanlinExternalModel(id: $0.id, displayName: $0.displayName, isEnabled: $0.isEnabled)
                })
        }
    }

    func credential(for reference: String, endpoint: URL) throws -> String {
        try reading {
            guard let account = CredentialReference(id: reference),
                  let key = try store.credentials.credential(for: account, destination: endpoint) else {
                throw HanlinExternalCredentialError.accountNotFound
            }
            return key
        }
    }

    func changes() -> AsyncStream<Void> { store.preferences.changes() }

    // MARK: Adding

    var canAddAccounts: Bool { true }

    func addAccount(_ draft: HanlinExternalAccountDraft) async throws -> HanlinExternalAccount {
        try reading {
            // These are this device's own models and servers, not accounts.
            guard !["LOCAL", "LAN", "APPLE"].contains(draft.provider?.uppercased()) else {
                throw HanlinExternalCredentialError.endpointNotApproved
            }
            let id = draft.provider.map(Self.sharedProvider) ?? .customAI(identifier: UUID())
            let existing = try store.accounts(for: id)
            // The same key copied from two apps is one account, not two.
            if let same = try existing.first(where: { account in
                guard !account.requiresEndpointConfirmation, let record = try store.record(for: account.reference) else { return false }
                return record.kind == .apiKey && record.secret == draft.secret
                    && (try? EndpointSecurity.requireSameOrigin(draft.endpoint, approvedEndpoint: record.approvedEndpoint)) != nil
            }) { return try added(same.reference, to: id) }

            let name = Self.name(draft.displayName, besides: existing.map(\.displayName))
            let known = registry.descriptor(for: id)
            if known == nil {
                // Before the key: an account whose provider is not listed would be invisible.
                try registry.registerCustom(ProviderDescriptor(id: id, category: .ai, displayName: name,
                    description: draft.api == .openAI ? "OpenAI-compatible service" : "", symbolName: "server.rack",
                    defaultBaseURL: draft.endpoint, isCustomBaseURLAllowed: true, api: Self.sharedAPI(draft.api)))
            }
            // The other apps keep the short base address for the providers they know.
            var endpoint = draft.endpoint
            if let base = known?.defaultBaseURL,
               (try? EndpointSecurity.requireSameOrigin(endpoint, approvedEndpoint: base)) != nil { endpoint = base }
            let reference = CredentialReference(providerID: id, accountID: UUID().uuidString.lowercased())
            do {
                try store.save(CredentialRecord(reference: reference, secret: draft.secret, approvedEndpoint: endpoint),
                               displayName: name)
            } catch {
                if known == nil { try? registry.removeCustom(id) }
                throw error
            }
            return try added(reference, to: id)
        }
    }

    private func added(_ reference: CredentialReference, to id: ProviderIdentifier) throws -> HanlinExternalAccount {
        guard let provider = registry.descriptor(for: id),
              let account = try accounts(of: provider).first(where: { $0.reference == reference.id }) else {
            throw HanlinExternalCredentialError.accountNotFound
        }
        return account
    }

    /// The store takes 1 to 100 characters. A number tells accounts of one provider apart.
    private static func name(_ proposed: String, besides taken: [String]) -> String {
        let clean = proposed.components(separatedBy: .controlCharacters).joined()
        let base = String(clean.prefix(90)).trimmingCharacters(in: .whitespaces)
        guard taken.contains(base) else { return base }
        return (2...).lazy.map { "\(base) \($0)" }.first { !taken.contains($0) } ?? base
    }

    func addModels(_ models: [HanlinExternalModel], to reference: String) async throws {
        try reading {
            guard let account = CredentialReference(id: reference) else { throw HanlinExternalCredentialError.accountNotFound }
            // Not `saveModels`, which replaces the whole list.
            try store.addModels(models.map { SharedModel(id: $0.id, displayName: $0.displayName, isEnabled: $0.isEnabled) },
                                for: account)
        }
    }

    // MARK: Last model

    func lastUsedModel() async throws -> HanlinExternalModelSelection? {
        try reading {
            try store.lastUsedModel(appID: appID).map { .init(reference: $0.reference.id, modelID: $0.modelID) }
        }
    }

    func recordLastUsedModel(_ selection: HanlinExternalModelSelection) async throws {
        try reading {
            guard let account = CredentialReference(id: selection.reference) else {
                throw HanlinExternalCredentialError.accountNotFound
            }
            // The store accepts only a listed model, and the SDK's built-in models are not
            // listed until they are used. A model disabled in another app stays disabled.
            try store.addModels([SharedModel(id: selection.modelID)], for: account)
            try store.recordLastUsedModel(SharedModelSelection(reference: account, modelID: selection.modelID), appID: appID)
        }
    }

    // MARK: Errors

    private func reading<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch { throw Self.failure(error) }
    }

    /// Without this the SDK shows every failure as "unlock the device and try again".
    static func failure(_ error: Error) -> HanlinExternalCredentialError {
        if let error = error as? HanlinExternalCredentialError { return error }
        if let error = error as? KeychainError {
            return error == .unhandledStatus(errSecMissingEntitlement) ? .accessDenied : .unavailable
        }
        switch error as? SharedSettingsError {
        case .missingKeychainAccessGroup, .appGroupUnavailable, .unsupportedPlatform: return .accessDenied
        case .accountNotFound: return .accountNotFound
        case .unapprovedOrigin, .invalidEndpoint, .legacyCredentialRequiresMigration: return .endpointNotApproved
        case .expiredCredential, .invalidCredential: return .accountNotUsable
        default: return .unavailable
        }
    }
}
#endif
