import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// How the words a search found are marked inside a result, in every engine.
public enum SearchMatchStyle {
    /// Set on found words by the formatter below.
    static let marker = NSAttributedString.Key("MaktabahSearchHighlight")

    #if canImport(UIKit)
    /// The mark of the original archives' snippets. A system colour, because
    /// saved results archive it.
    static var attributes: [NSAttributedString.Key: Any] {
        [.backgroundColor: UIColor.systemYellow.withAlphaComponent(0.4)]
    }

    /// The app's own search mark, softer on the light card.
    static let background = UIColor { traits in
        let color = UIColor(named: "HighlightText") ?? .systemYellow
        return color.resolvedColor(with: traits)
            .withAlphaComponent(traits.userInterfaceStyle == .dark ? 1 : 0.45)
    }
    #endif
}

/// The text of a search result's found line, as plain characters, so that it can be tested by itself.
enum SearchFoundLineText {
    /// `pieces` of one line with every run of spaces and line breaks made one space, also where two pieces
    /// meet, and none at either end. A verse printed in short lines otherwise breaks the card's three lines.
    static func singleSpaced(_ pieces: [String]) -> [String] {
        var endsInSpace = true
        var result = pieces.map { piece in
            var text = ""
            for character in piece where !(character.isWhitespace && endsInSpace) {
                endsInSpace = character.isWhitespace
                text.append(endsInSpace ? " " : character)
            }
            return text
        }
        if endsInSpace, let last = result.lastIndex(where: { !$0.isEmpty }) { result[last].removeLast() }
        return result
    }
}

public enum MaktabahSearchSnippetFormatter {
    public static func formatSnippet(_ html: String) -> (attributedString: NSAttributedString, highlightTerms: [String]) {
        var highlightTerms: [String] = []
        let mutable = NSMutableAttributedString(string: "")
        
        let pattern = "<(/?[a-zA-Z0-9]+)(?:\\s+[^>]*)?/?>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return (NSAttributedString(string: html), [])
        }
        
        let nsString = html as NSString
        var currentIndex = 0
        var isBold = false
        var isItalic = false
        
        let matches = regex.matches(in: html, options: [], range: NSRange(location: 0, length: nsString.length))
        
        for match in matches {
            let tagRange = match.range
            if tagRange.location > currentIndex {
                let textChunk = nsString.substring(with: NSRange(location: currentIndex, length: tagRange.location - currentIndex))
                let decoded = decodeEntities(textChunk)
                if !decoded.isEmpty {
                    let attrs = attributes(isBold: isBold, isItalic: isItalic)
                    mutable.append(NSAttributedString(string: decoded, attributes: attrs))
                    if isBold || isItalic {
                        highlightTerms.append(contentsOf: extractWords(from: decoded))
                    }
                }
            }
            
            let tagMatch = nsString.substring(with: tagRange)
            let isClosing = tagMatch.hasPrefix("</")
            let rawTagName = nsString.substring(with: match.range(at: 1)).lowercased()
            let tagName = rawTagName.hasPrefix("/") ? String(rawTagName.dropFirst()) : rawTagName
            
            switch tagName {
            case "b", "strong":
                isBold = !isClosing
            case "em", "i":
                isItalic = !isClosing
            case "br", "p":
                if !isClosing || tagName == "p" {
                    mutable.append(NSAttributedString(string: "\n"))
                }
            default:
                break
            }
            
            currentIndex = tagRange.location + tagRange.length
        }
        
        if currentIndex < nsString.length {
            let textChunk = nsString.substring(with: NSRange(location: currentIndex, length: nsString.length - currentIndex))
            let decoded = decodeEntities(textChunk)
            if !decoded.isEmpty {
                let attrs = attributes(isBold: isBold, isItalic: isItalic)
                mutable.append(NSAttributedString(string: decoded, attributes: attrs))
                if isBold || isItalic {
                    highlightTerms.append(contentsOf: extractWords(from: decoded))
                }
            }
        }
        
        var seen = Set<String>()
        let uniqueTerms = highlightTerms.filter { seen.insert($0).inserted }
        
        return (mutable, uniqueTerms)
    }
    
    public static func attributes(isBold: Bool, isItalic: Bool) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [:]
        if isBold || isItalic {
            attrs[SearchMatchStyle.marker] = true
        }
        if isBold {
            attrs[NSAttributedString.Key("NSBold")] = true
        }
        if isItalic {
            attrs[NSAttributedString.Key("NSItalic")] = true
        }
        #if canImport(UIKit)
        if isBold || isItalic { attrs.merge(SearchMatchStyle.attributes) { _, new in new } }
        var traits: UIFontDescriptor.SymbolicTraits = []
        if isBold { traits.insert(.traitBold) }
        if isItalic { traits.insert(.traitItalic) }
        if !traits.isEmpty {
            let base = UIFont.systemFont(ofSize: 15)
            if let descriptor = base.fontDescriptor.withSymbolicTraits(traits) {
                attrs[.font] = UIFont(descriptor: descriptor, size: 15)
            } else if isBold {
                attrs[.font] = UIFont.boldSystemFont(ofSize: 15)
            }
        }
        #elseif canImport(AppKit)
        if isBold || isItalic { attrs[.foregroundColor] = NSColor.systemRed }
        if isBold {
            attrs[.font] = NSFont.boldSystemFont(ofSize: 15)
        }
        #endif
        return attrs
    }
    
    public static func decodeEntities(_ text: String) -> String {
        var res = text
        let entities: [(String, String)] = [
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&#39;", "'"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&nbsp;", " "),
            ("&amp;", "&")
        ]
        // Match the original input once so decoded ampersands stay literal.
        let pattern = "&(?:quot|apos|lt|gt|nbsp|amp|#([0-9]+)|#x([0-9a-fA-F]+));"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed()
            for match in matches {
                let entity = ns.substring(with: match.range)
                let replacement: String?
                if let named = entities.first(where: { $0.0 == entity })?.1 {
                    replacement = named
                } else {
                    let decimalRange = match.range(at: 1)
                    let isDecimal = decimalRange.location != NSNotFound
                    let codeRange = isDecimal ? decimalRange : match.range(at: 2)
                    let codeStr = ns.substring(with: codeRange)
                    if let code = UInt32(codeStr, radix: isDecimal ? 10 : 16), let scalar = UnicodeScalar(code) {
                        replacement = String(Character(scalar))
                    } else {
                        replacement = nil
                    }
                }
                if let replacement {
                    res = (res as NSString).replacingCharacters(in: match.range, with: replacement)
                }
            }
        }
        return res
    }
    
    public static func extractWords(from text: String) -> [String] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = cleaned.components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return words
    }
}
