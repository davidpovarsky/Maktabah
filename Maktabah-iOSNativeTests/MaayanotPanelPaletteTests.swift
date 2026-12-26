import XCTest
import SwiftUI
@testable import Maayanot

/// The study panel on every reader paper (white, sepia, grey, dark brown and
/// black), under a light and a dark system appearance: its text, secondary
/// text, accent text, capsule buttons (Add Note included) and the current
/// shortcut read at 4.5:1 on the paper and on the panel's card surface. The
/// panel draws all of its secondary text (previews, counts, "אין הערות") in the
/// palette's secondary colour (kit 3d6c052); the system's secondary colour and
/// 70% of the primary fell under 4.5:1 on some papers.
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
                // Capsule buttons, Add Note among them, are the accent on 5% of
                // the primary colour over the card.
                let capsule = MaayanotCoverPalette.mix(p.surface, p.isDark ? [1, 1, 1] : [0, 0, 0], amount: 0.05)
                pairs.append(("Add Note and other capsule buttons", accent, capsule))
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
