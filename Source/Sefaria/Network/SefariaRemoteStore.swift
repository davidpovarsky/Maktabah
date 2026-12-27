import Foundation
import CryptoKit

actor SefariaRemoteStore: LibraryCatalogProviding, LibraryVersionedTextProviding,
    LibraryNavigationProviding, LibrarySearchProviding, LibraryMetadataProviding,
    LibraryRelationshipsProviding, LibraryWorkMetadataProviding {
    private let configuration: SefariaNetworkConfiguration
    private let client: SefariaHTTPClient
    private let cache: SefariaDiskCache
    private var knownTitles: Set<String> = []
    private var catalogTask: Task<[SefariaTOCEntryDTO], Error>?
    private var indexTasks: [String: Task<SefariaWorkContents, Error>] = [:]
    private var contentsTasks: [String: Task<SefariaWorkContents, Error>] = [:]
    private var contentsByWork: [String: SefariaWorkContents] = [:]
    private var contentsRefreshes: Set<String> = []
    private var sectionRefByReference: [String: String] = [:]
    private var relatedRowsBySection: [String: SefariaRelatedResponseDTO] = [:]
    private var relatedTasksBySection: [String: Task<SefariaRelatedResponseDTO, Error>] = [:]
    private var searchScope: (workKeys: [String], filters: [String])?
    private var activeSession: BooleanSearchSession?
    private var activeSessionKey: BooleanSearchSessionKey?
    private var searchServiceObservation: (available: Bool, until: UInt64)?
    private var searchServiceProbe: Task<Bool, Error>?
    private var searchServiceGeneration: UInt64 = 0

    init(
        configuration: SefariaNetworkConfiguration = .production,
        client: SefariaHTTPClient = SefariaHTTPClient(),
        cache: SefariaDiskCache = SefariaDiskCache()
    ) {
        self.configuration = configuration
        self.client = client
        self.cache = cache
    }

    /// A bounded, read-only observation of the actual existing search endpoint.
    /// It does not reset UI search sessions, write a disk cache, use user query
    /// text, or infer availability from generic connectivity/downloaded books.
    func observeSearchService(timeout: TimeInterval = 2) async throws -> Bool {
        try Task.checkCancellation()
        let now = DispatchTime.now().uptimeNanoseconds
        if let observation = searchServiceObservation, now < observation.until { return observation.available }
        let generation = searchServiceGeneration
        if let probe = searchServiceProbe {
            let value = try await probe.value
            try Task.checkCancellation()
            guard generation == searchServiceGeneration else { throw LibraryBackendError.staleRequest }
            return value
        }
        let url = try configuration.apiURL(path: "/api/search-wrapper")
        var options = LibrarySearchOptions()
        options.matchMode = .exact; options.wordDistance = 0
        let body = SefariaSearchBody(query: "maktabah_readiness_" + UUID().uuidString,
            start: 0, size: 1, options: options)
        let probe = Task { [client] in
            let response = try await client.post(SefariaSearchResponseDTO.self, url: url, body: body,
                timeoutInterval: timeout, maxAttempts: 1)
            return response.hits.hits.count <= 1
        }
        searchServiceProbe = probe
        do {
            let available = try await probe.value
            guard generation == searchServiceGeneration else { throw LibraryBackendError.staleRequest }
            searchServiceProbe = nil
            searchServiceObservation = (available, DispatchTime.now().uptimeNanoseconds + 5_000_000_000)
            try Task.checkCancellation()
            return available
        } catch {
            if generation == searchServiceGeneration { searchServiceProbe = nil }
            throw error
        }
    }

    func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] {
        if !forceRefresh, let cached: [SefariaTOCEntryDTO] = await cache.decode("catalog.json") {
            rememberTitles(cached)
            return cached.map { Self.mapCatalog($0, parentPath: []) }
        }
        let dto: [SefariaTOCEntryDTO]
        if let catalogTask {
            dto = try await catalogTask.value
        } else {
            let url = try configuration.apiURL(path: "/api/index")
            let task = Task { try await client.get([SefariaTOCEntryDTO].self, url: url) }
            catalogTask = task
            do {
                dto = try await task.value
                catalogTask = nil
            } catch {
                catalogTask = nil
                throw error
            }
        }
        // The answer is here: a full disk must not turn it into a failure.
        try? await cache.encode(dto, as: "catalog.json")
        rememberTitles(dto)
        return dto.map { Self.mapCatalog($0, parentPath: []) }
    }

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        do {
            return try await section(at: locator, redirectDepth: 0)
        } catch LibraryBackendError.unavailableOffline {
            try Task.checkCancellation()
            guard let local = MishnahEditionPolicy.bundledSection(at: locator) else {
                throw LibraryBackendError.unavailableOffline
            }
            return local
        }
    }

    private func section(at locator: TextLocator, redirectDepth: Int) async throws -> LibraryTextSection {
        guard redirectDepth <= 3 else {
            throw LibraryBackendError.invalidResponse("Exceeded maximum redirects for section \(locator)")
        }
        guard locator.backend == .sefaria, case .canonicalRef(let ref) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        // After a redirect the server itself named the whole book as the
        // section: a book without chapters ("Megillat Antiochus") is one unit.
        if redirectDepth == 0, LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let work = LibraryWork(locator: locator, title: locator.workKey, heTitle: nil,
                categories: [], description: nil)
            return try await section(at: firstReadingUnit(for: work), redirectDepth: redirectDepth)
        }
        let changed = DefaultEditionPolicy.contains(locator.workKey)
        let choices = DefaultEditionPolicy.choices(for: locator)
        if let section = choices.first?.sectionRef, section != ref, section != locator.workKey {
            return try await self.section(at: .init(backend: .sefaria, workKey: locator.workKey,
                position: .canonicalRef(section)), redirectDepth: redirectDepth + 1)
        }
        let groups = DefaultEditionPolicy.pageChoices(for: locator)
        let request = try await defaultCache(for: locator, choices: groups.isEmpty ? choices : groups)
        if let cached = request.dto {
            rememberSectionReferences(cached)
            if cached.sectionRef != ref {
                guard SefariaRef.probingPage != locator else { throw LibraryBackendError.invalidLocator }
                return try await section(at: TextLocator(backend: .sefaria, workKey: locator.workKey, position: .canonicalRef(cached.sectionRef)), redirectDepth: redirectDepth + 1)
            }
            return map(cached, origin: .diskCache).asLibrarySection()
        }

        if let cached = await cachedCommentaryGroup(for: locator, version: nil) { return cached }
        let probing = SefariaRef.probingPage == locator
        if !groups.isEmpty {
            return try await commentaryPage(locator, choices: groups, cacheName: request.name)
        }
        let cacheName = request.name
        // A successful v3 response can omit one edition or contain only padding.
        // Retry only the missing roles with the provider's own default, never fill holes.
        var requested = choices
        while true {
            let url = try configuration.apiURL(pathPrefix: "/api/v3/texts/", pathComponent: ref,
                queryItems: Self.defaultQuery(choices: requested, changed: changed))
            let dto: SefariaTextsV3DTO
            do {
                let read = changed ? SefariaRef.commentaryRead : nil
                try await read?.reserveDefaultRequest()
                dto = try await client.get(SefariaTextsV3DTO.self, url: url, timeoutInterval: 20,
                    maxAttempts: probing || read != nil ? 1 : nil)
            } catch LibraryBackendError.httpStatus(let status) where !probing && !requested.isEmpty && [400, 404].contains(status) {
                requested = []
                continue
            }
            try Task.checkCancellation()
            if changed {
                guard dto.indexTitle == locator.workKey, SefariaRef.canonicalInput(dto.ref) == SefariaRef.canonicalInput(ref)
                else { throw LibraryBackendError.invalidLocator }
            }
            if dto.sectionRef != ref {
                guard !probing else { throw LibraryBackendError.invalidLocator }
                if !changed {
                    try? await cache.encode(dto, as: cacheName)
                    rememberSectionReferences(dto)
                }
                return try await section(at: .init(backend: .sefaria, workKey: locator.workKey,
                    position: .canonicalRef(dto.sectionRef)), redirectDepth: redirectDepth + 1)
            }
            let verified = verifiedChoices(requested, in: dto)
            if !probing && verified.count < requested.count {
                requested = verified
                continue
            }
            let result = map(dto, origin: .remote).asLibrarySection()
            if changed && !result.segments.contains(where: {
                !$0.primaryText.readerPlainText.isEmpty || $0.translation?.readerPlainText.isEmpty == false
            }) { throw LibraryBackendError.invalidResponse("No readable edition for this section") }
            if verified.count == choices.count {
                try? await cache.encode(dto, as: cacheName)
            }
            rememberSectionReferences(dto)
            return result
        }
    }

    // The offline group shortcut must validate the same witness as a direct read.
    private func defaultCache(for locator: TextLocator, choices: [DefaultEditionPolicy.Entry]) async throws
        -> (name: String, dto: SefariaTextsV3DTO?) {
        let ref = locator.position.description
        guard DefaultEditionPolicy.contains(locator.workKey) else {
            let name = "section-b-\(Data(ref.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_"))"
            return (name, await cache.decode(name))
        }
        // Keep PR 169's keys for existing groups. A page also binds every count to its group.
        let page = locator.commentaryPageCandidate == locator
        var fields = [locator.workKey, ref]
        // Earlier page entries lost which versions came from a named-only retry.
        if page { fields += ["page-v2", "source", "translation"] }
        for choice in choices {
            if page { fields.append(choice.sectionRef) }
            fields += [choice.role.rawValue, choice.selection.language, choice.selection.title,
                       choice.languageFamilyName, choice.license, String(choice.expectedCount)]
        }
        let key = try JSONEncoder().encode(fields)
        let name = "default-pair-" + SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
        guard let dto: SefariaTextsV3DTO = await cache.decode(name),
              dto.indexTitle == locator.workKey, dto.ref == ref, dto.sectionRef == ref else { return (name, nil) }
        let valid = page
            ? DefaultEditionPolicy.isPreferred(dto.section(origin: .diskCache).asLibrarySection())
            : verifiedChoices(choices, in: dto).count == choices.count
        return (name, valid ? dto : nil)
    }

    // One supplementary read at most, independent of the number of groups on this page.
    static let missingEditionRequestLimit = 1

    private func commentaryPage(_ locator: TextLocator, choices: [DefaultEditionPolicy.Entry],
                                cacheName: String) async throws -> LibraryTextSection {
        let ref = locator.position.description
        let url = try configuration.apiURL(pathPrefix: "/api/v3/texts/", pathComponent: ref,
            queryItems: Self.defaultQuery(choices: choices, changed: true, page: true))
        func fetch(_ url: URL, attempts: Int) async throws -> SefariaTextsV3DTO {
            try await SefariaRef.commentaryRead?.reserveDefaultRequest()
            let dto = try await client.get(SefariaTextsV3DTO.self, url: url, timeoutInterval: 20, maxAttempts: attempts)
            try Task.checkCancellation()
            guard dto.indexTitle == locator.workKey, dto.ref == ref, dto.sectionRef == ref else {
                throw LibraryBackendError.invalidLocator
            }
            return dto
        }
        var dto = try await fetch(url, attempts: 1)
        let missing = choices.filter { choice in
            !dto.versions.contains { choice.identifies($0) && $0.text != nil }
        }
        if !missing.isEmpty {
            // Request the missing selectors together. Never merge partial text from two responses.
            let extraURL = try configuration.apiURL(pathPrefix: "/api/v3/texts/", pathComponent: ref,
                queryItems: Self.defaultQuery(choices: missing, changed: true))
            if let extra = try? await fetch(extraURL, attempts: Self.missingEditionRequestLimit) {
                let recovered = extra.versions.filter { version in
                    version.text?.isCommentaryRows == true && missing.contains { $0.identifies(version) }
                }
                dto.versions.removeAll { version in version.text == nil && missing.contains { $0.identifies(version) } }
                for var version in recovered {
                    version.namedOnly = true
                    dto.versions.append(version)
                }
            }
            try Task.checkCancellation()
        }
        let result = dto.section(origin: .remote).asLibrarySection()
        guard result.isCommentaryPage, !result.segments.isEmpty else { throw LibraryBackendError.invalidLocator }
        if DefaultEditionPolicy.isPreferred(result) { try? await cache.encode(dto, as: cacheName) }
        rememberSectionReferences(dto)
        return result
    }

    static func defaultQuery(choices: [DefaultEditionPolicy.Entry], changed: Bool, page: Bool = false) -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        for role in [LibraryTextCredit.Role.source, .translation] {
            var selectors = [String]()
            for entry in choices where entry.role == role {
                let selector = entry.languageFamilyName + "|" + entry.selection.title
                if !selectors.contains(selector) { selectors.append(selector) }
            }
            if page || selectors.isEmpty { items.append(URLQueryItem(name: "version", value: role.rawValue)) }
            items += selectors.map { URLQueryItem(name: "version", value: $0) }
        }
        items.append(URLQueryItem(name: "fill_in_missing_segments", value: changed ? "0" : "1"))
        items.append(URLQueryItem(name: "return_format", value: "strip_only_footnotes"))
        return items
    }

    private func verifiedChoices(_ choices: [DefaultEditionPolicy.Entry], in dto: SefariaTextsV3DTO)
        -> [DefaultEditionPolicy.Entry] {
        choices.filter { choice in
            if choice.selection == MishnahEditionPolicy.edition,
               MishnahEditionPolicy.metadata(for: dto.indexTitle) != nil { return true }
            return dto.versions.filter { choice.matches($0) }.count == 1
        }
    }

    /// Fetches exactly the selected search edition. Its cache is separate from
    /// the ordinary default source/translation cache and includes the full tuple.
    func section(
        at locator: TextLocator, version: LibraryTextVersionSelection
    ) async throws -> LibraryTextSection {
        if version == MishnahEditionPolicy.preferred(for: locator.workKey),
           MishnahEditionPolicy.bundledSection(at: locator) != nil {
            return try await section(at: locator)
        }
        return try await section(at: locator, version: version, redirectDepth: 0)
    }

    private func section(
        at locator: TextLocator, version: LibraryTextVersionSelection, redirectDepth: Int
    ) async throws -> LibraryTextSection {
        guard redirectDepth <= 3 else {
            throw LibraryBackendError.invalidResponse("Exceeded maximum redirects for selected edition")
        }
        guard locator.backend == .sefaria, case .canonicalRef(let ref) = locator.position,
              !version.title.isEmpty, !version.language.isEmpty else {
            throw LibraryBackendError.invalidLocator
        }
        if redirectDepth == 0, LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let work = LibraryWork(locator: locator, title: locator.workKey, heTitle: nil,
                categories: [], description: nil)
            return try await section(at: firstReadingUnit(for: work), version: version, redirectDepth: redirectDepth)
        }
        let cacheName = try SefariaSelectedVersionRequest.cacheName(ref: ref, version: version)
        if let cached: SefariaTextsV3DTO = await cache.decode(cacheName) {
            try SefariaSelectedVersionRequest.validate(cached, locator: locator, version: version)
            rememberSectionReferences(cached)
            if cached.sectionRef != ref {
                guard SefariaRef.probingPage != locator else { throw LibraryBackendError.invalidLocator }
                return try await section(at: TextLocator(backend: .sefaria, workKey: locator.workKey,
                    position: .canonicalRef(cached.sectionRef)), version: version, redirectDepth: redirectDepth + 1)
            }
            return map(cached, origin: .diskCache).asLibrarySection(selected: version)
        }
        if let cached = await cachedCommentaryGroup(for: locator, version: version) { return cached }
        let versionsURL = try configuration.apiURL(
            pathPrefix: "/api/texts/versions/", pathComponent: locator.workKey)
        let versions: [SefariaVersion]
        if let read = SefariaRef.commentaryRead {
            versions = try await read.editionList { [client] in
                try await client.get([SefariaVersion].self, url: versionsURL)
            }
        } else {
            versions = try await client.get([SefariaVersion].self, url: versionsURL)
        }
        let metadata = try SefariaSelectedVersionRequest.metadata(for: version, in: versions)
        let url = try configuration.apiURL(pathPrefix: "/api/v3/texts/", pathComponent: ref,
            queryItems: try SefariaSelectedVersionRequest.queryItems(for: metadata))
        let dto = try await client.get(SefariaTextsV3DTO.self, url: url,
            maxAttempts: SefariaRef.probingPage == locator ? 1 : nil)
        try Task.checkCancellation()
        // A missing edition can be a successful HTTP response containing a warning.
        // Validate the response before caching or displaying a body under its title.
        try SefariaSelectedVersionRequest.validate(dto, locator: locator, version: version)
        try? await cache.encode(dto, as: cacheName)
        rememberSectionReferences(dto)
        if dto.sectionRef != ref {
            guard SefariaRef.probingPage != locator else { throw LibraryBackendError.invalidLocator }
            return try await section(at: TextLocator(backend: .sefaria, workKey: locator.workKey,
                position: .canonicalRef(dto.sectionRef)), version: version, redirectDepth: redirectDepth + 1)
        }
        return map(dto, origin: .remote).asLibrarySection(selected: version)
    }

    // Only the exact group and edition may satisfy a hit without networking.
    private func cachedCommentaryGroup(for locator: TextLocator, version: LibraryTextVersionSelection?) async -> LibraryTextSection? {
        guard SefariaRef.probingPage == locator, let read = SefariaRef.commentaryRead,
              let group = read.focus.commentaryGroup, group != read.focus else { return nil }
        let ref = group.position.description
        let dto: SefariaTextsV3DTO
        if let version {
            guard let name = try? SefariaSelectedVersionRequest.cacheName(ref: ref, version: version),
                  let cached: SefariaTextsV3DTO = await cache.decode(name),
                  (try? SefariaSelectedVersionRequest.validate(cached, locator: group, version: version)) != nil else { return nil }
            dto = cached
        } else {
            guard let cached = try? await defaultCache(for: group, choices: DefaultEditionPolicy.choices(for: group)).dto
            else { return nil }
            dto = cached
        }
        guard dto.sectionRef == ref else { return nil }
        let section = map(dto, origin: .diskCache).asLibrarySection(selected: version)
        return read.cachedHit(section) ? section : nil
    }

    func normalizedLocator(for input: String) async throws -> TextLocator {
        let normalized = SefariaRef.canonicalInput(input)
        let url = try configuration.apiURL(pathPrefix: "/api/name/", pathComponent: normalized)
        // Someone is waiting on a typed place; a downloaded book can still answer it.
        let response = try await client.get(SefariaNameDTO.self, url: url, timeoutInterval: 8, maxAttempts: 2)
        guard response.isRef == true, let ref = response.ref else { throw LibraryBackendError.invalidLocator }
        // The answer names its book. Only without that is the whole catalogue
        // (4 MB) worth waiting for.
        if let book = response.index, ref == book || ref.hasPrefix(book + " ") || ref.hasPrefix(book + ", ") {
            return TextLocator(backend: .sefaria, workKey: book, position: .canonicalRef(ref))
        }
        if knownTitles.isEmpty { _ = try? await catalog(forceRefresh: false) }
        guard let work = SefariaRef.workKey(from: ref, knownTitles: Array(knownTitles)) else {
            throw LibraryBackendError.invalidLocator
        }
        return TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(ref))
    }

    /// The very answer the mobile engine reads for its own table of contents.
    func mobileIndex(for workKey: String) async throws -> SefariaOfflineIndexDTO {
        try await client.get(SefariaOfflineIndexDTO.self, url: configuration.apiURL(
            pathPrefix: "/api/v2/index/", pathComponent: workKey,
            queryItems: [URLQueryItem(name: "with_content_counts", value: "1")]))
    }

    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        let contents = try await workContents(for: work.locator.workKey)
        return SefariaNavigationParser.structures(
            shapes: contents.shapes,
            schema: contents.schema,
            alternateStructures: contents.alternateStructures,
            indexTitle: contents.title
        )
    }

    /// The first section of a book from its short index record alone. The full
    /// contents also need /api/shape, which took up to 13 seconds while the
    /// text itself took 0.3; opening a book must not wait for it.
    func firstReadingUnit(for work: LibraryWork) async throws -> TextLocator {
        guard LibraryReadingUnitPolicy.isWorkRoot(work.locator) else { return work.locator }
        if let local = MishnahEditionPolicy.bundledSection(at: work.locator) { return local.locator }
        let workKey = work.locator.workKey
        let index: SefariaWorkContents
        if let kept = await keptContents(for: workKey) { index = kept }
        else { index = try await workIndex(for: workKey) }
        if let ref = SefariaNavigationParser.firstSectionReference(schema: index.schema, indexTitle: index.title) {
            let unit = TextLocator(backend: .sefaria, workKey: workKey, position: .canonicalRef(ref))
            // Some books begin later than their schema does, so the section is
            // read here; the reader then finds it in the cache.
            do {
                if try await section(at: unit).hasReadableText { return unit }
            } catch is CancellationError { throw CancellationError() }
            catch LibraryBackendError.unavailableOffline { throw LibraryBackendError.unavailableOffline }
            catch { try Task.checkCancellation() }
        }
        return try LibraryReadingUnitPolicy.resolve(work.locator, navigationItems: await navigationItems(for: work))
    }

    /// The kept contents are shown at once and renewed behind them, as the
    /// catalogue is.
    private func workContents(for workKey: String) async throws -> SefariaWorkContents {
        guard let kept = await keptContents(for: workKey) else { return try await fetchContents(for: workKey) }
        if contentsRefreshes.insert(workKey).inserted {
            Task { _ = try? await self.fetchContents(for: workKey) }
        }
        return kept
    }

    private func keptContents(for workKey: String) async -> SefariaWorkContents? {
        #if DEBUG && (targetEnvironment(simulator) || SEFARIA_TOC_TRANSPORT_ACCEPTANCE_TESTS)
        // That check needs its request to reach the network.
        if SefariaTOCTransportAcceptance.context != nil { return nil }
        #endif
        if let known = contentsByWork[workKey] { return known }
        let kept: SefariaWorkContents? = await cache.decode(Self.contentsCacheName(workKey))
        if let kept, contentsByWork[workKey] == nil { contentsByWork[workKey] = kept }
        return contentsByWork[workKey]
    }

    /// The contents list and the bottom bar ask for the same book together.
    private func fetchContents(for workKey: String) async throws -> SefariaWorkContents {
        if let task = contentsTasks[workKey] { return try await task.value }
        let task = Task { try await self.loadContents(for: workKey) }
        contentsTasks[workKey] = task
        defer { contentsTasks[workKey] = nil }
        return try await task.value
    }

    private func loadContents(for workKey: String) async throws -> SefariaWorkContents {
        let shapeURL = try configuration.apiURL(pathPrefix: "/api/shape/", pathComponent: workKey)
        // It only completes the chapter list, so it gets one bounded attempt.
        async let shapeRequest = client.get([SefariaShapeDTO].self, url: shapeURL, timeoutInterval: 20, maxAttempts: 1)
        var contents = try await workIndex(for: workKey)
        contents.shapes = try? await shapeRequest
        try Task.checkCancellation()
        // Without the shape the list may be partial: shown now, not kept.
        guard contents.shapes != nil else { return contents }
        contentsRefreshes.insert(workKey)
        contentsByWork[workKey] = contents
        try? await cache.encode(contents, as: Self.contentsCacheName(workKey))
        return contents
    }

    /// The reader and the contents list ask for the same record together.
    private func workIndex(for workKey: String) async throws -> SefariaWorkContents {
        if let task = indexTasks[workKey] { return try await task.value }
        let url = try configuration.apiURL(pathPrefix: "/api/v2/raw/index/", pathComponent: workKey)
        let task = Task { [client] in
            let index = try await client.get(SefariaIndexDTO.self, url: url)
            return SefariaWorkContents(title: index.title, schema: index.schema,
                alternateStructures: index.alternateStructures, shapes: nil)
        }
        indexTasks[workKey] = task
        defer { indexTasks[workKey] = nil }
        return try await task.value
    }

    private static func contentsCacheName(_ workKey: String) -> String {
        "contents-\(Data(workKey.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_"))"
    }

    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        let structs = try await navigationStructures(for: work)
        return structs.first?.nodes ?? []
    }

    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        let toc = try await tableOfContents(for: work)
        var items: [LibraryNavigationItem] = []
        func collectLeaves(_ nodes: [LibraryTOCNode]) {
            for node in nodes {
                if node.children.isEmpty {
                    items.append(LibraryNavigationItem(
                        locator: node.locator,
                        title: node.title,
                        index: items.count
                    ))
                } else {
                    collectLeaves(node.children)
                }
            }
        }
        collectLeaves(toc)
        return items
    }

    func workMetadata(for workKey: String) async throws -> LibraryWorkMetadata? {
        // The raw record has only English places and author slugs; this one
        // carries every displayed value in both languages.
        let indexURL = try configuration.apiURL(
            pathPrefix: "/api/v2/index/",
            pathComponent: workKey
        )
        let index = try await client.get(SefariaIndexDTO.self, url: indexURL)
        return index.asWorkMetadata(workKey: workKey)
    }
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        if !request.scopeWorkKeys.isEmpty {
            return try await searchWithinWorks(request)
        }
        let terms = Self.extractSearchTerms(from: request.query)
        if request.options.searchMode == .or && terms.count > 1 {
            return try await searchOr(terms: terms, request: request)
        }
        var request = request
        if request.options.searchMode == .contains && terms.count > 1 {
            // A quoted phrase among the words has to be matched as it stands.
            if terms.contains(where: { $0.contains(where: \.isWhitespace) }) {
                return try await searchContains(terms: terms, request: request)
            }
            request = Self.anywhereInPassage(terms, request)
        }

        invalidateSearchSession()

        let response = try await basicSearchResponse(SefariaSearchResponseDTO.self, request: request)
        let page = try projectSearchResponse(response, request: request)
        hydrateCatalogInBackgroundIfNeeded()
        return page
    }

    /// All the words, in any order and at any distance within one passage, as
    /// one question to the server. Asking for each word by itself and keeping
    /// what is common read thousands of results of two frequent words to find
    /// a few, page after page.
    private static func anywhereInPassage(_ terms: [String], _ request: LibrarySearchRequest) -> LibrarySearchRequest {
        var options = request.options
        options.searchMode = .phrase
        options.wordDistance = wholePassage
        return LibrarySearchRequest(query: terms.joined(separator: " "), offset: request.offset, limit: request.limit,
                                    filters: request.filters, scopeWorkKeys: request.scopeWorkKeys, options: options)
    }

    /// More words apart than any passage is long.
    static let wholePassage = 10_000

    /// Preserve actual source evidence at the existing provider boundary.
    /// No second provider, query, catalog parser or action-wire DTO is created.
    func projectSearchResponse(_ response: SefariaSearchResponseDTO, request: LibrarySearchRequest) throws -> LibrarySearchPage {
        let wordCount = request.query.split(whereSeparator: \.isWhitespace).count
        let hits = mapSearchHits(response.hits.hits, wordCount: wordCount)
        let receivedCount = response.hits.hits.count
        guard hits.count == receivedCount else {
            throw LibraryBackendError.invalidResponse("A search source row has no usable work identity")
        }
        let consumed = request.offset.addingReportingOverflow(receivedCount)
        guard !consumed.overflow else { throw LibraryBackendError.invalidResponse("Search cursor overflow") }
        let next = receivedCount > 0 && (response.hits.total.relation != "eq" || consumed.partialValue < response.hits.total.value)
            ? consumed.partialValue : nil
        return LibrarySearchPage(hits: hits, total: response.hits.total.value, nextOffset: next,
            sourceEvidence: .init(backend: .sefaria, rawHitCount: receivedCount,
                allRowsMapped: hits.count == receivedCount,
                // An unfinished search counted only what it reached, so its zero does not mean "nothing found".
                totalRelation: response.isUnfinished ? "gte" : response.hits.total.relation))
    }

    /// The server answers about a hundred book paths slowly and three hundred
    /// not at all, so a larger choice is asked in a few parallel parts.
    private static let pathsPerRequest = 60
    private static let maximumScopeRequests = 6

    /// Search paths of the chosen books, with whole categories as one path.
    private func scopeFilters(for request: LibrarySearchRequest) async throws -> [String] {
        if let known = searchScope, known.workKeys == request.scopeWorkKeys { return known.filters }
        let works = Set(request.scopeWorkKeys)
        let scope = SefariaCatalogIdentity.scopePaths(for: works, in: try await catalog(forceRefresh: false))
        // The app's catalogue can be a little newer or older than this one.
        let suppliedPaths = Dictionary(request.filters.map { ($0.split(separator: "/").last.map(String.init) ?? $0, $0) },
                                       uniquingKeysWith: { first, _ in first })
        var filters = scope.paths
        for missing in works.subtracting(scope.found).sorted() {
            guard let path = suppliedPaths[missing] else {
                throw LibraryBackendError.invalidResponse(LibraryPresentationPolicy.prefersHebrew()
                    ? "הספר ״\(missing)״ אינו נמצא בקטלוג החיפוש של ספריא."
                    : "“\(missing)” is not in Sefaria’s search catalogue.")
            }
            filters.append(path)
        }
        searchScope = (request.scopeWorkKeys, filters)
        return filters
    }

    private func searchWithinWorks(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        let filters = try await scopeFilters(for: request)
        try Task.checkCancellation()
        func part(_ filters: [String], offset: Int, limit: Int) -> LibrarySearchRequest {
            LibrarySearchRequest(query: request.query, offset: offset, limit: limit,
                                 filters: filters, scopeWorkKeys: [], options: request.options)
        }
        guard filters.count > Self.pathsPerRequest else {
            return try await search(part(filters, offset: request.offset, limit: request.limit))
        }
        guard filters.count <= Self.pathsPerRequest * Self.maximumScopeRequests else {
            throw LibraryBackendError.invalidResponse(LibraryPresentationPolicy.prefersHebrew()
                ? "נבחרו יותר מדי ספרים בודדים (\(filters.count)). אפשר לבחור מדור שלם או פחות ספרים."
                : "Too many separate books are selected (\(filters.count)). Choose a whole category or fewer books.")
        }
        // Every part is read from its start, so that the parts merge into the
        // same order on each page.
        let needed = request.offset + request.limit
        let parts = stride(from: 0, to: filters.count, by: Self.pathsPerRequest).map {
            part(Array(filters[$0..<min($0 + Self.pathsPerRequest, filters.count)]), offset: 0, limit: needed)
        }
        let pages = try await withThrowingTaskGroup(
            of: (Int, LibrarySearchPage).self, returning: [LibrarySearchPage].self
        ) { group in
            for (index, part) in parts.enumerated() {
                group.addTask { (index, try await self.search(part)) }
            }
            var pages: [Int: LibrarySearchPage] = [:]
            for try await (index, page) in group { pages[index] = page }
            return parts.indices.compactMap { pages[$0] }
        }
        var hits = pages.flatMap(\.hits)
        if request.options.sortOrder == .relevance {
            hits = hits.enumerated().sorted {
                let (left, right) = ($0.element.score ?? 0, $1.element.score ?? 0)
                if left != right { return request.options.reverseSort ? left < right : left > right }
                return $0.offset < $1.offset
            }.map(\.element)
        }
        let slice = Array(hits.dropFirst(request.offset).prefix(request.limit))
        let total = pages.reduce(0) { $0 + $1.total }
        let end = request.offset + slice.count
        let next = !slice.isEmpty && end < total && end < 1_000 ? end : nil
        return LibrarySearchPage(hits: slice, total: total, nextOffset: next)
    }

    nonisolated static func extractSearchTerms(from query: String) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // Protect internal quotes between letters (Hebrew gershayim abbreviations like רש"י)
        let protected = trimmed.replacingOccurrences(
            of: #"(\S)"(\S)"#,
            with: "$1\u{05F4}$2",
            options: .regularExpression
        )

        var terms: [String] = []
        var inQuotes = false
        var current = ""

        for char in protected {
            if char == "\"" {
                if inQuotes {
                    let term = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !term.isEmpty {
                        terms.append(term)
                    }
                    current = ""
                    inQuotes = false
                } else {
                    let term = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !term.isEmpty {
                        terms.append(contentsOf: term.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty })
                    }
                    current = ""
                    inQuotes = true
                }
            } else {
                current.append(char)
            }
        }
        let remainder = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty {
            if inQuotes {
                terms.append(remainder)
            } else {
                terms.append(contentsOf: remainder.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty })
            }
        }
        return terms
    }

    private struct BooleanSearchSessionKey: Equatable {
        let query: String
        let searchMode: LibrarySearchMode
        let matchMode: LibrarySearchMatchMode
        let filters: [String]
        let sortOrder: LibrarySearchSortOrder
        let reverseSort: Bool

        init(request: LibrarySearchRequest) {
            self.query = request.query
            self.searchMode = request.options.searchMode
            self.matchMode = request.options.matchMode
            self.filters = request.filters
            self.sortOrder = request.options.sortOrder
            self.reverseSort = request.options.reverseSort
        }
    }

    private final class TermStreamState {
        let term: String
        var nextRemoteStart: Int = 0
        var total: Int = 0
        var hasMoreRemote: Bool = true
        var hitsByLocator: [String: LibrarySearchHit] = [:]
        var orderedLocators: [String] = []

        init(term: String) {
            self.term = term
        }
    }

    private final class BooleanSearchSession {
        let key: BooleanSearchSessionKey
        let streams: [TermStreamState]
        var uniqueHitsMap: [String: LibrarySearchHit] = [:]

        init(key: BooleanSearchSessionKey, terms: [String]) {
            self.key = key
            self.streams = terms.map { TermStreamState(term: $0) }
        }
    }

    /// A page that is not full yet is shown after this time with what was found;
    /// the next page goes on from there.
    private static let longestWaitForMore: Duration = .seconds(6)

    private func searchOr(terms: [String], request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        hydrateCatalogInBackgroundIfNeeded()
        try Task.checkCancellation()

        let key = BooleanSearchSessionKey(request: request)
        let session: BooleanSearchSession
        if let existing = activeSession, activeSessionKey == key {
            session = existing
        } else {
            session = BooleanSearchSession(key: key, terms: terms)
            activeSession = session
            activeSessionKey = key
        }

        let targetCount = request.offset + request.limit
        let batchSize = max(request.limit, 25)
        let maxBatchesPerCall = 15

        typealias BatchResult = (termIndex: Int, rawHits: [SefariaSearchResponseDTO.Hit], total: Int)
        var iterations = 0
        let started = ContinuousClock.now

        while session.streams.contains(where: { $0.hasMoreRemote }) {
            try Task.checkCancellation()
            let activeIndices = session.streams.indices.filter { session.streams[$0].hasMoreRemote }
            guard !activeIndices.isEmpty else { break }

            iterations += 1

            let batchResults: [BatchResult]
            do { batchResults = try await withThrowingTaskGroup(of: BatchResult.self) { group in
                for idx in activeIndices {
                    let term = session.streams[idx].term
                    let start = session.streams[idx].nextRemoteStart
                    let filters = request.filters
                    var termOptions = request.options
                    termOptions.searchMode = .phrase
                    termOptions.wordDistance = 0
                    let apiURL = try self.configuration.apiURL(path: "/api/search-wrapper")

                    group.addTask {
                        let response = try await self.client.post(
                            SefariaSearchResponseDTO.self,
                            url: apiURL,
                            body: SefariaSearchBody(
                                query: term,
                                start: start,
                                size: batchSize,
                                filters: filters,
                                options: termOptions
                            ),
                            maxAttempts: 2
                        )
                        return (termIndex: idx, rawHits: response.hits.hits, total: response.hits.total.value)
                    }
                }
                var results: [BatchResult] = []
                for try await item in group {
                    results.append(item)
                }
                return results
            } } catch {
                try Task.checkCancellation()
                // A later part that fails does not take away what was found.
                guard session.uniqueHitsMap.count > request.offset else { throw error }
                break
            }

            for result in batchResults {
                let idx = result.termIndex
                let rawHits = result.rawHits
                let total = result.total
                let stream = session.streams[idx]
                stream.total = total
                stream.nextRemoteStart += rawHits.count
                if rawHits.isEmpty || stream.nextRemoteStart >= total {
                    stream.hasMoreRemote = false
                }
                let hits = mapSearchHits(rawHits)
                for hit in hits {
                    let locatorKey = hit.id
                    if let existing = session.uniqueHitsMap[locatorKey] {
                        let best = (hit.score ?? 0) > (existing.score ?? 0) ? hit : existing
                        session.uniqueHitsMap[locatorKey] = LibrarySearchHit(
                            locator: best.locator, displayRef: best.displayRef, heRef: best.heRef,
                            snippet: SefariaSnippetMarks.combining([existing.snippet, hit.snippet]),
                            score: best.score, versionTitle: best.versionTitle, language: best.language,
                            isTranslation: best.isTranslation
                        )
                    } else {
                        session.uniqueHitsMap[locatorKey] = hit
                    }
                }
            }

            let hasReachedTarget = session.uniqueHitsMap.count >= targetCount
            let hasAtLeastOneForOffset = session.uniqueHitsMap.count > request.offset
            let allStreamsExhausted = !session.streams.contains(where: { $0.hasMoreRemote })

            if allStreamsExhausted || hasReachedTarget {
                break
            }
            if hasAtLeastOneForOffset,
               iterations >= maxBatchesPerCall || ContinuousClock.now - started > Self.longestWaitForMore {
                break
            }
        }

        let sortedHits = session.uniqueHitsMap.values.sorted { a, b in
            let sa = a.score ?? 0
            let sb = b.score ?? 0
            if sa != sb {
                return sa > sb
            }
            return a.locator.persistenceKey < b.locator.persistenceKey
        }

        let slice = Array(sortedHits.dropFirst(min(request.offset, sortedHits.count)).prefix(request.limit))
        let anyStreamHasMore = session.streams.contains { $0.hasMoreRemote }
        let hasMoreHits = (sortedHits.count > request.offset + slice.count) || anyStreamHasMore
        let nextOffset = (hasMoreHits && !slice.isEmpty) ? request.offset + slice.count : nil

        let maxTermTotal = session.streams.map(\.total).max() ?? sortedHits.count
        let total = anyStreamHasMore
            ? max(sortedHits.count + (hasMoreHits ? 1 : 0), maxTermTotal)
            : sortedHits.count

        return LibrarySearchPage(hits: slice, total: total, nextOffset: nextOffset)
    }

    private func searchContains(terms: [String], request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        hydrateCatalogInBackgroundIfNeeded()
        try Task.checkCancellation()

        let key = BooleanSearchSessionKey(request: request)
        let session: BooleanSearchSession
        if let existing = activeSession, activeSessionKey == key {
            session = existing
        } else {
            session = BooleanSearchSession(key: key, terms: terms)
            activeSession = session
            activeSessionKey = key
        }

        let targetCount = request.offset + request.limit
        let batchSize = max(request.limit, 25)
        let maxBatchesPerCall = 15

        typealias BatchResult = (termIndex: Int, rawHits: [SefariaSearchResponseDTO.Hit], total: Int)
        var candidateKeys: [String] = []
        var iterations = 0
        let started = ContinuousClock.now

        while session.streams.contains(where: { $0.hasMoreRemote }) {
            try Task.checkCancellation()
            let activeIndices = session.streams.indices.filter { session.streams[$0].hasMoreRemote }
            guard !activeIndices.isEmpty else { break }

            iterations += 1

            let batchResults: [BatchResult]
            do { batchResults = try await withThrowingTaskGroup(of: BatchResult.self) { group in
                for idx in activeIndices {
                    let term = session.streams[idx].term
                    let start = session.streams[idx].nextRemoteStart
                    let filters = request.filters
                    var termOptions = request.options
                    termOptions.searchMode = .phrase
                    termOptions.wordDistance = 0
                    let apiURL = try self.configuration.apiURL(path: "/api/search-wrapper")

                    group.addTask {
                        let response = try await self.client.post(
                            SefariaSearchResponseDTO.self,
                            url: apiURL,
                            body: SefariaSearchBody(
                                query: term,
                                start: start,
                                size: batchSize,
                                filters: filters,
                                options: termOptions
                            ),
                            maxAttempts: 2
                        )
                        return (termIndex: idx, rawHits: response.hits.hits, total: response.hits.total.value)
                    }
                }
                var results: [BatchResult] = []
                for try await item in group {
                    results.append(item)
                }
                return results
            } } catch {
                try Task.checkCancellation()
                // A later part that fails does not take away what was found.
                guard candidateKeys.count > request.offset else { throw error }
                break
            }

            for result in batchResults {
                let idx = result.termIndex
                let rawHits = result.rawHits
                let total = result.total
                let stream = session.streams[idx]
                stream.total = total
                stream.nextRemoteStart += rawHits.count
                if rawHits.isEmpty || stream.nextRemoteStart >= total {
                    stream.hasMoreRemote = false
                }
                let hits = mapSearchHits(rawHits)
                for hit in hits {
                    let locatorKey = hit.id
                    if stream.hitsByLocator[locatorKey] == nil {
                        stream.orderedLocators.append(locatorKey)
                        stream.hitsByLocator[locatorKey] = hit
                    }
                }
            }

            guard !session.streams.isEmpty else { break }
            candidateKeys = session.streams[0].orderedLocators.filter { key in
                session.streams.dropFirst().allSatisfy { $0.hitsByLocator[key] != nil }
            }

            let hasReachedTarget = candidateKeys.count >= targetCount
            let hasAtLeastOneForOffset = candidateKeys.count > request.offset
            let allStreamsExhausted = !session.streams.contains(where: { $0.hasMoreRemote })

            if allStreamsExhausted || hasReachedTarget {
                break
            }
            if hasAtLeastOneForOffset,
               iterations >= maxBatchesPerCall || ContinuousClock.now - started > Self.longestWaitForMore {
                break
            }
        }

        if !session.streams.isEmpty {
            candidateKeys = session.streams[0].orderedLocators.filter { key in
                session.streams.dropFirst().allSatisfy { $0.hitsByLocator[key] != nil }
            }
        }

        var commonHits: [LibrarySearchHit] = []
        for key in candidateKeys {
            guard let first = session.streams[0].hitsByLocator[key] else { continue }
            var totalScore: Double = 0
            var scoreCount = 0
            for stream in session.streams {
                if let h = stream.hitsByLocator[key], let s = h.score {
                    totalScore += s
                    scoreCount += 1
                }
            }
            let combinedScore = scoreCount > 0 ? totalScore / Double(scoreCount) : nil
            commonHits.append(LibrarySearchHit(
                locator: first.locator,
                displayRef: first.displayRef,
                heRef: first.heRef,
                // Each word is its own request, so each snippet marks only its own word.
                snippet: SefariaSnippetMarks.combining(
                    session.streams.compactMap { $0.hitsByLocator[key]?.snippet }),
                score: combinedScore,
                isTranslation: first.isTranslation
            ))
        }

        commonHits.sort { a, b in
            let sa = a.score ?? 0
            let sb = b.score ?? 0
            if sa != sb {
                return sa > sb
            }
            return a.locator.persistenceKey < b.locator.persistenceKey
        }

        let slice = Array(commonHits.dropFirst(min(request.offset, commonHits.count)).prefix(request.limit))
        let anyStreamHasMore = session.streams.contains { $0.hasMoreRemote }
        let hasMoreCandidates = (commonHits.count > request.offset + slice.count) || anyStreamHasMore
        let nextOffset = (hasMoreCandidates && !slice.isEmpty) ? request.offset + slice.count : nil

        let total = anyStreamHasMore
            ? max(commonHits.count + (hasMoreCandidates ? 1 : 0), request.offset + slice.count + (hasMoreCandidates ? 1 : 0))
            : commonHits.count

        return LibrarySearchPage(hits: slice, total: total, nextOffset: nextOffset)
    }


    private func mapSearchHits(_ rawHits: [SefariaSearchResponseDTO.Hit], wordCount: Int = 1) -> [LibrarySearchHit] {
        rawHits.compactMap { hit -> LibrarySearchHit? in
            let inferred = SefariaRef.inferredWorkKey(from: hit.source.ref)
            let auditedWork = DefaultEditionPolicy.contains(inferred) ? inferred : nil
            guard let work = SefariaRef.workKey(from: hit.source.ref, among: knownTitles)
                ?? auditedWork
                ?? hit.source.indexTitle
                ?? hit.source.path?.split(separator: "/").last.map(String.init)
                ?? hit.source.title else { return nil }
            let snippet = hit.highlight?.values.first.flatMap { SefariaSnippetMarks.bestFragment($0, wordCount: wordCount) }
                ?? hit.source.content
                ?? hit.source.naiveLemmatizer
                ?? hit.source.exact
                ?? ""
            return LibrarySearchHit(
                locator: TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(hit.source.ref)),
                displayRef: hit.source.ref,
                heRef: hit.source.heRef,
                snippet: snippet,
                score: hit.score,
                versionTitle: hit.source.version,
                language: hit.source.lang,
                isTranslation: hit.source.isPrimary.map { !$0 }
            )
        }
    }

    private func hydrateCatalogInBackgroundIfNeeded() {
        guard knownTitles.isEmpty else { return }
        // Search hits already carry an index title/path. Catalog hydration improves
        // later reference parsing, but must not delay an otherwise successful search.
        Task { _ = try? await self.catalog(forceRefresh: false) }
    }

    func versions(for workKey: String) async throws -> [TextVersionMetadata] {
        let url = try configuration.apiURL(pathPrefix: "/api/texts/versions/", pathComponent: workKey)
        let name = "versions-" + SHA256.hash(data: Data(workKey.utf8)).map { String(format: "%02x", $0) }.joined()
        do {
            let values = try await client.get([SefariaVersion].self, url: url).map(\.metadata)
            try? await cache.encode(values, as: name)
            return values
        } catch LibraryBackendError.unavailableOffline {
            if let values: [TextVersionMetadata] = await cache.decode(name) { return values }
            throw LibraryBackendError.unavailableOffline
        }
    }

    func related(to locator: TextLocator) async throws -> [TextLocator] {
        guard case .canonicalRef(let ref) = locator.position else { throw LibraryBackendError.invalidLocator }
        let url = try configuration.apiURL(pathPrefix: "/api/related/", pathComponent: ref)
        let response = try await client.get(SefariaRelatedDTO.self, url: url)
        return response.links.compactMap { link in
            guard let ref = link.ref ?? link.sourceRef,
                  let work = SefariaRef.workKey(from: ref, knownTitles: Array(knownTitles)) else { return nil }
            return TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(ref))
        }
    }

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        guard locator.backend == .sefaria, case .canonicalRef(let ref) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        let requestedRef = SefariaRef.canonicalInput(ref)
        let sectionRef = relationshipSectionRef(for: requestedRef, workKey: locator.workKey)
        let rows = try await relationshipRows(for: sectionRef).links
        var results: [LibraryRelatedSource] = []
        var seen = Set<String>()
        let matchingRows = rows
            .filter { relationship($0, includes: requestedRef, sectionRef: sectionRef) }
            .sorted { relationshipSpecificity($0) < relationshipSpecificity($1) }
        for row in matchingRows {
            if let source = SefariaRelationshipMapper.source(row, knownTitles: knownTitles),
               seen.insert(source.id).inserted {
                results.append(DefaultEditionPolicy.preview(source))
            }
        }
        return results
    }


    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        guard locator.backend == .sefaria, case .canonicalRef(let ref) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        // The answer that already brings the links names every topic in both
        // languages; /api/ref-topic-links has only slugs ("terumah").
        let requestedRef = SefariaRef.canonicalInput(ref)
        let sectionRef = relationshipSectionRef(for: requestedRef, workKey: locator.workKey)
        let rows = try await relationshipRows(for: sectionRef).topics
        return SefariaRelationshipMapper.topics(rows.filter {
            anchors($0.anchorRefExpanded ?? [], or: $0.anchorRef, include: requestedRef, sectionRef: sectionRef)
        })
    }

    func invalidateSearchSession() {
        activeSession = nil
        activeSessionKey = nil
    }

    func clearTransientState() {
        searchServiceGeneration &+= 1
        searchServiceProbe?.cancel()
        searchServiceProbe = nil
        searchServiceObservation = nil
        knownTitles.removeAll()
        searchScope = nil
        sectionRefByReference.removeAll()
        relatedRowsBySection.removeAll()
        relatedTasksBySection.values.forEach { $0.cancel() }
        relatedTasksBySection.removeAll()
        catalogTask?.cancel()
        catalogTask = nil
        indexTasks.values.forEach { $0.cancel() }
        indexTasks.removeAll()
        contentsTasks.values.forEach { $0.cancel() }
        contentsTasks.removeAll()
        contentsByWork.removeAll()
        contentsRefreshes.removeAll()
        invalidateSearchSession()
    }

    private func rememberSectionReferences(_ dto: SefariaTextsV3DTO) {
        let canonicalSection = SefariaRef.canonicalInput(dto.sectionRef)
        sectionRefByReference[SefariaRef.canonicalInput(dto.ref)] = canonicalSection
        sectionRefByReference[canonicalSection] = canonicalSection
        for segment in map(dto, origin: .diskCache).asLibrarySection().segments {
            if case .canonicalRef(let reference) = segment.locator.position {
                sectionRefByReference[SefariaRef.canonicalInput(reference)] = canonicalSection
            }
        }
    }

    private func relationshipSectionRef(for requestedRef: String, workKey: String) -> String {
        if let known = sectionRefByReference[requestedRef] { return known }
        let suffix = requestedRef.hasPrefix(workKey + " ")
            ? String(requestedRef.dropFirst(workKey.count + 1))
            : ""
        let addressDepth = suffix.split(separator: ":").count
        let workUsuallyAddsCommentDepth = workKey.localizedCaseInsensitiveContains(" on ")
        if addressDepth > (workUsuallyAddsCommentDepth ? 2 : 1),
           let parent = SefariaRef.sectionAncestors(of: requestedRef).dropFirst().first {
            return parent
        }
        return requestedRef
    }

    private func relationshipRows(for sectionRef: String) async throws -> SefariaRelatedResponseDTO {
        if let cached = relatedRowsBySection[sectionRef] { return cached }
        if let task = relatedTasksBySection[sectionRef] { return try await task.value }
        let task = Task { try await loadRelationshipRows(for: sectionRef) }
        relatedTasksBySection[sectionRef] = task
        do {
            let rows = try await task.value
            relatedRowsBySection[sectionRef] = rows
            relatedTasksBySection.removeValue(forKey: sectionRef)
            return rows
        } catch {
            relatedTasksBySection.removeValue(forKey: sectionRef)
            throw error
        }
    }

    private func loadRelationshipRows(
        for sectionRef: String
    ) async throws -> SefariaRelatedResponseDTO {
        // "t": saved with the topics.
        let cacheName = "related-t-\(Data(sectionRef.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_"))"
        if let disk: SefariaRelatedResponseDTO = await cache.decode(cacheName) {
            return disk
        }
        let url = try configuration.apiURL(pathPrefix: "/api/related/", pathComponent: sectionRef)
        let response = try await client.get(SefariaRelatedResponseDTO.self, url: url, timeoutInterval: 15, maxAttempts: 2)
        try? await cache.encode(response, as: cacheName)
        return response
    }

    private func relationship(
        _ row: SefariaRelationshipLinkDTO,
        includes requestedRef: String,
        sectionRef: String
    ) -> Bool {
        anchors(row.anchorRefExpanded, or: row.anchorRef, include: requestedRef, sectionRef: sectionRef)
    }

    private func anchors(_ expanded: [String], or anchor: String?, include requestedRef: String,
                         sectionRef: String) -> Bool {
        guard requestedRef != sectionRef else { return true }
        return (expanded.isEmpty ? [anchor].compactMap { $0 } : expanded)
            .contains { SefariaRef.anchorReference($0, contains: requestedRef) }
    }

    /// Sefaria can return book-wide essays before links anchored to the exact
    /// segment. Exact/small anchors are the useful default for Inspector cards
    /// and also preserve deterministic linked-source navigation.
    private func relationshipSpecificity(_ row: SefariaRelationshipLinkDTO) -> Int {
        row.anchorRefExpanded.isEmpty ? 1 : row.anchorRefExpanded.count
    }

    private func map(_ dto: SefariaTextsV3DTO, origin: LibraryTextSection.Origin) -> SefariaSection {
        dto.section(origin: origin)
    }

    private func rememberTitles(_ entries: [SefariaTOCEntryDTO]) {
        for entry in entries {
            if let title = entry.title { knownTitles.insert(title) }
            rememberTitles(entry.contents)
        }
    }

    private static func mapCatalog(_ entry: SefariaTOCEntryDTO, parentPath: [String]) -> LibraryCatalogNode {
        if let title = entry.title {
            let locator = TextLocator(backend: .sefaria, workKey: title, position: .canonicalRef(title))
            var work = LibraryWork(locator: locator, title: title, heTitle: entry.heTitle,
                categories: parentPath, description: nil)
            work.searchPath = SefariaCatalogIdentity.searchPath(parentPath: parentPath, title: title)
            return LibraryCatalogNode(id: locator.persistenceKey, kind: .work, title: title,
                heTitle: entry.heTitle, work: work, children: [])
        }
        let title = entry.category ?? ""
        let path = parentPath + [title]
        return LibraryCatalogNode(id: SefariaCatalogIdentity.categoryID(path: path), kind: .category,
            title: title, heTitle: entry.heCategory, work: nil,
            children: entry.contents.map { mapCatalog($0, parentPath: path) })
    }

}

