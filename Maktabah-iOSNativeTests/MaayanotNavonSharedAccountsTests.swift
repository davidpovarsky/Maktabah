import AI_Hanlin
import SharedSettingsKit
import XCTest
@testable import Maktabah

/// The shared accounts as Navon sees them. Two stores over one folder and one key store
/// stand in for two apps; a real App Group needs two signed apps. Every key is made up.
@MainActor
final class MaayanotNavonSharedAccountsTests: XCTestCase {
    private var directory: URL!
    private var suite: String!
    private var defaults: UserDefaults!
    private var credentials: SharedCredentialStore!
    /// The account app, or any other iTorah app.
    private var other: SharedAccountStore!
    private var source: MaayanotNavonSharedAccounts!
    private var application: HanlinApplicationContext?
    private let key = "made-up-key-5512"
    private let base = URL(string: "https://api.openai.com/v1")!
    private let full = URL(string: "https://api.openai.com/v1/chat/completions")!

    override func setUp() async throws {
        suite = "navon-shared-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        credentials = SharedCredentialStore(backend: InMemoryCredentialBackend(), accessGroup: "TEST")
        other = makeStore()
        source = MaayanotNavonSharedAccounts(store: makeStore(), appID: "test.maayanot")
    }

    override func tearDown() async throws {
        application = nil
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> SharedAccountStore {
        SharedAccountStore(credentials: credentials,
            preferences: SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory))
    }

    @discardableResult
    private func save(_ provider: ProviderIdentifier = .openAI, _ account: String = "one", key: String? = nil,
                      endpoint: URL? = nil, name: String = "Study") throws -> CredentialReference {
        let reference = CredentialReference(providerID: provider, accountID: account)
        try other.save(CredentialRecord(reference: reference, secret: key ?? self.key, approvedEndpoint: endpoint ?? base),
                       displayName: name)
        return reference
    }

    /// The SDK keeps one chat context for the life of a process, so a test that needs these
    /// made-up accounts in it must run alone: select it with `-only-testing`.
    private func open() throws -> HanlinApplicationContext {
        do {
            let context = try HanlinApplicationContext(configuration: .init(appIdentifier: suite, storage: .inMemory,
                credentials: .init(service: suite), externalCredentials: source,
                runtime: .applicationSupport(appIdentifier: XCTUnwrap(Bundle.main.bundleIdentifier)), embeddedHost: true))
            application = context
            return context
        } catch HanlinApplicationError.incompatibleRuntimeContainer {
            throw XCTSkip("This process already has a chat context. Run this test alone.")
        }
    }

    // MARK: Providers

    func testEveryIdentifierIsOneOfTheSDKs() throws {
        let rows = Dictionary(uniqueKeysWithValues: try OtzariaHanlinApplicationCatalog.context().providers().map { ($0.configuration.identifier, $0.configuration) })
        let registry = ProviderRegistry(preferences: other.preferences)
        for (shared, sdk) in MaayanotNavonSharedAccounts.builtInProviders {
            let row = try XCTUnwrap(rows[sdk], sdk)
            // An account saved with the store's own address must fit the server the SDK calls.
            try EndpointSecurity.requireSameOrigin(XCTUnwrap(row.endpoint), approvedEndpoint: XCTUnwrap(registry.descriptor(for: shared)?.defaultBaseURL))
            XCTAssertEqual(MaayanotNavonSharedAccounts.sharedProvider(sdk), shared)
        }
        // If the SDK learns these two, they belong in the table.
        XCTAssertNil(rows["GROQ"]); XCTAssertNil(rows["OLLAMA"])
        for sdk in rows.keys {
            XCTAssertEqual(MaayanotNavonSharedAccounts.sdkProvider(MaayanotNavonSharedAccounts.sharedProvider(sdk)), sdk)
        }
    }

    func testOnlyABaseAddressIsCompleted() throws {
        for (address, api, expected) in [
            ("https://a.test/v1", HanlinApplicationProviderAPI.openAI, "https://a.test/v1/chat/completions"),
            ("https://a.test", .openAI, "https://a.test/v1/chat/completions"),
            ("https://a.test/v1beta/openai/", .openAI, "https://a.test/v1beta/openai/chat/completions"),
            ("https://a.test/v1/chat/completions", .openAI, "https://a.test/v1/chat/completions"),
            ("https://a.test/v1/text/chatcompletion_v2", .openAI, "https://a.test/v1/text/chatcompletion_v2"),
            ("https://a.test/v1", .openAIResponses, "https://a.test/v1/responses"),
            ("https://a.test/v1", .anthropic, "https://a.test/v1")] {
            XCTAssertEqual(MaayanotNavonSharedAccounts.requestAddress(try XCTUnwrap(URL(string: address)), api: api).absoluteString, expected)
        }
    }

    // MARK: From another app to Navon

