#if os(iOS)
import SwiftUI

/// A measured, ordered column layout for real native text blocks. The first
/// column is at the reading-leading edge; Hebrew thus flows right-to-left.
struct LibraryStudyColumns: Layout {
    /// Which commentary stands in which column. Once everything has loaded the
    /// division stays: opening one comment must not move the others.
    final class Division: @unchecked Sendable {
        fileprivate var key = ""
        fileprivate var isFinal = false
        fileprivate var ranges: [Range<Int>] = []
    }

    var count: Int
    var spacing: CGFloat = 20
    var division: Division?
    /// The content and type size that the division belongs to.
    var key = ""
    var isLoaded = false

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
            // SwiftUI mirrors a custom Layout's child x positions in RTL.
            // Keep these coordinates logical so Hebrew is mirrored once.
            let x = bounds.minX + CGFloat(column) * (cache.columnWidth + spacing)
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
        let current = "\(key)|\(columns)|\(subviews.count)|\(Int(cache.width))"
        if let division, division.isFinal, division.key == current {
            cache.ranges = division.ranges
        } else {
            cache.ranges = LibraryStudyColumnPlan.partition(heights: cache.sizes.map { Double($0.height) },
                                                           columns: columns, spacing: Double(spacing))
            division?.key = current
            division?.ranges = cache.ranges
            division?.isFinal = isLoaded
        }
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
    let sourceIsCurrent: () -> Bool
    @State private var overscroll: CGFloat = 0
    @State private var interacting = false
    @State private var interactionIsCurrent: (() -> Bool)?
    /// The original reader's distance.
    private static let threshold: CGFloat = 80

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                CGFloat(LibraryStudyScrollGeometry.overscroll(
                    offset: Double(geometry.contentOffset.y), contentHeight: Double(geometry.contentSize.height),
                    viewportHeight: Double(geometry.containerSize.height), topInset: Double(geometry.contentInsets.top),
                    bottomInset: Double(geometry.contentInsets.bottom)))
            } action: { _, value in
                guard sourceIsCurrent() else { resetInteraction(); return }
                if interacting {
                    guard interactionIsCurrent?() == true else { resetInteraction(); return }
                    overscroll = value
                }
            }
            .onScrollPhaseChange { old, new in
                guard sourceIsCurrent() else { resetInteraction(); return }
                if new == .interacting {
                    interacting = true; overscroll = 0
                    interactionIsCurrent = sourceIsCurrent
                }
                if old == .interacting, new != .interacting {
                    let released = overscroll
                    let releaseIsCurrent = interactionIsCurrent?() == true
                    resetInteraction()
                    guard releaseIsCurrent else { return }
                    if released <= -Self.threshold { reader.goToPrevPage() }
                    else if released >= Self.threshold { reader.goToNextPage() }
                }
            }
            .onDisappear { resetInteraction() }
            .overlay(alignment: .top) { indicator(.prev, distance: -overscroll) }
            .overlay(alignment: .bottom) { indicator(.next, distance: overscroll) }
            .sensoryFeedback(.impact, trigger: abs(overscroll) >= Self.threshold) { _, isArmed in isArmed }
    }

    private func indicator(_ direction: PullDirection, distance: CGFloat) -> some View {
        PullNavigationIndicator(direction: direction, progress: max(0, distance) / Self.threshold)
            .frame(width: 160, height: 44)
            .padding(8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func resetInteraction() {
        interacting = false; overscroll = 0; interactionIsCurrent = nil
    }
}
#endif