// MARK: - Exact shared sources through the original remote engine

extension SefariaRemoteStore {
    /// This is the existing basic service request, shared with ordinary search.
    /// It does not alter the original OR/CONTAINS continuation or reader caches.
    private func basicSearchResponse<Response: Decodable & Sendable>(
        _ type: Response.Type, request: LibrarySearchRequest
    ) async throws -> Response {
        let url = try configuration.apiURL(path: "/api/search-wrapper")
        return try await client.post(type, url: url, body: SefariaSearchBody(
            query: request.query, start: request.offset, size: request.limit,
            filters: request.filters, options: request.options), maxAttempts: 2)
    }

    /// Reads one explicitly selected edition. No default source, companion
    /// translation, section redirect, missing-segment fill or legacy alias cache.
    func exactText(reference: String, edition: SefariaExactEdition) async throws -> SefariaExactTextResult {
        try Task.checkCancellation()
        try edition.validate()
        guard SefariaExactIdentity.isValid(reference) else { throw LibraryBackendError.invalidLocator }
        let generation = searchServiceGeneration
        async let referenceCall = exactReference(reference)
        async let versionsCall = exactVersions(reference)
        async let textCall = exactJSON(pathPrefix: "/api/v3/texts/", reference: reference,
            query: [URLQueryItem(name: "version", value: edition.family + "|" + edition.title),
                    URLQueryItem(name: "fill_in_missing_segments", value: "0"),
                    URLQueryItem(name: "return_format", value: "text_only")], maximumBytes: 4_194_304)
        let (metadata, versions, payload) = try await (referenceCall, versionsCall, textCall)
        try validateExactGeneration(generation)
        let selected = try exactVersion(edition, versions: versions, book: metadata.indexTitle)
        try SefariaExactPayload.requireNoWarnings(payload.value)
        let text = try exactDecode(SefariaTextsV3DTO.self, data: payload.data)
        let sectionRef = try metadata.sectionReference()
        guard SefariaExactIdentity.equal(text.ref, reference),
              SefariaExactIdentity.equal(text.indexTitle, metadata.indexTitle),
              SefariaExactIdentity.equal(text.sectionRef, sectionRef),
              text.versions.count == 1, let version = text.versions.first,
              edition.matches(version),
              sameOptionalIdentity(version.actualLanguage, selected.version.actualLanguage),
              sameOptionalIdentity(version.direction, selected.version.direction),
              version.license == nil || selected.version.license == nil
                || sameOptionalIdentity(version.license, selected.version.license) else {
            throw SefariaExactIdentity.invalidResponse
        }
        let source = try exactSource(metadata: metadata, version: selected.version)
        let segments = try await exactSegments(version.text, metadata: metadata, generation: generation)
        let previous = try exactNavigation(text.prev, metadata.navigation.previousSectionRef)
        let next = try exactNavigation(text.next, metadata.navigation.nextSectionRef)
        guard let raw = String(data: payload.data, encoding: .utf8) else {
            throw SefariaExactIdentity.invalidResponse
        }
        try validateExactGeneration(generation)
        return .init(source: source, segments: segments, previousSectionRef: previous,
                     nextSectionRef: next, rawProviderPayload: raw)
    }