    func testAnAccountOfAnotherAppIsUsedWithItsModelAndNeverCopied() async throws {
        let reference = try save()
        try other.saveModels([SharedModel(id: "made-up-model", displayName: "Made-up model")], for: reference)
        let application = try open()
        try await application.refreshExternalAccounts()
        let provider = try XCTUnwrap(application.providers().first { $0.configuration.identifier == "OPENAI" })
        XCTAssertTrue(provider.configuration.isEnabled)
        XCTAssertEqual(try application.providerCredential("OPENAI"), key)
        XCTAssertTrue(try application.models().contains { $0.displayName == "Made-up model" && $0.provider == "OPENAI" })
        XCTAssertThrowsError(try source.credential(for: reference.id, endpoint: XCTUnwrap(URL(string: "https://other.test/v1")))) {
            XCTAssertEqual($0 as? HanlinExternalCredentialError, .endpointNotApproved)
        }
        try other.delete(reference)
        XCTAssertThrowsError(try application.providerCredential("OPENAI"), "A removed account must not leave a key behind")
    }

    func testACustomProviderOfAnotherAppAppearsWithItsAPI() async throws {
        let id = ProviderIdentifier.customAI(identifier: UUID())
        try ProviderRegistry(preferences: other.preferences).registerCustom(ProviderDescriptor(id: id, category: .ai,
            displayName: "Our server", description: "", symbolName: "server.rack",
            defaultBaseURL: URL(string: "https://ours.test/v1"), api: .openAIResponses))
        try save(id, endpoint: URL(string: "https://ours.test/v1"))
        let account = try await source.accounts().first
        XCTAssertEqual(account?.provider, id.rawValue)
        XCTAssertEqual(account?.providerName, "Our server")
        XCTAssertEqual(account?.endpoint?.absoluteString, "https://ours.test/v1/responses")
        XCTAssertEqual(account?.api, .openAIResponses)
    }

    func testAccountsThatThisAppCannotUseAreNotOffered() async throws {
        try other.save(CredentialRecord(reference: .init(providerID: .openAI, accountID: "login"), secret: key, kind: .oauthTokens,
            clientIdentifier: "another-app", approvedEndpoint: base), displayName: "Login")
        try credentials.setCredential(key, for: .anthropic) // An old key without an approved server.
        let accounts = try await source.accounts()
        XCTAssertEqual(accounts, [])
    }

    func testTwoAccountsWithoutAChoiceAreNotChosenForThePerson() async throws {
        let first = try save(.openAI, "a", name: "A")
        try save(.openAI, "b", key: "made-up-b", name: "B"); try save(.openAI, "c", key: "made-up-c", name: "C")
        try other.delete(first)
        let accounts = try await source.accounts()
        XCTAssertEqual(accounts.map(\.isDefault), [false, false])
        let application = try open()
        try await application.refreshExternalAccounts()
        XCTAssertEqual(try application.providers().first { $0.configuration.identifier == "OPENAI" }?.configuration.isEnabled, false)
    }

    func testAChangeInAnotherAppIsSignalled() async throws {
        let changed = expectation(description: "signal")
        let changes = source.changes()
        let listening = Task { for await _ in changes { changed.fulfill(); return } }
        try save()
        await fulfillment(of: [changed], timeout: 5)
        listening.cancel()
    }

    // MARK: From Navon to the other apps

    func testAnAccountAddedInNavonAppearsInTheOtherApps() async throws {
        let draft = HanlinExternalAccountDraft(provider: "OPENAI", displayName: "OpenAI", endpoint: full, api: .openAI, secret: key)
        let added = try await source.addAccount(draft)
        XCTAssertEqual(added.provider, "OPENAI")
        XCTAssertEqual(added.endpoint, full)
        let seen = try XCTUnwrap(other.accounts(for: .openAI).first)
        XCTAssertEqual(seen.endpoint, base, "The other apps expect the short address")
        XCTAssertEqual(try other.record(for: seen.reference)?.secret, key)

        let again = try await source.addAccount(draft)
        XCTAssertEqual(again.reference, added.reference, "The same key is the same account")
        let second = try await source.addAccount(.init(provider: "OPENAI", displayName: "OpenAI", endpoint: full, api: .openAI, secret: "made-up-2"))
        XCTAssertEqual(second.displayName, "OpenAI 2")
        XCTAssertEqual(try other.accounts(for: .openAI).count, 2)
    }

    func testOtherProvidersBecomeSharedCustomProviders() async throws {
        let router = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
        let added = try await source.addAccount(.init(provider: "OPENROUTER", displayName: "OpenRouter", endpoint: router, api: .openAI, secret: key))
        XCTAssertEqual(added.provider, "OPENROUTER", "Here it returns to the SDK's own row")
        let own = URL(string: "https://mine.test/v1/chat/completions")!
        let custom = try await source.addAccount(.init(provider: nil, displayName: "Mine", endpoint: own, api: .openAI, secret: key))
        let providers = try ProviderRegistry(preferences: other.preferences).customProviders()
        XCTAssertEqual(Set(providers.map(\.displayName)), ["OpenRouter", "Mine"])
        for provider in providers { XCTAssertEqual(try other.accounts(for: provider.id).count, 1) }
        let all = try await source.accounts()
        XCTAssertEqual(Set(all), [added, custom])
    }

