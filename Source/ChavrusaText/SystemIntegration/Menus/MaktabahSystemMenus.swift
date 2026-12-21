#if os(iOS)
import UIKit

enum MaktabahSystemMenuCommand: String, CaseIterable {
    case library, search, history, annotations, settings, tableOfContents, newWindow
    case previousSection, nextSection, previousTab, nextTab, closeTab

    var destination: String? {
        switch self {
        case .library: "native.library"
        case .search: "native.search"
        case .history: "native.history"
        case .annotations: "native.annotations"
        case .settings: "native.settings"
        case .tableOfContents: "native.reader.toc"
        default: nil
        }
    }

    var title: String {
        switch self {
        case .newWindow: "New window"
        case .library: "Open Library"
        case .search: "Search"
        case .history: "Show History"
        case .annotations: "Annotations"
        case .settings: "Settings…"
        case .tableOfContents: "Show Table of Contents"
        case .previousSection: "Previous section"
        case .nextSection: "Next section"
        case .previousTab: "Previous tab"
        case .nextTab: "Next tab"
        case .closeTab: "Close tab"
        }
    }

    /// The title in the app's language. Screen names come from `MaayanotName`.
    var localizedTitle: String {
        switch self {
        case .search: MaayanotName.search.text
        case .annotations: MaayanotName.annotations.text
        case .settings: MaayanotName.settings.text + "…"
        default: MaktabahSystemMenuText.string(title)
        }
    }

    @MainActor var shortcut: (String, UIKeyModifierFlags) {
        switch self {
        case .newWindow: ("n", [.command])
        case .library: ("l", [.command])
        case .search: ("f", [.command, .shift])
        case .history: ("y", [.command])
        case .annotations: ("a", [.command, .shift])
        case .settings: (",", [.command])
        case .tableOfContents: ("t", [.command, .alternate])
        case .previousSection: ("[", [.command, .alternate])
        case .nextSection: ("]", [.command, .alternate])
        case .previousTab: ("\t", [.control, .shift])
        case .nextTab: ("\t", [.control])
        case .closeTab: ("w", [.command, .alternate])
        }
    }
}

/// Thin AppDelegate hooks install real UIKit menus. Apple re-asks the focused
/// responder for each presentation; children are uncached deferred elements.
@MainActor
enum MaktabahSystemMenus {
    private static let libraryMenu = UIMenu.Identifier("org.otzaria.system.library")
    private static let readerMenu = UIMenu.Identifier("org.otzaria.system.reader")
    private static let tabsMenu = UIMenu.Identifier("org.otzaria.system.tabs")

    @available(iOS 26.0, *)
    private enum Content {
        static let catalog = UIDeferredMenuElement.Identifier("org.otzaria.system.catalog")
        static let toc = UIDeferredMenuElement.Identifier("org.otzaria.system.toc")
        static let tabs = UIDeferredMenuElement.Identifier("org.otzaria.system.tabList")
        static let history = UIDeferredMenuElement.Identifier("org.otzaria.system.history")
        static let bookmarks = UIDeferredMenuElement.Identifier("org.otzaria.system.bookmarks")
        static let commentaries = UIDeferredMenuElement.Identifier("org.otzaria.system.commentaries")
    }

    static func buildMenu(with builder: any UIMenuBuilder) {
        guard #available(iOS 26.0, *), builder.system == UIMenuSystem.main else { return }
        let library = UIMenu(title: MaayanotName.library.text, identifier: libraryMenu, children: [
            UIMenu(options: .displayInline, children: [.newWindow, .library, .search, .annotations].map(keyCommand)),
            UIMenu(title: MaktabahSystemMenuText.string("Book Tree"), image: UIImage(systemName: "books.vertical"), children: [
                UIDeferredMenuElement.usingFocus(identifier: Content.catalog, shouldCacheItems: false)
            ]),
            UIMenu(title: MaayanotName.history.text, image: UIImage(systemName: "clock"), children: [
                UIDeferredMenuElement.usingFocus(identifier: Content.history, shouldCacheItems: false),
                UIMenu(options: .displayInline, children: [keyCommand(.history)])
            ]),
            UIMenu(title: MaktabahSystemMenuText.string("Bookmarks"), image: UIImage(systemName: "bookmark"), children: [
                UIDeferredMenuElement.usingFocus(identifier: Content.bookmarks, shouldCacheItems: false)
            ]),
            UIMenu(options: .displayInline, children: [keyCommand(.settings)])
        ])
        let reader = UIMenu(title: MaktabahSystemMenuText.string("Reader"), identifier: readerMenu, children: [
            UIMenu(options: .displayInline, children: [.previousSection, .nextSection].map(keyCommand)),
            UIMenu(title: MaktabahSystemMenuText.string("Table of Contents"), image: UIImage(systemName: "list.bullet"), children: [
                UIDeferredMenuElement.usingFocus(identifier: Content.toc, shouldCacheItems: false)
            ]),
            UIMenu(title: MaktabahSystemMenuText.string("Commentaries and sources"), image: UIImage(systemName: "text.book.closed"), children: [
                UIDeferredMenuElement.usingFocus(identifier: Content.commentaries, shouldCacheItems: false)
            ]),
            keyCommand(.tableOfContents)
        ])
        let tabs = UIMenu(title: MaktabahSystemMenuText.string("Tabs"), identifier: tabsMenu, children: [
            UIMenu(options: .displayInline, children: [.previousTab, .nextTab, .closeTab].map(keyCommand)),
            UIMenu(options: .displayInline, children: [
                UIDeferredMenuElement.usingFocus(identifier: Content.tabs, shouldCacheItems: false)
            ])
        ])
        for id in [libraryMenu, readerMenu, tabsMenu] where builder.menu(for: id) != nil {
            builder.remove(menu: id)
        }
        if builder.menu(for: .view) != nil { builder.insertSibling(library, afterMenu: .view) }
        else { builder.insertChild(library, atEndOfMenu: .root) }
        builder.insertSibling(reader, afterMenu: libraryMenu)
        builder.insertSibling(tabs, afterMenu: readerMenu)
    }

