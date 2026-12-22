#if os(iOS)
import SwiftUI
import UIKit
import HanlinPlatformContracts

/// The app's colours for every Hanlin screen: connection settings, chat, model
/// and provider lists, history and add-ons. The only place that maps this app's
/// theme to the SDK, which knows nothing about it.
///
/// The Action and Share extensions compile this file too, so it may use only plain
/// colours, never the app's settings or theme owners.
enum MaayanotHanlinAppearance {
    /// - Parameter accent: the tint of the screen around it, as in `themeTint()`.
    static func colors(systemTheme: Bool, accent: Color?) -> HanlinHostColors {
        let accent = accent ?? (systemTheme ? nil : .iosTint)
        // The system theme keeps the SDK's own look, label colours on filled buttons
        // included. Only the tint of the screen around it is passed, as before.
        guard !systemTheme else { return .init(accent: accent) }
        // No separator: the app's own lists use the system one too.
        return .init(background: .appBackground, surface: .appCellBackground,
                     foreground: Color(uiColor: .label), secondaryForeground: secondaryText,
                     accent: accent, accentForeground: accent.map(textOnAccent))
    }

    private static let onTint = readableText(on: .iosTint)
    private static let onHeader = readableText(on: .header)

    /// Kept for the two tints in use: a new dynamic colour never equals the last
    /// one, so building it on every render would redraw every Hanlin view.
    private static func textOnAccent(_ accent: Color) -> Color {
        switch accent {
        case .iosTint: onTint
        case .header: onHeader
        default: readableText(on: accent)
        }
    }

    /// White on the accent where it reads at 4.5:1, black otherwise. White on the
    /// dark-mode orange is 2.2:1.
    private static func readableText(on accent: Color) -> Color {
        let accent = UIColor(accent)
        return Color(uiColor: UIColor { traits in
            let fill = MaayanotCoverPalette.rgb(accent.resolvedColor(with: traits))
            let whiteReads = MaayanotCoverPalette.contrast([1, 1, 1], fill) >= MaayanotCoverPalette.minimumContrast
            return whiteReads ? .white : .black
        })
    }

    /// The system's secondary text is too pale on beige. The same colour is moved
    /// toward the text colour until it reads on the screen, on the cards, and on
    /// the reader's papers, because the conversation stands on the paper.
    static let secondaryText = Color(uiColor: UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark
        func rgb(_ color: UIColor) -> [Double] { MaayanotCoverPalette.rgb(color.resolvedColor(with: traits)) }
        let screen = rgb(.appBackground)
        let papers = BackgroundColor.allCases.filter { $0.isDark == dark }.map { rgb($0.nsColor) }
        let system = UIColor.secondaryLabel.resolvedColor(with: traits)
        let start = MaayanotCoverPalette.mix(screen, MaayanotCoverPalette.rgb(system),
                                             amount: Double(system.cgColor.alpha))
        let text = MaayanotCoverPalette.readable(start, on: [screen, rgb(.appCellBackground)] + papers, dark: dark)
        return UIColor(red: text[0], green: text[1], blue: text[2], alpha: 1)
    })
}

private struct MaayanotHanlinColors: ViewModifier {
    // Read here so a change of theme reaches open Hanlin screens at once. In an extension
    // MaktabahSystemDefaults has copied the app's choice here before the first screen.
    @AppStorage("useDefaultTheme") private var useDefaultTheme = false
    @Environment(\.themeAccent) private var accent

    func body(content: Content) -> some View {
        content.hanlinHostColors(MaayanotHanlinAppearance.colors(systemTheme: useDefaultTheme, accent: accent))
    }
}

extension View {
    /// Puts a Hanlin screen, and every sheet it opens, in the app's colours.
    func maayanotHanlinColors() -> some View { modifier(MaayanotHanlinColors()) }
}
#endif
