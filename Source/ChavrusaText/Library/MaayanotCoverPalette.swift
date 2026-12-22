#if os(iOS)
import SwiftUI

// The Action and Share extensions compile this file too, for the Hanlin colours.
// Keep app-only types out of it.

/// Sefaria's own category colours (Sefaria-Project, static/css/color-palette.css
/// and static/js/sefaria/palette.js), used for the drawn book covers.
struct MaayanotCoverPalette: Hashable {
    let base: UInt32

    private var channels: [Double] { [base >> 16 & 255, base >> 8 & 255, base & 255].map { Double($0) / 255 } }
    private var isLight: Bool { zip(channels, [0.299, 0.587, 0.114]).reduce(0) { $0 + $1.0 * $1.1 } > 0.52 }

    private func tone(_ factor: Double) -> Color {
        Color(red: channels[0] * factor, green: channels[1] * factor, blue: channels[2] * factor)
    }

    var colors: [Color] { isLight ? [tone(1), tone(0.80)] : [tone(1.08), tone(0.62)] }
    /// Title and tooling: gilt on dark leather, dark ink on light.
    var ink: Color { isLight ? Color(red: 0.23, green: 0.16, blue: 0.08) : Color(red: 0.96, green: 0.85, blue: 0.61) }
    /// The category colour as text on a library card ("המשך קריאה"). The hue
    /// stays; the shade is darkened in light mode and lightened in dark mode
    /// until it reads at 4.5:1 on the card actually drawn there (the card colour
    /// with the category's 20% wash). A fixed shade was dark teal on a nearly
    /// black card in dark mode.
    var text: Color {
        Color(uiColor: UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let card = Self.rgb(UIColor.appCellBackground.resolvedColor(with: traits))
            // The wash fades from 20% to nothing across the card: both ends count.
            let surfaces = [card, Self.mix(card, channels, amount: Self.cardWash)]
            let start = channels.map { $0 * (dark ? 0.92 : 0.55) }
            return Self.color(Self.readable(start, on: surfaces, dark: dark))
        })
    }

    /// The share of the category colour in the card's leading wash.
    static let cardWash = 0.20
    /// WCAG AA for normal text.
    static let minimumContrast = 4.5

    /// The hue moved toward black (light mode) or white (dark mode), in small
    /// steps, until it reaches the minimum contrast on the surface.
    static func readable(_ hue: [Double], on surfaces: [[Double]], dark: Bool) -> [Double] {
        let target: [Double] = dark ? [1, 1, 1] : [0, 0, 0]
        var amount = 0.0
        var result = hue
        while surfaces.contains(where: { contrast(result, $0) < minimumContrast }) && amount < 1 {
            amount = min(1, amount + 0.05)
            result = mix(hue, target, amount: amount)
        }
        return result
    }

    static func contrast(_ a: [Double], _ b: [Double]) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ c: [Double]) -> Double {
        let linear = c.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    static func mix(_ a: [Double], _ b: [Double], amount: Double) -> [Double] {
        zip(a, b).map { $0 + ($1 - $0) * amount }
    }

    static func rgb(_ color: UIColor) -> [Double] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return [Double(r), Double(g), Double(b)].map { min(1, max(0, $0)) }
    }

    private static func color(_ c: [Double]) -> UIColor {
        UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
    }

    /// The category colour as plain channels, for checks.
    var rgbChannels: [Double] { channels }

    static let named: [(words: [String], palette: Self)] = [
        (["תנ\"ך", "תנך", "תנ״ך", "Tanakh"], .init(base: 0x004E5F)),
        (["הלכה", "Halakhah"], .init(base: 0x802F3E)),
        (["משנה", "Mishnah"], .init(base: 0x5A99B7)),
        (["תלמוד", "Talmud"], .init(base: 0xCCB479)),
        (["מדרש", "Midrash"], .init(base: 0x5D956F)),
        (["קבלה", "זוהר", "Kabbalah"], .init(base: 0x594176)),
        (["תפיל", "סידור", "Liturgy"], .init(base: 0xAB4E66)),
        (["חסידות", "Chasidut"], .init(base: 0x97B386)),
        (["תוספתא", "Tosefta"], .init(base: 0x00827F)),
        (["מחשב", "Thought"], .init(base: 0x7F85A9)),
        (["מוסר", "Musar"], .init(base: 0x7C406F)),
        (["שו\"ת", "שו״ת", "Responsa"], .init(base: 0xCB6158)),
        (["בית שני", "Second Temple"], .init(base: 0xC6A7B4)),
        (["מילונ", "יעץ", "Reference"], .init(base: 0xD4896C)),
        (["תרגום", "Targum"], .init(base: 0x3B5849)),
        (["מפרשים", "Commentary"], .init(base: 0x4B71B7))
    ]

    /// Unlisted categories still keep one colour across launches.
    static func forCategory(_ name: String) -> Self {
        if let match = named.first(where: { $0.words.contains(where: name.contains) }) { return match.palette }
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return named[sum % named.count].palette
    }
}
#endif