    @available(iOS 26.0, *)
    static func provider(for element: UIDeferredMenuElement) -> UIDeferredMenuElement.Provider? {
        let identifier = element.identifier
        guard [Content.catalog, Content.toc, Content.tabs, Content.history, Content.bookmarks, Content.commentaries]
            .contains(identifier) else { return nil }
        return UIDeferredMenuElement.Provider { completion in
            Task { @MainActor in
                guard let source = MaktabahSystemMenuRegistry.focused()?.source() else {
                    completion(MaktabahSystemMenuContent.unavailable()); return
                }
                let result: [UIMenuElement]
                if identifier == Content.catalog { result = await MaktabahSystemMenuContent.library(source: source) }
                else if identifier == Content.toc { result = await MaktabahSystemMenuContent.tableOfContents(source: source) }
                else if identifier == Content.history { result = await MaktabahSystemMenuContent.savedLocations(.history, source: source) }
                else if identifier == Content.bookmarks { result = await MaktabahSystemMenuContent.savedLocations(.bookmarks, source: source) }
                else if identifier == Content.commentaries { result = await MaktabahSystemMenuContent.commentaries(source: source) }
                else { result = MaktabahSystemMenuContent.tabs(source: source) }
                completion(source.owner() == nil ? MaktabahSystemMenuContent.unavailable() : result)
            }
        }
    }

    static func validate(_ command: UICommand) {
        guard command.action == #selector(AppDelegate.maktabahPerformSystemMenuCommand(_:)),
              let value = command.propertyList as? String,
              let action = MaktabahSystemMenuCommand(rawValue: value) else { return }
        let source = MaktabahSystemMenuRegistry.focused()?.source()
        let available: Bool
        if let source, let manager = source.owner() {
            if action == .newWindow { available = UIApplication.shared.supportsMultipleScenes }
            else if let destination = action.destination { available = source.isAvailable(destination: destination) }
            else if action == .previousTab || action == .nextTab {
                available = manager.openTabs.count > 1 && manager.activeTabId != nil
                    && source.isAvailable(destination: "native.library")
            } else { available = MaktabahSystemMenuReader(source: source)?.reader() != nil }
        } else { available = false }
        if available { command.attributes.remove(.disabled) }
        else { command.attributes.insert(.disabled) }
    }

    static func perform(_ command: UICommand) {
        guard let value = command.propertyList as? String,
              let action = MaktabahSystemMenuCommand(rawValue: value),
              let source = MaktabahSystemMenuRegistry.focused()?.source() else { return }
        MaktabahSystemMenuActions.perform(action, source: source)
    }

    static func keyCommand(_ command: MaktabahSystemMenuCommand) -> UIKeyCommand {
        let (input, modifiers) = command.shortcut
        return UIKeyCommand(title: command.localizedTitle,
            action: #selector(AppDelegate.maktabahPerformSystemMenuCommand(_:)),
            input: input, modifierFlags: modifiers, propertyList: command.rawValue)
    }
}

extension AppDelegate {
    /// Commands remain in the menu tree for keyboard discoverability. UIKit
    /// resolves this target through the responder chain and invokes the normal
    /// AppDelegate validation hook before showing their enabled state.
    @objc func maktabahPerformSystemMenuCommand(_ command: UICommand) {
        MaktabahSystemMenus.perform(command)
    }
}
#endif
