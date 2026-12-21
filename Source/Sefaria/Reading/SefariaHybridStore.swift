import Foundation
import CryptoKit
import ZIPFoundation

actor SefariaHybridStore: LibraryVersionedTextProviding {
    private let offline: SefariaOfflineStore
    private let remote: any LibraryVersionedTextProviding
    private let isOffline: @Sendable () async -> Bool
    private let navigation: any LibraryNavigationProviding
    private var memoryCache: [String: LibraryTextSection] = [:]
    private var cacheOrder: [String] = []
    private let cacheLimit: Int

    init(
        offline: SefariaOfflineStore,
        remote: any LibraryVersionedTextProviding,
        navigation: any LibraryNavigationProviding,
        cacheLimit: Int = 12,
        isOffline: @escaping @Sendable () async -> Bool = { false }
    ) {
        self.offline = offline
        self.remote = remote
        self.navigation = navigation
        self.cacheLimit = cacheLimit
        self.isOffline = isOffline
    }

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let work = LibraryWork(locator: locator, title: locator.workKey, heTitle: nil,
                categories: [], description: nil)
            let items = try await navigation.navigationItems(for: work)
            return try await section(at: LibraryReadingUnitPolicy.resolve(locator, navigationItems: items))
        }
        try Task.checkCancellation()
        do {
            return try await offline.section(at: locator)
        } catch {
            try Task.checkCancellation()
            if await isOffline() { throw error }
            if let cached = memoryCache[locator.persistenceKey] { return cached }
            #if DEBUG
            print("[SefariaHybridStore] Local read failed for \(locator), falling back to remote: \(error)")
            #endif
            do {
                let fetched = try await remote.section(at: locator)
                remember(fetched)
                prefetch(fetched.next)
                return fetched
            } catch is URLError {
                throw LibraryBackendError.unavailableOffline
            }
        }
    }

    func section(
        at locator: TextLocator, version: LibraryTextVersionSelection
    ) async throws -> LibraryTextSection {
        try Task.checkCancellation()
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let work = LibraryWork(locator: locator, title: locator.workKey, heTitle: nil, categories: [], description: nil)
            let items = try await navigation.navigationItems(for: work)
            return try await section(at: LibraryReadingUnitPolicy.resolve(locator, navigationItems: items), version: version)
        }
        if let local = try? await offline.section(at: locator, version: version) { return local }
        try Task.checkCancellation()
        if await isOffline() { throw LibraryBackendError.unavailableOffline }
        do {
            return try await remote.section(at: locator, version: version)
        } catch is URLError {
            throw LibraryBackendError.unavailableOffline
        }
    }

    func clearTransientState() {
        memoryCache.removeAll()
        cacheOrder.removeAll()
    }

    private func remember(_ section: LibraryTextSection) {
        let key = section.locator.persistenceKey
        memoryCache[key] = section
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while cacheOrder.count > cacheLimit, let oldest = cacheOrder.first {
            cacheOrder.removeFirst()
            memoryCache.removeValue(forKey: oldest)
        }
    }

    private func prefetch(_ locator: TextLocator?) {
        guard let locator, memoryCache[locator.persistenceKey] == nil else { return }
        Task(priority: .utility) { [weak self] in _ = try? await self?.section(at: locator) }
    }
}

actor SefariaHybridRelationshipsStore: LibraryRelationshipsProviding, LibraryMetadataProviding {
    private let offline: SefariaOfflineStore
    private let remote: any LibraryRelationshipsProviding & LibraryMetadataProviding
    private let isOffline: @Sendable () async -> Bool

    init(offline: SefariaOfflineStore, remote: any LibraryRelationshipsProviding & LibraryMetadataProviding,
         isOffline: @escaping @Sendable () async -> Bool = { false }) {
        self.isOffline = isOffline
        self.offline = offline
        self.remote = remote
    }

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        let installed = await offline.contains(workKey: locator.workKey)
        if installed {
            do {
                switch try await offline.relationshipAvailability(at: locator) {
                case .available(let local): return local
                case .missing: break
                }
            } catch {
                #if DEBUG
                print("[SefariaHybridRelationshipsStore] Local relationship lookup failed for \(locator), falling back to remote: \(error)")
                #endif
            }
        }
        try Task.checkCancellation()
        if await isOffline() { throw LibraryBackendError.unavailableOffline }
        return try await remote.links(for: locator)
    }

    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        try Task.checkCancellation()
        if await isOffline() { throw LibraryBackendError.unavailableOffline }
        return try await remote.topics(for: locator)
    }

    func versions(for workKey: String) async throws -> [TextVersionMetadata] {
        try Task.checkCancellation()
        if await isOffline() { return try await offline.index(for: workKey).versions.map(\.metadata) }
        return try await remote.versions(for: workKey)
    }

    func related(to locator: TextLocator) async throws -> [TextLocator] {
        try Task.checkCancellation()
        if await isOffline() { return try await links(for: locator).map(\.locator) }
        return try await remote.related(to: locator)
    }
}

