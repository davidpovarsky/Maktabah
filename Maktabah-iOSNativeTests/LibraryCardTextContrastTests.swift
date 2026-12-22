import XCTest
import SwiftUI
@testable import Maktabah

/// "המשך קריאה" on the library's recent cards is written in the category colour.
/// In every category, light and dark, app theme and system theme, it must read
/// at 4.5:1 on the card and on the card's category wash.
final class LibraryCardTextContrastTests: XCTestCase {
    func testCategoryTextReadsOnTheCardInEveryCategoryAndAppearance() {
        let key = "useDefaultTheme"
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        for systemTheme in [false, true] {
            UserDefaults.standard.set(systemTheme, forKey: key)
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                let card = MaayanotCoverPalette.rgb(UIColor.appCellBackground.resolvedColor(with: traits))
                for entry in MaayanotCoverPalette.named {
                    let palette = entry.palette
                    let text = MaayanotCoverPalette.rgb(UIColor(palette.text).resolvedColor(with: traits))
                    let washed = MaayanotCoverPalette.mix(card, palette.rgbChannels, amount: MaayanotCoverPalette.cardWash)
                    for surface in [card, washed] {
                        let ratio = MaayanotCoverPalette.contrast(text, surface)
                        XCTAssertGreaterThanOrEqual(ratio, MaayanotCoverPalette.minimumContrast,
                            "\(entry.words[0]) \(style == .dark ? "dark" : "light") \(systemTheme ? "system" : "app") theme: \(ratio)")
                    }
                }
            }
        }
    }
}