    /// Stateless bounded preview page. Raw service offset remains the only
    /// pagination position; Core's caller binds it to its query/source lifetime.
    /// This never hydrates full text or resets a foreground Boolean search.
    func exactSearch(_ request: LibrarySearchRequest) async throws -> SefariaExactSearchPage {
        try Task.checkCancellation()
        guard SefariaExactIdentity.isValid(request.query),
              (0..<10_000).contains(request.offset), (1...100).contains(request.limit),
              request.limit <= 10_000 - request.offset,
              request.scopeWorkKeys.isEmpty, request.filters.count <= 32,
              request.filters.allSatisfy({ SefariaExactIdentity.isValid($0, limit: 1_024) }),
              (0...100).contains(request.options.wordDistance),
              request.options.searchMode == .phrase || request.options.searchMode == .near else {
            throw LibraryBackendError.capabilityUnavailable
        }
        let generation = searchServiceGeneration
        let raw = try await basicSearchResponse(SefariaJSONValue.self, request: request)
        let data = try SefariaExactPayload.data(raw, maximumBytes: 4_194_304)
        try SefariaExactPayload.requireNoWarnings(raw)
        let status = try exactDecode(SefariaExactSearchStatusDTO.self, data: data)
        let response = try exactDecode(SefariaSearchResponseDTO.self, data: data)
        let count = response.hits.hits.count
        let consumed = request.offset + count
        guard !status.timedOut, status.shards.failed == 0, count <= request.limit,
              response.hits.total.relation.map({ ["eq", "gte"].contains($0) }) ?? true,
              response.hits.total.relation != "eq" || response.hits.total.value >= consumed,
              // Both an exact total and a lower bound can prove rows remain.
              // Such an empty page must not become terminal success.
              count > 0 || response.hits.total.relation == nil
                || response.hits.total.value <= request.offset else {
            throw SefariaExactIdentity.invalidResponse
        }
        try validateExactGeneration(generation)

        struct HitIdentity: Hashable { let reference: Data; let title: Data; let language: Data }
        var unique: [SefariaSearchResponseDTO.Hit] = []
        var seen = Set<HitIdentity>()
        var references: [String] = []
        var seenReferences = Set<Data>()
        for hit in response.hits.hits {
            try Task.checkCancellation()
            guard SefariaExactIdentity.isValid(hit.source.ref),
                  let title = hit.source.version, SefariaExactIdentity.isValid(title, limit: 2_048),
                  let language = hit.source.lang, ["he", "en"].contains(language),
                  hit.score.map(\.isFinite) ?? true else { throw SefariaExactIdentity.invalidResponse }
            let identity = HitIdentity(reference: Data(hit.source.ref.utf8),
                                       title: Data(title.utf8), language: Data(language.utf8))
            guard seen.insert(identity).inserted else { continue }
            unique.append(hit)
            if seenReferences.insert(identity.reference).inserted { references.append(hit.source.ref) }
        }
        let lookups = references.map { reference in
            ExactLookup(reference: reference, editions: unique.filter {
                SefariaExactIdentity.equal($0.source.ref, reference)
            }.compactMap { hit in
                guard let title = hit.source.version, let language = hit.source.lang else { return nil }
                return ExactSelection(title: title, language: language)
            })
        }
        let metadata = try await exactSearchMetadata(lookups, generation: generation)
        var results: [SefariaExactSearchHit] = []
        for hit in unique {
            try Task.checkCancellation()
            guard let item = metadata[Data(hit.source.ref.utf8)],
                  item.reference.isSegment, let title = hit.source.version, let language = hit.source.lang else {
                throw SefariaExactIdentity.invalidResponse
            }
            let matching = item.versions.filter {
                SefariaExactIdentity.equal($0.version.versionTitle, title)
                    && SefariaExactIdentity.equal($0.version.language, language)
            }
            guard matching.count == 1, let selected = matching.first,
                  SefariaExactIdentity.equal(selected.bookTitle, item.reference.indexTitle) else {
                throw SefariaExactIdentity.invalidResponse
            }
            if let claimedBook = hit.source.indexTitle,
               !SefariaExactIdentity.equal(claimedBook, item.reference.indexTitle) {
                throw SefariaExactIdentity.invalidResponse
            }
            let source = try exactSource(metadata: item.reference, version: selected.version)
            let field = request.options.matchMode == .hebrewLemmatized
                && request.query.unicodeScalars.contains(where: { (0x0590...0x05FF).contains(Int($0.value)) })
                ? "naive_lemmatizer" : "exact"
            let preview = hit.highlight?[field]?.first ?? hit.source.content
                ?? hit.source.naiveLemmatizer ?? hit.source.exact ?? ""
            guard preview.utf8.count <= 65_536 else { throw SefariaExactIdentity.invalidResponse }
            results.append(.init(source: source, title: source.hebrewRef ?? source.canonicalRef,
                                 snippet: preview.readerPlainText, score: hit.score))
        }
        let next = count > 0 && consumed < 10_000
            && (response.hits.total.relation != "eq" || consumed < response.hits.total.value)
            ? consumed : nil
        try validateExactGeneration(generation)
        return .init(hits: results, total: response.hits.total.value, rawHitCount: count,
                     nextOffset: next, totalRelation: response.hits.total.relation)
    }

