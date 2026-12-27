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
            usesNativeMaayanotDataPath: true,
            invalidateTransientState: {}
        ))
        SefariaBackend.shared.register(with: coordinator)
        SefariaMobileEmbeddedBackend.shared.register(with: coordinator)
    }
}

#if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
import CryptoKit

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
    var workLinks: SefariaEmbeddedTextAdapter.WorkLinkAuthority? = nil
    var deltaSHA256: String? = nil

    /// The same reviewed catalog may have several independently authorized
    /// graphs, semantic recipes or companions. Transport pins are not content.
    func generation() throws -> String {
        let identity = EditionHostPolicy.Entry(
            bookPublicKey: books.ed25519PublicKey, semanticPublicKey: semantic.ed25519PublicKey,
            catalogSHA256: books.catalogSHA256, reviewSHA256: books.reviewSHA256, scope: books.scope,
            bookPayload: bookPayload, bookSignature: bookSignature,
            semanticPayload: semanticPayload, semanticSignature: semanticSignature,
            graph: graph.map { .init(publicKey: $0.authority.ed25519PublicKey, signature: $0.signature,
                graphSHA256: $0.authority.graphSHA256, sourceSHA256: $0.authority.sourceSHA256) },
            workLinks: workLinks.map { .init(publicKey: $0.ed25519PublicKey, signature: $0.signature,
                sourceSHA256: $0.sourceSHA256, payloadSHA256: $0.payloadSHA256) },
            deltaSHA256: nil)
        return try EditionDelta.digest(EditionDelta.canonical(identity))
    }

    func reader(_ root: URL) throws -> SefariaEmbeddedTextAdapter {
        var reader = try SefariaEmbeddedTextAdapter.signedEditionReader(root: root, payload: bookPayload,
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
        if let graph {
            reader = try reader.withSignedRelationshipIndex(signature: graph.signature, authority: graph.authority)
        }
        return try reader.withWorkLinks(root: root, authority: workLinks)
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

struct EditionStudyRelationships: LibraryStudyRelationshipsProviding, LibraryStudyTextProviding {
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
        return try await studyTexts(for: [link])[link.id] ?? []
    }

    func studyTexts(for links: [LibraryStudyLink]) async throws -> [String: [LibraryTextSegment]] {
        guard let first = links.first else { return [:] }
        try Task.checkCancellation()
        if first.source.locator.archiveSelection == nil {
            guard links.allSatisfy({ $0.source.locator.archiveSelection == nil && $0.matchedSide == nil })
            else { throw LibraryBackendError.invalidLocator }
            let reader = SefariaEmbeddedTextAdapter.shared
            let section = try await reader.section(at: first.source.locator)
            var result = LibraryStudyGraphMapper.texts(in: section, for: links)
            // A partial embedded response cannot prove another comment is empty.
            for link in links.dropFirst() where result[link.id]?.isEmpty == true {
                let own = try await reader.section(at: link.source.locator)
                result[link.id] = LibraryStudyGraphMapper.targetSegments(in: own, for: link)
            }
            return result
        }

        var verified = [String: Set<LibraryStudyLink>]()
        for link in links {
            guard let target = link.targetLocators.first, target == link.source.locator,
                  target.archiveSelection != nil else { throw LibraryBackendError.invalidLocator }
            if link.matchedSide != nil {
                guard let anchor = link.matchedAnchor else { throw LibraryBackendError.invalidLocator }
                if verified[anchor.persistenceKey] == nil {
                    verified[anchor.persistenceKey] = Set(try await archiveLinks(anchor) ?? [])
                }
                guard verified[anchor.persistenceKey]?.contains(link) == true else {
                    throw LibraryBackendError.invalidLocator
                }
            } else if link.targetLocators.count != 1 {
                throw LibraryBackendError.invalidLocator
            }
        }
        return try editions.studySegments(for: links)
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
            relationships: EditionStudyRelationships(editions: editionReader, legacy: relationships),
            offline: downloads,
            offlineWorks: downloads,
            usesNativeMaayanotDataPath: false,
            invalidateTransientState: {
                await SefariaJSRPCBridge.shared.cancelAllInFlight()
            }
        ))
    }
}

/// Transport metadata is independently pinned by the app. Only changed files
/// are supplied. The signed target inventory, never this list, defines the mount.
struct EditionDelta: Codable, Sendable {
    struct File: Codable, Sendable {
        let path: String
        let size: UInt64
        let sha256: String
    }
    let schema, baseSHA256, targetSHA256: String
    let files: [File]

