#if os(iOS)
import UIKit

@MainActor
enum MaktabahSystemMenuContent {
    #if DEBUG
    /// A native-test observer of the exact production deferred closures. It
    /// cannot replace a provider, its source, its result, or an action. Draining
    /// these closures proves model completeness, never system-menu presentation.
    struct NativeDeferredExpansion {
        let resolve: @MainActor () -> [UIMenuElement]
    }
    static var nativeAcceptanceDeferredObserver:
        ((UIDeferredMenuElement, NativeDeferredExpansion) -> Void)?
    #endif

    private static func identity(_ kind: String, path: [Int]) -> String {
        "org.otzaria.system." + kind + "." + path.map(String.init).joined(separator: ".")
    }

    static func unavailable(_ title: String = "This window is not ready") -> [UIMenuElement] {
        [UIAction(title: MaktabahSystemMenuText.string(title), attributes: .disabled) { _ in }]
    }

    static func library(source: MaktabahSystemMenuSource) async -> [UIMenuElement] {
        guard source.owner() != nil, BackendCoordinator.shared.activeCapabilities.contains(.catalog) else {
            return unavailable("Library unavailable")
        }
        do {
            // This is the original coordinator's cached, generation-checked
            // catalog. The menu does not own another book database or resolver.
            let roots = try await BackendCoordinator.shared.catalog()
            guard source.owner() != nil, !Task.isCancelled else { return unavailable() }
            guard !roots.isEmpty else { return unavailable("No books") }
            return catalog(roots, bounds: roots.indices, path: [], source: source)
        } catch {
            return unavailable(source.owner() == nil ? "This window is not ready" : "Library unavailable")
        }
    }

