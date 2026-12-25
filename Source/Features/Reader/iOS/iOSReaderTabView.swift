import SwiftUI

struct iOSReaderTabView: View {
    @Environment(iOSNavigationManager.self) var bManager
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.maayanotReturnToLibrary) private var returnToLibrary
    @Environment(\.readerHasRoomForStudyButtons) private var showsStudyButtons
    @State private var readerWidth: CGFloat = 0
    @Binding var columnVisibility: NavigationSplitViewVisibility
    @Binding var preferredCompactColumn: NavigationSplitViewColumn
    private let usesToolbarDocumentTabs: Bool

    init(
        columnVisibility: Binding<NavigationSplitViewVisibility> = .constant(.all),
        preferredCompactColumn: Binding<NavigationSplitViewColumn> = .constant(.detail),
        usesToolbarDocumentTabs: Bool = true
    ) {
        self._columnVisibility = columnVisibility
        self._preferredCompactColumn = preferredCompactColumn
        self.usesToolbarDocumentTabs = usesToolbarDocumentTabs
    }

    private var activeTab: iOSNavigationManager.ReaderTab? {
        bManager.openTabs.first(where: { $0.id == bManager.activeTabId }) ?? bManager.openTabs.first
    }

    private var isRegularLayout: Bool {
        horizontalSizeClass == .regular
    }

    private func tabsRoom(for tab: iOSNavigationManager.ReaderTab) -> CGFloat? {
        ReaderTabsRoom(
            readerWidth: readerWidth,
            sidebarIsOpen: columnVisibility != .detailOnly,
            hasBackButton: returnToLibrary != nil,
            hasStudyButtons: showsStudyButtons,
            hasSearchMarks: tab.viewModel.hasActiveSearchHighlight,
            studyPanelIsOpen: tab.viewModel.readerInspectorVisible
        ).width
    }

    var body: some View {
        Group {
            if let activeTab {
                iOSReaderWorkspaceView(
                    book: activeTab.book,
                    viewModel: activeTab.viewModel,
                    initialContentId: activeTab.initialContentId,
                    libraryColumnVisibility: $columnVisibility,
                    preferredCompactColumn: $preferredCompactColumn
                )
                .id(activeTab.id)
                .toolbar {
                    if usesToolbarDocumentTabs, bManager.openTabs.count > 1 {
                        if isRegularLayout || MaktabahApp.isIpad {
                            ToolbarItem(placement: .principal) {
                                ReaderTabsView(room: tabsRoom(for: activeTab))
                            }
                        } else {
                            ToolbarItem(placement: .topBarTrailing) {
                                ReaderTabsView()
                            }
                        }
                    }
                }
            } else {
                ThemeView {
                    VStack(spacing: 16) {
                        Image(systemName: "book.closed")
                            .font(.system(size: 64))
                            .foregroundColor(.secondary)
                        Text(.Library.selectBookToRead)
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }
                }
                .modifier(MaktabahNativeRoutingSurface(kind: .emptyReader))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { readerWidth = $0 }
    }
}
