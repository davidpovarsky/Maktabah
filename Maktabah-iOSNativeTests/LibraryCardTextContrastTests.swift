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

/// A cover's face is narrow, and a word wider than it was hyphenated ("Mish-nah").
final class MaayanotCoverTitleTests: XCTestCase {
    /// A shelf cover (122 pt) less its spine, frame and margins.
    private let face: CGFloat = 122 - 122 * 0.09 - 38

    func testEveryLatinWordFitsTheCoverAtEveryOrdinaryTextSize() {
        for size in [DynamicTypeSize.small, .large, .xxxLarge] {
            let font = MaayanotCoverTitle.font(for: size)
            for title in ["Mishnah Berakhot", "Deuteronomy", "Shulchan Arukh, Orach Chayim"] {
                let scale = MaayanotCoverTitle.scale(title, width: face, font: font)
                XCTAssertGreaterThan(font.pointSize * scale, 10, "still readable: \(title) \(size)")
                let scaled = font.withSize(font.pointSize * scale)
                for word in title.split(separator: " ") {
                    let width = (String(word) as NSString).size(withAttributes: [.font: scaled]).width
                    XCTAssertLessThanOrEqual(width, face, "\(word) \(size)")
                }
            }
        }
    }

    func testATitleThatFitsKeepsItsSize() {
        let font = MaayanotCoverTitle.font(for: .large)
        for title in ["Job", "שמות", "משנה פאה"] {
            XCTAssertEqual(MaayanotCoverTitle.scale(title, width: face, font: font), 1, title)
        }
    }

    /// At the largest text size build 16 broke "בראש / ית" and "במדב / ר".
    func testEveryHebrewWordFitsTheCoverAtEveryTextSize() {
        for size in DynamicTypeSize.allCases {
            let font = MaayanotCoverTitle.font(for: size)
            for title in ["בראשית", "במדבר", "יהושע", "משנה שביעית", "אנציקלופדיהתלמודיתגדולה"] {
                let scaled = font.withSize(font.pointSize * MaayanotCoverTitle.scale(title, width: face, font: font))
                for word in title.split(separator: " ") {
                    let width = (String(word) as NSString).size(withAttributes: [.font: scaled]).width
                    XCTAssertLessThanOrEqual(width, face, "\(word) \(size)")
                }
            }
        }
    }
}

/// The recent cards cut their first and last lines at the largest text sizes: they stopped growing at 170 pt.
final class MaayanotRecentCardSizeTests: XCTestCase {
    func testOrdinarySizesKeepTheirHeight() {
        XCTAssertEqual(MaayanotRecentCardSize.height(for: .large, scale: 1), 106)
        XCTAssertEqual(MaayanotRecentCardSize.height(for: .xxxLarge, scale: 1.35), 106 * 1.35, accuracy: 0.01)
        XCTAssertEqual(MaayanotRecentCardSize.titleLines(for: .xxxLarge), 2)
    }

    func testTheCardHoldsItsLinesAtTheLargestSizes() {
        for size in DynamicTypeSize.allCases where size.isAccessibilitySize {
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
            func line(_ style: UIFont.TextStyle) -> CGFloat { UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).lineHeight }
            let lines = CGFloat(MaayanotRecentCardSize.titleLines(for: size)) * line(.headline) + line(.subheadline) + line(.footnote)
            XCTAssertGreaterThanOrEqual(MaayanotRecentCardSize.height(for: size, scale: 1.65), lines + 44, "\(size)")
        }
    }
}

/// The library list in the iPad reader's sidebar stood 35 pt below its search
/// field: a grouped list's own space above its first row, which holds nothing here.
@MainActor
final class LibraryListTopSpaceTests: XCTestCase {
    func testTheFirstRowStandsAtTheTopWithoutABar() throws {
        let list = iOSLibraryViewController()
        list.loadViewIfNeeded()
        list.view.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        list.applyCategories([CategoryData(id: 1, name: "תנ״ך", level: 0, order: 1)])
        list.view.layoutIfNeeded()
        let first = try XCTUnwrap(list.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        XCTAssertEqual(first.frame.minY, 5, accuracy: 1)
    }
}