    private struct ExactJSON: Sendable { let value: SefariaJSONValue; let data: Data }
    private struct ExactMetadata: Sendable {
        let reference: SefariaExactReferenceDTO
        let versions: [SefariaExactVersionDTO]
    }
    private struct ExactSelection: Sendable { let title: String; let language: String }
    private struct ExactLookup: Sendable { let reference: String; let editions: [ExactSelection] }

    private func exactJSON(pathPrefix: String, reference: String, query: [URLQueryItem] = [],
                           maximumBytes: Int) async throws -> ExactJSON {
        try Task.checkCancellation()
        let url = try configuration.apiURL(pathPrefix: pathPrefix, pathComponent: reference, queryItems: query)
        let value = try await client.get(SefariaJSONValue.self, url: url)
        let data = try SefariaExactPayload.data(value, maximumBytes: maximumBytes)
        return .init(value: value, data: data)
    }

    private func exactReference(_ reference: String) async throws -> SefariaExactReferenceDTO {
        guard SefariaExactIdentity.isValid(reference) else { throw LibraryBackendError.invalidLocator }
        let payload = try await exactJSON(pathPrefix: "/api/ref/", reference: reference, maximumBytes: 262_144)
        try SefariaExactPayload.requireNoWarnings(payload.value)
        let metadata = try exactDecode(SefariaExactReferenceDTO.self, data: payload.data)
        try metadata.validate(reference: reference)
        return metadata
    }

