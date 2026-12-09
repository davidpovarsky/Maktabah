import Foundation

public struct StudyAnchor: Codable, Equatable, Sendable {
    public static let topic = "itorah.study.anchor.v1"
    public let version: Int
    public let bookID: String
    public let locationID: String
    public let sequence: UInt64

    public init(bookID: String, locationID: String, sequence: UInt64) {
        self.version = 1
        self.bookID = bookID
        self.locationID = locationID
        self.sequence = sequence
    }

    public var isValid: Bool {
        version == 1 && !bookID.isEmpty && !locationID.isEmpty &&
        bookID.utf8.count <= 256 && locationID.utf8.count <= 512
    }

    public static func decode(_ data: Data) -> StudyAnchor? {
        guard data.count <= 2048,
              let value = try? JSONDecoder().decode(Self.self, from: data),
              value.isValid else { return nil }
        return value
    }
}
