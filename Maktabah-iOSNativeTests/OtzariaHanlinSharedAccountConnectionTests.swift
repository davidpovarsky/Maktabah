import XCTest
import SharedSettingsKit
import ITorahSharedAccountAdapter
@testable import Maktabah

final class OtzariaHanlinSharedAccountConnectionTests: XCTestCase {
    @MainActor
    private func fixture() -> (OtzariaHanlinSharedAccountConnection, SharedAccountStore, UserDefaults) {
        let suite = "test.maktabah.shared-selection.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let preferences = SharedPreferencesStore(userDefaults: defaults)
        let credentials = SharedCredentialStore(backend: InMemoryCredentialBackend(), accessGroup: "test.shared")
        let accounts = SharedAccountStore(credentials: credentials, preferences: preferences)
        let connection = OtzariaHanlinSharedAccountConnection(
            adapter: ITorahSharedAccountAdapter(accounts: accounts),
            registry: ProviderRegistry(preferences: preferences), verifyAccess: {})
        return (connection, accounts, defaults)
    }

    private func record(_ id: String, endpoint: String = "https://api.openai.com/v1") -> CredentialRecord {
        CredentialRecord(reference: .init(providerID: .openAI, accountID: id), secret: "test-key-\(id)",
            approvedEndpoint: URL(string: endpoint)!)
    }

    @MainActor
    func testSharedModeNeverSelectsTheSettingsDefaultOrInvokesHostAutomatically() throws {
        let (connection, accounts, _) = fixture()
        try accounts.save(record("default"), displayName: "Default")
        connection.refresh()
        XCTAssertNil(connection.providerID)
        connection.selectProvider(.openAI)
        XCTAssertNil(connection.accountReference)
        var called = false
        XCTAssertFalse(connection.connect(modelID: "test-model") { _ in called = true })
        XCTAssertFalse(called)
        XCTAssertNotNil(connection.errorMessage)
    }

    @MainActor
    func testOnlyTheExplicitAccountEndpointModelAndKeyReachTheExistingHostCallback() throws {
        let (connection, accounts, _) = fixture()
        try accounts.save(record("default"), displayName: "Default")
        let selected = record("chosen", endpoint: "https://api.openai.com/v1/chat/completions")
        try accounts.save(selected, displayName: "Chosen")
        connection.refresh()
        connection.selectProvider(.openAI)
        connection.selectAccount(selected.reference)
        var invocations = 0
        XCTAssertTrue(connection.connect(modelID: " selected-model ") { result in
            invocations += 1
            XCTAssertEqual(result.reference, selected.reference)
            XCTAssertEqual(result.endpoint, selected.approvedEndpoint)
            XCTAssertEqual(result.modelID, "selected-model")
            result.withAPIKey { XCTAssertEqual($0, selected.secret) }
        })
        XCTAssertEqual(invocations, 1)
        XCTAssertEqual(try accounts.record(for: selected.reference), selected)
    }

    @MainActor
    func testChangingProviderAndRefreshingRequireAnotherExplicitAccountChoice() throws {
        let (connection, accounts, _) = fixture()
        let selected = record("chosen")
        try accounts.save(selected, displayName: "Chosen")
        connection.refresh()
        connection.selectProvider(.openAI)
        connection.selectAccount(selected.reference)
        connection.refresh()
        XCTAssertNil(connection.accountReference)
        connection.selectAccount(selected.reference)
        connection.selectProvider(.gemini)
        XCTAssertNil(connection.accountReference)
        XCTAssertFalse(connection.connect(modelID: "model") { _ in XCTFail("Must not reuse prior provider") })
    }

    @MainActor
    func testDeletedSelectedAccountNeverDispatchesOrFallsBackToDefault() throws {
        let (connection, accounts, _) = fixture()
        try accounts.save(record("default"), displayName: "Default")
        let selected = record("chosen")
        try accounts.save(selected, displayName: "Chosen")
        connection.refresh()
        connection.selectProvider(.openAI)
        connection.selectAccount(selected.reference)
        try accounts.delete(selected.reference)
        XCTAssertFalse(connection.connect(modelID: "model") { _ in XCTFail("Deleted account cannot connect") })
        XCTAssertNil(connection.accountReference)
        XCTAssertNotNil(connection.errorMessage)
    }

    @MainActor
    func testChangedApprovedOriginNeverDispatchesTheOldPickerSelection() throws {
        let (connection, accounts, _) = fixture()
        let selected = record("chosen")
        try accounts.save(selected, displayName: "Chosen")
        connection.refresh()
        connection.selectProvider(.openAI)
        connection.selectAccount(selected.reference)
        try accounts.save(record("chosen", endpoint: "https://new.example.invalid/v1"), displayName: "Chosen")
        XCTAssertFalse(connection.connect(modelID: "model") { _ in XCTFail("Changed origin cannot connect") })
        XCTAssertNotNil(connection.errorMessage)
    }

    @MainActor
    func testNativeGeminiEndpointIsNotSilentlyRewrittenForCompatibleTransport() throws {
        let (connection, accounts, _) = fixture()
        let native = CredentialRecord(reference: .init(providerID: .gemini, accountID: "native"),
            secret: "test-gemini-native", approvedEndpoint: URL(string: "https://generativelanguage.googleapis.com")!)
        let compatible = CredentialRecord(reference: .init(providerID: .gemini, accountID: "compatible"),
            secret: "test-gemini-compatible", approvedEndpoint: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai/")!)
        try accounts.save(native, displayName: "Native")
        try accounts.save(compatible, displayName: "Compatible")
        connection.refresh()
        connection.selectProvider(.gemini)
        connection.selectAccount(native.reference)
        XCTAssertNil(connection.accountReference)
        XCTAssertFalse(connection.connect(modelID: "gemini-test") { _ in XCTFail("No implicit endpoint rewrite") })
        connection.selectAccount(compatible.reference)
        XCTAssertTrue(connection.connect(modelID: "gemini-test") { result in
            XCTAssertEqual(result.endpoint, compatible.approvedEndpoint)
        })
        XCTAssertEqual(try accounts.record(for: native.reference), native)
    }

    @MainActor
    func testSameOriginEndpointChangeRequiresANewChoiceBeforeHostDispatch() throws {
        let (connection, accounts, _) = fixture()
        let reference = CredentialReference(providerID: .gemini, accountID: "chosen")
        var selected = CredentialRecord(reference: reference, secret: "test-gemini-compatible",
            approvedEndpoint: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai/")!)
        try accounts.save(selected, displayName: "Chosen")
        connection.refresh()
        connection.selectProvider(.gemini)
        connection.selectAccount(reference)
        selected.approvedEndpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta")!
        try accounts.save(selected, displayName: "Changed")
        XCTAssertFalse(connection.connect(modelID: "gemini-test") { _ in XCTFail("Stale compatible path cannot connect") })
        XCTAssertNil(connection.accountReference)
        XCTAssertNotNil(connection.errorMessage)
    }

    @MainActor
    func testLegacyUnboundAccountIsNotSelectedOrMigrated() throws {
        let (connection, accounts, _) = fixture()
        try accounts.credentials.setCredential("legacy-test-value", for: .openAI)
        connection.refresh()
        connection.selectProvider(.openAI)
        connection.selectAccount(.init(providerID: .openAI))
        XCTAssertNil(connection.accountReference)
        XCTAssertFalse(connection.connect(modelID: "model") { _ in XCTFail("No implicit legacy migration") })
        XCTAssertEqual(try accounts.credentials.credential(for: .openAI), "legacy-test-value")
    }
}