    private func exactVersions(_ reference: String) async throws -> [SefariaExactVersionDTO] {
        let payload = try await exactJSON(pathPrefix: "/api/texts/versions/", reference: reference,
                                          maximumBytes: 2_097_152)
        let versions = try exactDecode([SefariaExactVersionDTO].self, data: payload.data)
        guard (1...512).contains(versions.count) else { throw SefariaExactIdentity.invalidResponse }
        return versions
    }

    private func exactSearchMetadata(_ lookups: [ExactLookup], generation: UInt64) async throws -> [Data: ExactMetadata] {
        try await withThrowingTaskGroup(of: ExactMetadata.self) { group in
            var next = min(4, lookups.count)
            for lookup in lookups.prefix(next) {
                group.addTask { [self] in try await exactMetadata(lookup, generation: generation) }
            }
            var result: [Data: ExactMetadata] = [:]
            for try await item in group {
                try Task.checkCancellation()
                result[Data(item.reference.normalized.utf8)] = item
                if next < lookups.count {
                    let lookup = lookups[next]
                    next += 1
                    group.addTask { [self] in try await exactMetadata(lookup, generation: generation) }
                }
            }
            return result
        }
    }

    private func exactMetadata(_ lookup: ExactLookup, generation: UInt64) async throws -> ExactMetadata {
        try validateExactGeneration(generation)
        async let referenceCall = exactReference(lookup.reference)
        async let versionsCall = exactVersions(lookup.reference)
        let (metadata, versions) = try await (referenceCall, versionsCall)
        try validateExactGeneration(generation)
        // Discard every unrequested edition before returning from the child.
        // The page never retains 100 complete book-version catalogs.
        let selected = try lookup.editions.map { requested in
            try Task.checkCancellation()
            let matches = versions.filter {
                SefariaExactIdentity.equal($0.version.versionTitle, requested.title)
                    && SefariaExactIdentity.equal($0.version.language, requested.language)
            }
            guard matches.count == 1, let version = matches.first,
                  SefariaExactIdentity.equal(version.bookTitle, metadata.indexTitle) else {
                throw SefariaExactIdentity.invalidResponse
            }
            return version
        }
        return .init(reference: metadata, versions: selected)
    }

