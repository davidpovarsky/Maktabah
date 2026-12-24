//
//  ReaderTabItemView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 28/05/26.
//

import SwiftUI

struct ReaderTabsView: View {
    @Environment(iOSNavigationManager.self) var bManager
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.chavrusaReaderNavigationChromeVisible) private var chromeVisible
    @State private var stripWidth: CGFloat = 0

    private var isCompactHeight: Bool {
        verticalSizeClass == .compact
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(bManager.openTabs, id: \.id) { tab in
                        ReaderTabItemView(
                            tab: tab,
                            isActive: bManager.activeTabId == tab.id,
                            isCompactHeight: isCompactHeight,
                            nameWidth: ReaderTabItemView.nameWidth(strip: stripWidth),
                            onSelect: {
                                bManager.selectTab(id: tab.id)
                                scrollToTab(tab.id, proxy: proxy)
                            },
                            onClose: { bManager.closeTab(id: tab.id) }
                        )
                        .id(tab.id)
                    }
                }
                .padding(.horizontal, 4)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .padding(.vertical, isCompactHeight ? 2 : 4)
            .background(Color(.systemBackground).opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 30))
            .accessibilityIdentifier(chromeVisible == nil ? "" : "reader-document-tabs")
            // The enabled iPad host can collapse the original strip. Nil
            // preserves the original phone and feature-off sizing policy.
            .frame(height: chromeVisible == false ? 0 : nil)
            .opacity(chromeVisible == false ? 0 : 1)
            .clipped()
            .allowsHitTesting(chromeVisible != false)
            .accessibilityHidden(chromeVisible == false)
            .onAppear {
                if let activeId = bManager.activeTabId {
                    DispatchQueue.main.async {
                        proxy.scrollTo(activeId, anchor: .center)
                    }
                }
            }
            .onChange(of: bManager.activeTabId) { _, newActiveId in
                guard let newActiveId else { return }
                scrollToTab(newActiveId, proxy: proxy)
            }
            // Opening the sidebar narrows the strip, and a scroll view keeps its offset. Only a new
            // width moves it: the reader's own scrolling of the strip stays as it is.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                stripWidth = width
                guard let activeId = bManager.activeTabId else { return }
                proxy.scrollTo(activeId, anchor: .center)
            }
        }
    }

    private func scrollToTab(_ id: UUID, proxy: ScrollViewProxy) {
        withAnimation(.easeInOut(duration: 0.25)) {
            proxy.scrollTo(id, anchor: .center)
        }
    }
}

struct ReaderTabItemView: View {
    let tab: iOSNavigationManager.ReaderTab
    let isActive: Bool
    var isCompactHeight: Bool = false
    var nameWidth: CGFloat = 250
    let onSelect: () -> Void
    let onClose: () -> Void

    /// Beside the study panel the strip is narrower than a long name: the tab was cut at both ends, with its
    /// close button and without a "…". 60 pt are the close button, the gaps and the margins.
    static func nameWidth(strip: CGFloat) -> CGFloat {
        strip > 0 ? min(250, max(60, strip - 60)) : 250
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            if isActive {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: isCompactHeight ? 9 : 10, weight: .medium))
                        .foregroundColor(.white)
                        .padding(isCompactHeight ? 2 : 3)
                        .background(Color.secondary.opacity(0.7))
                        .clipShape(Circle())
                }
                .accessibilityLabel(String(localized: "Close Tab"))
                .accessibilityIdentifier("reader-close-document-tab-" + tab.id.uuidString)
                .help(String(localized: "Close Tab"))
                .buttonStyle(.plain)
            }

            Button(action: onSelect) {
                Text(tab.book.shownTitle)
                    .fontWeight(isActive ? .medium : .regular)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: nameWidth)
                    .foregroundColor(
                        isActive
                            ? Color.accentColor
                            : .primary
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("reader-document-tab-" + tab.id.uuidString)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, isCompactHeight ? 3 : 6)
        .background(
            isActive
                ? Color(uiColor: .tertiarySystemFill)
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    let bManager = iOSNavigationManager()
    let mockBook1 = BooksData(id: 1, book: "صحيح البخاري", archive: 0, muallif: 1)
    let mockBook2 = BooksData(id: 2, book: "صحيح المسلم", archive: 0, muallif: 2)

    let mockViewModel1 = ReaderViewModel(book: mockBook1)
    let mockViewModel2 = ReaderViewModel(book: mockBook2)

    let mockTab1 = iOSNavigationManager.ReaderTab(id: UUID(), book: mockBook1, initialContentId: nil, viewModel: mockViewModel1)
    let mockTab2 = iOSNavigationManager.ReaderTab(id: UUID(), book: mockBook2, initialContentId: nil, viewModel: mockViewModel2)

    bManager.openTabs = [mockTab1, mockTab2]
    bManager.activeTabId = mockTab1.id

    return ReaderTabsView()
        .environment(bManager)
        .padding()
}
