#if os(iOS)
import CryptoKit
import Foundation
import TorahInspectorCore

/// Adapts the ORIGINAL retained Inspector and search engines. This object owns
/// no database, downloader, text decoder, search engine, or document-write grant.
@MainActor
final class MaktabahTorahProviderAdapter {
    let registry: TorahProviderRegistry
    let id = UUID()
    private weak var session: MaktabahTorahInspectorSession?
    private weak var zayit: ZayitSearchSessionController?
    private let repository: TorahInspectorRepository
    private let coordinator: BackendCoordinator
    private let bridge: OtzariaMaktabahBridge
    private let backend: BackendID
    private let backendGeneration: UInt64
    private let validateOwner: @MainActor @Sendable () throws -> Void
    private var active = true
    private var preparedGenerationID: String?
    private var registration: Task<Void, Error>?
    private var operations: [UUID: @Sendable () -> Void] = [:]

    init(session: MaktabahTorahInspectorSession, repository: TorahInspectorRepository,
         registry: TorahProviderRegistry,
         coordinator: BackendCoordinator, bridge: OtzariaMaktabahBridge,
         zayit: ZayitSearchSessionController,
         validateOwner: @escaping @MainActor @Sendable () throws -> Void) {
        self.session = session
        self.repository = repository
        self.registry = registry
        self.coordinator = coordinator
        self.bridge = bridge
        self.zayit = zayit
        backend = coordinator.activeBackendID
        backendGeneration = coordinator.generation
        self.validateOwner = validateOwner
    }

    func uses(_ original: ZayitSearchSessionController) -> Bool { zayit === original && active }

    func retire() {
        guard active else { return }
        active = false
        preparedGenerationID = nil
        registration?.cancel()
        registration = nil
        let cancellations = operations.values
        operations.removeAll()
        cancellations.forEach { $0() }
    }