    private func exactVersion(_ edition: SefariaExactEdition, versions: [SefariaExactVersionDTO],
                              book: String) throws -> SefariaExactVersionDTO {
        let matches = versions.filter {
            SefariaExactIdentity.equal($0.version.versionTitle, edition.title)
                && SefariaExactIdentity.equal($0.version.language, edition.language)
        }
        guard matches.count == 1, let selected = matches.first,
              SefariaExactIdentity.equal(selected.bookTitle, book), edition.matches(selected.version) else {
            throw SefariaExactIdentity.invalidResponse
        }
        return selected
    }

    private func exactSource(metadata: SefariaExactReferenceDTO,
                             version: SefariaVersion) throws -> SefariaExactSource {
        guard let family = version.languageFamilyName, let actualLanguage = version.actualLanguage,
              SefariaExactIdentity.isValid(actualLanguage, limit: 64),
              let direction = version.direction, direction == (version.language == "he" ? "rtl" : "ltr"),
              version.license.map({ SefariaExactIdentity.isValid($0, limit: 1_024) }) ?? true else {
            throw SefariaExactIdentity.invalidResponse
        }
        let edition = SefariaExactEdition(language: version.language, title: version.versionTitle, family: family)
        try edition.validate()
        let url = try metadata.urlRef.map { reference in
            try configuration.apiURL(pathPrefix: "/", pathComponent: reference,
                queryItems: [URLQueryItem(name: direction == "rtl" ? "vhe" : "ven",
                                         value: family + "|" + version.versionTitle)])
        }
        return .init(canonicalRef: metadata.normalized, sectionRef: try metadata.sectionReference(),
            bookTitle: metadata.indexTitle, hebrewRef: metadata.hebrew, edition: edition,
            actualLanguage: actualLanguage, direction: direction, sourceURL: url, license: version.license)
    }

