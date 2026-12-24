import SwiftUI
import XCTest
@testable import Maktabah

/// A growing row of a search place shows `progress` of its full height, so the
/// List gets a new height in every frame of the spring and the rows below and
/// the found line move with it (docs/FORK_DECISIONS.md, "Search cards open in rows").
final class SearchCardGrowthTests: XCTestCase {
    func testHeightFollowsProgress() {
        XCTAssertEqual(SearchCardGrowth.height(progress: 0, fullHeight: 120), 0)
        XCTAssertEqual(SearchCardGrowth.height(progress: 0.25, fullHeight: 120), 30)
        XCTAssertEqual(SearchCardGrowth.height(progress: 1, fullHeight: 120), 120)
    }

    func testIntermediateFramesAreNeitherStartNorEnd() {
        // A jump would be 0 then 120; a spring passes through values in between.
        let steps = (1..<10).map { SearchCardGrowth.height(progress: Double($0) / 10, fullHeight: 120) }
        XCTAssertTrue(steps.allSatisfy { $0 > 0 && $0 < 120 })
        XCTAssertEqual(steps, steps.sorted())
    }

    func testAnOvershootingSpringNeverShowsMoreOrLessThanTheContent() {
        XCTAssertEqual(SearchCardGrowth.height(progress: 1.08, fullHeight: 120), 120)
        XCTAssertEqual(SearchCardGrowth.height(progress: -0.05, fullHeight: 120), 0)
    }

