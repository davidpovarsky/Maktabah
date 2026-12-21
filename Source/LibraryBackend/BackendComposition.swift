import Foundation

@MainActor
enum BackendComposition {
    private static var didRegister = false

    static func registerAll() {
        guard !didRegister else { return }
        didRegister = true
        registerAll(with: .shared)
        #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
        observeEditionHost()
        #endif
    }

    /// Reuses the original providers for a process-local background authority.
    /// Registering does not select a backend or create an application scene.
    static func registerAll(with coordinator: BackendCoordinator) {
        let otzaria = OtzariaGenericBackendAdapter()
        let otzariaRelationships = OtzariaInspectorRelationshipsProvider()
        coordinator.register(.init(
            id: .otzaria,
            sourceDescription: "Use the existing local Otzaria library.",
            capabilities: [.catalog, .reading, .navigation, .search, .authors, .links, .workMetadata],
            catalog: otzaria,
            text: otzaria,
            navigation: otzaria,
            search: otzaria,
            authors: otzaria,
            metadata: nil,
            workMetadata: otzaria,
            relationships: otzariaRelationships,
            offline: nil,
            offlineWorks: nil,
            usesNativeMaktabahDataPath: true,
            invalidateTransientState: {}
        ))
        SefariaBackend.shared.register(with: coordinator)
        SefariaMobileEmbeddedBackend.shared.register(with: coordinator)
    }
}

#if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
/// Only the host supplies these detached admissions and trust anchors. Never
/// interpret a key or a policy from the folder presented by the document picker.
struct PrivateEditionAdmission: Sendable {
    let books: SefariaEmbeddedTextAdapter.EditionAuthority
    let bookPayload, bookSignature: Data
    let semantic: SemanticImportAuthority
    let semanticPayload, semanticSignature: Data

    struct Graph: Sendable {
        let authority: SefariaEmbeddedTextAdapter.GraphAuthority
        let signature: Data
    }
    var graph: Graph? = nil

    func reader(_ root: URL) throws -> SefariaEmbeddedTextAdapter {
        let reader = try SefariaEmbeddedTextAdapter.signedEditionReader(root: root, payload: bookPayload,
            signature: bookSignature, authority: books)
        // Directory enumeration also exposes dangling symlinks. Never silently
        // downgrade a present, unsigned or damaged index to a graphless reader.
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        let index = "relationships.sqlite"
        guard names.contains(index) == (graph != nil),
              !names.contains(where: { name in
                  let lower = name.lowercased()
                  return (lower == index && name != index) || lower.hasPrefix(index + "-")
              }),
              !names.contains("graph.required") || graph != nil
        else { throw LibraryBackendError.invalidLocator }
        guard let graph else { return reader }
        return try reader.withSignedRelationshipIndex(signature: graph.signature, authority: graph.authority)
    }

    func profile() throws -> String {
        guard books.scope == semantic.scope, books.catalogSHA256 == semantic.catalogSHA256
        else { throw LibraryBackendError.invalidLocator }
        return try semantic.verify(payload: semanticPayload, signature: semanticSignature).profile
    }
}

private struct EditionLiteralSearch: LocalSefariaSearch, Sendable {
    let reader: SefariaEmbeddedTextAdapter

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await search(request, mode: .standard)
    }

    func search(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode) async throws -> LibrarySearchPage {
        try reader.literalArchiveSearch(request, mode: mode)
    }
}

private struct EditionCatalog: LibraryCatalogProviding {
    let reader: SefariaEmbeddedTextAdapter

    func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] {
        var seen = Set<Data>()
        var groups = [String: [LibraryCatalogNode]]()
        let metadata = SefariaEmbeddedCatalogAdapter.bundledEditionMetadata()
        for (locator, signedCategories) in reader.mountedEditionStarts {
            try Task.checkCancellation()
            guard let selection = locator.archiveSelection,
                  seen.insert(Data(locator.workKey.utf8)).inserted else { continue }
            // Scope the work by its stable key. The entry locator independently
            // pins the exact first edition and address used when opening the work.
            let title = selection.source.title
            let info = locator.workKey.hasPrefix("sefaria:") ? metadata[title] : nil
            let categories = info?.categories.isEmpty == false ? (info?.categories ?? signedCategories) : signedCategories
            guard let category = categories.first else { continue }
            let work = LibraryWork(locator: locator, title: title, heTitle: info?.heTitle,
                                   categories: categories, description: nil)
            groups[category, default: []].append(.init(id: locator.workKey, kind: .work,
                title: title, heTitle: info?.heTitle, work: work, children: []))
        }
        return groups.keys.sorted().map { category in
            .init(id: "edition:" + category, kind: .category, title: category, heTitle: nil,
                  work: nil, children: groups[category] ?? [])
        }
    }
}

