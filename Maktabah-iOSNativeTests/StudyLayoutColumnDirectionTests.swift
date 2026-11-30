import XCTest
import SwiftUI
import UIKit
@testable import Maktabah

/// Regression for manually mirroring x coordinates that SwiftUI already flips
/// in an RTL Layout. This hosts the actual production Layout and measures real
/// UIKit descendant frames; it does not reproduce or invoke its partition code.
final class StudyLayoutColumnDirectionTests: XCTestCase {
    @MainActor
    func testActualColumnsPreserveRTLAndLTROrderWithoutChangingTextDirection() async throws {
        executionTimeAllowance = 30
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
                                 "Run in the existing genuine iOS application host")
        for count in [2, 3] {
            for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                try await verify(count: count, direction: direction, scene: scene)
            }
        }
    }

    @MainActor
    private func verify(count: Int, direction: LayoutDirection, scene: UIWindowScene) async throws {
        let spacing: CGFloat = 20
        let rowHeight: CGFloat = 44
        let width = min(720, scene.coordinateSpace.bounds.width - 40)
        XCTAssertGreaterThan(width, 200, "A real native hosting viewport is required")
        // Equal measured rows give one unambiguous optimum: two consecutive
        // rows in each column. The independent oracle is their physical order.
        let root = LibraryStudyColumns(count: count, spacing: spacing) {
            ForEach(0..<(count * 2), id: \.self) { index in
                StudyColumnDirectionProbe(index: index, height: rowHeight)
            }
        }
        .frame(width: width, height: rowHeight * 2 + spacing, alignment: .topLeading)
        .environment(\.layoutDirection, direction)
        let host = UIHostingController(rootView: root)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        // A separate non-key window leaves the application's existing scene,
        // key window, navigation and reading settings intact.
        window.isHidden = false
        addTeardownBlock {
            await MainActor.run {
                window.isHidden = true
                window.rootViewController = nil
            }
        }
        defer { window.isHidden = true; window.rootViewController = nil }
        host.loadViewIfNeeded()

        var previous: [CGRect] = []
        var stable = false
        var probes: [StudyColumnDirectionLabel] = []
        for _ in 0..<150 {
            window.setNeedsLayout(); window.layoutIfNeeded()
            host.view.setNeedsLayout(); host.view.layoutIfNeeded()
            probes = labels(in: host.view).sorted { $0.logicalIndex < $1.logicalIndex }
            let frames = probes.map { $0.convert($0.bounds, to: window) }
            let ready = probes.count == count * 2
                && probes.allSatisfy { $0.window === window && $0.observedDirection != nil }
                && frames.allSatisfy { !$0.isEmpty && !$0.isInfinite && !$0.isNull }
            if ready && frames == previous { stable = true; break }
            previous = frames
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(stable, "The genuine SwiftUI/UIKit hierarchy must finish layout")
        XCTAssertEqual(probes.map(\.logicalIndex), Array(0..<(count * 2)), "Each real subview appears exactly once")
        guard stable, probes.count == count * 2 else { throw LayoutFailure.unmountedHierarchy }
        let frames = probes.map { $0.convert($0.bounds, to: window) }
        let name = direction == .rightToLeft ? "RTL" : "LTR"
        let evidence: [[String: Any]] = zip(probes, frames).map { label, frame in
            ["index": label.logicalIndex, "text": label.text ?? "",
             "inheritedDirection": label.observedDirection == .rightToLeft ? "RTL" : "LTR",
             "x": Double(frame.minX), "y": Double(frame.minY),
             "width": Double(frame.width), "height": Double(frame.height)]
        }
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: [
            "columns": count, "direction": name, "measuredSubviews": evidence,
            "productionLayout": "LibraryStudyColumns", "oracle": "actual-native-frames"
        ], options: [.prettyPrinted, .sortedKeys]), uniformTypeIdentifier: "public.json")
        attachment.name = "study-columns-\(count)-\(name)-native-frames"
        attachment.lifetime = .keepAlways; add(attachment)

        let columnWidth = (width - CGFloat(count - 1) * spacing) / CGFloat(count)
        for (index, probe) in probes.enumerated() {
            XCTAssertEqual(probe.observedDirection, direction, "Layout must preserve each child's original text environment")
            XCTAssertEqual(probe.textAlignment, .natural, "Column placement must not force text alignment")
            // SwiftUI sets the UIKit semantic attribute while bridging its
            // environment; verify the resulting direction, not that attribute's default.
            let expectedDirection: UIUserInterfaceLayoutDirection = direction == .rightToLeft ? .rightToLeft : .leftToRight
            XCTAssertEqual(probe.effectiveUserInterfaceLayoutDirection, expectedDirection,
                           "Native text keeps the actual requested reading direction")
            XCTAssertEqual(probe.text, StudyColumnDirectionProbe.text(index), "Hebrew and mixed-direction text remains unchanged")
            XCTAssertEqual(frames[index].width, columnWidth, accuracy: 0.5, "The real measured width reaches the child")
            XCTAssertEqual(frames[index].height, rowHeight, accuracy: 0.5)
        }
        for column in 0..<count {
            let first = frames[column * 2], second = frames[column * 2 + 1]
            XCTAssertEqual(first.minX, second.minX, accuracy: 0.5, "Consecutive rows share their logical column")
            XCTAssertEqual(first.minY, frames[0].minY, accuracy: 0.5, "All columns start at the same physical top")
            XCTAssertEqual(second.minY - first.maxY, spacing, accuracy: 0.5, "Reading order flows down each column")
            if column > 0 {
                let preceding = frames[(column - 1) * 2]
                if direction == .rightToLeft {
                    XCTAssertLessThan(first.maxX, preceding.minX, "Logical columns must advance physically right-to-left")
                    XCTAssertEqual(preceding.minX - first.maxX, spacing, accuracy: 0.5)
                } else {
                    XCTAssertGreaterThan(first.minX, preceding.maxX, "Logical columns must advance physically left-to-right")
                    XCTAssertEqual(first.minX - preceding.maxX, spacing, accuracy: 0.5)
                }
            }
        }
        let firstColumn = frames[0]
        let edge = direction == .rightToLeft ? frames.map(\.maxX).max()! : frames.map(\.minX).min()!
        XCTAssertEqual(direction == .rightToLeft ? firstColumn.maxX : firstColumn.minX, edge, accuracy: 0.5,
                       "The first logical column occupies the native reading-leading edge")
        for first in frames.indices {
            for second in frames.indices where second > first {
                XCTAssertFalse(frames[first].intersects(frames[second]), "No actual native subviews overlap")
            }
        }
    }

    @MainActor
    private func labels(in view: UIView) -> [StudyColumnDirectionLabel] {
        if let label = view as? StudyColumnDirectionLabel { return [label] }
        return view.subviews.flatMap { labels(in: $0) }
    }

    private enum LayoutFailure: Error { case unmountedHierarchy }
}

@MainActor
private final class StudyColumnDirectionLabel: UILabel {
    var logicalIndex = -1
    var observedDirection: LayoutDirection?
}

/// Only the measured content is deterministic. Placement, mirroring, proposal
/// propagation and environment inheritance are performed by real SwiftUI.
@MainActor
private struct StudyColumnDirectionProbe: UIViewRepresentable {
    let index: Int
    let height: CGFloat

    static func text(_ index: Int) -> String { "מקור \(index) — Source \(index)" }

    func makeUIView(context: Context) -> StudyColumnDirectionLabel {
        let label = StudyColumnDirectionLabel()
        label.textAlignment = .natural
        label.semanticContentAttribute = .unspecified
        label.font = .systemFont(ofSize: 16)
        label.numberOfLines = 1
        return label
    }

    func updateUIView(_ label: StudyColumnDirectionLabel, context: Context) {
        label.logicalIndex = index
        label.observedDirection = context.environment.layoutDirection
        label.text = Self.text(index)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: StudyColumnDirectionLabel, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 100, height: height)
    }
}
