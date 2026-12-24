#if os(iOS)
import CryptoKit
import Foundation
import Dispatch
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
        let library = libraryAdapters(supported)
        capabilities.formUnion(libraryCapabilities(supported))

        let descriptor = TorahProviderDescriptor(
            id: backend.rawValue, displayName: backend.maayanotName.hebrew,
            connectivity: backend == .otzaria ? .local : .online,
            capabilities: capabilities,
            attribution: .init(title: backend.englishDisplayName),
            corpusID: backend.rawValue
        )
        let read: TorahProviderRegistration.Read = { [weak self] request in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.read(request) }
        }
        let links: TorahProviderRegistration.Links = { [weak self] source in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.relationships(source) }
        }
        let topics: TorahProviderRegistration.Topics = { [weak self] source in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.topicResults(source) }
        }
        let search: TorahProviderRegistration.Search = { [weak self] request in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            return try await self.run { try await self.search(request) }
        }

        let registry = registry
        let useZayit = backend == .otzaria
        let searchOptions = supportedSearchOptions
        let task = Task { @MainActor [weak self] in
            guard let self else { throw TorahProviderError.unavailable(descriptor.id) }
            try self.validateHost()
            try await registry.register(.init(
                descriptor: descriptor, read: read,
                links: capabilities.contains(.links) ? links : nil,
                topics: capabilities.contains(.topics) ? topics : nil,
                search: capabilities.contains(.search) ? search : nil,
                searchOptions: capabilities.contains(.search) ? searchOptions : [],
                library: library
            ))
            try self.validateHost()
            if useZayit {
                try await registry.register(.init(descriptor: .init(
                    id: "zayit", displayName: MaayanotName.zayit.hebrew, connectivity: .local,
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
            // This observation also runs inside Core SH. Never wait for a
            // publisher that owns the bridge before acquiring storage EX.
            guard let generation = bridge.tryGenerationSnapshot() else {
                throw TorahProviderError.staleSource
            }
            return .init(databaseGeneration: generation, selection: selection,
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
            do { try zayit.validateTorahProvider(snapshot: before) }
            catch is CancellationError { throw CancellationError() }
            catch { requiresPreparation = true }
        }
        if requiresPreparation {
            // Enter original managed configuration outside this caller's SH.
            // It validates and closes the SAME engine under its own live Core
            // callback, binding readiness to the actual accepted generation.
            try await zayit.prepareTorahProvider(databaseURL: databaseURL, expected: before)
            guard try witness() == captured else { throw TorahProviderError.staleSource }
        }
        let snapshot = try await corpus.withSnapshot { snapshot in
            guard snapshot.generation == before.generation else { throw TorahProviderError.staleSource }
            try await zayit.validateTorahProvider(snapshot: snapshot)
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
                try await zayit.validateTorahProvider(snapshot: snapshot)
                return snapshot
            }
            guard before.generation == after.generation,
                  try witness() == operation.witness else { throw TorahProviderError.staleSource }
        }
        try validateHost()
    }

    /// Keep original preparation outside SH. The bridge reserves its existing
    /// owner before Core acquires the live lease, opens a fresh original SQLite
    /// handle inside that callback, and drains it before Core releases SH.
    private func withPreparedRead<Value: Sendable>(
        _ operation: Operation,
        retirePreparedResources: @escaping @Sendable () -> Void = {},
        _ body: @escaping @MainActor @Sendable (Operation) async throws -> Value
    ) async throws -> (value: Value, operation: Operation) {
        guard let corpus = operation.corpus, let expected = operation.snapshot else {
            let value = try await body(operation)
            try await finish(operation)
            return (value, operation)
        }
        guard try witness() == operation.witness,
              let selection = operation.witness.selection,
              let generation = operation.witness.databaseGeneration,
              let zayit else { throw TorahProviderError.staleSource }
        let result = try await bridge.withManagedCorpusRead(access: corpus, expected: expected,
            selection: selection, generation: generation,
            retirePreparedResources: retirePreparedResources) { snapshot, admittedGeneration in
                try zayit.validateTorahProvider(snapshot: snapshot)
                let admitted = Operation(witness: Witness(databaseGeneration: admittedGeneration,
                    selection: selection, profileID: operation.witness.profileID,
                    rpcEpoch: operation.witness.rpcEpoch), corpus: corpus, snapshot: snapshot)
                let value = try await body(admitted)
                guard try self.witness() == admitted.witness else { throw TorahProviderError.staleSource }
                try zayit.validateTorahProvider(snapshot: snapshot)
                return value
            }
        // Advance only by the exact bridge transition owned by this read. A
        // competing reset/selection is still rejected, including during drain.
        let completed = Operation(witness: Witness(databaseGeneration: result.generation,
            selection: selection, profileID: operation.witness.profileID,
            rpcEpoch: operation.witness.rpcEpoch), corpus: corpus, snapshot: expected)
        guard try witness() == completed.witness else { throw TorahProviderError.staleSource }
        try validateHost()
        return (result.value, completed)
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
        return try await withPreparedRead(operation) { admitted in
            try await self.readOriginalProjection(request, operation: admitted)
        }.value
    }

    private func readOriginalProjection(_ request: TorahReadRequest,
                                        operation: Operation) async throws -> TorahResolvedText {
        guard let session else { throw TorahProviderError.staleSource }
        let document = try await session.providerDocument(for: request.reference, providerID: backend.rawValue,
            repository: repository, generation: backendGeneration)
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        let source = try await resolve(document: document, requestedReference: request.reference,
                                       operation: operation)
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
        return try await withPreparedRead(operation) { _ in
            guard let session = self.session else { throw TorahProviderError.staleSource }
            return try await session.providerLinks(for: source.canonicalRef, providerID: self.backend.rawValue,
                repository: self.repository, generation: self.backendGeneration)
        }.value
    }

    private func topicResults(_ source: TorahSourceReference) async throws -> [TorahLinkedTopic] {
        _ = try await registry.read(.init(source: source), providerID: backend.rawValue, allowNetwork: true)
        let operation = try await begin()
        try requireGeneration(source, operation: operation)
        return try await withPreparedRead(operation) { _ in
            guard let session = self.session else { throw TorahProviderError.staleSource }
            return try await session.providerTopics(for: source.canonicalRef, providerID: self.backend.rawValue,
                repository: self.repository, generation: self.backendGeneration)
        }.value
    }

    private func requireGeneration(_ source: TorahSourceReference, operation: Operation) throws {
        if let expected = source.generationID,
           !exact(expected, operation.snapshot?.generation.id ?? "") { throw TorahProviderError.staleSource }
    }

    private func search(_ request: TorahProviderSearchRequest) async throws -> TorahProviderSearchPage {
        var operation = try await begin()
        if backend == .otzaria {
            return try await searchOtzaria(request, operation: operation)
        }
        let offset = try offset(request, providerID: backend.rawValue, operation: operation)
        if backend == .sefaria {
            // Stateless original-engine paging does not replace its retained
            // foreground Boolean search session or visible results.
            let page = try await SefariaBackend.shared.remote.exactSearch(
                try originalSearchRequest(request, offset: offset))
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
        let page = try await coordinator.search(originalSearchRequest(request, offset: offset))
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        var hits: [TorahSearchHit] = []
        for hit in page.hits {
            try Task.checkCancellation()
            let result = try await withPreparedRead(operation) { admitted in
                try await self.resolveSearchHit(hit, operation: admitted)
            }
            operation = result.operation
            hits.append(result.value)
        }
        try await finish(operation)
        return .init(hits: hits, nextCursor: try cursor(next: page.nextOffset, after: offset,
            request: request, providerID: backend.rawValue, operation: operation))
    }


    private struct GlobalSearchSource: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable { case sqlite, tantivy }
        let kind: Kind
        let revision: UInt64
        let fingerprintDigest: String?
    }

    private struct GlobalSearchObservation: Sendable {
        let databasePath: String
        let revision: UInt64
        let fingerprint: Data?
        let source: GlobalSearchSource
    }

    /// This observation selects an original route and binds pagination only.
    /// It is not a read grant: engine admission and Core SH still happen in
    /// their original owners before any query can use these values.
    private func globalSearchObservation(_ operation: Operation) throws -> GlobalSearchObservation {
        guard backend == .otzaria, let snapshot = operation.snapshot,
              try witness() == operation.witness else { throw TorahProviderError.staleSource }
        let path = snapshot.paths.databaseURL.path
        let index = OtzariaSearchIndexManager.shared.indexURL(for: path)
        let hasIndex = FileManager.default.fileExists(atPath: index.path)
        let observation = OtzariaTantivySearchRepository.shared.resourceObservation(databasePath: path)
        guard hasIndex == FileManager.default.fileExists(atPath: index.path),
              try witness() == operation.witness else { throw TorahProviderError.staleSource }
        if hasIndex, observation.fingerprint == nil { throw TorahProviderError.unavailable("otzaria") }
        let fingerprintDigest = observation.fingerprint.map {
            SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined()
        }
        return .init(databasePath: path, revision: observation.revision, fingerprint: observation.fingerprint,
            source: .init(kind: hasIndex ? .tantivy : .sqlite, revision: observation.revision,
                          fingerprintDigest: fingerprintDigest))
    }

    private func validateGlobalSearchObservation(
        _ expected: GlobalSearchObservation, operation: Operation
    ) throws {
        let current = try globalSearchObservation(operation)
        guard exact(current.databasePath, expected.databasePath),
              current.source == expected.source, current.fingerprint == expected.fingerprint else {
            throw TorahProviderError.staleSource
        }
    }

    private func searchOtzaria(
        _ request: TorahProviderSearchRequest, operation: Operation
    ) async throws -> TorahProviderSearchPage {
        let observation = try globalSearchObservation(operation)
        let offset = try offset(request, providerID: backend.rawValue, operation: operation,
                                searchSource: observation.source)
        if observation.source.kind == .sqlite {
            // Preserve the original no-index SQL path. If an index appears,
            // the same mapper reaches this refusal instead of acquiring EX
            // or silently changing the engine used by an existing cursor.
            return try await searchOtzariaPage(request, offset: offset, operation: operation,
                observation: observation, pageSearch: { _, _ in throw TorahProviderError.staleSource },
                closePreparedPage: {})
        }
        guard let fingerprint = observation.fingerprint else { throw TorahProviderError.staleSource }
        let (deadline, overflow) = DispatchTime.now().uptimeNanoseconds
            .addingReportingOverflow(30_000_000_000)
        guard !overflow else { throw TorahProviderError.unavailable("otzaria") }
        do {
            // Invoke OUTSIDE Core SH. The original repository performs its
            // ordinary EX admission and captures exactly that same engine
            // before releasing EX and calling our live Core scope below.
            return try await OtzariaTantivySearchRepository.shared.withPreparedExistingPageSearch(
                databasePath: observation.databasePath, expectedRevision: observation.revision,
                expectedFingerprint: fingerprint, deadlineUptimeNanoseconds: deadline
            ) { execution in
                try await self.searchOtzariaPage(request, offset: offset, operation: operation,
                    observation: observation, pageSearch: { databasePath, query in
                        guard databasePath.utf8.elementsEqual(observation.databasePath.utf8) else {
                            throw TorahProviderError.staleSource
                        }
                        return try await execution.search(query)
                    }, closePreparedPage: { execution.close() })
            }
        } catch OtzariaExactOccurrenceError.cancelled {
            throw CancellationError()
        }
    }

    private func searchOtzariaPage(
        _ request: TorahProviderSearchRequest, offset: Int, operation: Operation,
        observation: GlobalSearchObservation,
        pageSearch: @escaping @Sendable (String, OtzariaSearchRequest) async throws -> OtzariaSearchPage,
        closePreparedPage: @escaping @Sendable () -> Void
    ) async throws -> TorahProviderSearchPage {
        let original = try originalSearchRequest(request, offset: offset, engine: observation.source.kind)
        let result = try await withPreparedRead(operation,
            retirePreparedResources: closePreparedPage) { admitted in
            // Retirement is already installed at the first actual Core
            // callback entry, including failures before this query body.
            // The repository's outer cleanup covers pre-callback rejection.
            try self.validateGlobalSearchObservation(observation, operation: admitted)
            let page = try await self.coordinator.searchPreparedOtzaria(original, pageSearch: pageSearch)
            try self.validateGlobalSearchObservation(observation, operation: admitted)
            var hits: [TorahSearchHit] = []
            for hit in page.hits {
                try Task.checkCancellation()
                hits.append(try await self.resolveSearchHit(hit, operation: admitted))
            }
            try self.validateGlobalSearchObservation(observation, operation: admitted)
            return TorahProviderSearchPage(hits: hits, nextCursor: try self.cursor(next: page.nextOffset, after: offset,
                request: request, providerID: self.backend.rawValue, operation: admitted,
                searchSource: observation.source))
        }
        return result.value
    }

    private func resolveSearchHit(_ hit: LibrarySearchHit, operation: Operation) async throws -> TorahSearchHit {
        guard hit.locator.backend == backend else { throw TorahProviderError.staleSource }
        let reference = try await originalReference(for: hit.locator)
        let resolved = try await readOriginalProjection(.init(reference: reference), operation: operation)
        try requireGeneration(resolved.source, operation: operation)
        if backend != .otzaria, let title = hit.versionTitle,
           !exact(title, resolved.document.version.versionTitle) {
            throw TorahProviderError.staleSource
        }
        return .init(searchProviderID: backend.rawValue, source: resolved.source,
            title: hit.heRef ?? hit.displayRef, snippet: hit.snippet)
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
        // Preparation retains only the original validated source description.
        // This direct scoped query opens and closes the SAME engine under SH.
        var operation = try await begin()
        guard let corpus = operation.corpus, let expected = operation.snapshot else {
            throw TorahProviderError.unavailable("otzaria")
        }
        let offset = try offset(request, providerID: "zayit", operation: operation)
        let page = try await corpus.withSnapshot { snapshot in
            guard snapshot.generation == expected.generation else { throw TorahProviderError.staleSource }
            return try await zayit.searchTorahProvider(query: request.query, offset: offset,
                                                      limit: request.limit, snapshot: snapshot)
        }
        guard try witness() == operation.witness else { throw TorahProviderError.staleSource }
        var hits: [TorahSearchHit] = []
        for hit in page.hits {
            guard let bookID = Int(exactly: hit.bookId), bookID > 0, hit.lineIndex >= 0 else {
                throw TorahProviderError.invalidResponse("Zayit returned an invalid source address.")
            }
            let locator = TextLocator(backend: .otzaria, workKey: "book:\(bookID)",
                                      position: .legacyLine(hit.lineIndex))
            let result = try await withPreparedRead(operation) { admitted in
                try await self.readOriginalProjection(.init(
                    reference: MaktabahTorahInspectorSession.reference(for: locator)), operation: admitted)
            }
            operation = result.operation
            let resolved = result.value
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
        let searchSource: GlobalSearchSource?
    }

    private func offset(_ request: TorahProviderSearchRequest, providerID: String,
                        operation: Operation, searchSource: GlobalSearchSource? = nil) throws -> Int {
        guard let encoded = request.cursor else { return 0 }
        guard let data = Data(base64Encoded: encoded), data.count <= 1_536,
              let value = try? JSONDecoder().decode(Continuation.self, from: data),
              value.owner == id, exact(value.providerID, providerID),
              exact(value.queryDigest, try digest(request)), value.limit == request.limit,
              value.generationID == operation.snapshot?.generation.id,
              value.rpcEpoch == operation.witness.rpcEpoch, value.searchSource == searchSource,
              value.offset >= 0, value.offset <= Int.max - request.limit else {
            throw TorahProviderError.invalidRequest("The search continuation belongs to another source or query.")
        }
        return value.offset
    }

    private func cursor(next: Int?, after offset: Int, request: TorahProviderSearchRequest,
                        providerID: String, operation: Operation,
                        searchSource: GlobalSearchSource? = nil) throws -> String? {
        guard let next else { return nil }
        guard next > offset, next <= Int.max - request.limit else {
            throw TorahProviderError.invalidResponse("The original search did not advance its continuation.")
        }
        let data = try JSONEncoder().encode(Continuation(owner: id, providerID: providerID,
            queryDigest: try digest(request), limit: request.limit, offset: next,
            generationID: operation.snapshot?.generation.id, rpcEpoch: operation.witness.rpcEpoch,
            searchSource: searchSource))
        let value = data.base64EncodedString()
        guard value.utf8.count <= 2_048 else { throw TorahProviderError.invalidResponse("Oversized search continuation.") }
        return value
    }

    /// A continuation belongs to the query and to every option it was searched with.
    private func digest(_ request: TorahProviderSearchRequest) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var hash = SHA256()
        hash.update(data: try encoder.encode(request.options))
        hash.update(data: Data(request.query.utf8))
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func exact(_ lhs: String, _ rhs: String) -> Bool { lhs.utf8.elementsEqual(rhs.utf8) }
}

// MARK: - Library services

/// The same coordinator the app's own screens use. Nothing here opens a second
/// catalog, table of contents or downloader; offline status is read-only.
extension MaktabahTorahProviderAdapter {
    private func libraryCapabilities(_ supported: BackendCapabilities) -> TorahProviderCapabilities {
        var result: TorahProviderCapabilities = []
        if supported.contains(.catalog) { result.insert(.catalog) }
        if supported.contains(.workMetadata) { result.insert(.workMetadata) }
        if supported.contains(.navigation) { result.insert(.navigation) }
        if supported.contains(.authors) { result.insert(.authors) }
        // Only Sefaria's name service recognizes a typed citation. Otzaria accepts
        // its own numeric address, and the Embedded adapter echoes what was typed.
        if backend == .sefaria, supported.contains(.navigation) { result.insert(.referenceResolution) }
        if supported.contains(.versions) { result.formUnion([.editions, .relatedReferences]) }
        if supported.contains(.offlineLibrary) { result.insert(.offlineLibrary) }
        return result
    }

    private func libraryAdapters(_ supported: BackendCapabilities) -> TorahLibraryAdapters {
        let capabilities = libraryCapabilities(supported)
        let providerID = backend.rawValue
        var library = TorahLibraryAdapters()
        if capabilities.contains(.catalog) {
            library.catalog = { [weak self] forceRefresh in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library { try await self.catalogNodes(forceRefresh: forceRefresh) }
            }
        }
        if capabilities.contains(.workMetadata) {
            library.workMetadata = { [weak self] work in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library { try await self.metadata(for: work) }
            }
        }
        if capabilities.contains(.authors) {
            library.authors = { [weak self] in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library {
                    try await self.coordinator.authors().map { .init(id: $0.id, name: $0.name, biography: $0.biography) }
                }
            }
        }
        if capabilities.contains(.referenceResolution) {
            library.resolveReference = { [weak self] text in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library { try self.resolvedReference(try await self.coordinator.normalize(text)) }
            }
        }
        if capabilities.contains(.navigation) {
            library.navigation = { [weak self] work in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library { try await self.navigationStructures(for: work) }
            }
        }
        if capabilities.contains(.editions) {
            library.editions = { [weak self] work in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library { try await self.editions(of: work) }
            }
        }
        if capabilities.contains(.relatedReferences) {
            library.relatedReferences = { [weak self] source in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library {
                    try await self.coordinator.related(to: .init(backend: self.backend, workKey: source.stableBookID,
                        position: .canonicalRef(source.canonicalRef))).map { try self.resolvedReference($0) }
                }
            }
        }
        if capabilities.contains(.offlineLibrary) {
            library.offlineStatus = { [weak self] in
                guard let self else { throw TorahProviderError.unavailable(providerID) }
                return try await self.library { try await self.offlineLibraryStatus() }
            }
        }
        return library
    }

    /// Every library service is admitted like a text read, so an Otzaria answer
    /// always comes from the installed generation that was validated.
    private func library<Value: Sendable>(
        _ body: @escaping @MainActor @Sendable () async throws -> Value
    ) async throws -> Value {
        try await run {
            let operation = try await self.begin()
            return try await self.withPreparedRead(operation) { _ in try await body() }.value
        }
    }

    private func catalogNodes(forceRefresh: Bool) async throws -> [TorahCatalogNode] {
        func node(_ original: LibraryCatalogNode) throws -> TorahCatalogNode {
            guard original.work.map({ $0.locator.backend == backend }) ?? true else {
                throw TorahProviderError.staleSource
            }
            return .init(id: original.id, title: original.title, hebrewTitle: original.heTitle,
                work: original.work.map { .init(providerID: backend.rawValue, workID: $0.locator.workKey) },
                children: try original.children.map { try node($0) })
        }
        return try await coordinator.catalog(forceRefresh: forceRefresh).map { try node($0) }
    }

    private func metadata(for work: TorahWorkReference) async throws -> TorahWorkMetadata? {
        guard let original = try await coordinator.workMetadata(for: work.workID) else { return nil }
        // The caller's key stays the identity: the source may answer with its row id.
        return .init(work: work, title: original.title, hebrewTitle: original.heTitle, authors: original.authors,
            summary: original.description, categories: original.categories,
            fields: original.factualFields.map { .init(key: $0.key, label: $0.label, value: $0.value) })
    }

    private func navigationStructures(for work: TorahWorkReference) async throws -> [TorahNavigationStructure] {
        let bookID = backend == .otzaria ? try await otzariaBookID(for: work.workID) : nil
        let original = LibraryWork(
            locator: .init(backend: backend, workKey: work.workID,
                           position: backend == .otzaria ? .legacyLine(0) : .canonicalRef(work.workID)),
            title: work.workID, heTitle: nil, categories: [], description: nil)
        func node(_ value: LibraryTOCNode) throws -> TorahTableNode {
            let reference: String
            switch value.locator.position {
            case .canonicalRef(let ref): reference = ref
            case .legacyLine(let line):
                guard let bookID, line >= 0 else {
                    throw TorahProviderError.invalidResponse("The table of contents has no exact source address.")
                }
                // A heading opens its whole chapter, not the heading's single line.
                reference = "otzaria:unit-request:v1:\(bookID):\(line):\(OtzariaUnitMode.chapter.storageValue)"
            }
            return .init(reference: reference, title: value.title, children: try value.children.map { try node($0) })
        }
        return try await coordinator.navigationStructures(for: original).map {
            .init(id: $0.id, title: $0.title, nodes: try $0.nodes.map { try node($0) })
        }
    }

    private func otzariaBookID(for workKey: String) async throws -> Int {
        let bridge = bridge
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            guard let book = try bridge.resolveBook(stableKey: workKey, expectedBookId: 0), book.id > 0 else {
                throw TorahProviderError.invalidRequest("The work is not in the installed library.")
            }
            return book.id
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func editions(of work: TorahWorkReference) async throws -> [TorahEditionMetadata] {
        try await coordinator.versions(for: work.workID).map { version in
            var editionID: String?
            // Only Sefaria reads a named edition, and only when all three parts are known.
            if backend == .sefaria, let family = version.languageFamily {
                editionID = try? canonicalEdition(.init(language: version.language, title: version.title, family: family))
            }
            return .init(title: version.title, language: version.language, actualLanguage: version.actualLanguage,
                license: version.license, sourceURL: version.sourceURL, notes: version.notes,
                isPrimary: version.isPrimary, editionID: editionID)
        }
    }

    private func resolvedReference(_ locator: TextLocator) throws -> TorahResolvedReference {
        guard locator.backend == backend, case .canonicalRef(let reference) = locator.position else {
            throw TorahProviderError.staleSource
        }
        return .init(work: .init(providerID: backend.rawValue, workID: locator.workKey), reference: reference)
    }

    private func offlineLibraryStatus() async throws -> TorahOfflineStatus {
        let works = await coordinator.offlineWorkProvider()?.installedWorkKeys() ?? []
        var packages: [TorahOfflinePackage] = []
        if let provider = coordinator.offlineProvider() {
            let installed = await provider.installedPackageIDs()
            do {
                packages = try await provider.packages(forceRefresh: false).map {
                    .init(id: $0.id, title: $0.title, hebrewTitle: $0.heTitle, parentID: $0.parentID,
                          compressedSize: $0.compressedSize, isInstalled: installed.contains($0.id))
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch where !works.isEmpty {
                // The package list may need the network. The installed works do
                // not, and they are what a person without a connection asks about.
            }
        }
        return .init(packages: packages, installedWorks: works.sorted().map {
            .init(providerID: backend.rawValue, workID: $0)
        })
    }

    // MARK: Search options

    /// Declared only where the original engine changes its results.
    private var supportedSearchOptions: TorahSearchOptionSupport {
        switch backend {
        case .otzaria:
            [.phrase, .contains, .anyWord, .near, .exactMatch, .lemmatizedMatch,
             .relevanceOrder, .canonicalOrder, .works]
        case .sefaria:
            [.phrase, .near, .exactMatch, .lemmatizedMatch, .relevanceOrder, .canonicalOrder, .chronologicalOrder]
        case .sefariaEmbedded: []
        }
    }

    private func originalSearchRequest(_ request: TorahProviderSearchRequest, offset: Int,
                                       engine: GlobalSearchSource.Kind? = nil) throws -> LibrarySearchRequest {
        let options = request.options
        // Otzaria has two engines and each ignores some choices. Refuse those
        // instead of returning results that did not follow the request.
        if engine == .sqlite, options.match != nil || options.order != nil {
            throw TorahProviderError.capabilityUnavailable(backend.rawValue)
        }
        if engine == .tantivy, options.mode == .contains {
            throw TorahProviderError.capabilityUnavailable(backend.rawValue)
        }
        var original = LibrarySearchOptions()
        switch options.mode {
        case .phrase:
            original.searchMode = .phrase
            // Sefaria reads the distance also for a phrase; its default allows gaps.
            original.wordDistance = 0
        case .contains: original.searchMode = .contains
        case .anyWord: original.searchMode = .or
        case .near: original.searchMode = .near
        case nil: break
        }
        switch options.match {
        case .exact: original.matchMode = .exact
        case .lemmatized: original.matchMode = .hebrewLemmatized
        case nil: break
        }
        switch options.order {
        case .relevance: original.sortOrder = .relevance
        case .canonical: original.sortOrder = .canonical
        case .chronological: original.sortOrder = .chronological
        case nil: break
        }
        if let distance = options.wordDistance { original.wordDistance = distance }
        return .init(query: request.query, offset: offset, limit: request.limit,
                     filters: options.works.map(\.workID), options: original)
    }
}

/// One verification cache for the actual installed paths, shared across retained
/// readers. It stores metadata only; all source text/engine ownership stays original.
@MainActor
enum MaktabahTorahCorpusAccess {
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
