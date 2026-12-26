import SwiftUI
import UIKit
import XCTest
@testable import Maayanot

/// The iPad reader's book tabs end where the bar's buttons begin, and the open book's tab is whole. In build 16 the
/// strip ran on under the buttons in portrait, with the study panel or the contents open, and hid the open tab.
@MainActor
final class ReaderTabsRoomTests: XCTestCase {
    private typealias Reader = (label: String, room: ReaderTabsRoom, leadingEnd: CGFloat, trailingEnd: CGFloat)

    /// How far the buttons reach from each side of the reader, in points, read from the pictures of builds 14 to 16.
    private let readers: [Reader] = [
        ("portrait", .init(readerWidth: 834), 232, 173),
        ("portrait, search marks", .init(readerWidth: 834, hasSearchMarks: true), 232, 229),
        ("portrait, study panel", .init(readerWidth: 834, studyPanelIsOpen: true), 232, 307),
        ("portrait, study panel, search marks",
         .init(readerWidth: 834, hasSearchMarks: true, studyPanelIsOpen: true), 232, 363),
        ("portrait, contents", .init(readerWidth: 524, sidebarIsOpen: true, hasStudyButtons: false), 54, 173),
        ("landscape, study panel", .init(readerWidth: 1210, studyPanelIsOpen: true), 232, 307),
    ]

    func testTheRoomEndsWhereTheButtonsBegin() throws {
        for reader in readers {
            let width = try XCTUnwrap(reader.room.width)
            let free = reader.room.readerWidth - reader.leadingEnd - reader.trailingEnd
            XCTAssertLessThanOrEqual(width, free, "under the buttons: \(reader.label)")
            XCTAssertGreaterThan(width, free - 60, "room is wasted: \(reader.label)")
        }
        XCTAssertNil(ReaderTabsRoom(readerWidth: 0).width)
        XCTAssertEqual(ReaderTabItemView.nameWidth(room: nil), 250)
    }

    private func tab(_ id: Int, _ name: String) -> iOSNavigationManager.ReaderTab {
        let book = BooksData(id: id, book: name, archive: 0, muallif: 1)
        return .init(id: UUID(), book: book, initialContentId: nil, viewModel: ReaderViewModel(book: book))
    }

    private func views<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        (view as? V).map { [$0] } ?? view.subviews.flatMap { views(type, in: $0) }
    }

    /// Its own width, as a horizontal scroll view asks for it: offered more room, every name grows to its limit.
    /// A navigation bar draws symbols at the large scale, here the open tab's "x".
    private func itemWidth(_ tab: iOSNavigationManager.ReaderTab, isActive: Bool, room: CGFloat) -> CGFloat {
        UIHostingController(rootView: ReaderTabItemView(
            tab: tab, isActive: isActive, nameWidth: ReaderTabItemView.nameWidth(room: room), onSelect: {}, onClose: {}
        ).fixedSize().imageScale(.large)).sizeThatFits(in: CGSize(width: 10_000, height: 100)).width
    }

    /// The strip in a real navigation bar, first with nothing open and then in the narrower room.
    func testTheOpenTabIsInsideTheRoomWhenItNarrows() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone has no book tabs")
        let hebrew = ["שמות", "ויקרא", "עירובין", "משנה דמאי", "בראשית", "פניני הלכה, תפילה",
                      "אור שמח על משנה תורה, הלכות תפילה וברכת כהנים", "משנה אבות"]
        let english = ["Exodus", "Leviticus", "Eruvin", "Mishnah Demai", "Genesis", "Peninei Halakhah, Prayer",
                       "Or Sameach on Mishneh Torah, Prayer and the Priestly Blessing", "Pirkei Avot"]
        let wide = try XCTUnwrap(readers[0].room.width)
        for (names, rightToLeft) in [(hebrew, true), (english, false)] {
            for active in [0, 4, 6, 7] {
                let manager = iOSNavigationManager()
                manager.temporaryLibrarySession = true
                defer { BackendCoordinator.shared.removeSwitchParticipant(manager) }
                let tabs = names.enumerated().map { tab(9_300 + $0.offset, $0.element) }
                manager.openTabs = tabs
                manager.activeTabId = tabs[active].id
                func root(_ room: CGFloat) -> some View {
                    NavigationStack {
                        Color.clear.navigationBarTitleDisplayMode(.inline).toolbar {
                            ToolbarItem(placement: .principal) { ReaderTabsView(room: room) }
                        }
                    }
                    .environment(manager)
                    .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
                }
                let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
                let window = UIWindow(windowScene: scene)
                window.frame = CGRect(x: 0, y: 0, width: 834, height: 700)
                let host = UIHostingController(rootView: root(wide))
                window.rootViewController = host
                window.makeKeyAndVisible()
                defer { window.isHidden = true }
                try await Task.sleep(for: .milliseconds(600))
                for reader in readers {
                    let room = try XCTUnwrap(reader.room.width)
                    host.rootView = root(room)
                    try await Task.sleep(for: .milliseconds(600))
                    let label = "\(names[active]), \(reader.label), right to left \(rightToLeft)"
                    let bar = try XCTUnwrap(views(UINavigationBar.self, in: window).first)
                    let strip = try XCTUnwrap(views(UIScrollView.self, in: bar).first, "no strip: \(label)")
                    XCTAssertLessThanOrEqual(strip.bounds.width, room + 1, "the strip is wider than its room: \(label)")

                    // The same sums the strip's stack does: margins of 4 and gaps of 4.
                    let widths = tabs.enumerated().map { itemWidth($0.element, isActive: $0.offset == active, room: room) }
                    let total = widths.reduce(8, +) + 4 * CGFloat(tabs.count - 1)
                    XCTAssertEqual(strip.contentSize.width, total, accuracy: 3, "the tabs were measured wrongly: \(label)")
                    let before = 4 + widths.prefix(active).reduce(0, +) + 4 * CGFloat(active)
                    let left = rightToLeft ? total - before - widths[active] : before
                    XCTAssertGreaterThanOrEqual(left, strip.contentOffset.x - 2, "cut on the left: \(label)")
                    XCTAssertLessThanOrEqual(left + widths[active], strip.contentOffset.x + strip.bounds.width + 2,
                                             "cut on the right: \(label)")
                }
            }
        }
    }
}
