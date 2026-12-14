import Foundation
#if canImport(UIKit)
import UIKit
#endif

struct OriginalSnippetRepository {
    func format(_ html: String) -> (NSAttributedString, [String]) {
        highlightedText(from: html)
    }

    private func highlightedText(from html: String) -> (NSAttributedString, [String]) {
        let mutable = NSMutableAttributedString(string: "")
        var remaining = html
        var terms: [String] = []
        let openTag = "<font color=red>"
        let closeTag = "</font>"

        // Decode fragments without trimming away word boundaries around a hit.
        // Collapse a shared boundary once, then trim only the complete snippet.
        func appendFragment(_ text: String, attributes: [NSAttributedString.Key: Any]? = nil) {
            var fragment = text
            if mutable.string.hasSuffix(" "), fragment.hasPrefix(" ") {
                fragment.removeFirst()
            }
            mutable.append(NSAttributedString(string: fragment, attributes: attributes))
        }

        while let openRange = remaining.range(of: openTag, options: [.caseInsensitive]) {
            let before = String(remaining[..<openRange.lowerBound])
            if !before.isEmpty {
                appendFragment(OtzariaSearchSnippetRenderer.plainText(
                    fromHTML: before, trimmingBoundaryWhitespace: false
                ))
            }
            remaining = String(remaining[openRange.upperBound...])
            guard let closeRange = remaining.range(of: closeTag, options: [.caseInsensitive]) else { break }
            let highlighted = String(remaining[..<closeRange.lowerBound])
            let plainHighlighted = OtzariaSearchSnippetRenderer.plainText(
                fromHTML: highlighted, trimmingBoundaryWhitespace: false
            )
            appendFragment(plainHighlighted, attributes: highlightAttributes())
            let words = plainHighlighted
                .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            terms.append(contentsOf: words)
            remaining = String(remaining[closeRange.upperBound...])
        }

        if !remaining.isEmpty {
            appendFragment(OtzariaSearchSnippetRenderer.plainText(
                fromHTML: remaining, trimmingBoundaryWhitespace: false
            ))
        }

        var seen = Set<String>()
        let uniqueTerms = terms.filter { seen.insert($0).inserted }

        if mutable.length == 0 {
            return (NSAttributedString(string: OtzariaSearchSnippetRenderer.plainText(fromHTML: html)), uniqueTerms)
        }
        let string = mutable.string as NSString
        let visibleCharacters = CharacterSet.whitespacesAndNewlines.inverted
        let first = string.rangeOfCharacter(from: visibleCharacters)
        guard first.location != NSNotFound else {
            return (NSAttributedString(string: ""), uniqueTerms)
        }
        let last = string.rangeOfCharacter(from: visibleCharacters, options: .backwards)
        let visibleRange = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        return (mutable.attributedSubstring(from: visibleRange), uniqueTerms)
    }

    private func highlightAttributes() -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key("NSBold"): true
        ]
        #if canImport(UIKit)
        attrs[.foregroundColor] = UIColor.systemRed
        attrs[.font] = UIFont.boldSystemFont(ofSize: 17)
        #endif
        return attrs
    }
}