private extension SefariaMobileEmbeddedBackend {
    private struct SelectedReader: LibraryEditionLocatorProviding, LibraryMetadataProviding {
        func editionLocator(from entry: TextLocator, reference: String) async throws -> TextLocator {
            try editions.editionLocator(from: entry, reference: reference)
        }

        let editions: SefariaEmbeddedTextAdapter
        func related(to locator: TextLocator) async throws -> [TextLocator] {
            let provider = locator.archiveSelection == nil ? SefariaEmbeddedTextAdapter.shared : editions
            return try await provider.related(to: locator)
        }

        func versions(for workKey: String) async throws -> [TextVersionMetadata] {
            let local = try await editions.versions(for: workKey)
            if !local.isEmpty { return local }
            return try await SefariaEmbeddedTextAdapter.shared.versions(for: workKey)
        }

        func section(at locator: TextLocator) async throws -> LibraryTextSection {
            let provider = locator.archiveSelection == nil ? SefariaEmbeddedTextAdapter.shared : editions
            return try await provider.section(at: locator)
        }
    }

    private struct SelectedRelationships: LibraryStudyRelationshipsProviding, LibraryStudyTextProviding {
        let editions: SefariaEmbeddedTextAdapter
        let legacy: any LibraryRelationshipsProviding

        /// The reader has already resolved both sides and applied suppression.
        /// Keep a provider row as one link, including disconnected coverage.
        private func archiveLinks(_ locator: TextLocator) async throws -> [LibraryStudyLink]? {
            guard locator.archiveSelection != nil else { return nil }
            let relations: [SefariaEmbeddedTextAdapter.ArchiveRelation]
            do { relations = try await editions.archiveRelations(to: locator) }
            catch LibraryBackendError.capabilityUnavailable { return nil }
            return try relations.map { relation in
                let link = relation.link, original = link.source
                guard let first = link.targetLocators.first, first == original.locator else {
                    throw LibraryBackendError.invalidLocator
                }
                // Compact only consecutive source ordinals. Keep both canonical
                // endpoints and never imply coverage of a disconnected gap.
                var runs = [(start: String, end: String)]()
                var previous: Int64?
                for target in link.targetLocators {
                    guard case .canonicalRef(let ref) = target.position,
                          let ordinal = target.archiveSelection?.source.ordinal else {
                        throw LibraryBackendError.invalidLocator
                    }
                    if let previous, ordinal == previous + 1 {
                        runs[runs.count - 1].end = ref
                    } else {
                        runs.append((ref, ref))
                    }
                    previous = ordinal
                }
                let label = runs.map { $0.start == $0.end ? $0.start : $0.start + " – " + $0.end }
                    .joined(separator: ", ")
                let source = LibraryRelatedSource(locator: first, displayRef: label, heRef: label,
                    category: original.category, type: relation.kind,
                    collectiveTitle: original.collectiveTitle ?? original.displayRef,
                    heCollectiveTitle: original.heCollectiveTitle, primaryText: original.primaryText,
                    translation: original.translation, versionTitle: original.versionTitle,
                    heVersionTitle: original.heVersionTitle, license: original.license, anchorRefs: original.anchorRefs)
                return LibraryStudyLink(id: link.id, sourceLocators: link.sourceLocators,
                    targetLocators: link.targetLocators, source: source,
                    rawKind: relation.rawKind, matchedSide: relation.matchedSide, matchedAnchor: locator)
            }
        }

        func studyGraph(for section: LibraryTextSection) async throws -> LibraryStudyGraph {
            if let links = try await archiveLinks(section.locator) {
                return .init(sectionLocator: section.locator, links: links, unanchoredSources: [])
            }
            let sources = try await pointLinks(section.locator)
            if section.locator.archiveSelection != nil {
                // V1 already resolves a single exact address on each side.
                let links = sources.map { LibraryStudyLink(id: $0.id, sourceLocators: [section.locator],
                                                          targetLocators: [$0.locator], source: $0) }
                return .init(sectionLocator: section.locator, links: links, unanchoredSources: [])
            }
            return LibraryStudyGraphMapper.graph(for: section, sources: sources)
        }

