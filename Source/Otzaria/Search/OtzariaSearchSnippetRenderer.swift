import Foundation

/// Presentation-only decoding for snippets already normalized and highlighted
/// by upstream. This type must never alter a query or indexing input.
enum OtzariaSearchSnippetRenderer {
    static func plainText(
        fromHTML input: String,
        trimmingBoundaryWhitespace: Bool = true
    ) -> String {
        // Remove markup before decoding entities so escaped angle brackets
        // remain literal source text, including text inside a highlight.
        var text = input.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        let replacements: [(String, String)] = [
            ("&nbsp;", " "), ("&quot;", "\""), ("&apos;", "'"),
            ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")
        ]
        for (source, destination) in replacements {
            text = text.replacingOccurrences(of: source, with: destination, options: .caseInsensitive)
        }
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return trimmingBoundaryWhitespace
            ? text.trimmingCharacters(in: .whitespacesAndNewlines)
            : text
    }
}