    /// Registration only. Opening an Inspector does not read source text,
    /// prepare an engine, request network access, or grant Hanlin permission.
    func install() async throws {
        try validateHost()
        if let registration { return try await registration.value }
        let supported = coordinator.activeCapabilities
        guard supported.contains(.reading) else { throw TorahProviderError.capabilityUnavailable(backend.rawValue) }
        var capabilities: TorahProviderCapabilities = [.text]
        if supported.contains(.links) { capabilities.formUnion([.links, .commentaries]) }
        if supported.contains(.search) { capabilities.insert(.search) }
        // The legacy Sefaria adapter has a real topics endpoint. BackendCapabilities
        // does not certify topics for Otzaria or the Embedded adapter.
        if backend == .sefaria, supported.contains(.links) { capabilities.insert(.topics) }

        let descriptor = TorahProviderDescriptor(
            id: backend.rawValue, displayName: backend.displayName,
            connectivity: backend == .otzaria ? .local : .online,
            capabilities: capabilities,
            attribution: .init(title: backend.englishDisplayName),
            corpusID: backend.rawValue
        )
        let read: TorahProviderRegistration.Read = { [weak self] request in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.read(request) }
        }
        let links: TorahProviderRegistration.Links? = capabilities.contains(.links) ? { [weak self] source in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.relationships(source) }
        } : nil
        let topics: TorahProviderRegistration.Topics? = capabilities.contains(.topics) ? { [weak self] source in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.topicResults(source) }
        } : nil
        let search: TorahProviderRegistration.Search? = capabilities.contains(.search) ? { [weak self] request in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.search(request) }
        } : nil

        let registry = registry
        let useZayit = backend == .otzaria
        let task = Task { @MainActor [weak self] in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            try self.validateHost()
            try await registry.register(.init(descriptor: descriptor, read: read,
                links: links, topics: topics, search: search))
            try self.validateHost()
            if useZayit {
                try await registry.register(.init(descriptor: .init(
                    id: "zayit", displayName: "זית", connectivity: .local,
                    capabilities: [.search], attribution: .init(title: "Zayit"), corpusID: "otzaria"),
                    search: { [weak self] request in
                        guard let self else { throw TorahProviderError.unavailable("zayit") }
                        return try await self.run { try await self.searchZayit(request) }
                    }))
            }
            try self.validateHost()
        }
        registration = task
        do { try await task.value }
        catch { retire(); throw error }
    }

    private func run<Value: Sendable>(
        _ operation: @escaping @MainActor @Sendable () async throws -> Value
    ) async throws -> Value {
        try validateHost()
        let key = UUID()
        let task = Task { @MainActor in try await operation() }
        operations[key] = { task.cancel() }
        defer { operations.removeValue(forKey: key) }
        let value = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: { task.cancel() }
        try validateHost()
        return value
    }

    private func validateHost() throws {
        try Task.checkCancellation()
        try validateOwner()
        guard active, let session, !coordinator.isTransitioning,
              coordinator.activeBackendID == backend,
              coordinator.generation == backendGeneration else {
            throw TorahProviderError.staleProvider(backend.rawValue)
        }
        try session.validateProviderSource(repository: repository, generation: backendGeneration)
        try validateOwner()
        guard active else { throw TorahProviderError.staleProvider(backend.rawValue) }
    }

    private struct Witness: Equatable, Sendable {
        let databaseGeneration: UInt64?
        let selection: OtzariaDatabaseAccessController.SelectionObservation?
        let profileID: String?
        let rpcEpoch: UInt64?
    }

    private func witness() throws -> Witness {
        try validateHost()
        switch backend {
        case .otzaria:
            let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
            guard selection.source == .managedInternal, let url = selection.url,
                  url.standardizedFileURL == bridge.databaseURL?.standardizedFileURL else {
                throw TorahProviderError.unavailable("otzaria")
            }
            return .init(databaseGeneration: bridge.generationSnapshot(), selection: selection,
                profileID: OtzariaDataProfileRegistry.activeProfileID, rpcEpoch: nil)
        case .sefariaEmbedded:
            let epoch = SefariaJSRPCBridge.shared.currentSessionEpoch
            return .init(databaseGeneration: nil, selection: nil, profileID: nil, rpcEpoch: epoch)
        case .sefaria:
            _ = try ITorahSharedContainer.resolveSharedRootURL()
            guard SefariaBackend.shared.sharedStorageIsReady else {
                throw TorahProviderError.unavailable(BackendID.sefaria.rawValue)
            }
            return .init(databaseGeneration: nil, selection: nil, profileID: nil, rpcEpoch: nil)
        }
    }

    private struct Operation: Sendable {
        let witness: Witness
        let corpus: TorahCorpusAccess?
        let snapshot: TorahCorpusSnapshot?
    }

    private func begin() async throws -> Operation {
        let captured = try witness()
        guard backend == .otzaria else { return .init(witness: captured, corpus: nil, snapshot: nil) }
        let identity = OtzariaDataProfileRegistry.activeIdentity
        let paths = try TorahCorpusPaths.resolveAppGroup(profileID: identity.id, profileVersion: identity.version)
        guard let databaseURL = captured.selection?.url,
              paths.databaseURL == databaseURL.resolvingSymlinksInPath().standardizedFileURL else {
            throw TorahProviderError.unavailable("otzaria")
        }
        let corpus = MaktabahTorahCorpusAccess.access(paths: paths)
        let before = try await corpus.withSnapshot { $0 }
        guard try witness() == captured, let zayit else { throw TorahProviderError.staleSource }
        var requiresPreparation = preparedGenerationID.map { !exact($0, before.generation.id) } ?? true
        if !requiresPreparation {
            do { try zayit.validateTorahProvider(paths: paths) }
            catch is CancellationError { throw CancellationError() }
            catch { requiresPreparation = true }
        }
        if requiresPreparation {
            // The existing engine really opens/validates its index here. Keep
            // original preparation OUTSIDE SH; never substitute fileExists for
            // engine readiness or construct another repository instance.
            try await zayit.prepareTorahProvider(databaseURL: databaseURL)
            guard try witness() == captured else { throw TorahProviderError.staleSource }
        }
        let snapshot = try await corpus.withSnapshot { snapshot in
            guard snapshot.generation == before.generation else { throw TorahProviderError.staleSource }
            try await zayit.validateTorahProvider(paths: paths)
            return snapshot
        }
        guard try witness() == captured else { throw TorahProviderError.staleSource }
        guard let session else { throw TorahProviderError.staleSource }
        try session.acceptProviderCorpusGeneration(snapshot.generation.id, repository: repository,
                                                   generation: backendGeneration)
        preparedGenerationID = snapshot.generation.id
        return .init(witness: captured, corpus: corpus, snapshot: snapshot)
    }

    private func finish(_ operation: Operation) async throws {
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        if let corpus = operation.corpus, let before = operation.snapshot {
            guard let zayit else { throw TorahProviderError.staleSource }
            let after = try await corpus.withSnapshot { snapshot in
                try await zayit.validateTorahProvider(paths: snapshot.paths)
                return snapshot
            }
            guard before.generation == after.generation,
                  try witness() == operation.witness else { throw TorahProviderError.staleSource }
        }
        try validateHost()
    }

    func corpusAvailability() async throws -> TorahCorpusAvailability {
        try await run {
            guard self.backend == .otzaria else { throw TorahProviderError.capabilityUnavailable("otzaria") }
            // begin/finish validate the SAME original prepared Zayit engine;
            // Core availability retains its actual staging/manifest status.
            let operation = try await self.begin()
            guard let corpus = operation.corpus, let snapshot = operation.snapshot else {
                throw TorahProviderError.unavailable("otzaria")
            }
            let value = try await corpus.availability()
            guard value.generation == snapshot.generation else { throw TorahProviderError.staleSource }
            try await self.finish(operation)
            return value
        }
    }

    private func read(_ request: TorahReadRequest) async throws -> TorahResolvedText {
        if backend == .sefaria { return try await readExactSefaria(request) }
        // The original reader/session owns its language mode. Do not silently
        // turn a new request into a different edition or reconfigure the reader.
        let usesOriginalProjection = request.textRequest == TorahTextRequest()
            || (backend == .otzaria && request.textRequest.language == TorahTextRequest().language)
        guard usesOriginalProjection else {
            throw TorahProviderError.capabilityUnavailable(backend.rawValue)
        }
        let operation = try await begin()
        guard let session else { throw TorahProviderError.staleSource }
        let document = try await session.providerDocument(for: request.reference, providerID: backend.rawValue,
            repository: repository, generation: backendGeneration)
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        let source = try await resolve(document: document, requestedReference: request.reference,
                                       operation: operation)
        try await finish(operation)
        return .init(source: source, document: document)
    }

    private struct CanonicalSefariaEdition: Codable {
        let language: String
        let title: String
        let family: String
    }

    private func canonicalEdition(_ edition: SefariaExactEdition) throws -> String {
        try edition.validate()
        let encoder = JSONEncoder()
        // Match the existing Pinkha/Notebook three-field representation,
        // including its original JSON escaping policy.
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(CanonicalSefariaEdition(
            language: edition.language, title: edition.title, family: edition.family)), as: UTF8.self)
    }

    private func exactSefariaEdition(_ source: TorahSourceReference) throws -> SefariaExactEdition {
        try source.validate()
        guard exact(source.providerID, BackendID.sefaria.rawValue),
              source.profileID == nil, source.generationID == nil,
              source.startLine == nil, source.endLine == nil,
              source.editionID.utf8.count <= 4_096,
              let object = try? JSONSerialization.jsonObject(with: Data(source.editionID.utf8)) as? [String: Any],
              Set(object.keys) == Set(["language", "title", "family"]),
              let value = try? JSONDecoder().decode(CanonicalSefariaEdition.self, from: Data(source.editionID.utf8)) else {
            // Historical {language,actualLanguage,versionTitle} bytes remain
            // unchanged. Their display-mode projection cannot prove this exact
            // named edition, so it is explicitly refused before network I/O.
            throw TorahProviderError.staleSource
        }
        let edition = SefariaExactEdition(language: value.language, title: value.title, family: value.family)
        guard exact(try canonicalEdition(edition), source.editionID) else { throw TorahProviderError.staleSource }
        return edition
    }

    private func sefariaSource(_ original: SefariaExactSource) throws -> TorahSourceReference {
        let source = TorahSourceReference(providerID: BackendID.sefaria.rawValue,
            stableBookID: original.bookTitle, editionID: try canonicalEdition(original.edition),
            canonicalRef: original.canonicalRef, sectionRef: original.sectionRef)
        try source.validate()
        return source
    }

    private func readExactSefaria(_ request: TorahReadRequest) async throws -> TorahResolvedText {
        guard let bound = request.expectedSource ?? request.sourceContext else {
            // Legacy unbound readers keep their original display-mode API. An
            // exact registry read never invents a default named edition.
            throw TorahProviderError.capabilityUnavailable(BackendID.sefaria.rawValue)
        }
        let edition = try exactSefariaEdition(bound)
        if let context = request.sourceContext { _ = try exactSefariaEdition(context) }
        let operation = try await begin()
        // The selected exact edition, not a preferred-language fallback, owns
        // this projection. The original engine always disables missing fill.
        let result = try await SefariaBackend.shared.remote.exactText(reference: request.reference, edition: edition)
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        let source = try sefariaSource(result.source)
        let document = TorahTextDocument(providerID: BackendID.sefaria.rawValue,
            requestedRef: request.reference, canonicalRef: result.source.canonicalRef,
            hebrewRef: result.source.hebrewRef, sectionRef: result.source.sectionRef,
            segments: result.segments.map { .init(canonicalRef: $0.canonicalRef, hebrewRef: $0.hebrewRef,
                                                 text: $0.text, ordinal: $0.ordinal) },
            previousSectionRef: result.previousSectionRef, nextSectionRef: result.nextSectionRef,
            version: .init(language: result.source.edition.language, actualLanguage: result.source.actualLanguage,
                languageFamilyName: result.source.edition.family, versionTitle: result.source.edition.title,
                license: result.source.license, direction: result.source.direction),
            rawProviderPayload: result.rawProviderPayload)
        try await finish(operation)
        return .init(source: source, document: document)
    }

    private func resolve(document: TorahTextDocument, requestedReference: String,
                         operation: Operation) async throws -> TorahSourceReference {
        guard let session, exact(document.providerID, backend.rawValue) else { throw TorahProviderError.staleSource }
        let exactSegment = document.segments.first { exact($0.canonicalRef, requestedReference) }
        let reference = exactSegment?.canonicalRef ?? document.canonicalRef
        let selection = TorahInspectorSelection(providerID: backend.rawValue,
            canonicalRef: document.canonicalRef, preferredSegmentRef: exactSegment?.canonicalRef,
            scope: exactSegment == nil ? .section : .segment)
        guard let locator = session.locator(for: selection), locator.backend == backend else {
            throw TorahProviderError.invalidResponse("The original reader cannot resolve the returned source.")
        }
        let edition: String
        if backend == .otzaria {
            // Original point/unit reads select the same base line content;
            // the mapper's display title/language is not a named edition.
            edition = OtzariaCorpusEdition.baseLineContent.rawValue
        } else {
            let version = document.version
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            edition = try String(decoding: encoder.encode([
                "language": version.language, "actualLanguage": version.actualLanguage ?? version.language,
                "versionTitle": version.versionTitle
            ]), as: UTF8.self)
        }

        let stableBook: String
        var firstLine: Int?
        var lastLine: Int?
        if backend == .otzaria {
            guard let bookID = MaktabahTorahInspectorSession.otzariaBookID(from: locator.workKey),
                  case .legacyLine(let line) = locator.position, line >= 0 else {
                throw TorahProviderError.invalidResponse("The original reader returned no exact Otzaria address.")
            }
            let bridge = bridge
            let task = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                guard let book = try bridge.fetchBook(byId: bookID) else { throw TorahProviderError.staleSource }
                try Task.checkCancellation()
                return OtzariaCorpusIdentity.stableBookID(bookID: bookID, filePath: book.backendSearchPath)
            }
            stableBook = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: { task.cancel() }
            firstLine = line
            lastLine = line
            if exactSegment == nil {
                let lines = try document.segments.map { segment -> Int in
                    guard let item = session.locator(for: .init(providerID: backend.rawValue,
                        canonicalRef: document.canonicalRef, preferredSegmentRef: segment.canonicalRef, scope: .segment)),
                          item.workKey == locator.workKey, case .legacyLine(let line) = item.position, line >= 0 else {
                        throw TorahProviderError.invalidResponse("The original reader returned a mixed source range.")
                    }
                    return line
                }
                firstLine = lines.min()
                lastLine = lines.max()
            }
        } else {
            stableBook = locator.workKey
        }
        let source = TorahSourceReference(providerID: backend.rawValue, stableBookID: stableBook,
            editionID: edition, profileID: operation.snapshot?.generation.profileID,
            generationID: operation.snapshot?.generation.id, canonicalRef: reference,
            // A segment's containing document can differ between a point read and
            // an original cached section. Do not promote that cache shape to identity.
            sectionRef: exactSegment == nil ? document.sectionRef : nil,
            startLine: firstLine, endLine: lastLine)
        try source.validate()
        return source
    }

    private func relationships(_ source: TorahSourceReference) async throws -> [TorahLinkedSource] {
        // Outer registry admission already applies the caller's network policy.
        // Re-read through that registry so exact edition/address/generation checks
        // also apply to legacy relationship outputs that cannot echo provenance.
        _ = try await registry.read(.init(source: source), providerID: backend.rawValue, allowNetwork: true)
        let operation = try await begin()
        try requireGeneration(source, operation: operation)
        guard let session else { throw TorahProviderError.staleSource }
        let result = try await session.providerLinks(for: source.canonicalRef, providerID: backend.rawValue,
            repository: repository, generation: backendGeneration)
        try await finish(operation)
        return result
    }

    private func topicResults(_ source: TorahSourceReference) async throws -> [TorahLinkedTopic] {
        _ = try await registry.read(.init(source: source), providerID: backend.rawValue, allowNetwork: true)
        let operation = try await begin()
        try requireGeneration(source, operation: operation)
        guard let session else { throw TorahProviderError.staleSource }
        let result = try await session.providerTopics(for: source.canonicalRef, providerID: backend.rawValue,
            repository: repository, generation: backendGeneration)
        try await finish(operation)
        return result
    }

    private func requireGeneration(_ source: TorahSourceReference, operation: Operation) throws {
        if let expected = source.generationID,
           !exact(expected, operation.snapshot?.generation.id ?? "") { throw TorahProviderError.staleSource }
    }

    private func search(_ request: TorahProviderSearchRequest) async throws -> TorahProviderSearchPage {
        let operation = try await begin()
        let offset = try offset(request, providerID: backend.rawValue, operation: operation)
        if backend == .sefaria {
            // Stateless original-engine paging does not replace its retained
            // foreground Boolean search session or visible results.
            let page = try await SefariaBackend.shared.remote.exactSearch(
                .init(query: request.query, offset: offset, limit: request.limit))
            guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
            let hits = try page.hits.map { hit in
                try Task.checkCancellation()
                return TorahSearchHit(searchProviderID: BackendID.sefaria.rawValue,
                    source: try sefariaSource(hit.source), title: hit.title, snippet: hit.snippet,
                    sourceURL: hit.source.sourceURL, editionDisplayName: hit.source.edition.title)
            }
            try await finish(operation)
            return .init(hits: hits, nextCursor: try cursor(next: page.nextOffset, after: offset,
                request: request, providerID: backend.rawValue, operation: operation))
        }
        // The original coordinator owns its registered search implementation.
        // No selection, navigation, search UI query or search results are mutated.
        let page = try await coordinator.search(.init(query: request.query, offset: offset, limit: request.limit))
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        var hits: [TorahSearchHit] = []
        for hit in page.hits {
            try Task.checkCancellation()
            guard hit.locator.backend == backend else { throw TorahProviderError.staleSource }
            let reference = try await originalReference(for: hit.locator)
            let resolved = try await read(.init(reference: reference))
            try requireGeneration(resolved.source, operation: operation)
            if backend != .otzaria, let title = hit.versionTitle,
               !exact(title, resolved.document.version.versionTitle) {
                throw TorahProviderError.staleSource
            }
            hits.append(.init(searchProviderID: backend.rawValue, source: resolved.source,
                title: hit.heRef ?? hit.displayRef, snippet: hit.snippet))
        }
        try await finish(operation)
        return .init(hits: hits, nextCursor: try cursor(next: page.nextOffset, after: offset,
            request: request, providerID: backend.rawValue, operation: operation))
    }


    private func originalReference(for locator: TextLocator) async throws -> String {
        guard locator.backend == backend else { throw TorahProviderError.staleSource }
        guard backend == .otzaria else { return MaktabahTorahInspectorSession.reference(for: locator) }
        guard case .legacyLine(let line) = locator.position, line >= 0 else {
            throw TorahProviderError.invalidResponse("Search returned no exact source line.")
        }
        let bridge = bridge
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            // The original search returns a stable work key; the Inspector's
            // canonical address uses its resolved database book id. Resolve the
            // key independently, without the resolver's expected-id fallback.
            guard let book = try bridge.resolveBook(stableKey: locator.workKey, expectedBookId: 0),
                  book.id > 0, let canonical = book.backendLocator,
                  canonical.backend == .otzaria,
                  canonical.workKey.utf8.elementsEqual(locator.workKey.utf8) else {
                throw TorahProviderError.staleSource
            }
            try Task.checkCancellation()
            return MaktabahTorahInspectorSession.reference(for: .init(
                backend: .otzaria, workKey: "book:\(book.id)", position: .legacyLine(line)))
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: { task.cancel() }
    }

    private func searchZayit(_ request: TorahProviderSearchRequest) async throws -> TorahProviderSearchPage {
        try validateHost()
        guard backend == .otzaria, let zayit else { throw TorahProviderError.unavailable("zayit") }
        // begin validates canonical snapshots around the original engine
        // preparation, outside SH. Only this direct prepared query holds SH.
        let operation = try await begin()
        guard let corpus = operation.corpus, let expected = operation.snapshot else {
            throw TorahProviderError.unavailable("otzaria")
        }
        let offset = try offset(request, providerID: "zayit", operation: operation)
        let page = try await corpus.withSnapshot { snapshot in
            guard snapshot.generation == expected.generation else { throw TorahProviderError.staleSource }
            return try await zayit.searchTorahProvider(query: request.query, offset: offset,
                                                      limit: request.limit, paths: snapshot.paths)
        }
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        var hits: [TorahSearchHit] = []
        for hit in page.hits {
            guard let bookID = Int(exactly: hit.bookId), bookID > 0, hit.lineIndex >= 0 else {
                throw TorahProviderError.invalidResponse("Zayit returned an invalid source address.")
            }
            let locator = TextLocator(backend: .otzaria, workKey: "book:\(bookID)",
                                      position: .legacyLine(hit.lineIndex))
            let resolved = try await read(.init(reference: MaktabahTorahInspectorSession.reference(for: locator)))
            guard exact(hit.stableBookKey, resolved.source.stableBookID) else { throw TorahProviderError.staleSource }
            try requireGeneration(resolved.source, operation: operation)
            hits.append(.init(searchProviderID: "zayit", source: resolved.source,
                title: hit.reference.isEmpty ? hit.bookTitle : hit.reference,
                snippet: SearchInlineMarkupSanitizer.plainText(from: hit.snippetHtml)))
        }
        try await finish(operation)
        let next = page.isLastPage ? nil : offset.addingReportingOverflow(request.limit)
        if let next, next.overflow { throw TorahProviderError.invalidResponse("Invalid Zayit continuation.") }
        return .init(hits: hits, nextCursor: try cursor(next: next?.partialValue, after: offset,
            request: request, providerID: "zayit", operation: operation))
    }

    private struct Continuation: Codable {
        let owner: UUID
        let providerID: String
        let queryDigest: String
        let limit: Int
        let offset: Int
        let generationID: String?
        let rpcEpoch: UInt64?
    }

    private func offset(_ request: TorahProviderSearchRequest, providerID: String,
                        operation: Operation) throws -> Int {
        guard let encoded = request.cursor else { return 0 }
        guard let data = Data(base64Encoded: encoded), data.count <= 1_536,
              let value = try? JSONDecoder().decode(Continuation.self, from: data),
              value.owner == id, exact(value.providerID, providerID),
              exact(value.queryDigest, digest(request.query)), value.limit == request.limit,
              value.generationID == operation.snapshot?.generation.id,
              value.rpcEpoch == operation.witness.rpcEpoch,
              value.offset >= 0, value.offset <= Int.max - request.limit else {
            throw TorahProviderError.invalidRequest("The search continuation belongs to another source or query.")
        }
        return value.offset
    }

    private func cursor(next: Int?, after offset: Int, request: TorahProviderSearchRequest,
                        providerID: String, operation: Operation) throws -> String? {
        guard let next else { return nil }
        guard next > offset, next <= Int.max - request.limit else {
            throw TorahProviderError.invalidResponse("The original search did not advance its continuation.")
        }
        let data = try JSONEncoder().encode(Continuation(owner: id, providerID: providerID,
            queryDigest: digest(request.query), limit: request.limit, offset: next,
            generationID: operation.snapshot?.generation.id, rpcEpoch: operation.witness.rpcEpoch))
        let value = data.base64EncodedString()
        guard value.utf8.count <= 2_048 else { throw TorahProviderError.invalidResponse("Oversized search continuation.") }
        return value
    }

    private func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func exact(_ lhs: String, _ rhs: String) -> Bool { lhs.utf8.elementsEqual(rhs.utf8) }
}

/// One verification cache for the actual installed paths, shared across retained
/// readers. It stores metadata only; all source text/engine ownership stays original.
@MainActor
private enum MaktabahTorahCorpusAccess {
    private static var current: (paths: TorahCorpusPaths, access: TorahCorpusAccess)?

    static func access(paths: TorahCorpusPaths) -> TorahCorpusAccess {
        if let current, current.paths == paths { return current.access }
        let access = TorahCorpusAccess(paths: paths, leaseProvider: TorahCorpusFileLeaseProvider(),
            attribution: [.init(title: "Otzaria / SeforimLibrary"), .init(title: "Zayit")],
            indexValidator: { snapshot in
                _ = try ZayitSearchDataValidator.managedPaths(seforimDB: snapshot.paths.databaseURL,
                    lexicalDB: snapshot.paths.lexicalDatabaseURL, indexDirectory: snapshot.paths.zayitIndexURL)
            })
        current = (paths, access)
        return access
    }
}
#endif