// MARK: - Installed edition search

/// Searches the same archives the reader opens. An explicit local request never
/// sends its query over the network or expands a library into the reader cache.
protocol LocalSefariaSearch: LibrarySearchProviding {
    func search(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode) async throws -> LibrarySearchPage
}

actor SefariaOfflineSearchStore: LocalSefariaSearch {
    private let archiveSource: @Sendable () async throws -> [String: URL]
    private let cache: URL?
    private struct CachedPage: Codable {
        let fingerprint: Data
        let page: LibrarySearchPage
    }

    init(packages: SefariaPackageManager, cache: URL? = nil) {
        self.archiveSource = { try await packages.searchArchives() }
        self.cache = cache
    }

    init(archiveSource: @escaping @Sendable () async throws -> [String: URL], cache: URL? = nil) {
        self.archiveSource = archiveSource
        self.cache = cache
    }

    // Direct mapping keeps at most 16 pages of 512 KiB each. A collision is
    // always a miss. No query or archive path is written to the cache.
    private func cacheEntry(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode, archives: [String: URL]) throws -> (URL, Data)? {
        guard let cache else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var hash = SHA256()
        hash.update(data: Data("quoted-boundary-v3/\(mode.rawValue)".utf8))
        if request.options.sortOrder == .chronological {
            hash.update(data: Data("title-bound-row-v3/\(SefariaCompositionDate.evidenceSHA256)".utf8))
        }
        hash.update(data: try encoder.encode(request))
        for title in archives.keys.sorted() where request.scopeWorkKeys.isEmpty || request.scopeWorkKeys.contains(title) {
            try Task.checkCancellation()
            guard let file = archives[title] else { continue }
            hash.update(data: try encoder.encode(title))
            hash.update(data: Data(try SefariaOfflineStore.fileRevision(file).utf8))
        }
        let digest = Data(hash.finalize())
        return (cache.appendingPathComponent("\(digest[0] % 16).json"), digest)
    }

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await search(request, mode: .standard)
    }

    func search(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode) async throws -> LibrarySearchPage {
        guard request.offset >= 0, request.limit > 0, request.offset <= Int.max - request.limit else {
            throw LibraryBackendError.invalidResponse("Invalid search page")
        }
        try Task.checkCancellation()
        let query = try PackageQuery(request, mode: mode)
        guard mode != .standard || !query.groups.isEmpty else { return .init(hits: [], total: 0, nextOffset: nil) }
        let archives = try await archiveSource()
        guard !archives.isEmpty else { throw LibraryBackendError.unavailableOffline }
        let slot = try cacheEntry(request, mode: mode, archives: archives)
        if let (url, digest) = slot, let bytes = try? Data(contentsOf: url),
           let cached = try? JSONDecoder().decode(CachedPage.self, from: bytes),
           cached.fingerprint == digest {
            try Task.checkCancellation()
            return cached.page
        }
        var results = PackageResults(request: request)
        for title in archives.keys.sorted() {
            try Task.checkCancellation()
            guard request.scopeWorkKeys.isEmpty || request.scopeWorkKeys.contains(title),
                  let url = archives[title] else { continue }
            try autoreleasepool {
                try scan(url, title: title, query: query, results: &results)
            }
        }
        let page = results.page()
        try Task.checkCancellation()
        if let (url, digest) = slot,
           let data = try? JSONEncoder().encode(CachedPage(fingerprint: digest, page: page)),
           data.count <= 512 * 1024 {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
        return page
    }

    // Cold catalog discovery only needs the index, never every expanded book.
    static func installedIndex(_ title: String, at url: URL) throws -> SefariaOfflineIndexDTO {
        let archive = try Archive(url: url, accessMode: .read)
        let name = "\(title)_index.json"
        let index = try decode(archive[name], in: archive, as: SefariaOfflineIndexDTO.self)
        guard index.title == title else { throw LibraryBackendError.corruptData("Mismatched installed index") }
        return index
    }

    private static func decode<T: Decodable>(_ entry: Entry?, in archive: Archive, as type: T.Type) throws -> T {
        guard let entry, entry.type == .file else {
            throw LibraryBackendError.corruptData("Missing installed data")
        }
        var data = Data()
        let checksum = try archive.extract(entry) { portion in
            try Task.checkCancellation()
            data.append(portion)
        }
        guard checksum == entry.checksum else { throw LibraryBackendError.corruptData("Invalid archive checksum") }
        return try JSONDecoder().decode(type, from: data)
    }

    private struct HebrewPostings: Decodable {
        let title: String
        let names: [String]
        let postings: [String: [Int]]

        /// An embedded chapter can own many section names. The ungrouped
        /// format instead uses one metadata file per name. If the mapping is
        /// ambiguous, leave the existing full scan in charge.
        func selection(keys: [String], files: Set<String>) -> [String: Set<String>]? {
            guard Set(names).count == names.count else { return nil }
            let indices = Set(keys.flatMap { postings[$0] ?? [] })
            guard indices.allSatisfy({ names.indices.contains($0) }) else { return nil }

            var covered = Set<String>()
            var result: [String: Set<String>] = [:]
            for (index, name) in names.enumerated() {
                var file = name + ".metadata.json"
                if !files.contains(file) {
                    guard let colon = name.lastIndex(of: ":") else { return nil }
                    file = String(name[..<colon]) + ".metadata.json"
                    guard files.contains(file) else { return nil }
                }
                covered.insert(file)
                if indices.contains(index) { result[file, default: []].insert(name) }
            }
            guard covered == files else { return nil }
            return result
        }
    }

    private func scan(_ url: URL, title: String, query: PackageQuery, results: inout PackageResults) throws {
        let archive = try Archive(url: url, accessMode: .read)
        var entries: [String: Entry] = [:]
        for entry in archive where entry.type == .file && entry.path.hasSuffix(".json") {
            guard entries.updateValue(entry, forKey: entry.path) == nil else {
                throw LibraryBackendError.corruptData("Duplicate file in installed work")
            }
        }
        func decode<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
            try Self.decode(entries[name], in: archive, as: type)
        }
        let index = try decode("\(title)_index.json", as: SefariaOfflineIndexDTO.self)
        guard index.title == title else { throw LibraryBackendError.corruptData("Mismatched installed index") }
        let path = SefariaCatalogIdentity.searchPath(parentPath: index.categories ?? ["Downloaded"], title: title)
        guard results.request.filters.isEmpty || results.request.filters.contains(where: {
            path == $0 || path.hasPrefix($0 + "/")
        }) else { return }

        let composition = SefariaCompositionDate.lookup(index: index)
        var foundSections = false
        var sectionFiles = entries.keys.filter { $0.hasSuffix(".metadata.json") }
        guard !sectionFiles.isEmpty else { throw LibraryBackendError.corruptData("No sections in \(title)") }
        var selectedChildren: [String: Set<String>]?
        if let keys = query.lookupKeys,
           let entry = entries["cr-hebrew-v1.json"] ?? entries[title + ".cr-hebrew-v1.json"],
           let table = try? Self.decode(entry, in: archive, as: HebrewPostings.self),
           table.title == title,
           let selection = table.selection(keys: keys, files: Set(sectionFiles)) {
            if selection.isEmpty { return }
            selectedChildren = selection
            sectionFiles = Array(selection.keys)
        }
        for file in sectionFiles.sorted(by: Self.naturalOrder) {
            try Task.checkCancellation()
            let metadata = try decode(file, as: SefariaOfflineMetadataDTO.self)
            var parts = metadata.flattenedSections
            if let selected = selectedChildren?[file] {
                let candidates = parts.filter { selected.contains($0.sectionRef) }
                // A mismatched group falls back to checking the entire file.
                if Set(candidates.map(\.sectionRef)) == selected { parts = candidates }
            }
            // Share decoded version bodies only within this parent. Releasing
            // them before the next chapter bounds memory even on a full scan.
            var documents: [String: SefariaJSONValue] = [:]
            for part in parts.sorted(by: { Self.naturalOrder($0.sectionRef, $1.sectionRef) }) {
                foundSections = true
                var seen = Set<LibraryTextVersionSelection>()
                for pointer in part.versions {
                    let selection = LibraryTextVersionSelection(title: pointer.versionTitle, language: pointer.language)
                    guard seen.insert(selection).inserted else { continue }
                    let name = SefariaOfflineStore.versionFile(part, pointer)
                    let document: SefariaJSONValue
                    if let cached = documents[name] {
                        document = cached
                    } else {
                        document = try decode(name, as: SefariaJSONValue.self)
                        documents[name] = document
                    }
                    let body = document.value(inSectionsFor: part.sectionRef) ?? document
                    let strings = body.addressedSegments
                    let prefix = SefariaRef.segmentPrefix(part.sectionRef)
                    // Never carry a boundary across sections, files or versions.
                    var prior: (number: Int, text: String, words: [String])?
                    for (address, raw) in strings {
                        try Task.checkCancellation()
                        guard let raw else { prior = nil; continue }
                        let single = strings.count == 1 && part.ref != part.sectionRef
                        let suffix = address.map(String.init).joined(separator: ":")
                        let ref = single ? part.ref : prefix + suffix
                        let heRef = single ? part.heRef : part.heRef.map { "\($0):\(suffix)" }
                        func record(_ start: String, _ display: String, _ hebrew: String?, _ snippet: String, _ score: Double) {
                            let locator = TextLocator(backend: .sefaria, workKey: title, position: .canonicalRef(start))
                            results.append(.init(locator: locator, displayRef: display, heRef: hebrew,
                                                 snippet: snippet, score: score,
                                                 versionTitle: selection.title, language: selection.language),
                                           composition: composition)
                        }
                        let text = PackageQuery.visible(raw)
                        let words = query.words(text)
                        if let score = query.score(text, words: words) {
                            record(ref, ref, heRef, text, score)
                        }
                        guard query.crossesBoundary, address.count == 1, let n = address.first,
                              prefix.hasSuffix(":"), part.ref == part.sectionRef, !words.isEmpty,
                              raw.range(of: #"<\s*h[1-6]\b"#, options: [.regularExpression, .caseInsensitive]) == nil
                        else { prior = nil; continue }
                        if let previous = prior, previous.number + 1 == n,
                           query.bridges(previous.words, words) {
                            let start = prefix + String(previous.number)
                            let range = "\(previous.number)-\(n)"
                            record(start, prefix + range, part.heRef.map { "\($0):\(range)" },
                                   previous.text + " " + text, 1.0 / Double(previous.words.count + words.count))
                        }
                        prior = (n, text, words)
                    }
                }
            }
        }
        guard foundSections else { throw LibraryBackendError.corruptData("No sections in \(title)") }
    }

    private static func naturalOrder(_ a: String, _ b: String) -> Bool {
        let cmp = a.compare(b, options: .numeric, locale: Locale(identifier: "en_US_POSIX"))
        return cmp == .orderedSame ? a < b : cmp == .orderedAscending
    }
}

