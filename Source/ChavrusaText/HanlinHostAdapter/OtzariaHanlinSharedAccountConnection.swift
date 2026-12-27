#if os(iOS)
import Foundation
import Observation
import SwiftUI
import SharedSettingsKit
import ITorahSharedAccountAdapter

/// Metadata-only state for the original connection form. Secrets are resolved
/// only inside its explicit Connect action and passed to the original session.
@MainActor
@Observable
final class OtzariaHanlinSharedAccountConnection {
    private(set) var providers: [ProviderDescriptor] = []
    private(set) var accounts: [CredentialAccount] = []
    private(set) var providerID: ProviderIdentifier?
    private(set) var accountReference: CredentialReference?
    private(set) var errorMessage: String?

    private let adapter: ITorahSharedAccountAdapter
    private let registry: ProviderRegistry
    private let verifyAccess: () throws -> Void

    init(adapter: ITorahSharedAccountAdapter = .init(),
         registry: ProviderRegistry = .shared,
         verifyAccess: @escaping () throws -> Void = {
             let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
             _ = try SharedAppClient(app: .chavrusaText).connect(version: version)
         }) {
        self.adapter = adapter
        self.registry = registry
        self.verifyAccess = verifyAccess
    }

    var selectedAccount: CredentialAccount? {
        accounts.first { $0.reference == accountReference && $0.providerID == providerID }
    }

    /// The current host configuration is OpenAI-compatible. Native Anthropic and
    /// Gemini endpoints must not be silently reinterpreted as that protocol.
    static func supports(_ account: CredentialAccount) -> Bool {
        if account.requiresEndpointConfirmation { return false }
        if account.providerID == .openAI || account.providerID.rawValue.hasPrefix("ai.custom.") { return true }
        guard account.providerID == .gemini,
              account.endpoint.host?.lowercased() == "generativelanguage.googleapis.com" else { return false }
        let path = account.endpoint.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path == "v1beta/openai" || path == "v1beta/openai/chat/completions"
    }

    /// Explicit refresh invalidates the previous account choice. The SDK probe
    /// records real local capability access; it never copies a user's credential.
    func refresh() {
        accountReference = nil
        accounts = []
        errorMessage = nil
        do {
            try verifyAccess()
            providers = registry.providers(in: .ai).filter {
                $0.id == .openAI || $0.id == .gemini || $0.id.rawValue.hasPrefix("ai.custom.")
            }
            guard registry.lastPersistenceFailure == nil else { throw SharedSettingsError.persistenceFailure }
            if let providerID {
                guard providers.contains(where: { $0.id == providerID }) else {
                    self.providerID = nil
                    throw SharedSettingsError.invalidIdentifier
                }
                accounts = try adapter.availableAccounts(for: providerID)
            }
        } catch {
            providers = []
            providerID = nil
            show(error)
        }
    }

    func selectProvider(_ id: ProviderIdentifier?) {
        accountReference = nil
        accounts = []
        providerID = id
        errorMessage = nil
        guard let id else { return }
        guard providers.contains(where: { $0.id == id }) else {
            providerID = nil
            show(SharedSettingsError.invalidIdentifier)
            return
        }
        do { accounts = try adapter.availableAccounts(for: id) }
        catch { show(error) }
    }

    func selectAccount(_ reference: CredentialReference?) {
        errorMessage = nil
        accountReference = nil
        guard let reference else { return }
        guard let account = accounts.first(where: { $0.reference == reference }),
              account.providerID == providerID, Self.supports(account) else {
            errorMessage = Self.text("Choose an account with an approved OpenAI-compatible service address.")
            return
        }
        accountReference = reference
    }

    /// True means the original host callback was invoked, not that the remote
    /// connection succeeded. Its owner/session keeps reporting that outcome.
    @discardableResult
    func connect(modelID: String, perform: (SharedAPIKeyConnection) -> Void) -> Bool {
        errorMessage = nil
        do {
            guard let providerID, providers.contains(where: { $0.id == providerID }),
                  let account = selectedAccount, Self.supports(account) else {
                throw SharedAccountAdapterError.selectionRequired
            }
            // Core authorizes the origin. The host also keeps the exact API path
            // and protocol the person reviewed in this form. A changed endpoint
            // requires a new choice, even if its host/port stayed the same.
            let currentAccounts = try adapter.availableAccounts(for: providerID)
            accounts = currentAccounts
            guard let current = currentAccounts.first(where: { $0.reference == account.reference }) else {
                accountReference = nil
                throw SharedAccountAdapterError.accountNotFound
            }
            guard current.endpoint == account.endpoint, Self.supports(current) else {
                accountReference = nil
                throw SharedSettingsError.unapprovedOrigin
            }
            let selection = try SharedAccountSelection(reference: current.reference,
                approvedEndpoint: current.endpoint, modelID: modelID)
            let connection = try adapter.resolveAPIKey(selection, expectedProvider: providerID)
            perform(connection)
            return true
        } catch {
            show(error)
            return false
        }
    }

