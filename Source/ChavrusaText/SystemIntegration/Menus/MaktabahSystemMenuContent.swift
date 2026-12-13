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


    static func savedLocations(_ kind: MaktabahSystemMenuSavedLocations.Kind,
                               source: MaktabahSystemMenuSource) async -> [UIMenuElement] {
        guard let snapshot = await MaktabahSystemMenuSavedLocations.capture(kind, source: source) else {
            return unavailable("Saved locations unavailable")
        }
        guard !snapshot.items.isEmpty else {
            return unavailable(kind == .history ? "No history" : "No bookmarks")
        }
        return savedLocations(snapshot, bounds: snapshot.items.indices)
    }

    private static func savedLocations(_ snapshot: MaktabahSystemMenuSavedLocations,
                                       bounds: Range<Int>) -> [UIMenuElement] {
        guard snapshot.isCurrent() else { return unavailable() }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range),
                       identifier: .init(identity(snapshot.kind.rawValue + ".page",
                                                  path: [range.lowerBound, range.upperBound])),
                       children: [deferred { savedLocations(snapshot, bounds: range) }])
            }
        }
        return bounds.map { index in
            let item = snapshot.items[index]
            let action = UIAction(
                title: item.title.isEmpty ? MaktabahSystemMenuText.string("Untitled") : item.title,
                image: UIImage(systemName: snapshot.kind == .history ? "clock" : "bookmark"),
                identifier: .init(identity(snapshot.kind.rawValue + ".open", path: [index]))) { _ in
                MaktabahSystemMenuActions.open(item.locator, title: item.title, source: snapshot.source,
                                               hasExplicitLocator: item.hasExplicitLocator) {
                    snapshot.isCurrent()
                }
            }
            switch item.locator.position {
            case .canonicalRef(let ref): action.subtitle = ref
            case .legacyLine(let line):
                action.subtitle = String(format: MaktabahSystemMenuText.string("Line %@"),
                    locale: Locale.current, LibraryPresentationPolicy.localizedNumber(line))
            }
            return action
        }
    }

    static func commentaries(source: MaktabahSystemMenuSource) async -> [UIMenuElement] {
        guard let passage = MaktabahSystemMenuPassage(source: source) else {
            return unavailable("Select a book to read")
        }
        guard BackendCoordinator.shared.activeCapabilities.contains(.links) else {
            return unavailable("Commentaries unavailable")
        }
        do {
            let sources = try await BackendCoordinator.shared.links(for: passage.locator)
            guard passage.isCurrent(), !Task.isCancelled else { return unavailable() }
            // Preserve provider identities and order, including related sources.
            // Titles are presentation only and never become navigation locators.
            var seen = Set<String>()
            let links = sources.filter {
                $0.locator.backend == source.backend && seen.insert($0.id).inserted
            }
            guard !links.isEmpty else { return unavailable("No commentaries for this passage") }
            var order: [String] = [], grouped: [String: [LibraryRelatedSource]] = [:]
            for link in links {
                let key = link.locator.workKey
                if grouped[key] == nil { order.append(key) }
                grouped[key, default: []].append(link)
            }
            let groups = order.compactMap { grouped[$0] }
            return commentaryGroups(groups, bounds: groups.indices, passage: passage)
        } catch {
            return unavailable(passage.isCurrent() ? "Commentaries unavailable" : "This window is not ready")
        }
    }

    private static func commentaryGroups(_ groups: [[LibraryRelatedSource]], bounds: Range<Int>,
                                         passage: MaktabahSystemMenuPassage) -> [UIMenuElement] {
        guard passage.isCurrent() else { return unavailable() }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range),
                       identifier: .init(identity("commentary.groups", path: [range.lowerBound, range.upperBound])),
                       children: [deferred { commentaryGroups(groups, bounds: range, passage: passage) }])
            }
        }
        return bounds.compactMap { index in
            let links = groups[index]
            guard let first = links.first else { return nil }
            let title = LibraryPresentationPolicy.workTitle(
                title: first.collectiveTitle ?? first.displayRef,
                heTitle: first.heCollectiveTitle ?? first.heRef)
            return UIMenu(title: title.isEmpty ? MaktabahSystemMenuText.string("Untitled") : title,
                          image: UIImage(systemName: "text.book.closed"),
                          identifier: .init(identity("commentary.work", path: [index])),
                          children: [deferred {
                commentaryLinks(links, bounds: links.indices, group: index, passage: passage)
            }])
        }
    }

    private static func commentaryLinks(_ links: [LibraryRelatedSource], bounds: Range<Int>,
                                        group: Int, passage: MaktabahSystemMenuPassage) -> [UIMenuElement] {
        guard passage.isCurrent() else { return unavailable() }
        if bounds.count > MaktabahSystemMenuPage.maximumItems {
            return MaktabahSystemMenuPage.groups(in: bounds).map { range in
                UIMenu(title: MaktabahSystemMenuText.range(range),
                       identifier: .init(identity("commentary.page", path: [group, range.lowerBound, range.upperBound])),
                       children: [deferred { commentaryLinks(links, bounds: range, group: group, passage: passage) }])
            }
        }
        return bounds.map { index in
            let link = links[index]
            let title = LibraryPresentationPolicy.workTitle(title: link.displayRef, heTitle: link.heRef)
            let action = UIAction(
                title: title.isEmpty ? MaktabahSystemMenuText.string("Untitled") : title,
                identifier: .init(identity("commentary.open", path: [group, index]))) { _ in
                MaktabahSystemMenuActions.open(link.locator, title: title, source: passage.reader.source) {
                    passage.isCurrent()
                }
            }
            action.subtitle = link.category
            return action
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

/// A read-only publication of the original saved-position stores. Menus do not
/// copy persistence, change a favorite, or filter history through a screen's query.
@MainActor
final class MaktabahSystemMenuSavedLocations {
    enum Kind: String { case history, bookmarks }
    struct Item {
        let locator: TextLocator
        let title: String
        let date: Date
        var hasExplicitLocator = true
    }
    private struct Legacy {
        let book: BooksData
        let bookLocator: TextLocator?
        let title: String
        let entry: ReadingEntry
        let registeredLocator: TextLocator?
    }
    let source: MaktabahSystemMenuSource
    let kind: Kind
    let items: [Item]
    private let qualified: QualifiedLocatorStore.PublicationSource.Observation
    private let native: MaktabahNativeComponentSourceObservation?
    private let nativeDataPath: Bool
    private let databaseGeneration: UInt64
    private let legacy: [Legacy]

    private init(source: MaktabahSystemMenuSource, kind: Kind, items: [Item],
                 qualified: QualifiedLocatorStore.PublicationSource.Observation,
                 native: MaktabahNativeComponentSourceObservation?, nativeDataPath: Bool,
                 databaseGeneration: UInt64, legacy: [Legacy]) {
        self.source = source; self.kind = kind; self.items = items
        self.qualified = qualified; self.native = native; self.nativeDataPath = nativeDataPath
        self.databaseGeneration = databaseGeneration; self.legacy = legacy
    }

    static func capture(_ kind: Kind, source: MaktabahSystemMenuSource) async -> MaktabahSystemMenuSavedLocations? {
        guard source.owner() != nil, source.isAvailable(destination: "native.library") else { return nil }
        let nativeDataPath = BackendCoordinator.shared.usesNativeMaktabahDataPath
        let databaseGeneration = OtzariaMaktabahBridge.shared.generationSnapshot()
        // A concurrent history write may retire the store read before the menu
        // can publish it. Only that read may be repeated, once, on the same source.
        var unpublished: MaktabahSystemMenuSavedLocations?
        func canRead() -> Bool {
            !Task.isCancelled && source.owner() != nil && source.isAvailable(destination: "native.library")
                && BackendCoordinator.shared.usesNativeMaktabahDataPath == nativeDataPath
                && (!nativeDataPath || (source.backend == .otzaria && OtzariaBackendActivation.isActive))
                && (source.backend != .otzaria || OtzariaMaktabahBridge.shared.generationSnapshot() == databaseGeneration)
                && (unpublished?.originalSourcesAreCurrent() ?? true)
        }
        for _ in 0..<2 {
            guard canRead() else { return nil }
            let publication = await QualifiedLocatorStore.shared.entriesWithObservation()
            guard canRead() else { return nil }
            guard let qualified = publication.observation, qualified.isCurrent else { continue }
            guard let result = assemble(kind, source: source, publication: publication, qualified: qualified,
                                        nativeDataPath: nativeDataPath, databaseGeneration: databaseGeneration),
                  result.originalSourcesAreCurrent(), canRead() else { return nil }
            if qualified.isCurrent { return result }
            unpublished = result
        }
        return nil
    }

    private static func assemble(_ kind: Kind, source: MaktabahSystemMenuSource,
                                 publication: QualifiedLocatorStore.PublishedEntries,
                                 qualified: QualifiedLocatorStore.PublicationSource.Observation,
                                 nativeDataPath: Bool, databaseGeneration: UInt64) -> MaktabahSystemMenuSavedLocations? {
        let records = publication.entries.filter {
            $0.locator.backend == source.backend && (kind == .bookmarks ? $0.isFavorite : $0.lastOpened != .distantPast)
        }
        guard Set(records.map(\.id)).count == records.count else { return nil }
        var items = records.map { Item(locator: $0.locator, title: $0.title, date: $0.lastOpened) }
        var identities = Set(items.map { $0.locator.persistenceKey })
        let model = HistoryViewModel.shared
        var legacy: [Legacy] = []
        var native: MaktabahNativeComponentSourceObservation?
        if nativeDataPath {
            guard source.backend == .otzaria, OtzariaBackendActivation.isActive else { return nil }
            native = MaktabahNativeComponentSourceObservation {
                _ = model.entriesByBookId; _ = model.historyOrder
                _ = model.historyBooks; _ = model.favoriteBooks
                for book in model.historyBooks + model.favoriteBooks {
                    _ = book.id; _ = book.book; _ = book.backendLocator
                }
            }
            let books = kind == .history ? model.historyBooks : model.favoriteBooks
            guard Set(books.map(\.id)).count == books.count else { return nil }
            for book in books {
                guard book.id > 0, let entry = model.entriesByBookId[book.id],
                      entry.bookId == book.id,
                      kind == .bookmarks ? entry.isFavorite : (entry.lastOpenedAt != nil && model.historyOrder.contains(book.id))
                else { continue }
                let key = "book:\(book.id)"
                guard book.backendLocator == nil
                        || (book.backendLocator?.backend == .otzaria && book.backendLocator?.workKey == key),
                      let actual = try? OtzariaMaktabahBridge.shared.resolveBook(stableKey: key, expectedBookId: book.id),
                      actual.id == book.id, actual.book.utf8.elementsEqual(book.book.utf8) else { continue }
                let work = TextLocator(backend: .otzaria, workKey: key, position: .legacyLine(0))
                let registered = entry.lastContentId.flatMap { LegacyIdentityRegistry.shared.locator(for: $0) }
                let locator: TextLocator
                if let contentID = entry.lastContentId {
                    guard let resolved = ReaderDestinationResolver.resolve(
                        contentID: contentID, in: work, registeredLocator: registered) else { continue }
                    locator = resolved.focusLocator ?? resolved.sectionLocator
                } else {
                    guard kind == .bookmarks else { continue }
                    locator = work
                }
                legacy.append(.init(book: book, bookLocator: book.backendLocator, title: book.book,
                                    entry: entry, registeredLocator: registered))
                if identities.insert(locator.persistenceKey).inserted {
                    items.append(.init(locator: locator, title: book.book,
                                       date: (kind == .bookmarks ? entry.favoritedAt : entry.lastOpenedAt) ?? .distantPast,
                                       hasExplicitLocator: entry.lastContentId != nil))
                }
            }
        }
        items.sort {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.locator.persistenceKey < $1.locator.persistenceKey
        }
        let result = MaktabahSystemMenuSavedLocations(source: source, kind: kind, items: items,
            qualified: qualified, native: native, nativeDataPath: nativeDataPath,
            databaseGeneration: databaseGeneration, legacy: legacy)
        return result
    }

    func isCurrent() -> Bool {
        source.owner() != nil && qualified.isCurrent && originalSourcesAreCurrent()
    }

    private func originalSourcesAreCurrent() -> Bool {
        guard BackendCoordinator.shared.usesNativeMaktabahDataPath == nativeDataPath else { return false }
        if source.backend == .otzaria,
           OtzariaMaktabahBridge.shared.generationSnapshot() != databaseGeneration { return false }
        do { try native?.validate() } catch { return false }
        let model = HistoryViewModel.shared
        return legacy.allSatisfy { frame in
            frame.book.backendLocator == frame.bookLocator && frame.book.book.utf8.elementsEqual(frame.title.utf8)
                && model.entriesByBookId[frame.entry.bookId] == frame.entry
                && frame.entry.lastContentId.flatMap { LegacyIdentityRegistry.shared.locator(for: $0) } == frame.registeredLocator
        }
    }
}
#endif