struct PackageResults {
    let request: LibrarySearchRequest
    private var hits: [(hit: LibrarySearchHit, years: ClosedRange<Int>?)] = []
    private var total = 0

    init(request: LibrarySearchRequest) { self.request = request }

    mutating func append(_ hit: LibrarySearchHit, composition: SefariaCompositionDate?) {
        total += 1
        hits.append((hit, composition?.years))
        if hits.count - (request.limit + request.offset) >= 512 { trim() }
    }

    // Only the requested prefix and one batch are retained, even for common words.
    private mutating func trim() {
        let options = request.options
        hits.sort { lhs, rhs in
            if options.sortOrder == .chronological {
                // Compare interval start, then end. Unknown dates stay last
                // in either direction. Equal dates use the canonical tie-break.
                switch (lhs.years, rhs.years) {
                case let (a?, b?) where a != b:
                    let earlier = (a.lowerBound, a.upperBound) < (b.lowerBound, b.upperBound)
                    return options.reverseSort ? !earlier : earlier
                case (_?, nil): return true
                case (nil, _?): return false
                default: break
                }
            }
            let first = options.reverseSort ? rhs.hit : lhs.hit
            let second = options.reverseSort ? lhs.hit : rhs.hit
            if options.sortOrder == .relevance, first.score != second.score {
                return (first.score ?? 0) > (second.score ?? 0)
            }
            let cmp = first.displayRef.compare(second.displayRef, options: .numeric,
                                               locale: Locale(identifier: "en_US_POSIX"))
            return cmp == .orderedSame ? first.id < second.id : cmp == .orderedAscending
        }
        let end = request.offset + request.limit
        if hits.count > end { hits.removeSubrange(end...) }
    }

