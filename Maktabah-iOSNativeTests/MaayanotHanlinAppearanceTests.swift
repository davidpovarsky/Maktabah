import XCTest
import SwiftUI
import HanlinPlatformContracts
@testable import Maktabah

/// The colours the app gives to the Hanlin screens, in light and dark: text,
/// secondary text and text on the tint read at 4.5:1. The system theme leaves
/// the SDK's own system colours alone.
final class MaayanotHanlinAppearanceTests: XCTestCase {
    private var savedTheme: Any?

    override func setUp() {
        super.setUp()
        savedTheme = UserDefaults.standard.object(forKey: "useDefaultTheme")
        UserDefaults.standard.set(false, forKey: "useDefaultTheme")
    }

    override func tearDown() {
        UserDefaults.standard.set(savedTheme, forKey: "useDefaultTheme")
        super.tearDown()
    }

    func testTextReadsOnTheScreenTheCardsAndTheReaderPapers() throws {
        let colors = MaayanotHanlinAppearance.colors(systemTheme: false, accent: nil)
        for style in [UIUserInterfaceStyle.light, .dark] {
            var surfaces: [(String, [Double])] = [
                ("screen", rgb(try XCTUnwrap(colors.background), style)),
                ("card", rgb(try XCTUnwrap(colors.surface), style))
            ]
            for paper in BackgroundColor.allCases where paper.isDark == (style == .dark) {
                surfaces.append(("\(paper) paper", rgb(Color(uiColor: paper.nsColor), style)))
            }
            for (name, surface) in surfaces {
                assertReads(rgb(try XCTUnwrap(colors.foreground), style), surface, "text on \(name)", style)
                assertReads(rgb(try XCTUnwrap(colors.secondaryForeground), style), surface,
                            "secondary text on \(name)", style)
            }
        }
    }

    func testTextOnTheTintReads() throws {
        for accent in [Color.iosTint, .header] {
            let colors = MaayanotHanlinAppearance.colors(systemTheme: false, accent: accent)
            XCTAssertEqual(colors.accent, accent)
            for style in [UIUserInterfaceStyle.light, .dark] {
                assertReads(rgb(try XCTUnwrap(colors.accentForeground), style), rgb(accent, style),
                            "text on \(accent)", style)
            }
        }
    }

    func testTheCardsAreTheAppsOwn() {
        let colors = MaayanotHanlinAppearance.colors(systemTheme: false, accent: nil)
        XCTAssertEqual(colors.background, .appBackground)
        XCTAssertEqual(colors.surface, .appCellBackground)
        XCTAssertEqual(colors.accent, .iosTint)
    }

    func testTheSystemThemeKeepsTheOriginalColours() {
        XCTAssertEqual(MaayanotHanlinAppearance.colors(systemTheme: true, accent: nil), .original)
    }

    /// Settings passes its orange in the system theme too. Only that tint may reach
    /// the SDK: labels on filled buttons keep their original colour.
    func testTheSystemThemeKeepsTheLabelColourOnFilledButtons() {
        for accent in [Color.iosTint, .header] {
            let colors = MaayanotHanlinAppearance.colors(systemTheme: true, accent: accent)
            XCTAssertNil(colors.accentForeground)
            XCTAssertEqual(colors, .init(accent: accent))
        }
    }

    /// Unequal values on every render would redraw every Hanlin view.
    func testTheSameThemeGivesEqualColours() {
        for accent in [Color.iosTint, .header] {
            XCTAssertEqual(MaayanotHanlinAppearance.colors(systemTheme: false, accent: accent),
                           MaayanotHanlinAppearance.colors(systemTheme: false, accent: accent))
        }
    }

    /// The Action and Share extensions run in their own process and learn the theme
    /// only from what the app publishes to the shared App Group.
    @MainActor
    func testTheExtensionsReceiveTheChosenTheme() {
        let defaults = UserDefaults.standard
        defer {
            // tearDown restores the app's own value; the shared copy must follow it.
            defaults.set(savedTheme, forKey: "useDefaultTheme")
            MaayanotSystemDefaults.publish()
        }
        for (choice, expected) in [(true, true), (false, false), (nil, false)] as [(Bool?, Bool)] {
            defaults.set(choice, forKey: "useDefaultTheme")
            MaayanotSystemDefaults.publish()
            defaults.set(!expected, forKey: "useDefaultTheme")
            XCTAssertTrue(MaayanotSystemDefaults.applyPresentationToExtensionDefaults())
            let systemTheme = defaults.bool(forKey: "useDefaultTheme")
            XCTAssertEqual(systemTheme, expected, "choice: \(String(describing: choice))")
            // With no choice the app's own palette is the default, as in the app.
            XCTAssertEqual(MaayanotHanlinAppearance.colors(systemTheme: systemTheme, accent: nil).background,
                           expected ? nil : .appBackground)
        }
    }

    private func rgb(_ color: Color, _ style: UIUserInterfaceStyle) -> [Double] {
        MaayanotCoverPalette.rgb(UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)))
    }

    private func assertReads(_ text: [Double], _ surface: [Double], _ what: String, _ style: UIUserInterfaceStyle) {
        let ratio = MaayanotCoverPalette.contrast(text, surface)
        XCTAssertGreaterThanOrEqual(ratio, MaayanotCoverPalette.minimumContrast,
                                    "\(style == .dark ? "dark" : "light"): \(what) \(ratio)")
    }
}
