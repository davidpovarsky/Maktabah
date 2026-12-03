import Foundation
import XCTest
import HanlinHostContracts
import HanlinPlatformContracts
@testable import OtzariaHanlinConsumerStore

@MainActor
final class OtzariaHanlinCatalogHostBindingTests: XCTestCase {
    @MainActor private final class Authority {
        var current = true
        var calls = 0
        weak var revokeDuringValidation: OtzariaHanlinCatalogHostBinding?

        func validate() throws {
            calls += 1
            guard current else { throw HanlinHostError.staleContext }
            revokeDuringValidation?.revoke()
        }
    }

    private func identity(conversationID: UUID = UUID(),
                          namespace: HanlinConversationNamespace? = nil) throws -> HanlinHostSession {
        let namespace = try namespace ?? HanlinConversationNamespace(
            app: "otzaria", account: "explicit-native-test-account",
            workspace: "explicit-native-test-workspace", space: "otzaria")
        return .init(conversationID: conversationID,
            context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }

    func testPreparationRechecksTheActualCurrentHostCallback() throws {
        let original = try identity()
        let authority = Authority()
        let binding = OtzariaHanlinCatalogHostBinding(origin: original) { try authority.validate() }
        XCTAssertNoThrow(try binding.requireCurrent())
        authority.current = false
        XCTAssertThrowsError(try binding.requireCurrent())
        XCTAssertEqual(authority.calls, 2)
    }

    func testDirectActivationUsesTheSameSessionAndIsSingleUse() throws {
        let original = try identity()
        let authority = Authority()
        let binding = OtzariaHanlinCatalogHostBinding(origin: original) {}
        try binding.activate(identity: original) { try authority.validate() }
        XCTAssertNoThrow(try binding.requireCurrent())
        XCTAssertThrowsError(try binding.activate(identity: original) {})
        authority.current = false
        XCTAssertThrowsError(try binding.requireCurrent())
    }

    func testOriginalHandoffDeniesWorkUntilTheSameConversationHasANewSession() throws {
        let original = try identity()
        let oldAuthority = Authority()
        let successorAuthority = Authority()
        let binding = OtzariaHanlinCatalogHostBinding(origin: original) { try oldAuthority.validate() }
        try binding.suspendForOriginalHandoff()
        oldAuthority.current = false
        XCTAssertThrowsError(try binding.requireCurrent())
        XCTAssertThrowsError(try binding.activate(identity: original) {})
        let successor = try identity(conversationID: original.conversationID,
                                     namespace: original.context.namespace)
        try binding.activate(identity: successor) { try successorAuthority.validate() }
        XCTAssertNoThrow(try binding.requireCurrent())
        successorAuthority.current = false
        XCTAssertThrowsError(try binding.requireCurrent())
    }

    func testOriginalHandoffRejectsForeignConversationAndNamespace() throws {
        let original = try identity()
        let binding = OtzariaHanlinCatalogHostBinding(origin: original) {}
        try binding.suspendForOriginalHandoff()
        let foreignConversation = try identity(namespace: original.context.namespace)
        let foreignNamespace = try HanlinConversationNamespace(app: "otzaria", account: "another-test-account",
            workspace: original.context.namespace.workspace, space: original.context.namespace.space)
        let foreignAccount = try identity(conversationID: original.conversationID, namespace: foreignNamespace)
        XCTAssertThrowsError(try binding.activate(identity: foreignConversation) {})
        XCTAssertThrowsError(try binding.activate(identity: foreignAccount) {})
        XCTAssertThrowsError(try binding.requireCurrent())
    }

    func testNativeValidationCannotSynchronouslyRevokeAndThenAuthorizeWork() throws {
        let original = try identity()
        let authority = Authority()
        let binding = OtzariaHanlinCatalogHostBinding(origin: original) { try authority.validate() }
        authority.revokeDuringValidation = binding
        XCTAssertThrowsError(try binding.requireCurrent())
        XCTAssertThrowsError(try binding.activate(identity: original) {})

        let activationAuthority = Authority()
        let fresh = OtzariaHanlinCatalogHostBinding(origin: original) {}
        activationAuthority.revokeDuringValidation = fresh
        XCTAssertThrowsError(try fresh.activate(identity: original) { try activationAuthority.validate() })
        XCTAssertThrowsError(try fresh.requireCurrent())
    }

    func testCancellationNeverReachesTheHostAndRevocationCannotResume() async throws {
        let original = try identity()
        let authority = Authority()
        let binding = OtzariaHanlinCatalogHostBinding(origin: original) { try authority.validate() }
        let pending = Task { @MainActor in try binding.requireCurrent() }
        pending.cancel()
        do {
            try await pending.value
            XCTFail("A cancelled model preparation reached the host")
        } catch is CancellationError {
            XCTAssertEqual(authority.calls, 0)
        }
        binding.revoke()
        XCTAssertThrowsError(try binding.requireCurrent())
        XCTAssertThrowsError(try binding.activate(identity: original) {})
    }
}
