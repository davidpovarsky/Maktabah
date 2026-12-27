import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

package struct PDFDigest {
    private var hash = SHA256()

    package init() {}

    package mutating func update(_ data: Data) {
        hash.update(data: data)
    }

    package mutating func finalize() -> String {
        hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    package static func hex(_ data: Data) -> String {
        var digest = Self()
        digest.update(data)
        return digest.finalize()
    }
}
