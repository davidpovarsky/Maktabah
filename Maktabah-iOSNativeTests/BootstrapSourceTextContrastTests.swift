import XCTest
import UIKit
@testable import Maayanot

/// The first-run source screen wrote light blue on a pale button: 1.68:1 and 2.64:1.
/// Its text must read at 4.5:1 on the card and on the button's fill, light and dark, in both themes.
final class BootstrapSourceTextContrastTests: XCTestCase {
    func testTheTextReadsInEveryAppearance() {
        let key = "useDefaultTheme"
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        for systemTheme in [false, true] {
            UserDefaults.standard.set(systemTheme, forKey: key)
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                for (name, surface) in surfaces(traits) {
                    for (role, color) in [("title", BootstrapSourceText.title), ("detail", BootstrapSourceText.detail)] {
                        let resolved = color.resolvedColor(with: traits)
                        let text = MaayanotCoverPalette.mix(surface, MaayanotCoverPalette.rgb(resolved),
                                                            amount: Double(resolved.cgColor.alpha))
                        XCTAssertGreaterThanOrEqual(MaayanotCoverPalette.contrast(text, surface), MaayanotCoverPalette.minimumContrast,
                            "\(role) on \(name), \(style == .dark ? "dark" : "light"), \(systemTheme ? "system" : "app") theme")
                    }
                }
            }
        }
    }

    /// The material and the button's fill can't be resolved to one colour, so the screen's own surfaces are taken as they
    /// are and moved a quarter of the way to middle grey, further than either moves them.
    private func surfaces(_ traits: UITraitCollection) -> [(String, [Double])] {
        [("background", UIColor.appBackground), ("card", .appCellBackground)].flatMap { name, color in
            let plain = MaayanotCoverPalette.rgb(color.resolvedColor(with: traits))
            return [(name, plain), ("filled \(name)", MaayanotCoverPalette.mix(plain, [0.5, 0.5, 0.5], amount: 0.25))]
        }
    }
}
