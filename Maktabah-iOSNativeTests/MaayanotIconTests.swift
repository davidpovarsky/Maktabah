import SwiftUI
import XCTest
@testable import Maktabah

/// Every line of `MaayanotIcon` shows a real icon.
final class MaayanotIconTests: XCTestCase {
    func testEveryIconIsARealSymbol() {
        for icon in MaayanotIcon.allCases {
            // A wrong name would leave an empty space on the screen, without an error.
            XCTAssertNotNil(UIImage(icon: icon), "\(icon) has no picture")
            XCTAssertNotNil(UIImage(systemName: icon.systemName), "\(icon): \(icon.systemName) is not an Apple symbol")
            XCTAssertEqual(UIImage(icon: icon)?.isSymbolImage, true, "\(icon) does not follow text size and colour")
        }
    }

    func testEveryIconHasAHebrewMeaningOfItsOwn() {
        let meanings = MaayanotIcon.allCases.map(\.meaning)
        XCTAssertFalse(meanings.contains(where: \.isEmpty))
        XCTAssertEqual(Set(meanings).count, meanings.count)
    }
}
