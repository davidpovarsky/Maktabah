import XCTest
import HanlinHostContracts
import HanlinExternalBridge
@testable import Maktabah

private struct UnavailableNativeCredentials: HanlinBridgeCredentialProvider {
    func accessToken(for resource: URL) async throws -> String { throw HanlinHostError.denied }
    func revoke() async throws {}
}

final class OtzariaHanlinDeviceGrantTests: XCTestCase {
    private let bundle = "com.davidpovarsky.chavrusatext"

    func testOnlyOriginalNamespaceAndAuthorizedBuildMayRequestRegistration() throws {
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
                                                        workspace: UUID().uuidString, space: "library")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let request = try OtzariaHanlinDeviceGrant.target(context: context, bundleID: bundle, device: "device")
        XCTAssertEqual(request.service, "maayanot")
        XCTAssertEqual(request.namespace, namespace)
        XCTAssertEqual(request.sceneID, context.sceneID)
        XCTAssertEqual(request.generation, context.generation)
        XCTAssertThrowsError(try OtzariaHanlinDeviceGrant.target(context: context, bundleID: nil, device: "device"))
        XCTAssertThrowsError(try OtzariaHanlinDeviceGrant.target(context: context, bundleID: bundle + ".dev", device: "device"))
        let foreign = try HanlinConversationNamespace(app: "maayanot", account: namespace.account,
                                                       workspace: namespace.workspace, space: namespace.space)
        XCTAssertThrowsError(try OtzariaHanlinDeviceGrant.target(
            context: .init(namespace: foreign, sceneID: context.sceneID, generation: context.generation),
            bundleID: bundle, device: "device"))
    }

    func testAccountBindingCannotBeRetargetedToAnotherHostOrReconnect() throws {
        let scene = UUID(), generation = UUID()
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: "profile", workspace: "group", space: "library")
        let context = HanlinHostContext(namespace: namespace, sceneID: scene, generation: generation)
        let target = try OtzariaHanlinDeviceGrant.target(context: context, bundleID: bundle, device: "device")
        let origin = try XCTUnwrap(URL(string: "https://example.invalid"))
        let binding = try HanlinBridgeAccountBinding(issuer: origin.appendingPathComponent("oauth/hanlin"),
            subject: "subject", accountID: "account", tenantID: "tenant", hostGrant: target,
            identityVerifier: { _, _ in throw HanlinHostError.denied })
        func transport(_ requested: HanlinBridgeHostGrant) throws -> HanlinBridgeHTTPTransport {
            try OtzariaHanlinDeviceGrant.transport(target: requested, binding: binding, gatewayURL: origin,
                                                  credentials: UnavailableNativeCredentials())
        }
        _ = try transport(target)
        for fields in [["otzaria", "other", "group", "library"], ["otzaria", "profile", "other", "library"],
                       ["otzaria", "profile", "group", "other"]] {
            let next = try HanlinConversationNamespace(app: fields[0], account: fields[1], workspace: fields[2], space: fields[3])
            let nextContext = HanlinHostContext(namespace: next, sceneID: scene, generation: generation)
            let request = try OtzariaHanlinDeviceGrant.target(context: nextContext, bundleID: bundle, device: "device")
            XCTAssertThrowsError(try transport(request))
        }
        for wrong in [
            try HanlinBridgeHostGrant(service: "pinkha", appID: bundle, deviceID: "device", context: context),
            try HanlinBridgeHostGrant(service: "maayanot", appID: "other", deviceID: "device", context: context),
            try HanlinBridgeHostGrant(service: "maayanot", appID: bundle, deviceID: "other", context: context),
            try HanlinBridgeHostGrant(service: "maayanot", appID: bundle, deviceID: "device",
                context: .init(namespace: namespace, sceneID: scene, generation: UUID())),
            try HanlinBridgeHostGrant(service: "maayanot", appID: bundle, deviceID: "device",
                context: .init(namespace: namespace, sceneID: UUID(), generation: generation))
        ] { XCTAssertThrowsError(try transport(wrong)) }
    }
}
