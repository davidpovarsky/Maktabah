import XCTest
import HanlinHostContracts
@testable import Maktabah

final class OtzariaHanlinDeviceGrantTests: XCTestCase {
    private let bundle = "com.davidpovarsky.chavrusatext"
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testOnlyEnrolledAppDeviceAndLiveGenerationCanRegister() throws {
        let namespace = try HanlinConversationNamespace(app: "otzaria", account: UUID().uuidString,
                                                        workspace: UUID().uuidString, space: "library")
        let scene = UUID(), generation = UUID()
        let context = HanlinHostContext(namespace: namespace, sceneID: scene, generation: generation)
        func grant(_ service: String = "maayanot", app: String? = nil) -> OtzariaHanlinDeviceGrant {
            .init(service: service, appID: app ?? bundle, deviceID: "device", namespace: namespace,
                  sceneID: scene, generation: generation, expiresAt: now.addingTimeInterval(60))
        }
        try grant().validate(context: context, bundleID: bundle, device: "device", now: now)
        for wrong in [grant("notebook"), grant(app: "com.itorah.vreader")] {
            XCTAssertThrowsError(try wrong.validate(context: context, bundleID: bundle, device: "device", now: now))
        }
        XCTAssertThrowsError(try grant().validate(context: context, bundleID: nil, device: "device", now: now))
        XCTAssertThrowsError(try grant(app: bundle + ".dev").validate(
            context: context, bundleID: bundle + ".dev", device: "device", now: now))
        XCTAssertThrowsError(try grant().validate(context: context, bundleID: bundle, device: "Device", now: now))
        XCTAssertThrowsError(try grant().validate(context: context, bundleID: bundle, device: "device",
                                                  now: now.addingTimeInterval(60)))
        for next in [HanlinHostContext(namespace: namespace, sceneID: scene, generation: UUID()),
                     HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: generation)] {
            XCTAssertThrowsError(try grant().validate(context: next, bundleID: bundle, device: "device", now: now))
        }
    }

    func testNativeProfileGroupBackendAndApplicationAreIndependent() throws {
        let scene = UUID(), generation = UUID()
        let original = try HanlinConversationNamespace(app: "otzaria", account: "profile", workspace: "group", space: "library")
        let grant = OtzariaHanlinDeviceGrant(service: "maayanot", appID: bundle, deviceID: "device",
            namespace: original, sceneID: scene, generation: generation, expiresAt: now.addingTimeInterval(60))
        for fields in [["maayanot", "profile", "group", "library"], ["otzaria", "other", "group", "library"],
                       ["otzaria", "profile", "other", "library"], ["otzaria", "profile", "group", "other"]] {
            let next = try HanlinConversationNamespace(app: fields[0], account: fields[1], workspace: fields[2], space: fields[3])
            let context = HanlinHostContext(namespace: next, sceneID: scene, generation: generation)
            XCTAssertThrowsError(try grant.validate(context: context, bundleID: bundle, device: "device", now: now))
        }
    }
}
