import Foundation
import CryptoKit
import XCTest

/// SwiftPM owns this test resource, so package tests never depend on checkout layout.
/// The Node parity test compares these exact bytes with the canonical Meetings fixture.
enum StudyFixtureResources {
    static let canonicalSHA256 = "d88f5dbe7352137ad53f98828b098c00d8bbb98d99d3d9e4d24403bff86edde7"
    static func vectors() throws -> [[String: Any]] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "vectors", withExtension: "json"),
                                "SwiftPM contract fixture resource is missing")
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        _ = try XCTUnwrap(digest == canonicalSHA256 ? true : nil,
                         "Bundled contract fixture changed without canonical SHA parity")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(object["vectors"] as? [[String: Any]])
    }
}