    private func show(_ error: Error) {
        // Fixed localizable messages only; never expose the provider response,
        // endpoint parser details, Keychain payload, or arbitrary error object.
        if let adapterError = error as? SharedAccountAdapterError, adapterError == .selectionRequired {
            errorMessage = Self.text("Choose a shared provider and account before connecting.")
        } else if let adapterError = error as? SharedAccountAdapterError, adapterError == .invalidModel {
            errorMessage = Self.text("Enter a valid model before connecting.")
        } else if let adapterError = error as? SharedAccountAdapterError, adapterError == .accountNotFound {
            errorMessage = Self.text("This shared account is no longer available. Refresh and choose an account.")
        } else if let storageError = error as? SharedSettingsError {
            switch storageError {
            case .unapprovedOrigin, .legacyCredentialRequiresMigration:
                errorMessage = Self.text("The account's service address changed or needs approval in iTorah Settings.")
            case .expiredCredential:
                errorMessage = Self.text("This shared credential has expired. Update it in iTorah Settings.")
            case .invalidOAuthClient, .insufficientScope, .invalidCredential:
                errorMessage = Self.text("This connection requires an API key for the selected service.")
            default:
                errorMessage = Self.text("Shared account storage is unavailable. Check access in iTorah Settings and try again.")
            }
        } else {
            errorMessage = Self.text("Shared account storage is unavailable. Check access in iTorah Settings and try again.")
        }
    }

    static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "ITorahSharedAccounts")
    }
}

/// Uses the original form's native rows. No alternate connection screen,
/// provider engine, persistent key field, or document-permission controller.
@MainActor
struct OtzariaHanlinSharedAccountFields: View {
    let connection: OtzariaHanlinSharedAccountConnection
    let selectionChanged: () -> Void

    var body: some View {
        Picker(OtzariaHanlinSharedAccountConnection.text("Shared provider"), icon: .provider, selection: Binding(
            get: { connection.providerID },
            set: { connection.selectProvider($0); selectionChanged() }
        )) {
            Text(OtzariaHanlinSharedAccountConnection.text("Choose a provider")).tag(ProviderIdentifier?.none)
            ForEach(connection.providers) { provider in
                Text(provider.displayName).tag(Optional(provider.id))
            }
        }
        .accessibilityIdentifier("otzaria-hanlin-shared-provider")
        Picker(OtzariaHanlinSharedAccountConnection.text("Shared account"), icon: .sharedAccount, selection: Binding(
            get: { connection.accountReference },
            set: { connection.selectAccount($0); selectionChanged() }
        )) {
            Text(OtzariaHanlinSharedAccountConnection.text("Choose an account")).tag(CredentialReference?.none)
            ForEach(connection.accounts) { account in
                Text(account.displayName).tag(Optional(account.reference))
                    .disabled(!OtzariaHanlinSharedAccountConnection.supports(account))
            }
        }
        .disabled(connection.providerID == nil)
        .accessibilityIdentifier("otzaria-hanlin-shared-account")
        if let account = connection.selectedAccount {
            LabeledContent {
                Text(account.endpoint.absoluteString)
            } label: {
                Label(OtzariaHanlinSharedAccountConnection.text("Approved service address"), icon: .serviceAddress)
            }
                .accessibilityIdentifier("otzaria-hanlin-shared-address")
        }
        Text(OtzariaHanlinSharedAccountConnection.text("Choose an OpenAI-compatible account. Gemini requires its approved /v1beta/openai address. Other login types stay in their original apps."))
            .font(.footnote).foregroundStyle(.secondary)
        if connection.accounts.contains(where: \.requiresEndpointConfirmation) {
            Text(OtzariaHanlinSharedAccountConnection.text("Some accounts need service-address approval in iTorah Settings before they can be used."))
                .font(.footnote).foregroundStyle(.secondary)
        }
        if connection.providerID != nil && connection.accounts.isEmpty && connection.errorMessage == nil {
            Text(OtzariaHanlinSharedAccountConnection.text("No shared accounts are available for this provider. Add one in iTorah Settings, then refresh."))
                .font(.footnote)
        }
        Button(OtzariaHanlinSharedAccountConnection.text("Refresh shared accounts"), icon: .refresh) {
            connection.refresh()
            selectionChanged()
        }
        .accessibilityIdentifier("otzaria-hanlin-refresh-shared-accounts")
        if let error = connection.errorMessage {
            Text(error).foregroundStyle(.red)
                .accessibilityIdentifier("otzaria-hanlin-shared-account-error")
        }
    }
}
#endif