        func studyText(for link: LibraryStudyLink, version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment] {
            guard version == nil else { throw LibraryBackendError.capabilityUnavailable }
            if link.matchedSide != nil {
                guard let anchor = link.matchedAnchor,
                      try await archiveLinks(anchor)?.contains(link) == true else {
                    throw LibraryBackendError.invalidLocator
                }
                var segments = [LibraryTextSegment]()
                for target in link.targetLocators {
                    try Task.checkCancellation()
                    let section = try await editions.section(at: target)
                    guard section.segments.count == 1, section.segments.first?.locator == target else {
                        throw LibraryBackendError.invalidLocator
                    }
                    segments.append(contentsOf: section.segments)
                }
                return segments
            }
            let target = link.source.locator
            let reader = target.archiveSelection == nil ? SefariaEmbeddedTextAdapter.shared : editions
            return LibraryStudyGraphMapper.targetSegments(in: try await reader.section(at: target), for: link)
        }

        func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
            if let links = try await archiveLinks(locator) { return links.map(\.source) }
            return try await pointLinks(locator)
        }

        private func pointLinks(_ locator: TextLocator) async throws -> [LibraryRelatedSource] {
            guard locator.archiveSelection != nil else { return try await legacy.links(for: locator) }
            guard case .canonicalRef(let anchor) = locator.position else { throw LibraryBackendError.invalidLocator }
            return try await editions.related(to: locator).map { target in
                guard case .canonicalRef(let ref) = target.position, let selection = target.archiveSelection
                else { throw LibraryBackendError.invalidLocator }
                return LibraryRelatedSource(locator: target, displayRef: ref, heRef: nil,
                    category: "Commentary", type: "commentary", collectiveTitle: selection.source.title,
                    heCollectiveTitle: nil, primaryText: nil, translation: nil, versionTitle: selection.versionTitle,
                    heVersionTitle: nil, license: nil, anchorRefs: [anchor])
            }
        }

        func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
            guard locator.archiveSelection == nil else { throw LibraryBackendError.capabilityUnavailable }
            return try await legacy.topics(for: locator)
        }
    }

    func register(with coordinator: BackendCoordinator, editionReader: SefariaEmbeddedTextAdapter,
                  editionSearch: any LibrarySearchProviding) {
        let reader = SelectedReader(editions: editionReader)
        coordinator.register(LibraryBackendRegistration(
            id: .sefariaEmbedded,
            sourceDescription: "Read from embedded Sefaria-Mobile engine with full original React Native runtime.",
            capabilities: [.catalog, .reading, .navigation, .search, .links, .versions, .offlineLibrary, .workMetadata],
            catalog: EditionCatalog(reader: editionReader),
            text: reader,
            navigation: navigation,
            search: editionSearch,
            authors: nil,
            metadata: reader,
            workMetadata: catalog,
            relationships: SelectedRelationships(editions: editionReader, legacy: relationships),
            offline: downloads,
            offlineWorks: downloads,
            usesNativeMaktabahDataPath: false,
            invalidateTransientState: {
                await SefariaJSRPCBridge.shared.cancelAllInFlight()
            }
        ))
    }
}

private struct PrivateEditionMount: Sendable {
    let id: UUID
    let reader: SefariaEmbeddedTextAdapter
    let search: any LibrarySearchProviding

    static func open(_ id: UUID, store: URL, admission: PrivateEditionAdmission) throws -> Self {
        let root = store.appendingPathComponent(id.uuidString)
        let profile = try admission.profile()
        let files = FileManager.default
        let directories = [
            "semantic": PrivateSemanticInstall.baseFiles + ["addons"],
            "semantic/addons": ["manifest.json", profile],
            "semantic/addons/" + profile: ["semantic-config.json", "semantic-content.sqlite", "e5-fp16.sqlite"]
        ]
        for (path, names) in directories {
            let folder = root.appendingPathComponent(path)
            guard folder.resolvingSymlinksInPath().path == folder.path,
                  Set(try files.contentsOfDirectory(atPath: folder.path)) == Set(names)
            else { throw LibraryBackendError.invalidLocator }
            for name in names where !directories.keys.contains(path + "/" + name) {
                let item = folder.appendingPathComponent(name)
                guard try files.attributesOfItem(atPath: item.path)[.type] as? FileAttributeType == .typeRegular
                else { throw LibraryBackendError.invalidLocator }
            }
        }
        let reader = try admission.reader(root)
        let pair = try EmbeddedEditionSearch(reader: reader, directory: root.appendingPathComponent("semantic"),
            admission: admission.semanticPayload, signature: admission.semanticSignature, authority: admission.semantic)
        // Preserve the existing explicit semantic preference and cursor rules.
        // Both literal routes are pinned to this reader, even while online.
        let local = EditionLiteralSearch(reader: reader)
        let search = SefariaHybridSearchStore(local: local, remote: local, isOffline: { true },
                                             semantic: { try await pair.search($0) })
        return Self(id: id, reader: reader, search: search)
    }

