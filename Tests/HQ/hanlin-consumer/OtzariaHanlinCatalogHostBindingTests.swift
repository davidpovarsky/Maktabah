import Foundation
import XCTest
import HanlinHostContracts
import HanlinPlatformContracts
@testable import OtzariaHanlinConsumerStore

@MainActor
final class OtzariaHanlinCatalogHostBindingTests: XCTestCase {
    private actor OriginalToolAuthority: HanlinHostNavigationTransitionSource, HanlinHostCapabilitySource {
        nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 2)
        let identity: HanlinHostSession
        private var current = true
        private(set) var contextCalls = 0
        private(set) var toolPreparationCalls = 0

        init(identity: HanlinHostSession) { self.identity = identity }
        func revoke() { current = false }
        func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
            contextCalls += 1
            guard current, session == identity else { throw HanlinHostError.staleContext }
            return identity.context
        }
        func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
            toolPreparationCalls += 1
            throw HanlinHostError.denied
        }
        func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
            toolPreparationCalls += 1
            throw HanlinHostError.denied
        }
        func execute(_ invocation: HanlinHostInvocation,
                     progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
            throw HanlinHostError.denied
        }
        func cancel(_ invocation: HanlinToolInvocationID) async {}
        func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
            throw HanlinHostError.denied
        }
        func openWithContextTransition(_ destination: HanlinHostDestination,
                                       session: HanlinHostSession) async throws -> HanlinHostNavigationReceipt {
            throw HanlinHostError.denied
        }
    }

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

    func testTextOnlyProjectionExposesNoToolsOrSkillInstructionsWithoutPreparingThem() async throws {
        let original = try identity()
        let authority = OriginalToolAuthority(identity: original)
        let projection = OtzariaHanlinTextOnlyHost(identity: original, original: authority)
        let context = try await projection.context(for: original)
        XCTAssertEqual(context, original.context)
        let catalog = try await projection.catalog(for: original.context)
        try catalog.validate()
        XCTAssertEqual(catalog.context, original.context)
        XCTAssertTrue(catalog.tools.isEmpty)
        let step = try await projection.prepareStep(0, session: original)
        XCTAssertTrue(step.activeAliases.isEmpty)
        XCTAssertTrue(step.skillIDs.isEmpty)
        XCTAssertTrue(step.instructions.isEmpty)
        let preparationCalls = await authority.toolPreparationCalls
        XCTAssertEqual(preparationCalls, 0)
        let contextCalls = await authority.contextCalls
        XCTAssertGreaterThan(contextCalls, 0)
    }

    func testTextOnlyProjectionRejectsForeignIdentityAndOriginalOwnerRevocation() async throws {
        let original = try identity()
        let foreign = try identity(namespace: original.context.namespace)
        let authority = OriginalToolAuthority(identity: original)
        let projection = OtzariaHanlinTextOnlyHost(identity: original, original: authority)
        do {
            _ = try await projection.context(for: foreign)
            XCTFail("A foreign conversation reached the original owner")
        } catch HanlinHostError.staleContext {}
        do {
            _ = try await projection.catalog(for: foreign.context)
            XCTFail("A foreign scene received a model catalog")
        } catch HanlinHostError.staleContext {}
        let foreignCalls = await authority.contextCalls
        XCTAssertEqual(foreignCalls, 0)
        await authority.revoke()
        do {
            _ = try await projection.catalog(for: original.context)
            XCTFail("A revoked original owner authorized the projection")
        } catch HanlinHostError.staleContext {}
        do {
            _ = try await projection.prepareStep(0, session: original)
            XCTFail("A revoked original owner authorized a model step")
        } catch HanlinHostError.staleContext {}
    }

    func testTextOnlyProjectionCancellationCannotReachTheOriginalOwner() async throws {
        let original = try identity()
        let authority = OriginalToolAuthority(identity: original)
        let projection = OtzariaHanlinTextOnlyHost(identity: original, original: authority)
        let pending = Task { @MainActor in try await projection.prepareStep(0, session: original) }
        pending.cancel()
        do {
            _ = try await pending.value
            XCTFail("A cancelled projection reached the original owner")
        } catch is CancellationError {}
        let calls = await authority.contextCalls
        XCTAssertEqual(calls, 0)
    }
}