    func testAFailedAddLeavesNoEmptyProvider() async throws {
        let source = try XCTUnwrap(source), key = key
        let local = try XCTUnwrap(URL(string: "https://mine.test/v1/chat/completions"))
        await XCTAssertThrowsErrorAsync(try await source.addAccount(.init(provider: nil, displayName: "Mine", endpoint: local, api: .openAI, secret: "  ")))
        await XCTAssertThrowsErrorAsync(try await source.addAccount(.init(provider: "LAN", displayName: "LAN", endpoint: local, api: .openAI, secret: key)))
        XCTAssertEqual(try ProviderRegistry(preferences: other.preferences).customProviders(), [])
    }

    // MARK: Models

    func testAddingAModelKeepsTheOtherAppsModels() async throws {
        let reference = try save()
        try other.saveModels([SharedModel(id: "one"), SharedModel(id: "two")], for: reference)
        try other.setModelEnabled(false, modelID: "two", for: reference)
        try await source.addModels([.init(id: "two"), .init(id: "three")], to: reference.id)
        XCTAssertEqual(try other.modelList(for: reference)?.models,
                       [SharedModel(id: "one"), SharedModel(id: "two", isEnabled: false), SharedModel(id: "three")])
    }

    func testTheLastModelIsSharedAlsoWhenItWasNotListed() async throws {
        let source = try XCTUnwrap(source)
        let reference = try save()
        let none = try await source.lastUsedModel()
        XCTAssertNil(none)
        try await source.recordLastUsedModel(.init(reference: reference.id, modelID: "built-in"))
        XCTAssertEqual(try other.lastUsedModel(appID: "test.other")?.modelID, "built-in")
        try other.setModelEnabled(false, modelID: "built-in", for: reference)
        await XCTAssertThrowsErrorAsync(try await source.recordLastUsedModel(.init(reference: reference.id, modelID: "built-in")))
        XCTAssertEqual(try other.modelList(for: reference)?.models.first?.isEnabled, false)
    }

    // MARK: A store that cannot be read

    func testAMissingGroupIsSaidAndHidesNothing() async throws {
        let missing = SharedAccountStore(credentials: credentials, preferences: SharedPreferencesStore(appGroupName: "group.invalid.maayanot.test"))
        try XCTSkipIf(missing.preferences.isAppGroupAccessible, "This simulator gives out any group")
        source = MaayanotNavonSharedAccounts(store: missing, appID: "test.maayanot")
        let application = try open()
        do { try await application.refreshExternalAccounts(); XCTFail("It must fail") } catch {}
        XCTAssertEqual(application.sharedAccounts, [])
        XCTAssertFalse(try XCTUnwrap(application.sharedAccountsFailure).isEmpty)
        XCTAssertFalse(try application.providers().isEmpty)
    }

    func testFailuresKeepTheirMeaningAndNeverAKey() {
        typealias Shared = MaayanotNavonSharedAccounts
        XCTAssertEqual(Shared.failure(KeychainError.unhandledStatus(errSecMissingEntitlement)), .accessDenied)
        XCTAssertEqual(Shared.failure(KeychainError.unhandledStatus(errSecInteractionNotAllowed)), .unavailable)
        XCTAssertEqual(Shared.failure(SharedSettingsError.missingKeychainAccessGroup), .accessDenied)
        XCTAssertEqual(Shared.failure(SharedSettingsError.expiredCredential), .accountNotUsable)
        XCTAssertEqual(Shared.failure(SharedSettingsError.legacyCredentialRequiresMigration), .endpointNotApproved)
        XCTAssertEqual(Shared.failure(CocoaError(.fileNoSuchFile)), .unavailable)
    }

    func testNoKeyReachesTheSharedFolder() async throws {
        _ = try await source.addAccount(.init(provider: nil, displayName: "Mine", endpoint: XCTUnwrap(URL(string: "https://mine.test/v1")), api: .openAI, secret: key))
        let files = try FileManager.default.subpathsOfDirectory(atPath: directory.path)
        XCTAssertFalse(files.isEmpty)
        for name in files {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { continue }
            for hidden in [Data(key.utf8), Data(Data(key.utf8).base64EncodedString().utf8)] { XCTAssertNil(data.range(of: hidden), name) }
        }
    }
}

private func XCTAssertThrowsErrorAsync<T>(_ body: @autoclosure @Sendable () async throws -> T, line: UInt = #line) async {
    do { _ = try await body(); XCTFail("It must fail", line: line) } catch {}
}