    private static let invalid = LibraryBackendError.invalidLocator

    static func canonical<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func regularSize(_ file: URL) throws -> UInt64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        guard file.isFileURL, (file.host ?? "").isEmpty,
              file.standardizedFileURL.resolvingSymlinksInPath().path == file.path,
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber else { throw invalid }
        return size.uint64Value
    }

    static func read(_ file: URL, limit: Int, pin: String) throws -> Data {
        let size = try regularSize(file)
        guard size <= limit else { throw invalid }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let bytes = try handle.read(upToCount: limit + 1) ?? Data()
        guard bytes.count == size, digest(bytes) == pin else { throw invalid }
        return bytes
    }

    private static func validHash(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private struct Inventory: Decodable {
        struct Book: Decodable { let size: UInt64; let sha256: String }
        let books: [String: Book]
    }

    struct Plan {
        let changed: [String: File]
        let paths: [String]
    }

    static func plan(source: URL, active: URL, pin: String, base: String, target: String,
                     catalog: String, dependencies: [String]) throws -> Plan {
        let bytes = try read(source.appendingPathComponent("delta.json"), limit: 16 << 20, pin: pin)
        let manifest = try JSONDecoder().decode(Self.self, from: bytes)
        guard try canonical(manifest) == bytes, manifest.schema == "maayanot.edition-delta.v1",
              manifest.baseSHA256 == base, manifest.targetSHA256 == target, base != target
        else { throw invalid }
        var changed = [String: File]()
        for item in manifest.files {
            guard validHash(item.sha256), item.size > 0,
                  changed.updateValue(item, forKey: item.path) == nil else { throw invalid }
        }
        let folder = changed["catalog.json"] == nil ? active : source
        let data = try read(folder.appendingPathComponent("catalog.json"), limit: 32 << 20, pin: catalog)
        let inventory = try JSONDecoder().decode(Inventory.self, from: data)
        guard !inventory.books.isEmpty else { throw invalid }
        var paths = dependencies + ["catalog.json"]
        for (name, book) in inventory.books {
            guard name.hasSuffix(".zip"), validHash(String(name.dropLast(4))), validHash(book.sha256),
                  (1...(128 << 20)).contains(book.size) else { throw invalid }
            let path = "Library/" + name
            if let entry = changed[path] {
                guard entry.sha256 == book.sha256, entry.size == book.size else { throw invalid }
            }
            paths.append(path)
        }
        guard Set(changed.keys).isSubset(of: Set(paths)) else { throw invalid }
        // Reject even a dangling symlink, stale policy, extra file or undeclared directory.
        var expected = ["": Set(["delta.json"])]
        for path in changed.keys {
            var parent = ""
            for component in path.split(separator: "/") {
                expected[parent, default: []].insert(String(component))
                parent = parent.isEmpty ? String(component) : parent + "/" + component
            }
        }
        for (path, names) in expected {
            let dir = path.isEmpty ? source : source.appendingPathComponent(path)
            guard dir.standardizedFileURL.resolvingSymlinksInPath().path == dir.path,
                  Set(try FileManager.default.contentsOfDirectory(atPath: dir.path)) == names else { throw invalid }
        }
        // Verify supplied bytes before cloning a potentially multi-GB unchanged corpus.
        return Plan(changed: changed, paths: manifest.files.map(\.path) + paths.filter { changed[$0] == nil })
    }

    static func copy(_ input: URL, to output: URL, expected: File?) throws {
        try Task.checkCancellation()
        let size = try regularSize(input)
        if let expected, size != expected.size { throw invalid }
        try FileManager.default.copyItem(at: input, to: output)
        guard try regularSize(output) == size else { throw invalid }
        guard let expected else { return }
        let handle = try FileHandle(forReadingFrom: output)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == expected.sha256
        else { throw invalid }
    }
}

struct PrivateEditionMount: Sendable {
    let admission: PrivateEditionAdmission
    let id: UUID
    let reader: SefariaEmbeddedTextAdapter
    let search: any LibrarySearchProviding

    static func open(_ id: UUID, store: URL, admission: PrivateEditionAdmission) throws -> Self {
        let root = store.appendingPathComponent(id.uuidString)
        try checkIdentity(root, admission: admission)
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
        return Self(admission: admission, id: id, reader: reader, search: search)
    }

