import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

/// The contents screen shows its structure picker (Chapters / Parasha) when a work has more than one
/// structure: visible, with a height, and not under the navigation bar. Both when the structures are there
/// from the start and when they arrive after the screen has appeared.
@MainActor
final class TOCStructurePickerLayoutTests: XCTestCase {
    private func model() -> BookTOCViewModel {
        let model = BookTOCViewModel(connFactory: { BookConnection() })
        let nodes = (1...3).map { TOCNode(backendTitle: "Chapter \($0)", level: 1, sub: 0, id: 9_000 + $0) }
        model.tocNodes = nodes
        model.loadingStatus = .loaded
        return model
    }

    private let structures = [
        LibraryNavigationStructure(id: "primary", title: "Chapters", nodes: []),
        LibraryNavigationStructure(id: "Parasha", title: "Parasha", nodes: []),
    ]

    private func host(_ model: BookTOCViewModel, embedsNavigationStack: Bool) -> (UIWindow, UIViewController) {
        let view = iOSTOCView(tocViewModel: model, selectedId: nil, bookTitle: "Exodus",
                              embedsNavigationStack: embedsNavigationStack, onSelect: { (_: Int) in })
        // iOSTOCView reads the app's navigation manager from the environment, as in the app.
        let manager = iOSNavigationManager()
        let root: AnyView = embedsNavigationStack ? AnyView(view.environment(manager))
            : AnyView(NavigationStack { view }.environment(manager))
        let controller = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        return (window, controller)
    }

    private func picker(in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == "toc-structure-picker" || view is UISegmentedControl { return view }
        for subview in view.subviews { if let found = picker(in: subview) { return found } }
        return nil
    }

    private func navigationBarBottom(in view: UIView) -> CGFloat {
        var bottom: CGFloat = 0
        func walk(_ v: UIView) {
            if let bar = v as? UINavigationBar, !bar.isHidden { bottom = max(bottom, bar.convert(bar.bounds, to: nil).maxY) }
            v.subviews.forEach(walk)
        }
        walk(view)
        return bottom
    }

    private func assertPickerVisible(_ window: UIWindow, _ label: String) async throws {
        var found: UIView?
        for _ in 0..<30 where found == nil {
            try await Task.sleep(for: .milliseconds(100))
            window.layoutIfNeeded()
            found = picker(in: window)
        }
        let control = try XCTUnwrap(found, "\(label): no structure picker in the contents screen")
        let frame = control.convert(control.bounds, to: nil)
        print("TOC-PICKER \(label): frame \(frame), bar bottom \(navigationBarBottom(in: window))")
        XCTAssertGreaterThan(frame.height, 0, "\(label): the picker has no height")
        XCTAssertGreaterThanOrEqual(frame.minY + 0.5, navigationBarBottom(in: window), "\(label): the picker is under the bar")
        XCTAssertTrue(window.bounds.intersects(frame), "\(label): the picker is off screen")
    }

    func testPickerShowsWhenStructuresAreThereFromTheStart() async throws {
        for embeds in [true, false] {
            let model = model()
            model.navigationStructures = structures
            model.selectedStructureID = "primary"
            let (window, _) = host(model, embedsNavigationStack: embeds)
            defer { window.isHidden = true }
            try await assertPickerVisible(window, "from the start, embedsNavigationStack \(embeds)")
        }
    }

    func testPickerShowsWhenStructuresArriveAfterTheScreenAppeared() async throws {
        for embeds in [true, false] {
            let model = model()
            let (window, _) = host(model, embedsNavigationStack: embeds)
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(300))
            model.navigationStructures = structures
            model.selectedStructureID = "primary"
            try await assertPickerVisible(window, "arriving later, embedsNavigationStack \(embeds)")
        }
    }
}