    /// Each folded row took about 20 pt, which left blank card under the text:
    /// the List makes room around the baselines of the hidden lines.
    @MainActor
    func testAFoldedRowTakesNoRoomInTheList() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: List {
            Section {
                Color.gray.frame(height: 40).listRowInsets(EdgeInsets())
                SearchCardGrowingRow(shown: false) {
                    VStack { Text(verbatim: "a"); Text(verbatim: "b").frame(minHeight: 44) }
                }
                .listRowInsets(EdgeInsets())
                Color.gray.frame(height: 40).listRowInsets(EdgeInsets())
            }
        }
        .searchCardList())
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var rows: UICollectionView?
        for _ in 0..<50 where rows?.numberOfSections != 1 {
            try await Task.sleep(for: .milliseconds(100))
            rows = window.rootViewController.flatMap { Self.collectionView(in: $0.view) }
        }
        try await Task.sleep(for: .milliseconds(500))
        let list = try XCTUnwrap(rows)
        let folded = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
        XCTAssertEqual(folded.frame.height, 0, accuracy: 1)
    }

    /// The last row of a card had no height while folded, and UIKit then did not measure it again when it opened: a book
    /// with one found place, or the last of several, showed no following lines and no buttons until the list was scrolled.
    @MainActor
    func testTheLastPlaceOfACardOpensWholeWithoutAScroll() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        // The last section of the list always opened, so the card under test has another one after it.
        let items = [1, 2].map {
            SearchResultItem(archive: "", tableName: "book\($0)", bookId: $0, bookTitle: "ספר \($0)", page: 1, part: 1,
                             attributedText: NSAttributedString(string: "מצוות תפילין"))
        }
        let actions = SearchResultCardActions()
        window.rootViewController = UIHostingController(rootView: SearchResultsListView(
            results: items, onSelect: { _ in }, actions: actions)
            .dynamicTypeSize(.large))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var rows: UICollectionView?
        for _ in 0..<50 where rows?.numberOfSections != 2 {
            try await Task.sleep(for: .milliseconds(100))
            rows = window.rootViewController.flatMap { Self.collectionView(in: $0.view) }
        }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(rows)
        XCTAssertEqual(list.numberOfSections, 2)
        let below = IndexPath(item: list.numberOfItems(inSection: 0) - 1, section: 0)
        XCTAssertLessThanOrEqual(try XCTUnwrap(list.layoutAttributesForItem(at: below)).frame.height, 1)

        // What the arrow of the first card does.
        actions.toggle(try XCTUnwrap(SearchResultSectionCache().update(items, showsBookTitle: true).first?.groups.first))
        try await Task.sleep(for: .seconds(1))
        // The buttons alone are 44 points high.
        XCTAssertGreaterThan(try XCTUnwrap(list.layoutAttributesForItem(at: below)).frame.height, 44)
    }

    @MainActor
    func testTheFoundLineRoundsTheCardOnlyWhileNothingIsBelowIt() {
        typealias Background = SearchCardFoundBackground
        XCTAssertEqual(Background.radius(endsCard: true, heightBelow: 0), Background.cornerRadius)
        XCTAssertEqual(Background.radius(endsCard: true, heightBelow: 10), Background.cornerRadius - 10)
        XCTAssertEqual(Background.radius(endsCard: true, heightBelow: 300), 0)
        XCTAssertEqual(Background.radius(endsCard: false, heightBelow: 0), 0)
    }

    /// A card without "more places" ends in a row without height, and its bottom
    /// corners were square. On the drawn list the bottom corners must be cut as
    /// far in as the top ones, which the system rounds.
    @MainActor
    func testAFoldedCardIsRoundedBelowAsAbove() async throws {
        try await checkCorners(showsBookTitle: true)
    }

    /// The search inside one book: its first place is the card's top edge.
    @MainActor
    func testACardWithoutATitleIsRoundedBelowAsAbove() async throws {
        try await checkCorners(showsBookTitle: false)
    }

    @MainActor
    private func checkCorners(showsBookTitle: Bool) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let item = SearchResultItem(archive: "", tableName: "t", bookId: 1, bookTitle: "ספר", page: 1, part: 1,
                                    attributedText: NSAttributedString(string: "מצוות תפילין"))
        window.rootViewController = UIHostingController(rootView: SearchResultsListView(
            results: [item], showsBookTitle: showsBookTitle, onSelect: { _ in })
            // At the largest sizes the title row is high enough by itself: the test iPhone was left at one, and passed.
            .dynamicTypeSize(.large))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var rows: UICollectionView?
        for _ in 0..<50 where rows?.numberOfSections != 1 {
            try await Task.sleep(for: .milliseconds(100))
            rows = window.rootViewController.flatMap { Self.collectionView(in: $0.view) }
        }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(rows)
        let frames = (0..<list.numberOfItems(inSection: 0)).compactMap {
            list.layoutAttributesForItem(at: IndexPath(item: $0, section: 0))?.frame
        }
        let card = list.convert(try XCTUnwrap(frames.reduce(nil as CGRect?) { $0?.union($1) ?? $1 }), to: window)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        // Points from the card's left edge until its own colour begins, four points inside the edge. Nearer the
        // edge the curve is so flat that a card ending on part of a point gave 19 below and 26 above.
        func cut(at y: CGFloat) throws -> Double {
            let row = Int((y * 3).rounded(.down)), left = Int((card.minX * 3).rounded())
            let inside = try XCTUnwrap(Self.pixel(image, x: Int(card.midX * 3), y: row))
            return Double(try XCTUnwrap((0..<180).first { Self.pixel(image, x: left + $0, y: row) == inside })) / 3
        }
        let top = try cut(at: card.minY + 4), bottom = try cut(at: card.maxY - 4)
        XCTAssertGreaterThan(top, 5)
        XCTAssertEqual(bottom, top, accuracy: 2, "card \(card)")
    }

    /// The system limits a cell's corners to half its height. The one-line title and "more places" rows were lower
    /// than twice the card's radius, so their corners were smaller than those at the card's other end.
    @MainActor
    func testTheCardsFirstAndLastRowsHaveRoomForItsCorners() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let items = (1...SearchResultBookSection.foldingThreshold + 1).map {
            SearchResultItem(archive: "", tableName: "t", bookId: 1, bookTitle: "ספר", page: $0, part: 1,
                             attributedText: NSAttributedString(string: "מצוות תפילין"))
        }
        window.rootViewController = UIHostingController(rootView: SearchResultsListView(results: items, onSelect: { _ in })
            .dynamicTypeSize(.large))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var rows: UICollectionView?
        for _ in 0..<50 where rows?.numberOfSections != 1 {
            try await Task.sleep(for: .milliseconds(100))
            rows = window.rootViewController.flatMap { Self.collectionView(in: $0.view) }
        }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(rows)
        // The title, the rows of the places shown, then "more places".
        let last = 1 + SearchResultBookSection.foldedCount * SearchResultPlacePart.allCases.count
        XCTAssertEqual(list.numberOfItems(inSection: 0), last + 1)
        for item in [0, last] {
            let row = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: item, section: 0)))
            XCTAssertGreaterThanOrEqual(row.frame.height, 2 * SearchCardFoundBackground.cornerRadius - 0.5, "row \(item)")
        }
    }

    /// Places of one book ran into each other: the next place's first row hid the
    /// line between them. There is one line between two places, inset by the text
    /// margin, and none inside a place.
    @MainActor
    func testALineSeparatesTwoPlacesOfOneBook() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let items = [1, 2].map {
            SearchResultItem(archive: "", tableName: "t", bookId: 1, bookTitle: "ספר", page: $0, part: 1,
                             attributedText: NSAttributedString(string: "מצוות תפילין"))
        }
        window.rootViewController = UIHostingController(rootView: SearchResultsListView(results: items, onSelect: { _ in }))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var rows: UICollectionView?
        for _ in 0..<50 where rows?.numberOfSections != 1 {
            try await Task.sleep(for: .milliseconds(100))
            rows = window.rootViewController.flatMap { Self.collectionView(in: $0.view) }
        }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(rows)
        // The title, then the rows of each place.
        let parts = SearchResultPlacePart.allCases.count
        XCTAssertEqual(list.numberOfItems(inSection: 0), 1 + 2 * parts)
        func top(_ item: Int) throws -> CGPoint {
            let frame = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: item, section: 0))).frame
            return list.convert(CGPoint(x: frame.midX, y: frame.minY), to: window)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        // The middle of the row holds no words, so any other colour there is a line.
        func hasLine(at point: CGPoint) throws -> Bool {
            let colours = try (-6...6).map { try XCTUnwrap(Self.pixel(image, x: Int(point.x * 3), y: Int(point.y * 3) + $0)) }
            return Set(colours).count > 1
        }
        XCTAssertTrue(try hasLine(at: top(1 + parts)), "No line between the two places")
        XCTAssertFalse(try hasLine(at: top(1)), "A line under the book's name")
        let found = try XCTUnwrap(SearchResultPlacePart.allCases.firstIndex(of: .found))
        XCTAssertFalse(try hasLine(at: top(1 + found)), "A line inside a place")
    }

    private static func pixel(_ image: UIImage, x: Int, y: Int) -> [UInt8]? {
        guard let source = image.cgImage?.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return bytes
    }

    @MainActor
    private static func collectionView(in view: UIView) -> UICollectionView? {
        view as? UICollectionView ?? view.subviews.lazy.compactMap { collectionView(in: $0) }.first
    }
}