    /// A folder with no delta manifest uses the original complete import.
    /// A present but invalid delta must never silently try the less specific path.
    static func stage(_ source: URL, store: URL, admission: PrivateEditionAdmission,
                      baseID: UUID? = nil, baseAdmission: PrivateEditionAdmission? = nil) throws -> Self {
        let profile = try admission.profile()
        let files = FileManager.default
        let overlay = "semantic/addons/" + profile
        var dependencies = ["semantic/addons/manifest.json"]
            + PrivateSemanticInstall.baseFiles.map { "semantic/" + $0 }
            + ["semantic-config.json", "semantic-content.sqlite", "e5-fp16.sqlite"].map { overlay + "/" + $0 }
        if admission.graph != nil { dependencies.append("relationships.sqlite") }
        if admission.workLinks != nil { dependencies.append("work-links.json") }
        let names = try files.contentsOfDirectory(atPath: source.path)
        let reuse: URL
        let plan: EditionDelta.Plan
        if names.contains(where: { $0.lowercased() == "delta.json" }) {
            guard let baseID, let baseAdmission, let pin = admission.deltaSHA256,
                  try currentID(in: store) == baseID else { throw LibraryBackendError.invalidLocator }
            reuse = store.appendingPathComponent(baseID.uuidString)
            try checkIdentity(reuse, admission: baseAdmission)
            plan = try EditionDelta.plan(source: source, active: reuse, pin: pin,
                base: baseAdmission.generation(), target: admission.generation(),
                catalog: admission.books.catalogSHA256, dependencies: dependencies)
        } else {
            _ = try admission.reader(source)
            let books = try files.contentsOfDirectory(atPath: source.appendingPathComponent("Library").path)
            reuse = source
            plan = .init(changed: [:], paths: dependencies + ["catalog.json"] + books.map { "Library/" + $0 })
        }
        let id = UUID(), root = store.appendingPathComponent(id.uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        do {
            for directory in ["Library", "semantic", "semantic/addons", overlay] {
                try files.createDirectory(at: root.appendingPathComponent(directory), withIntermediateDirectories: false)
            }
            if admission.graph != nil {
                try Data().write(to: root.appendingPathComponent("graph.required"), options: .withoutOverwriting)
            }
            let identity = try Data(admission.generation().utf8)
            try identity.write(to: root.appendingPathComponent("generation.sha256"), options: .withoutOverwriting)
            for path in plan.paths {
                let item = plan.changed[path]
                let folder = item == nil ? reuse : source
                try EditionDelta.copy(folder.appendingPathComponent(path), to: root.appendingPathComponent(path),
                                      expected: item)
            }
            try Task.checkCancellation()
            return try open(id, store: store, admission: admission)
        } catch {
            try? files.removeItem(at: root)
            throw error
        }
    }

    static func currentID(in store: URL) throws -> UUID? {
        let marker = store.appendingPathComponent("active.json")
        guard FileManager.default.fileExists(atPath: marker.path) else { return nil }
        return try JSONDecoder().decode([UUID].self, from: Data(contentsOf: marker)).first
    }

    private static func checkIdentity(_ root: URL, admission: PrivateEditionAdmission) throws {
        let file = root.appendingPathComponent("generation.sha256")
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        // Pre-delta generations carried no identity file and never had a companion.
        guard names.contains(file.lastPathComponent) else {
            guard admission.workLinks == nil else { throw LibraryBackendError.invalidLocator }
            return
        }
        guard try EditionDelta.regularSize(file) == 64,
              try Data(contentsOf: file) == Data(admission.generation().utf8)
        else { throw LibraryBackendError.invalidLocator }
    }
}

/// Provisioned by the authorized host in its code-signed main bundle only.
/// The selected folder never supplies either trust anchors or admission policy.
struct EditionHostPolicy: Codable {
    struct Entry: Codable {
        struct Graph: Codable {
            let publicKey, signature: Data
            let graphSHA256, sourceSHA256: String
        }
        let bookPublicKey, semanticPublicKey: Data
        let catalogSHA256, reviewSHA256, scope: String
        let bookPayload, bookSignature, semanticPayload, semanticSignature: Data
        let graph: Graph?
        struct WorkLinks: Codable {
            let publicKey, signature: Data
            let sourceSHA256, payloadSHA256: String
        }
        let workLinks: WorkLinks?
        let deltaSHA256: String?