    private func exactSegments(_ value: SefariaJSONValue?, metadata: SefariaExactReferenceDTO,
                                generation: UInt64) async throws -> [SefariaExactTextSegment] {
        let cells: [SefariaJSONValue]
        switch value {
        case .some(.string(let text)) where metadata.isSegment: cells = [.string(text)]
        case .some(.array(let values)): cells = values
        default: throw SefariaExactIdentity.invalidResponse
        }
        guard (1...100).contains(cells.count), !metadata.isSegment || cells.count == 1 else {
            throw SefariaExactIdentity.invalidResponse
        }
        let texts: [String?] = try cells.map { cell in
            switch cell {
            case .null: return nil
            case .string(let text):
                guard text.utf8.count <= 262_144 else { throw SefariaExactIdentity.invalidResponse }
                let plain = text.readerPlainText
                return plain.isEmpty ? nil : plain
            default: throw SefariaExactIdentity.invalidResponse
            }
        }
        if metadata.isSegment {
            guard let text = texts[0], let ordinal = metadata.startIndexes.last else {
                throw SefariaExactIdentity.invalidResponse
            }
            return [.init(canonicalRef: metadata.normalized, hebrewRef: metadata.hebrew,
                          text: text, ordinal: ordinal)]
        }

        // RefView publishes actual first_subref/next_segment_ref. Follow those
        // original addresses instead of appending guessed colon/index suffixes.
        // Every nonempty selected-version slot must be accounted for; a limit,
        // missing hop or changed section refuses the whole read, never truncates.
        var remaining = Set(texts.indices.filter { texts[$0] != nil })
        guard !remaining.isEmpty, var reference = metadata.navigation.firstSubref,
              let lastReference = metadata.navigation.lastSubref else { throw SefariaExactIdentity.invalidResponse }
        var result: [SefariaExactTextSegment] = []
        var seen = Set<Data>()
        var previousOrdinal = 0
        for _ in 0..<100 {
            guard seen.insert(Data(reference.utf8)).inserted else { throw SefariaExactIdentity.invalidResponse }
            let segment = try await exactReference(reference)
            try validateExactGeneration(generation)
            guard segment.isSegment,
                  SefariaExactIdentity.equal(segment.indexTitle, metadata.indexTitle),
                  SefariaExactIdentity.equal(try segment.sectionReference(), metadata.normalized),
                  segment.startIndexes.dropLast().elementsEqual(metadata.startIndexes),
                  let ordinal = segment.startIndexes.last, ordinal > previousOrdinal,
                  ordinal <= texts.count else { throw SefariaExactIdentity.invalidResponse }
            previousOrdinal = ordinal
            if let text = texts[ordinal - 1] {
                result.append(.init(canonicalRef: segment.normalized, hebrewRef: segment.hebrew,
                                    text: text, ordinal: ordinal))
                remaining.remove(ordinal - 1)
            }
            if remaining.isEmpty { return result }
            guard let next = segment.navigation.nextSegmentRef,
                  !SefariaExactIdentity.equal(reference, lastReference) else {
                throw SefariaExactIdentity.invalidResponse
            }
            reference = next
        }
        throw SefariaExactIdentity.invalidResponse
    }

