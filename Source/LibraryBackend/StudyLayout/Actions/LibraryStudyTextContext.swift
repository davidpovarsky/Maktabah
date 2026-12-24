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

/// What the long-press actions copy, search for and recognise. Shared by the
/// book page and the study layouts, so both offer the same text.
enum ReaderPassageText {
    /// A longer selection is a passage, not something to look up as a phrase.
    static let maximumSearchWords = 12
    // The reader wraps every line in invisible direction marks, so they come first.
    private static let openingNumberPattern = try! NSRegularExpression(
        pattern: #"\A[\s\x{200E}\x{200F}\x{202A}-\x{202E}]*(\([א-ת]{1,3}(?:["״][א-ת])?['׳]?\))"#)

    /// The "(א)" that opens a verse in Otzaria's own text.
    static func openingNumber(in text: String) -> NSRange? {
        openingNumberPattern.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))?.range(at: 1)
    }

    /// The direction marks the reader adds for display are not part of the text.
    static func withoutDirectionMarks(_ text: String) -> String {
        text.replacingOccurrences(of: #"[\x{202A}-\x{202E}]"#, with: "", options: .regularExpression)
    }

    static func withoutOpeningNumber(_ text: String) -> String {
        guard let range = openingNumber(in: text) else { return text }
        return (text as NSString).substring(from: NSMaxRange(range)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The selected words as a person would type them. Vowels, cantillation,
    /// verse numbers and punctuation would make an exact search miss its own source.
    static func searchQuery(from selection: String) -> String? {
        let lines = selection.components(separatedBy: .newlines).map(withoutOpeningNumber).joined(separator: " ")
            .replacingOccurrences(of: #"\{[פס]\}"#, with: " ", options: .regularExpression)
        var plain = String.UnicodeScalarView()
        for scalar in lines.unicodeScalars {
            // Maqaf, paseq and sof pasuq divide words, though they sit among the vowels.
            if [0x05BE, 0x05C0, 0x05C3].contains(scalar.value) { plain.append(" ") }
            else if (0x0591...0x05C7).contains(scalar.value) { continue }
            else if CharacterSet.alphanumerics.contains(scalar) || "\"'׳״’".unicodeScalars.contains(scalar) { plain.append(scalar) }
            else { plain.append(" ") }
        }
        let words = String(plain).split(separator: " ").compactMap { word -> String? in
            // Quotation marks around a word go; ר׳ and רמב״ם keep theirs.
            var word = word.drop { "\"'׳״’".contains($0) }
            while let last = word.last, "\"״".contains(last) { word.removeLast() }
            return word.isEmpty ? nil : String(word)
        }
        return (1...maximumSearchWords).contains(words.count) ? words.joined(separator: " ") : nil
    }

    /// The reader's citation line opens with a dash; inside parentheses it does not.
    static func sourceName(citation: String) -> String {
        citation.trimmingCharacters(in: CharacterSet(charactersIn: "— "))
    }

    static func quotation(_ text: String, source: String) -> String {
        let text = withoutDirectionMarks(text).trimmingCharacters(in: .whitespacesAndNewlines)
        return source.isEmpty ? text : "\(text)\n(\(source))"
    }

    static func composerText(_ text: String, source: String) -> String {
        let quoted = withoutDirectionMarks(text).components(separatedBy: .newlines).map { "> " + $0 }.joined(separator: "\n")
        return source.isEmpty ? quoted : "\(source)\n\n\(quoted)"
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