        var admission: PrivateEditionAdmission {
            .init(books: .init(ed25519PublicKey: bookPublicKey, catalogSHA256: catalogSHA256,
                               reviewSHA256: reviewSHA256, scope: scope),
                  bookPayload: bookPayload, bookSignature: bookSignature,
                  semantic: .init(ed25519PublicKey: semanticPublicKey, scope: scope, catalogSHA256: catalogSHA256),
                  semanticPayload: semanticPayload, semanticSignature: semanticSignature,
                  graph: graph.map { .init(authority: .init(ed25519PublicKey: $0.publicKey,
                      catalogSHA256: catalogSHA256, graphSHA256: $0.graphSHA256, sourceSHA256: $0.sourceSHA256),
                      signature: $0.signature) },
                  workLinks: workLinks.map { .init(ed25519PublicKey: $0.publicKey, scope: scope,
                      catalogSHA256: catalogSHA256, sourceSHA256: $0.sourceSHA256,
                      payloadSHA256: $0.payloadSHA256, signature: $0.signature) },
                  deltaSHA256: deltaSHA256)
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
    private static var mounted: PrivateEditionMount?
    private static var mountedID: UUID? { mounted?.id }

    static func workLinkTargets(from source: TextLocator) async throws -> [String] {
        guard let mounted, canImportEditions else { throw LibraryBackendError.unavailableOffline }
        return try await mounted.reader.workLinkTargets(from: source)
    }

    static func workLinks(from source: TextLocator, targetEditionID: String) async throws -> [LibraryStudyLink] {
        guard let mounted, canImportEditions else { throw LibraryBackendError.unavailableOffline }
        return try await mounted.reader.workLinks(from: source, targetEditionID: targetEditionID)
    }

    struct WorkLinkChoice: Identifiable, Sendable {
        let source: TextLocator
        let generation: UUID
        let backendGeneration: UInt64
        let workID, editionID, title, versionTitle: String
        var id: String { editionID }
    }

    static func hasWorkLinkCandidate(_ source: TextLocator) -> Bool {
        canImportEditions && mounted?.reader.hasWorkLinkCandidate(source) == true
    }

    static func workLinkChoices(from source: TextLocator) async throws -> [WorkLinkChoice] {
        guard let mount = mounted, hasWorkLinkCandidate(source) else { return [] }
        let generation = BackendCoordinator.shared.generation
        let works = try await workLinkTargets(from: source)
        try Task.checkCancellation()
        guard mount.id == mountedID, canImportEditions, generation == BackendCoordinator.shared.generation
        else { throw LibraryBackendError.staleRequest }
        return mount.reader.workLinkEditionStarts(for: Set(works)).compactMap { entry in
            guard let selection = entry.archiveSelection else { return nil }
            return WorkLinkChoice(source: source, generation: mount.id, backendGeneration: generation,
                workID: entry.workKey, editionID: selection.source.editionID,
                title: selection.source.title, versionTitle: selection.versionTitle)
        }
    }

    static func isCurrent(_ choice: WorkLinkChoice) -> Bool {
        choice.generation == mountedID && canImportEditions &&
            choice.backendGeneration == BackendCoordinator.shared.generation
    }

    static func workLinkTarget(_ choice: WorkLinkChoice) async throws -> TextLocator {
        guard isCurrent(choice) else { throw LibraryBackendError.staleRequest }
        let links = try await workLinks(from: choice.source, targetEditionID: choice.editionID)
        try Task.checkCancellation()
        guard isCurrent(choice) else { throw LibraryBackendError.staleRequest }
        guard links.count == 1, links[0].sourceLocators == [choice.source],
              links[0].targetLocators.count == 1, let target = links[0].targetLocators.first,
              target.workKey == choice.workID, target.archiveSelection?.source.editionID == choice.editionID
        else { throw LibraryBackendError.invalidLocator }
        return target
    }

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
        importing = true
        defer { importing = false }
        let store = try editionStore()
        let base = mounted
        let worker = Task.detached(priority: .userInitiated) {
            try PrivateEditionMount.stage(source, store: store, admission: admission,
                                          baseID: base?.id, baseAdmission: base?.admission)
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
            try Task.checkCancellation()
            if let mountedID {
                guard try PrivateEditionMount.currentID(in: marker.deletingLastPathComponent()) == mountedID
                else { throw LibraryBackendError.invalidLocator }
            }
            try receipt.write(to: marker, options: .atomic)
        }) {
            SefariaMobileEmbeddedBackend.shared.register(with: .shared, editionReader: mount.reader,
                                                         editionSearch: mount.search)
            mounted = mount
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