    mutating func page(backend: BackendID = .sefaria) -> LibrarySearchPage {
        trim()
        let rows = hits.dropFirst(request.offset).map { entry in
            var hit = entry.hit
            if backend == .sefaria, request.options.sortOrder == .chronological {
                hit.zipComposition = .init(years: entry.years)
            }
            return hit
        }
        let next = request.offset + rows.count
        return .init(hits: rows, total: total, nextOffset: next < total ? next : nil,
                     sourceEvidence: .init(backend: backend, rawHitCount: rows.count,
                                           allRowsMapped: true, totalRelation: "eq"))
    }
}

/// Explicit local-only expansion. The standard provider keeps the caller's
/// phrase, distance, OR and match settings. Expanded modes AND distinct terms.
enum SefariaOfflineMatchMode: String, Sendable {
    case standard, hebrew, spelling, semantic
}

private extension Unicode.Scalar {
    var isArchiveNikud: Bool {
        switch value {
        case 0x05B0...0x05BC, 0x05BF, 0x05C1, 0x05C2, 0x05C7: return true
        default: return false
        }
    }
}

private struct HebrewExpansion {
    private let forms: [String: Set<Int>]
    private let termCount: Int

    init(_ text: String, spelling: Bool) throws {
        let words = Self.tokens(text)
        guard (1...128).contains(words.count), words.allSatisfy({ word in
            word.unicodeScalars.count >= 3 &&
                word.unicodeScalars.allSatisfy { (0x05D0...0x05EA).contains($0.value) }
        }) else {
            throw LibraryBackendError.invalidResponse("Enter 1–128 Hebrew words of at least three letters each.")
        }
        if spelling && (words.count > 8 || words.contains(where: { $0.count > 32 })) {
            throw LibraryBackendError.invalidResponse("Spelling search accepts up to 8 words of at most 32 letters.")
        }
        let prefixes = ["", "ב", "כ", "ל", "מ", "ש", "ה", "מה", "שה", "כש", "שב", "של", "שמ", "שכ"]
        let allPrefixes = prefixes + prefixes.map { "ו" + $0 }
        let unique = Set(words)
        var index: [String: Set<Int>] = [:]
        for (id, word) in unique.enumerated() {
            var stems: Set<String> = [word]
            if spelling {
                let letters = Array(word)
                for i in 1..<letters.count {
                    let left = String(letters[..<i])
                    let right = String(letters[i...])
                    for vowel in ["י", "ו"] { stems.insert(left + vowel + right) }
                    if letters.count > 3, i < letters.count - 1, "יו".contains(letters[i]) {
                        stems.insert(left + right.dropFirst())
                    }
                }
            }
            for prefix in allPrefixes {
                for stem in stems { index[prefix + stem, default: []].insert(id) }
            }
        }
        forms = index
        termCount = unique.count
    }

