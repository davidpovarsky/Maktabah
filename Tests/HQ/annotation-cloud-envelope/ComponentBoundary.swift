import Foundation
import OSLog
#if os(Linux)
import COpenSSL
#endif

// Explicit UNRELATED boundaries only. Complete original Annotation,
// AnnotationRepository, SQLiteDatabase, SyncPendingStore, envelope, identity,
// ledger and persistence files are compiled unchanged. No CloudKit operation,
// SDK account, native editor or UI is represented as executed by this fixture.
extension Logger {
    static let annotations = Logger(subsystem: "org.otzaria.cloud-envelope-controls", category: "annotations")
}
enum ReusableFunc { static func showAlert(title: String, message: String) {} }
#if !NOTES_SYNC_CONTROLS
extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        return stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
extension String { func convertToArabicDigits() -> String { self } }
struct TextLocator: Codable, Sendable, Equatable {
    enum Backend: String, Codable, Sendable { case otzaria, sefaria, fixture }
    let backend: Backend
    let workKey: String
}
struct LibraryDataManager: Sendable {
    struct Book: Sendable { let book: String }
    static let shared = Self()
    func getBook(_ ids: [Int]) -> [Book] { [] }
}
struct LegacyIdentityRegistry: Sendable {
    static let shared = Self()
    func locator(for id: Int) -> TextLocator? { nil }
    func title(for locator: TextLocator) -> String? { nil }
}
struct CrossBackendBookIdentityIndex: Sendable {
    static let shared = Self()
    func areEquivalent(_ a: TextLocator, _ b: TextLocator) -> Bool { a == b }
}
struct AnnotationManager: Sendable {}
#endif

#if os(Linux)
// Actual system OpenSSL SHA-256; not a digest double. Production Apple builds
// compile the unchanged CryptoKit implementation in TorahAnnotationEnvelope.
struct AnnotationExchangePlatformDigest: AnnotationExchangeDigesting {
    func sha256(_ data: Data) -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = data.withUnsafeBytes { raw in
            bytes.withUnsafeMutableBufferPointer { output in
                SHA256(raw.bindMemory(to: UInt8.self).baseAddress, data.count, output.baseAddress)
            }
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
#endif

#if os(Linux)
extension String { init(localized key: String, table: String? = nil) { self = key } }
#endif
enum MaayanotUserDataEnvironment {
    static func connectionLifetime(for url: URL) throws -> (any Sendable)? { nil }
}
