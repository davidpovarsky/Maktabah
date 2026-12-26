import XCTest
@testable import Maayanot

/// FORK_DECISIONS: "The opening: the icon's books land on the shelf".
@MainActor
final class MaayanotOpeningTests: XCTestCase {
    /// Tests launch the app with arguments; the opening would stand in front of what they look for.
    func testItStaysAwayWhenTheAppIsLaunchedWithArguments() {
        XCTAssertTrue(MaayanotOpening.isWanted(arguments: ["Maayanot"]))
        XCTAssertFalse(MaayanotOpening.isWanted(arguments: ["Maayanot", "-smokeBypassBootstrap"]))
        XCTAssertTrue(MaayanotOpening.isWanted(arguments: ["Maayanot", "-smokeBypassBootstrap", "-MaayanotOpening"]))
    }

    /// The launch screen holds this colour as text, so the two can drift apart.
    func testTheLaunchScreenHasTheOpeningsColour() throws {
        let launch = UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController()
        let colour = try XCTUnwrap(launch?.view.backgroundColor)
        for (x, y) in zip(parts(of: colour), parts(of: MaayanotOpeningView.launchColor)) {
            XCTAssertEqual(x, y, accuracy: 0.01)
        }
    }

    /// The last book leans on the others, and everything is inside the screen at rest.
    func testTheBooksRestInsideTheScreen() throws {
        for size in [CGSize(width: 393, height: 852), CGSize(width: 1210, height: 834), CGSize(width: 320, height: 1024)] {
            let view = MaayanotOpeningView(frame: CGRect(origin: .zero, size: size))
            view.layoutIfNeeded()
            let places = try XCTUnwrap(view.layer.sublayers?.first { $0.sublayers?.count == 4 && $0.bounds.width == 512 }?.sublayers)
            XCTAssertEqual(places.count, 4)
            for place in places {
                XCTAssertTrue(view.bounds.contains(view.layer.convert(place.bounds, from: place)))
            }
            let last = try XCTUnwrap(places.last?.sublayers?.first)
            XCTAssertLessThan(last.transform.m12, 0)
        }
    }

    /// Four variables and not one array: Swift refuses several `&array[i]` in one call.
    private func parts(of colour: UIColor) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        XCTAssertTrue(colour.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return [red, green, blue, alpha]
    }
}