    /// The new UUID stays unreachable until both signatures, every copied book,
    /// the SQLite bundles and the reader inventory have passed on the private copy.
    static func stage(_ source: URL, store: URL, admission: PrivateEditionAdmission) throws -> Self {
        let profile = try admission.profile()
        _ = try admission.reader(source)
        let files = FileManager.default
        let id = UUID(), root = store.appendingPathComponent(id.uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        do {
            let overlay = "semantic/addons/" + profile
            for directory in ["Library", "semantic", "semantic/addons", overlay] {
                try files.createDirectory(at: root.appendingPathComponent(directory), withIntermediateDirectories: false)
            }
            let books = try files.contentsOfDirectory(atPath: source.appendingPathComponent("Library").path)
            var paths = ["catalog.json", "semantic/addons/manifest.json"]
                + books.map { "Library/" + $0 }
                + PrivateSemanticInstall.baseFiles.map { "semantic/" + $0 }
                + ["semantic-config.json", "semantic-content.sqlite", "e5-fp16.sqlite"].map { overlay + "/" + $0 }
            if admission.graph != nil {
                paths.append("relationships.sqlite")
                try Data().write(to: root.appendingPathComponent("graph.required"), options: .withoutOverwriting)
            }
            for path in paths {
                try Task.checkCancellation()
                let input = source.appendingPathComponent(path), output = root.appendingPathComponent(path)
                guard input.resolvingSymlinksInPath().path == input.path,
                      try files.attributesOfItem(atPath: input.path)[.type] as? FileAttributeType == .typeRegular
                else { throw LibraryBackendError.invalidLocator }
                try files.copyItem(at: input, to: output)
                guard try files.attributesOfItem(atPath: output.path)[.type] as? FileAttributeType == .typeRegular
                else { throw LibraryBackendError.invalidLocator }
            }
            return try open(id, store: store, admission: admission)
        } catch {
            try? files.removeItem(at: root)
            throw error
        }
    }
}

/// Provisioned by the authorized host in its code-signed main bundle only.
/// The selected folder never supplies either trust anchors or admission policy.
private struct EditionHostPolicy: Decodable {
    struct Entry: Decodable {
        struct Graph: Decodable {
            let publicKey, signature: Data
            let graphSHA256, sourceSHA256: String
        }
        let bookPublicKey, semanticPublicKey: Data
        let catalogSHA256, reviewSHA256, scope: String
        let bookPayload, bookSignature, semanticPayload, semanticSignature: Data
        let graph: Graph?

        var admission: PrivateEditionAdmission {
            .init(books: .init(ed25519PublicKey: bookPublicKey, catalogSHA256: catalogSHA256,
                               reviewSHA256: reviewSHA256, scope: scope),
                  bookPayload: bookPayload, bookSignature: bookSignature,
                  semantic: .init(ed25519PublicKey: semanticPublicKey, scope: scope, catalogSHA256: catalogSHA256),
                  semanticPayload: semanticPayload, semanticSignature: semanticSignature,
                  graph: graph.map { .init(authority: .init(ed25519PublicKey: $0.publicKey,
                      catalogSHA256: catalogSHA256, graphSHA256: $0.graphSHA256, sourceSHA256: $0.sourceSHA256),
                      signature: $0.signature) })
        }
    }
    let current: Entry
    let previous: [Entry]?
}

extension BackendComposition {
    private static var editionObserver: NSObjectProtocol?
    private static let editionPolicyURL = Bundle.main.url(forResource: "PrivateEditionAdmissions", withExtension: "json")

    private static func observeEditionHost() {
        guard editionPolicyURL != nil else { return }
        let start: @MainActor @Sendable () -> Void = {
            guard admission == nil, BackendCoordinator.shared.activeBackendID == .sefariaEmbedded else { return }
            Task {
                do { try await prepareEditionImport() }
                catch {
                    let failure = error as NSError
                    NSLog("Private edition restore failed (%@ %ld)", failure.domain, failure.code)
                }
            }
        }
        editionObserver = NotificationCenter.default.addObserver(forName: .activeLibraryBackendDidChange,
            object: nil, queue: .main) { _ in Task { @MainActor in start() } }
        start()
    }

    private static var admission: PrivateEditionAdmission?
    private static var importing = false
    private static var mountedID: UUID?

    static var hasMountedEditions: Bool { mountedID != nil }

