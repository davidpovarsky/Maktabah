import Foundation

/// One canonical text document and an exact visible slice. Reader coordinates
/// exist only when the entire document is a verified substring of that reader.
struct LibraryStudyTextContext: Hashable, Sendable {
    let locator: TextLocator
    let title: String
    let documentText: String
    let fragmentRange: NSRange
    let readerRange: NSRange?

    // Context equality controls the original annotation lifetime. Canonically
    // equal commentary can still have different source bytes and range ownership.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.locator == rhs.locator && lhs.title == rhs.title
            && lhs.fragmentRange == rhs.fragmentRange && lhs.readerRange == rhs.readerRange
            && LibraryStudyTextRanges.sameBytes(lhs.documentText, rhs.documentText)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(locator)
        hasher.combine(title)
        hasher.combine(fragmentRange)
        hasher.combine(readerRange)
        let usedContiguousBytes = documentText.utf8.withContiguousStorageIfAvailable { bytes in
            hasher.combine(bytes: UnsafeRawBufferPointer(bytes))
            return true
        } ?? false
        if !usedContiguousBytes {
            Data(documentText.utf8).withUnsafeBytes { hasher.combine(bytes: $0) }
        }
    }

    var text: String { LibraryStudyTextRanges.substring(documentText, range: fragmentRange) ?? "" }
    var isValid: Bool { LibraryStudyTextRanges.valid(fragmentRange, in: documentText) }

    func documentRange(forFragmentRange range: NSRange) -> NSRange? {
        guard isValid, LibraryStudyTextRanges.valid(range, in: text),
              range.length > 0 else { return nil }
        return NSRange(location: fragmentRange.location + range.location, length: range.length)
    }

    func verifiedReaderRange(in readerText: String) -> NSRange? {
        guard let readerRange,
              let actual = LibraryStudyTextRanges.substring(readerText, range: readerRange),
              LibraryStudyTextRanges.sameBytes(actual, documentText) else { return nil }
        return readerRange
    }
}

enum LibraryStudyTextRanges {
    static func sameBytes(_ lhs: String, _ rhs: String) -> Bool { SourceTextIdentity.sameBytes(lhs, rhs) }

    static func valid(_ range: NSRange, in text: String) -> Bool {
        let count = text.utf16.count
        return range.location != NSNotFound && range.location >= 0 && range.length >= 0
            && range.location <= count && range.length <= count - range.location
            && Range(range, in: text) != nil
    }

    static func substring(_ text: String, range: NSRange) -> String? {
        guard valid(range, in: text) else { return nil }
        return (text as NSString).substring(with: range)
    }

    static func clipped(_ range: NSRange, to bounds: NSRange) -> NSRange? {
        guard range.location >= 0, bounds.location >= 0,
              range.location != NSNotFound, bounds.location != NSNotFound,
              range.length > 0, bounds.length > 0,
              range.location <= Int.max - range.length,
              bounds.location <= Int.max - bounds.length else { return nil }
        let start = max(range.location, bounds.location)
        let end = min(range.location + range.length, bounds.location + bounds.length)
        return end > start ? NSRange(location: start - bounds.location, length: end - start) : nil
    }

    /// The existing backend renderer inserts bidi controls. This projection may
    /// remove those controls only; it never searches for a selected occurrence.
    struct DirectionalProjection: Sendable {
        let text: String
        private let sourceOffsets: [Int]
        private let sourceLength: Int

        init(_ source: String) {
            var output = ""
            var offsets: [Int] = []
            var position = 0
            for scalar in source.unicodeScalars {
                let count = scalar.utf16.count
                let control = (0x202A...0x202E).contains(scalar.value)
                    || (0x2066...0x2069).contains(scalar.value)
                if !control {
                    output.unicodeScalars.append(scalar)
                    for offset in 0..<count { offsets.append(position + offset) }
                }
                position += count
            }
            text = output; sourceOffsets = offsets; sourceLength = position
        }

        func sourceRange(for range: NSRange) -> NSRange? {
            guard LibraryStudyTextRanges.valid(range, in: text), range.length > 0,
                  range.location < sourceOffsets.count else { return nil }
            let last = range.location + range.length - 1
            guard last < sourceOffsets.count else { return nil }
            return NSRange(location: sourceOffsets[range.location],
                           length: sourceOffsets[last] + 1 - sourceOffsets[range.location])
        }
    }
}

struct LibraryStudySelectionDraft: Sendable {
    let locator: TextLocator
    let title: String
    let selectedText: String

    init?(context: LibraryStudyTextContext, fragmentRange: NSRange) {
        guard let range = context.documentRange(forFragmentRange: fragmentRange),
              let text = LibraryStudyTextRanges.substring(context.documentText, range: range),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        locator = context.locator; title = context.title; selectedText = text
    }

    var referencedText: String {
        "\(title)\n\(locator.backend.displayName) · \(locator.position.description)\n\n\(selectedText)"
    }

    var composerText: String {
        let quotation = selectedText.components(separatedBy: .newlines).map { "> " + $0 }.joined(separator: "\n")
        return "\(title)\n\(locator.backend.displayName) · \(locator.workKey) · \(locator.position.description)\n\n\(quotation)"
    }
}