    private func exactNavigation(_ text: String?, _ metadata: String?) throws -> String? {
        guard text.map({ SefariaExactIdentity.isValid($0) }) ?? true,
              metadata.map({ SefariaExactIdentity.isValid($0) }) ?? true,
              text == nil || metadata == nil || sameOptionalIdentity(text, metadata) else {
            throw SefariaExactIdentity.invalidResponse
        }
        return text ?? metadata
    }

    private func sameOptionalIdentity(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (.none, .none): true
        case (.some(let lhs), .some(let rhs)): SefariaExactIdentity.equal(lhs, rhs)
        default: false
        }
    }

    private func exactDecode<Value: Decodable>(_ type: Value.Type, data: Data) throws -> Value {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw SefariaExactIdentity.invalidResponse }
    }

    private func validateExactGeneration(_ generation: UInt64) throws {
        try Task.checkCancellation()
        guard searchServiceGeneration == generation else { throw LibraryBackendError.staleRequest }
    }
}

/// Shared with source-qualified controls; no alternate transport or provider.
enum SefariaSelectedVersionRequest {
    static func cacheName(ref: String, version: LibraryTextVersionSelection) throws -> String {
        let key = try JSONEncoder().encode([ref, version.title, version.language])
        return "selected-section-" + SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
    }

    static func metadata(
        for selection: LibraryTextVersionSelection, in versions: [SefariaVersion]
    ) throws -> SefariaVersion {
        let matches = versions.filter {
            $0.versionTitle == selection.title && $0.language == selection.language
        }
        guard matches.count == 1, let selected = matches.first else {
            throw LibraryBackendError.invalidResponse("The selected text edition is unavailable or ambiguous.")
        }
        return selected
    }

    static func queryItems(for version: SefariaVersion) throws -> [URLQueryItem] {
        guard let family = version.languageFamilyName, !family.isEmpty else {
            throw LibraryBackendError.invalidResponse("The selected text edition has no language family.")
        }
        return [
            URLQueryItem(name: "version", value: "\(family)|\(version.versionTitle)"),
            URLQueryItem(name: "version", value: version.isSource == true ? "translation" : "source"),
            URLQueryItem(name: "fill_in_missing_segments", value: "0"),
            URLQueryItem(name: "return_format", value: "text_only")
        ]
    }

    static func validate(
        _ dto: SefariaTextsV3DTO, locator: TextLocator, version: LibraryTextVersionSelection
    ) throws {
        guard case .canonicalRef(let ref) = locator.position,
              dto.indexTitle == locator.workKey,
              SefariaRef.canonicalInput(dto.ref) == SefariaRef.canonicalInput(ref),
              !dto.sectionRef.isEmpty else {
            throw LibraryBackendError.invalidResponse("The selected edition returned a different source.")
        }
        _ = try metadata(for: version, in: dto.versions)
    }
}

/// Sefaria marks matches with `<b>` and may split one passage into several
/// fragments. These helpers keep every matched word visible in one snippet.
enum SefariaSnippetMarks {
    /// The fragment with the most different matched words. When a match is cut
    /// between two fragments, the one holding the missing word is added.
    static func bestFragment(_ fragments: [String], wordCount: Int) -> String? {
        guard wordCount > 1, fragments.count > 1 else { return fragments.first }
        let words = fragments.map { Set(markedWords($0).map(withoutPoints)) }
        guard let most = words.map(\.count).max(),
              let best = words.firstIndex(where: { $0.count == most }) else { return fragments.first }
        guard most < wordCount,
              let other = words.firstIndex(where: { !$0.isSubset(of: words[best]) }) else { return fragments[best] }
        return fragments[min(best, other)] + " … " + fragments[max(best, other)]
    }

    /// Marks in the first snippet what the others mark, and adds a snippet
    /// whose matches are not part of that text.
    static func combining(_ snippets: [String]) -> String {
        guard var result = snippets.first else { return "" }
        for snippet in snippets.dropFirst() where snippet != result {
            let words = Set(markedWords(snippet))
            guard !words.isEmpty else { continue }
            result = marking(words, in: result)
            if words.isDisjoint(with: markedWords(result)) { result += " … " + snippet }
        }
        return result
    }

    private static func markedWords(_ html: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "<b>(.*?)</b>", options: .dotMatchesLineSeparators) else { return [] }
        let text = html as NSString
        return regex.matches(in: html, range: NSRange(location: 0, length: text.length))
            .map { text.substring(with: $0.range(at: 1)) }
            .filter { !$0.isEmpty }
    }

    private static func marking(_ words: Set<String>, in html: String) -> String {
        let list = words.sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        // Existing marks and tags are consumed first; only free whole words reach group 1.
        let pattern = "<b>.*?</b>|<[^>]*>|(?<![\\p{L}\\p{M}\\p{N}])(\(list))(?![\\p{L}\\p{M}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return html }
        let result = NSMutableString(string: html)
        for match in regex.matches(in: html, range: NSRange(location: 0, length: result.length)).reversed() {
            let range = match.range(at: 1)
            guard range.location != NSNotFound else { continue }
            result.replaceCharacters(in: range, with: "<b>\(result.substring(with: range))</b>")
        }
        return result as String
    }

    private static func withoutPoints(_ word: String) -> String {
        String(String.UnicodeScalarView(word.unicodeScalars.filter { !(0x0591...0x05C7).contains(Int($0.value)) }))
    }
}

private extension LibraryTextSection {
    var hasReadableText: Bool {
        segments.contains { segment in
            [segment.primaryText, segment.translation ?? ""].contains {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }
}
