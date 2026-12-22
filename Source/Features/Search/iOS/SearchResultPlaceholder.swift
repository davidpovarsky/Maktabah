import SwiftUI

enum SearchPlaceholderTiming {
    /// A faster load shows no placeholder at all.
    static let delay = Duration.milliseconds(300)
    /// One that did appear stays long enough not to flash.
    static let minimum = Duration.milliseconds(400)
}

/// One light band that sweeps over the bars of a card in reading direction.
struct SearchPlaceholderShimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    TimelineView(.animation(paused: !isVisible || scenePhase != .active)) { context in
                        let phase = context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 1.4) / 1.4
                        GeometryReader { proxy in
                            LinearGradient(colors: [.clear, .white.opacity(colorScheme == .dark ? 0.16 : 0.55), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .offset(x: proxy.size.width * (phase * 2 - 1))
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
                    .mask { content }
                    .allowsHitTesting(false)
                }
            }
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
    }
}

/// A bar as wide as a part of its line and as high as real text of `font`.
struct SearchPlaceholderBar: View {
    let width: CGFloat
    var font: Font = .body

    var body: some View {
        Text(verbatim: " ")
            .font(font)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.12))
                        .frame(width: proxy.size.width * width, height: proxy.size.height * 0.6)
                        .frame(maxHeight: .infinity)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Text lines that are still loading, inside a card that is already shown.
struct SearchPlaceholderLines: View {
    let widths: [CGFloat]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(widths.indices, id: \.self) { SearchPlaceholderBar(width: widths[$0]) }
        }
        .modifier(SearchPlaceholderShimmer())
    }
}

/// The shape of one book with one result, with the same fonts and spacing as
/// the real card, so replacing it barely moves the list.
struct SearchPlaceholderCard: View {
    let title: CGFloat
    let lines: [CGFloat]

    /// Five cards of a new search, as many as fill the first screen.
    static let firstPage: [Self] = [
        .init(title: 0.14, lines: [0.96, 0.58]), .init(title: 0.28, lines: [0.72]),
        .init(title: 0.24, lines: [0.96, 0.90, 0.62]), .init(title: 0.40, lines: [0.97, 0.92, 0.48]),
        .init(title: 0.38, lines: [0.95, 0.88, 0.55]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchPlaceholderBar(width: title, font: .headline)
                .padding(.top, 14)
                .padding(.bottom, 4)
            SearchPlaceholderBar(width: 0.18, font: .subheadline)
                .frame(minHeight: 44)
                .padding(.bottom, -6)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(lines.indices, id: \.self) { SearchPlaceholderBar(width: lines[$0]) }
            }
        }
        .modifier(SearchPlaceholderShimmer())
        .padding(.horizontal, 16)
        .padding(.bottom, 13)
        .accessibilityHidden(true)
    }
}

/// The first page of a new search while it loads.
struct SearchPlaceholderList: View {
    var body: some View {
        List {
            ForEach(SearchPlaceholderCard.firstPage.indices, id: \.self) { index in
                Section {
                    SearchPlaceholderCard.firstPage[index]
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.appCellBackground)
                }
            }
        }
        .searchCardList()
        .scrollDisabled(true)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The grouped list both real results and their placeholders use.
    func searchCardList() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(12)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .contentMargins(.top, 4, for: .scrollContent)
            // A folded place's rows above and below its found line have no
            // height (SearchResultPlacePart).
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
    }
}
