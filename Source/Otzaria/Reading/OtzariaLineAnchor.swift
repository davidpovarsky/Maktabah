import Foundation

struct OtzariaLineAnchor: Identifiable, Equatable {
    let id: Int
    let bookId: Int
    let lineIndex: Int
    let heRef: String?
    let text: String
    let range: NSRange
    // Saved source anchors still attest the unchanged database row.
    var originalText: String? = nil
}