    static var canImportEditions: Bool {
        editionPolicyURL != nil && BackendCoordinator.shared.activeBackendID == .sefariaEmbedded
    }

    private static func prepareEditionImport() async throws {
        guard admission == nil else { return }
        guard let resource = editionPolicyURL else { throw LibraryBackendError.unavailableOffline }
        let policy = try JSONDecoder().decode(EditionHostPolicy.self, from: Data(contentsOf: resource))
        try await configureEditionImport(policy.current.admission, previous: (policy.previous ?? []).map { $0.admission })
    }

    private static func editionStore() throws -> URL {
        let shared = try ITorahSharedContainer.resolveSharedRootURL().resolvingSymlinksInPath()
        let namespace = shared.appendingPathComponent("SefariaMobile", isDirectory: true)
        let store = namespace.appendingPathComponent("EditionGenerations", isDirectory: true)
        guard store.resolvingSymlinksInPath().path == store.path else { throw LibraryBackendError.invalidLocator }
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        guard store.resolvingSymlinksInPath().path == store.path else { throw LibraryBackendError.invalidLocator }
        return store
    }

    /// Once per foreground process, after registering the embedded backend.
    /// The host explicitly decides which previous admissions remain authorized.
    static func configureEditionImport(_ current: PrivateEditionAdmission,
                                       previous: [PrivateEditionAdmission] = []) async throws {
        guard admission == nil, !importing, BackendCoordinator.shared.activeBackendID == .sefariaEmbedded
        else { throw LibraryBackendError.unavailableOffline }
        _ = try current.profile()
        let store = try editionStore(), marker = store.appendingPathComponent("active.json")
        admission = current
        guard FileManager.default.fileExists(atPath: marker.path) else { return }
        importing = true
        defer { importing = false }
        let ids = try JSONDecoder().decode([UUID].self, from: Data(contentsOf: marker))
        for id in ids.prefix(2) {
            for policy in [current] + previous {
                guard let mount = try? await Task.detached(priority: .utility, operation: {
                    return try PrivateEditionMount.open(id, store: store, admission: policy)
                }).value else { continue }
                try await activate(mount, marker: marker, previous: ids.dropFirst().first)
                return
            }
        }
        throw LibraryBackendError.unavailableOffline
    }

    static func importEditions(from source: URL) async throws {
        guard canImportEditions, !importing else { throw LibraryBackendError.unavailableOffline }
        try await prepareEditionImport()
        guard canImportEditions, !importing, let admission else { throw LibraryBackendError.unavailableOffline }
        // A document picker grant can use an iPadOS path alias. Keep that grant
        // alive in the caller and pass the directory's canonical path to the
        // archive reader, which rejects symlinks in the signed directory tree.
        let properties = try source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard source.isFileURL, (source.host ?? "").isEmpty,
              properties.isDirectory == true, properties.isSymbolicLink == false
        else { throw LibraryBackendError.invalidLocator }
        let canonicalSource = source.standardizedFileURL.resolvingSymlinksInPath()
        importing = true
        defer { importing = false }
        let store = try editionStore()
        let worker = Task.detached(priority: .userInitiated) {
            try PrivateEditionMount.stage(canonicalSource, store: store, admission: admission)
        }
        let mount = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
        do {
            try await activate(mount, marker: store.appendingPathComponent("active.json"), previous: mountedID)
        } catch {
            try? FileManager.default.removeItem(at: store.appendingPathComponent(mount.id.uuidString))
            throw error
        }
    }

    private static func activate(_ mount: PrivateEditionMount, marker: URL, previous: UUID?) async throws {
        let receipt = try JSONEncoder().encode([mount.id] + [previous].compactMap { $0 }.filter { $0 != mount.id })
        try Task.checkCancellation()
        let coordinator = BackendCoordinator.shared
        try await coordinator.withExclusiveResourceUpdate(for: .sefariaEmbedded, prepare: {
            try receipt.write(to: marker, options: .atomic)
        }) {
            SefariaMobileEmbeddedBackend.shared.register(with: .shared, editionReader: mount.reader,
                                                         editionSearch: mount.search)
            mountedID = mount.id
        }
        // Only a committed generation may replace a previously loaded catalog.
        let generation = coordinator.generation
        let manager = LibraryCatalogStore.shared
        await manager.loadData()
        guard coordinator.activeBackendID == .sefariaEmbedded, coordinator.generation == generation,
              manager.loadedBackendID == .sefariaEmbedded, manager.loadedBackendGeneration == generation else { return }
        NotificationCenter.default.post(name: .libraryBackendDataDidReload, object: nil)
    }
}
#endif