    func score(_ text: String) -> Double? {
        let tokens = Self.tokens(text)
        var found = Set<Int>()
        var occurrences = 0
        for token in tokens {
            guard let terms = forms[token] else { continue }
            found.formUnion(terms)
            occurrences += 1
        }
        guard found.count == termCount else { return nil }
        return Double(occurrences) / Double(tokens.count)
    }

    private static func tokens(_ input: String) -> [String] {
        let scalars = input.decomposedStringWithCompatibilityMapping.unicodeScalars.filter {
            switch $0.value {
            case 0x0591...0x05AF, 0x05BD, 0x05C4, 0x05C5,
                 0x200B...0x200F, 0x202A...0x202E, 0x2066...0x2069, 0xFEFF: return false
            default: return !$0.isArchiveNikud && !"'\"׳״‘’“”\u{60}".unicodeScalars.contains($0)
            }
        }
        return String(scalars).precomposedStringWithCanonicalMapping
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}

/// The archive's phrase search is a raw substring search. Swift compares
/// canonically equivalent strings without changing the source or its offsets.
/// Other modes use the ordinary package tokenizer, distance and expansion rules.
struct ArchiveLiteralMatcher {
    private let phrase: String
    private let query: PackageQuery?
    private let ignoreNikud: Bool

    init(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode = .standard) throws {
        let literal = mode == .standard && request.options.searchMode == .phrase
        ignoreNikud = literal && request.options.ignoreHebrewNikud == true
        if ignoreNikud {
            let key = Self.withoutNikud(request.query)
            phrase = key.allSatisfy(\.isWhitespace) ? "" : key
        } else {
            phrase = request.query
        }
        query = literal ? nil : try PackageQuery(request, mode: mode)
    }