    private static func catalog(_ nodes: [LibraryCatalogNode], bounds: Range<Int>, path: [Int],
                                source: MaktabahSystemMenuSource) -> [UIMenuElement] {
        guard source.owner() != nil else { return unavailable() }
        guard path.count < MaktabahSystemMenuPage.maximumTreeDepth else {
            return unavailable("Open the Library to continue browsing")
        }
        guard !bounds.isEmpty else { return unavailable("No books") }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range),
                       identifier: .init(identity("catalog.page", path: path + [range.lowerBound, range.upperBound])),
                       children: [deferred {
                    catalog(nodes, bounds: range, path: path, source: source)
                }])
            }
        }
        return bounds.map { index in
            let node = nodes[index]
            let location = path + [index]
            let title = LibraryPresentationPolicy.categoryTitle(title: node.title, heTitle: node.heTitle)
            let label = title.isEmpty ? MaktabahSystemMenuText.string("Untitled") : title
            let work = node.work.flatMap { $0.locator.backend == source.backend ? $0 : nil }
            let open: UIAction? = work.map { work in
                UIAction(title: node.children.isEmpty ? label : MaktabahSystemMenuText.string("Open book in new tab"),
                         image: UIImage(systemName: "book"),
                         identifier: .init(identity("catalog.open", path: location)),
                         attributes: source.isAvailable(destination: "native.library") ? [] : .disabled) { _ in
                    MaktabahSystemMenuActions.open(work, source: source)
                }
            }
            if node.children.isEmpty {
                return open ?? UIAction(title: label,
                    identifier: .init(identity("catalog.empty", path: location)),
                    attributes: .disabled) { _ in }
            }
            return UIMenu(title: label, image: UIImage(systemName: work == nil ? "folder" : "book"),
                          identifier: .init(identity("catalog.node", path: location)), children: [deferred {
                guard source.owner() != nil else { return unavailable() }
                var children: [UIMenuElement] = []
                if let open { children.append(UIMenu(options: .displayInline, children: [open])) }
                children += catalog(node.children, bounds: node.children.indices,
                                    path: location, source: source)
                return children
            }])
        }
    }

    static func tableOfContents(source: MaktabahSystemMenuSource) async -> [UIMenuElement] {
        guard let lease = MaktabahSystemMenuReader(source: source), let reader = lease.reader(),
              let book = reader.currentBook else { return unavailable("Select a book to read") }
        let model = reader.tocViewModel
        if model.tocNodes.isEmpty, !model.isLoading, model.loadingStatus == .idle {
            reader.loadTOC(book: book)
        }
        // The original reader owns the load and cache. A deferred menu only
        // waits for that existing model; it never installs callback handlers
        // over the original TOC view or starts another backend navigation API.
        let deadline = ContinuousClock.now.advanced(by: .seconds(8))
        while model.isLoading, ContinuousClock.now < deadline {
            guard lease.reader() != nil, !Task.isCancelled else { return unavailable() }
            do { try await Task.sleep(for: .milliseconds(80)) }
            catch { return unavailable() }
        }
        guard lease.reader() != nil else { return unavailable() }
        if model.isLoading { return unavailable("Loading Table of Contents…") }
        if model.loadFailure != nil {
            return unavailable("Table of Contents unavailable") + [UIAction(
                title: MaktabahSystemMenuText.string("Retry"), image: UIImage(systemName: "arrow.clockwise")) { _ in
                guard let current = lease.reader(requireFocus: true), let book = current.currentBook else { return }
                current.loadTOC(book: book)
            }]
        }
        guard !model.tocNodes.isEmpty else { return unavailable("No Table of Contents") }
        var result: [UIMenuElement] = []
        if model.navigationStructures.count > 1 {
            let items = structures(model.navigationStructures, bounds: model.navigationStructures.indices, lease: lease)
            result.append(UIMenu(title: MaktabahSystemMenuText.string("Structure"), children: items))
        }
        result += toc(model.tocNodes, bounds: model.tocNodes.indices, path: [], ancestors: [],
                      structure: model.selectedStructureID, lease: lease)
        return result
    }

    private static func structures(_ values: [LibraryNavigationStructure], bounds: Range<Int>,
                                   lease: MaktabahSystemMenuReader) -> [UIMenuElement] {
        guard let reader = lease.reader() else { return unavailable() }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range), children: [deferred {
                    structures(values, bounds: range, lease: lease)
                }])
            }
        }
        return bounds.map { index in
            let structure = values[index]
            return UIAction(title: structure.title,
                            state: reader.tocViewModel.selectedStructureID == structure.id ? .on : .off) { _ in
                MaktabahSystemMenuActions.changeStructure(structure.id, reader: lease)
            }
        }
    }

    private static func toc(_ nodes: [TOCNode], bounds: Range<Int>, path: [Int],
                            ancestors: Set<ObjectIdentifier>, structure: String,
                            lease: MaktabahSystemMenuReader) -> [UIMenuElement] {
        guard lease.reader() != nil else { return unavailable() }
        guard path.count < MaktabahSystemMenuPage.maximumTreeDepth else {
            return unavailable("Open the Table of Contents to continue browsing")
        }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range),
                       identifier: .init(identity("toc.page", path: path + [range.lowerBound, range.upperBound])),
                       children: [deferred {
                    toc(nodes, bounds: range, path: path, ancestors: ancestors, structure: structure, lease: lease)
                }])
            }
        }
        return bounds.map { index in
            let node = nodes[index], location = path + [index]
            let label = node.bab.isEmpty ? MaktabahSystemMenuText.string("Untitled") : node.bab
            guard !ancestors.contains(ObjectIdentifier(node)),
                  lease.node(at: location, expected: node, structure: structure) != nil else {
                return UIAction(title: label, attributes: .disabled) { _ in }
            }
            let selected: Bool
            if let locator = node.backendLocator { selected = lease.reader()?.currentLocator == locator }
            else { selected = lease.reader()?.currentContentId == node.id }
            let action = UIAction(title: node.children.isEmpty ? label : MaktabahSystemMenuText.string("Open section"),
                                  identifier: .init(identity("toc.open", path: location)),
                                  state: selected ? .on : .off) { _ in
                MaktabahSystemMenuActions.selectTOC(node, path: location, structure: structure, reader: lease)
            }
            if node.children.isEmpty { return action }
            return UIMenu(title: label, identifier: .init(identity("toc.node", path: location)), children: [deferred {
                guard lease.node(at: location, expected: node, structure: structure) != nil else { return unavailable() }
                return [UIMenu(options: .displayInline, children: [action])] +
                    toc(node.children, bounds: node.children.indices, path: location,
                        ancestors: ancestors.union([ObjectIdentifier(node)]), structure: structure, lease: lease)
            }])
        }
    }

    static func tabs(source: MaktabahSystemMenuSource) -> [UIMenuElement] {
        guard let manager = source.owner(), source.isAvailable(destination: "native.library") else { return unavailable() }
        guard !manager.openTabs.isEmpty else { return unavailable("No open tabs") }
        return tabs(manager.openTabs, bounds: manager.openTabs.indices, source: source)
    }

    private static func tabs(_ tabs: [iOSNavigationManager.ReaderTab], bounds: Range<Int>,
                             source: MaktabahSystemMenuSource) -> [UIMenuElement] {
        guard let manager = source.owner() else { return unavailable() }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range), children: [deferred {
                    self.tabs(tabs, bounds: range, source: source)
                }])
            }
        }
        return bounds.map { index in
            let tab = tabs[index]
            let title = tab.book.book.isEmpty ? MaktabahSystemMenuText.string("Untitled") : tab.book.book
            let stillPresent = manager.openTabs.filter { $0.id == tab.id && $0.book === tab.book && $0.viewModel === tab.viewModel }.count == 1
            return UIAction(title: title, image: UIImage(systemName: "book"),
                            identifier: .init("org.otzaria.system.tab." + tab.id.uuidString),
                            attributes: stillPresent ? [] : .disabled,
                            state: manager.activeTabId == tab.id ? .on : .off) { _ in
                MaktabahSystemMenuActions.selectTab(tab, source: source)
            }
        }
    }

    private static func deferred(_ make: @escaping @MainActor () -> [UIMenuElement]) -> UIDeferredMenuElement {
        let element = UIDeferredMenuElement.uncached { completion in
            Task { @MainActor in completion(make()) }
        }
        #if DEBUG
        nativeAcceptanceDeferredObserver?(element, NativeDeferredExpansion(resolve: make))
        #endif
        return element
    }
}
#endif
