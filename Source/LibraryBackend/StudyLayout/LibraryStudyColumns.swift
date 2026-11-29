#if os(iOS)
import SwiftUI

/// A measured, ordered column layout for real native text blocks. The first
/// column is at the reading-leading edge; Hebrew thus flows right-to-left.
struct LibraryStudyColumns: Layout {
    var count: Int
    var direction: LayoutDirection
    var spacing: CGFloat = 20

    struct Cache {
        var width: CGFloat = 0
        var columnWidth: CGFloat = 0
        var sizes: [CGSize] = []
        var ranges: [Range<Int>] = []
        var height: CGFloat = 0
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        measure(width: proposal.width ?? 320, subviews: subviews, cache: &cache)
        return CGSize(width: cache.width, height: cache.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        if cache.width != bounds.width || cache.sizes.count != subviews.count {
            measure(width: bounds.width, subviews: subviews, cache: &cache)
        }
        for (column, range) in cache.ranges.enumerated() {
            let physical = LibraryStudyColumnPlan.physicalColumnIndex(logicalIndex: column,
                count: cache.ranges.count, rightToLeft: direction == .rightToLeft)
            let x = bounds.minX + CGFloat(physical) * (cache.columnWidth + spacing)
            var y = bounds.minY
            for index in range {
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: cache.columnWidth, height: cache.sizes[index].height))
                y += cache.sizes[index].height + spacing
            }
        }
    }

    private func measure(width: CGFloat, subviews: Subviews, cache: inout Cache) {
        let columns = max(1, min(count, subviews.count))
        cache.width = width.isFinite ? max(1, width) : 320
        cache.columnWidth = max(1, (cache.width - CGFloat(columns - 1) * spacing) / CGFloat(columns))
        cache.sizes = subviews.map { $0.sizeThatFits(.init(width: cache.columnWidth, height: nil)) }
        cache.ranges = LibraryStudyColumnPlan.partition(heights: cache.sizes.map { Double($0.height) },
                                                       columns: columns, spacing: Double(spacing))
        cache.height = cache.ranges.map { range in
            range.reduce(CGFloat(0)) { $0 + cache.sizes[$1].height } + CGFloat(max(0, range.count - 1)) * spacing
        }.max() ?? 0
    }
}

struct LibraryStudyPaneDivider: View {
    let totalWidth: CGFloat
    let sign: CGFloat
    @Binding var fraction: Double
    @State private var start: Double?

    var body: some View {
        Divider()
            .overlay { Capsule().fill(.secondary.opacity(0.5)).frame(width: 3, height: 32) }
            .frame(width: 16)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2)
                .onChanged { value in
                    if start == nil { start = fraction }
                    fraction = min(0.34, max(0.16, (start ?? fraction) + Double(sign * value.translation.width / max(1, totalWidth))))
                }
                .onEnded { _ in start = nil })
            .accessibilityElement()
            .accessibilityLabel(StudyWorkspaceText(locale: .current)("Commentary pane width", "רוחב אזור הפירוש"))
            .accessibilityValue("\(Int(fraction * 100))%")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: fraction = min(0.34, fraction + 0.02)
                case .decrement: fraction = max(0.16, fraction - 0.02)
                @unknown default: break
                }
            }
    }
}

/// Native ScrollView geometry provides one release decision per pull. A
/// cancelled pull that returns within its edge does not navigate.
struct LibraryStudyPullNavigation: ViewModifier {
    let reader: ReaderViewModel
    @State private var overscroll: CGFloat = 0
    @State private var interacting = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                CGFloat(LibraryStudyScrollGeometry.overscroll(
                    offset: Double(geometry.contentOffset.y), contentHeight: Double(geometry.contentSize.height),
                    viewportHeight: Double(geometry.containerSize.height), topInset: Double(geometry.contentInsets.top),
                    bottomInset: Double(geometry.contentInsets.bottom)))
            } action: { _, value in
                if interacting { overscroll = value }
            }
            .onScrollPhaseChange { old, new in
                if new == .interacting { interacting = true; overscroll = 0 }
                if old == .interacting, new != .interacting {
                    interacting = false
                    let released = overscroll; overscroll = 0
                    if released < -110 { reader.goToPrevPage() }
                    else if released > 110 { reader.goToNextPage() }
                }
            }
    }
}
#endif