    // Comparison keys only. Retain cantillation, meteg, punctuation and case.
    private static func withoutNikud(_ text: String) -> String {
        String(text.decomposedStringWithCanonicalMapping.unicodeScalars.filter { !$0.isArchiveNikud })
    }

    func score(_ raw: String) -> Double? {
        guard let query else {
            guard !phrase.isEmpty else { return nil }
            return (ignoreNikud ? Self.withoutNikud(raw) : raw).contains(phrase) ? 1 : nil
        }
        let visible = PackageQuery.visible(raw)
        return query.score(visible, words: query.words(visible))
    }

    func matches(_ raw: String) -> Bool { score(raw) != nil }
}

private struct PackageQuery {
    private let expansion: HebrewExpansion?
    let groups: [[String]]
    private let marked: Bool
    let options: LibrarySearchOptions

    init(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode) throws {
        guard mode != .semantic else { throw LibraryBackendError.unavailableOffline }
        expansion = mode == .standard ? nil : try HebrewExpansion(request.query, spelling: mode == .spelling)
        options = request.options
        let terms = SefariaRemoteStore.extractSearchTerms(from: request.query)
            .map { Self.tokens($0, marked: true) }.filter { !$0.isEmpty }
        marked = terms.joined().contains { $0.contains("״") || $0.contains("׳") }
        groups = request.options.searchMode == .phrase && !terms.isEmpty ? [terms.flatMap { $0 }] : terms
    }

    // Other scripts, broad expansions and legacy packages retain the full scan.
    var lookupKeys: [String]? {
        guard expansion == nil, groups.count == 1, groups[0].count == 1,
              let word = groups[0].first, !word.isEmpty,
              word.unicodeScalars.allSatisfy({ (0x05D0...0x05EA).contains($0.value) }) else { return nil }
        var result = [word]
        if options.matchMode == .hebrewLemmatized {
            result += "והבכלמש".map { String($0) + word }
        }
        return result
    }

    var crossesBoundary: Bool {
        expansion == nil && options.searchMode == .phrase && options.matchMode == .exact &&
            groups.count == 1 && groups[0].count > 1
    }

    func bridges(_ left: [String], _ right: [String]) -> Bool {
        let phrase = groups[0]
        let low = max(1, phrase.count - right.count)
        let high = min(phrase.count - 1, left.count)
        guard low <= high else { return false }
        return (low...high).contains { split in
            phrase.indices.allSatisfy { i in
                matches(i < split ? left[left.count - split + i] : right[i - split], phrase[i])
            }
        }
    }

