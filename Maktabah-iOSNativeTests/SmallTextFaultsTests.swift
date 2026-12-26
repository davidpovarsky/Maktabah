import SwiftUI
import XCTest
@testable import Maayanot

/// Text that was cut off or changed its colour on the search and History screens.
final class SmallTextFaultsTests: XCTestCase {
    /// "עוד N מקומות בספר" looked grey in light, though it is written in the app's tint.
    func testTheCardTintIsReadableAndKeepsItsColourInLight() {
        let tint = UIColor(Color.iosTint).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let parts = MaayanotCoverPalette.rgb(tint)
        let deep = SearchCardTint.deepened(Color.Resolved(colorSpace: .sRGB, red: Float(parts[0]),
                                                          green: Float(parts[1]), blue: Float(parts[2])))
        let text = [Double(deep.red), Double(deep.green), Double(deep.blue)]
        // The search card's paper in light, as measured on the screen.
        XCTAssertGreaterThanOrEqual(MaayanotCoverPalette.contrast(text, [242.0 / 255, 226.0 / 255, 201.0 / 255]), 4.5)
        func saturation(_ c: [Double]) -> Double { (c.max()! - c.min()!) / c.max()! }
        XCTAssertGreaterThan(saturation(text), saturation(parts))
    }

    /// In large text one line held only the first word or two of a book's name.
    func testAHistoryCardHasRoomForAWholeNameInLargeText() {
        XCTAssertEqual(HistoryBookCardSize.nameLines(.large), 1)
        XCTAssertEqual(HistoryBookCardSize.height(.large, line: 22, names: ["פניני הלכה, תפילה"]), 50)
        for size in [DynamicTypeSize.xxxLarge, .accessibility1, .accessibility5] {
            XCTAssertEqual(HistoryBookCardSize.nameLines(size), 2)
            XCTAssertGreaterThan(HistoryBookCardSize.height(size, line: 60, names: ["שמות"]), 120)
        }
        let long = "אור שמח על משנה תורה, הלכות תלמוד תורה"
        XCTAssertGreaterThan(HistoryBookCardSize.height(.accessibility5, line: 72, names: ["שמות", long]), 72 * 4)
    }
}
