import Foundation
import AppKit
import CoreText
final class TextViewState: @unchecked Sendable {
    static let shared = TextViewState()
    var showHarakat = true
    var fontName = "Helvetica"
    var fontSize: CGFloat = 19
    var lineHeight: Double = 1
    var clickableAnnotation = true
    var enhancedUnderline = false
    var readerTextMode: LibraryReaderTextMode = .source
    func setReaderTextMode(_ value: LibraryReaderTextMode) { readerTextMode=value }
    var currentFont: PlatformFont {
        PlatformFont(name: fontName, size: fontSize) ?? PlatformFont.systemFont(ofSize: fontSize)
    }

    var isThinUnderlineFont: Bool {
        Self.isThinUnderlineFont(font: currentFont)
    }

    static func isThinUnderlineFont(font: PlatformFont) -> Bool {
        guard font.pointSize > 0 else { return false }
        let ctFont = font as CTFont
        let thickness = CTFontGetUnderlineThickness(ctFont)
        let ratio = thickness / font.pointSize
        return ratio < 0.025
    }

    static func isThinUnderlineFont(fontName: String, fontSize: CGFloat) -> Bool {
        let font = PlatformFont(name: fontName, size: fontSize) ?? PlatformFont.systemFont(ofSize: fontSize)
        return isThinUnderlineFont(font: font)
    }

    var paragraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = 2.0
        style.alignment = .right // Default ke kanan untuk aplikasi Maktabah
        style.baseWritingDirection = .rightToLeft
        style.lineHeightMultiple = lineHeight
        return style
    }

    var defaultAttributes: [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: currentFont,
            .paragraphStyle: paragraphStyle
        ]
        #if os(macOS)
        attrs[.foregroundColor] = NSColor.labelColor
        #else
        attrs[.foregroundColor] = UIColor.label
        #endif
        return attrs
    }

}
