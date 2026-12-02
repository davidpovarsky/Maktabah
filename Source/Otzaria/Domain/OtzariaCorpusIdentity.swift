import Foundation

/// Identity of the original base line/line_content selection. Display labels,
/// reader language preferences, and installation counters are not editions.
public enum OtzariaCorpusEdition: String, Codable, Sendable {
    case baseLineContent = "otzaria:base-line-content"
}

public enum OtzariaCorpusIdentity {
    public static let providerID = "otzaria"
    public static let corpusID = "otzaria"

    public static func stableBookID(bookID: Int, filePath: String?) -> String {
        // Match the unchanged original Zayit builder's SQL TRIM(filePath).
        let path = filePath?.trimmingCharacters(in: CharacterSet(charactersIn: " ")) ?? ""
        return path.isEmpty ? "book:\(bookID)" : path
    }

    public static func lineReference(bookID: Int, lineIndex: Int) -> String {
        "otzaria:v1:\(bookID):\(lineIndex)"
    }
}

/// Explicit address contract used by the original app adapter and shared
/// reader. Ranges are bounded and preserve actual line indexes, including gaps.
public struct OtzariaCorpusAddress: Hashable, Sendable {
    public let bookID: Int
    public let startLine: Int
    public let endLine: Int

    public init(bookID: Int, startLine: Int, endLine: Int? = nil) throws {
        let end = endLine ?? startLine
        guard bookID >= 0, startLine >= 0, end >= startLine, end - startLine < 1_000 else {
            throw AddressError.invalidReference
        }
        self.bookID = bookID
        self.startLine = startLine
        self.endLine = end
    }

    public init(reference: String) throws {
        guard reference.utf8.count <= 128 else { throw AddressError.invalidReference }
        let parts = reference.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 4, parts[0] == "otzaria", parts[1] == "v1",
           let book = Int(parts[2]), let line = Int(parts[3]) {
            try self.init(bookID: book, startLine: line)
        } else if parts.count == 6, parts[0] == "otzaria", parts[1] == "range", parts[2] == "v1",
                  let book = Int(parts[3]), let start = Int(parts[4]), let end = Int(parts[5]) {
            try self.init(bookID: book, startLine: start, endLine: end)
        } else {
            throw AddressError.invalidReference
        }
        guard canonicalRef.utf8.elementsEqual(reference.utf8) else { throw AddressError.invalidReference }
    }

    public var canonicalRef: String {
        startLine == endLine
            ? OtzariaCorpusIdentity.lineReference(bookID: bookID, lineIndex: startLine)
            : "otzaria:range:v1:\(bookID):\(startLine):\(endLine)"
    }

    public enum AddressError: Error, Equatable, Sendable { case invalidReference }
}