    static func visible(_ raw: String) -> String {
        raw.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    func words(_ text: String) -> [String] {
        expansion == nil ? Self.tokens(text, marked: marked) : []
    }

    func score(_ text: String, words: [String]) -> Double? {
        if let expansion { return expansion.score(text) }
        var latest = Array(repeating: -1, count: groups.count)
        var occurrences = 0
        var close = false
        for i in words.indices {
            for (j, phrase) in groups.enumerated() where phrase.count <= words.count - i {
                guard phrase.indices.allSatisfy({ matches(words[i + $0], phrase[$0]) }) else { continue }
                latest[j] = i
                occurrences += 1
            }
            if options.searchMode == .near, let earliest = latest.min(), earliest >= 0,
               i - earliest <= max(1, options.wordDistance) { close = true }
        }
        guard occurrences > 0 else { return nil }
        if options.searchMode == .near && !close { return nil }
        if options.searchMode == .contains && latest.contains(-1) { return nil }
        return Double(occurrences) / Double(max(1, words.count))
    }

    private func matches(_ source: String, _ target: String) -> Bool {
        let word = marked && !target.contains("״") && !target.contains("׳")
            ? source.filter { $0 != "״" && $0 != "׳" } : source
        if word == target { return true }
        // Conservative prefix expansion only. Installed files carry no lemma index.
        guard options.matchMode == .hebrewLemmatized, target.count >= 2,
              let first = target.unicodeScalars.first, (0x05D0...0x05EA).contains(first.value),
              let prefix = word.first, "והבכלמש".contains(prefix) else { return false }
        return word.dropFirst() == target
    }

    private static func tokens(_ input: String, marked: Bool) -> [String] {
        let folded = input.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        let scalars = folded.unicodeScalars.filter { !CharacterSet.nonBaseCharacters.contains($0) }
        let quotes = "'\"׳״’‘“”"
        if !marked || !scalars.contains(where: { quotes.unicodeScalars.contains($0) }) {
            return String(scalars.filter { !quotes.unicodeScalars.contains($0) })
                .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        }
        // Preserve an explicit abbreviation mark only inside a Hebrew word.
        let canonical = String(scalars).replacingOccurrences(of: "''", with: "״")
        let chars = Array(canonical.unicodeScalars)
        var text = ""
        for (i, ch) in chars.enumerated() {
            if !quotes.unicodeScalars.contains(ch) { text.unicodeScalars.append(ch); continue }
            if i > 0, i + 1 < chars.count, (0x5d0...0x5ea).contains(chars[i-1].value),
               (0x5d0...0x5ea).contains(chars[i+1].value) {
                text += "\"״“”".unicodeScalars.contains(ch) ? "״" : "׳"
            }
        }
        return text.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "״׳")).inverted)
            .filter { !$0.isEmpty }
    }
}
/// Keep each paged query on its original source. A network failure after an
/// online first page must not silently replace the rest with a different corpus.
actor SefariaHybridSearchStore: LibrarySearchProviding {
    private let local: any LibrarySearchProviding
    private let remote: any LibrarySearchProviding
    private let isOffline: @Sendable () async -> Bool
    typealias SemanticSearch = @Sendable (LibrarySearchRequest) async throws -> LibrarySearchPage
    private let semantic: SemanticSearch?
    private let preference: @Sendable () -> SefariaOfflineMatchMode?
    private var routes: [(key: LibrarySearchRequest, local: Bool, mode: SefariaOfflineMatchMode?)] = []

    init(local: any LibrarySearchProviding, remote: any LibrarySearchProviding,
         isOffline: @escaping @Sendable () async -> Bool,
         semantic: SemanticSearch? = nil,
         preference: @escaping @Sendable () -> SefariaOfflineMatchMode? = {
             SefariaOfflineMatchMode(rawValue: UserDefaults.standard.string(forKey: "Sefaria.localSearch.v1") ?? "")
         }) {
        self.semantic = semantic
        self.preference = preference
        self.local = local
        self.remote = remote
        self.isOffline = isOffline
    }

    func clearTransientState() { routes.removeAll() }

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try Task.checkCancellation()
        let key = LibrarySearchRequest(query: request.query, offset: 0, limit: 1,
                                       filters: request.filters, scopeWorkKeys: request.scopeWorkKeys,
                                       options: request.options)
        let route = request.offset == 0 ? nil : routes.first(where: { $0.key == key })
        let selected = preference()
        if let route, route.mode != selected { throw LibraryBackendError.staleRequest }
        let pinned = route?.local
        let disconnected = selected == nil ? await isOffline() : true
        if pinned == false && disconnected { throw LibraryBackendError.unavailableOffline }
        let useLocal = pinned ?? disconnected
        try Task.checkCancellation()
        if !useLocal {
            do {
                let page = try await remote.search(request)
                try Task.checkCancellation()
                remember(key, local: false, mode: selected, page: page)
                return page
            } catch LibraryBackendError.unavailableOffline where pinned == nil {
                try Task.checkCancellation()
            }
        }
        let page: LibrarySearchPage
        if selected == .semantic {
            guard let semantic else { throw LibraryBackendError.unavailableOffline }
            page = try await semantic(request)
        } else if let selected, let provider = local as? any LocalSefariaSearch {
            page = try await provider.search(request, mode: selected)
        } else {
            page = try await local.search(request)
        }
        try Task.checkCancellation()
        remember(key, local: true, mode: selected, page: page)
        return page
    }

    private func remember(_ key: LibrarySearchRequest, local: Bool, mode: SefariaOfflineMatchMode?, page: LibrarySearchPage) {
        routes.removeAll { $0.key == key }
        if page.nextOffset != nil {
            routes.append((key, local, mode))
            if routes.count > 32 { routes.removeFirst() }
        }
    }
}
