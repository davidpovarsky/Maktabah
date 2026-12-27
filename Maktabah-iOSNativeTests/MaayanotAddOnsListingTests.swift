import HanlinMiniAppsBridge
import XCTest
@testable import Maayanot

/// The add-ons window and its settings list only add-ons whose own manifest names Maayanot.
final class MaayanotAddOnsListingTests: XCTestCase {
    func testOnlyAddOnsThatDeclareMaayanotAreListed() {
        let catalog = [
            MiniAppCatalogItem(id: "all", title: "All", hosts: ["notebook", "maayanot", "anytype"]),
            MiniAppCatalogItem(id: "other", title: "Other", hosts: ["notebook"]),
            MiniAppCatalogItem(id: "undeclared", title: "Undeclared"),
            MiniAppCatalogItem(id: "empty", title: "Empty", hosts: []),
            MiniAppCatalogItem(id: "own", title: "Own", hosts: ["maayanot"])
        ]
        XCTAssertEqual(MaayanotAddOnsModel.listed(catalog).map(\.id), ["all", "own"])
    }
}
