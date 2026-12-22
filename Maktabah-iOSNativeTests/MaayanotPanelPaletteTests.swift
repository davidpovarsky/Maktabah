import XCTest
import SwiftUI
@testable import Maktabah

/// The study panel on every reader paper (white, sepia, grey, dark brown and
/// black), under a light and a dark system appearance: its text, secondary
/// text, accent text, capsule buttons and the current shortcut read at 4.5:1
/// on the paper and on the panel's card surface. (The system's bordered button
/// cannot reach 4.5:1 on grey paper with any tint; it is not covered here.)
final class MaayanotPanelPaletteTests: XCTestCase {
    func testPanelTextAndButtonsReadOnEveryPaperInEitherSystemAppearance() {
        let minimum = MaayanotCoverPalette.minimumContrast
        for style in [UIUserInterfaceStyle.light, .dark] {
            let palette = { (paper: BackgroundColor) in
                var result: MaayanotPanelPalette!
                UITraitCollection(userInterfaceStyle: style).performAsCurrent {
                    result = MaayanotPanelPalette(paper: paper)
                }
                return result!
            }
            for paper in BackgroundColor.allCases {
                let p = palette(paper)
                let name = "\(paper) paper, \(style == .dark ? "dark" : "light") system"
                XCTAssertEqual(p.isDark, paper.isDark, name)
                let accent = p.drawnAccent
                var pairs: [(String, [Double], [Double])] = []
                for (surfaceName, surface) in [("paper", p.paper), ("card", p.surface)] {
                    pairs.append(("text on \(surfaceName)", p.primaryText, surface))
                    pairs.append(("secondary text on \(surfaceName)", p.secondaryText, surface))
                    pairs.append(("accent text and capsule buttons on \(surfaceName)", accent, surface))
                }
                // The current shortcut: the paper colour on an accent fill.
                pairs.append(("current shortcut", p.paper, accent))
                for (what, a, b) in pairs {
                    let ratio = MaayanotCoverPalette.contrast(a, b)
                    XCTAssertGreaterThanOrEqual(ratio, minimum, "\(name): \(what) \(ratio)")
                }
            }
        }
    }

    func testThePanelStandsOnThePaperItself() {
        for paper in BackgroundColor.allCases {
            let expected = MaayanotCoverPalette.rgb(paper.nsColor)
            let actual = MaayanotPanelPalette(paper: paper).paper
            for (a, e) in zip(actual, expected) {
                XCTAssertEqual(a, e, accuracy: 0.01, "\(paper)")
            }
        }
    }
}
