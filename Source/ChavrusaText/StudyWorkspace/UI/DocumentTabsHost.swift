import SwiftUI

struct DocumentTabsHost: UIViewControllerRepresentable {
    let tabs: [iOSNavigationManager.ReaderTab]
    let selectedID: UUID?
    let onSelect: (UUID) -> Void
    let onClose: (UUID) -> Void
    let onReorder: (UUID, Int) -> Void
    let backgroundColor: UIColor
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> TabsBarViewController {
        let controller = TabsBarViewController(showsToolbarButtons: false)
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: TabsBarViewController, context: Context) {
        let coordinator = context.coordinator
        let oldIDs = coordinator.model.tabs.map(\.id)
        let selectionChanged = coordinator.model.selectedID != selectedID
        coordinator.parent = self
        let old = Dictionary(uniqueKeysWithValues: coordinator.model.tabs.map { ($0.id, $0) })
        coordinator.model.tabs = tabs.map { tab in
            let item = old[tab.id] ?? ReaderBookTabAdapter(id: tab.id, title: tab.book.book)
            item.title = tab.book.book
            return item
        }
        coordinator.model.selectedID = selectedID
        coordinator.model.onMove = onReorder
        controller.loadViewIfNeeded()
        let localized = StudyWorkspaceText(locale: locale)
        controller.labels = ReaderTabsLabels(
            openBook: localized("Open a book from the library", "פתח ספר מהספרייה"),
            allTabs: localized("All Tabs", "כל הכרטיסיות"),
            closeTab: localized("Close Tab", "סגור כרטיסייה"),
            closeOtherTabs: localized("Close Other Tabs", "סגור כרטיסיות אחרות"),
            closeBookFormat: localized("Close %@", "סגור %@")
        )
        controller.theme = ReaderTabsTheme(tabsBarBackgroundColor: .appSecondaryBackground, omniBarBackgroundColor: backgroundColor)
        // Reader/chrome updates can arrive while the user browses other open
        // books. Only a new selection should move the strip's viewport.
        if oldIDs == tabs.map(\.id) {
            controller.refreshStyleInPlace(tabsModel: coordinator.model, scrollToSelected: selectionChanged)
        } else {
            // A single reload owns membership changes, including 0→1 and N→0. No diffable
            // reconfiguration or asynchronous scroll uses an obsolete item snapshot.
            controller.refresh(tabsModel: coordinator.model, scrollToSelected: selectionChanged)
        }
    }

    final class Coordinator: NSObject, TabsBarDelegate {
        var parent: DocumentTabsHost
        let model = ReaderBookTabsModel()
        init(_ parent: DocumentTabsHost) { self.parent = parent }
        func tabsBar(_ controller: TabsBarViewController, didSelectTabAtIndex index: Int) {
            if let tab = model.get(tabAt: index) { parent.onSelect(tab.id) }
        }
        func tabsBar(_ controller: TabsBarViewController, didRemoveTabAtIndex index: Int) {
            if let tab = model.get(tabAt: index) { parent.onClose(tab.id) }
        }
        func tabsBar(_ controller: TabsBarViewController, didRequestCloseOtherTabsForTabAtIndex index: Int) {
            guard let kept = model.get(tabAt: index) else { return }
            for tab in model.tabs where tab.id != kept.id { parent.onClose(tab.id) }
        }
        // These source-controller actions live in the Safari toolbar in the app.
        func tabsBarDidRequestNewTab(_ controller: TabsBarViewController) {}
        func tabsBarDidRequestTabSwitcher(_ controller: TabsBarViewController) {}
    }
}

struct WorkspaceDocumentTabStrip: View {
    let manager: iOSNavigationManager
    let workspace: StudyWorkspaceNavigationAdapter?
    let chromeVisible: Bool

    private var isVisible: Bool { chromeVisible && !manager.openTabs.isEmpty }

    var body: some View {
        DocumentTabsHost(
            tabs: manager.openTabs,
            selectedID: manager.activeTabId,
            onSelect: { manager.selectTab(id: $0) },
            onClose: { manager.closeTab(id: $0) },
            onReorder: { id, index in
                if manager.temporaryLibrarySession {
                    guard let old = manager.openTabs.firstIndex(where: { $0.id == id }),
                          manager.openTabs.indices.contains(index) else { return }
                    let moved = manager.openTabs.remove(at: old)
                    manager.openTabs.insert(moved, at: index)
                } else {
                    workspace?.reorder(id, to: index, manager: manager)
                }
            },
            backgroundColor: UIColor(Color.appBackground)
        )
        .frame(height: isVisible ? TabsBarViewController.Constants.buttonHeight : 0)
        .opacity(isVisible ? 1 : 0)
        .clipped()
        .allowsHitTesting(isVisible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reader-document-tabs")
        .accessibilityHidden(!isVisible)
    }
}
