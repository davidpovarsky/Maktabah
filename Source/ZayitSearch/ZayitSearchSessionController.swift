import Combine
import Foundation
import TorahInspectorCore

@MainActor
final class ZayitSearchSessionController: ObservableObject {
    enum State: Equatable {
        case notConfigured
        case restoring
        case ready
        case failed(String)
    }

    struct ResultSource: Equatable {
        fileprivate let generation: Int
        fileprivate let selection: OtzariaDatabaseAccessController.SelectionObservation
    }

    @Published private(set) var state: State = .restoring

    let model: ZayitSearchViewModel
    private let repository: ZayitSearchRepository
    private var torahProviderPreparation: (generation: Int, stamp: String)?

    /// This is a source description from actual validation, never a retained
    /// grant. Each query below enters a new original Core callback.
    private struct ManagedReadSource: Sendable {
        let paths: ZayitSearchDataPaths
        let corpus: TorahCorpusAccess
        let snapshot: TorahCorpusSnapshot
        let selection: OtzariaDatabaseAccessController.SelectionObservation
        let sessionGeneration: Int
        // Preserve the original optional input used by the host's observation.
        // This is not permission to open it; Core admits the canonical paths.
        let configurationDatabaseURL: URL?
        let stamp: String
    }
    private var managedReadSource: ManagedReadSource?

    private let folderAccess: ZayitSearchFolderAccess
    private var configuredStamp: String?
    private var configuredPaths: ZayitSearchDataPaths?
    private var pendingStamp: String?
    private var restoreTask: Task<Void, Never>?
    private var operationGeneration = 0
    private var modelObservation: AnyCancellable?
    private var dataObservation: AnyCancellable?

    init() {
        let repository = ZayitSearchRepository()
        self.repository = repository
        let model = ZayitSearchViewModel(repository: repository)
        self.model = model
        self.folderAccess = ZayitSearchFolderAccess()
        modelObservation = model.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        dataObservation = ZayitSearchDataController.shared.$revision.dropFirst().sink { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.invalidate()
            }
        }
    }

    func restoreIfNeeded(existingSeforimDB: URL?, allowsExternalFallback: Bool = true) async {
        let stamp = configurationStamp(existingSeforimDB: existingSeforimDB)
        if pendingStamp == stamp, let restoreTask {
            await restoreTask.value
            return
        }
        guard state != .ready || configuredStamp != stamp || restoreTask != nil else { return }
        state = .restoring
        pendingStamp = stamp
        await enqueue { generation in
            await self.restore(existingSeforimDB: existingSeforimDB, generation: generation, stamp: stamp,
                               allowsExternalFallback: allowsExternalFallback)
        }
    }

    /// A result may open only against the configuration that produced it.
    func currentResultSource(existingSeforimDB: URL?) -> ResultSource? {
        guard state == .ready, restoreTask == nil, model.configured, let configuredStamp else { return nil }
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard configuredStamp == configurationStamp(existingSeforimDB: existingSeforimDB),
              selection == OtzariaDatabaseAccessController.shared.selectionObservation() else { return nil }
        return ResultSource(generation: operationGeneration, selection: selection)
    }

    // Keep configure/reset ordered across suspension points. Superseded work
    // may finish in the repository, but cannot publish readiness or race a reset.
    private func enqueue(_ operation: @escaping @MainActor (Int) async -> Void) async {
        operationGeneration += 1
        let generation = operationGeneration
        let previous = restoreTask
        let task = Task { @MainActor in
            await previous?.value
            guard self.operationGeneration == generation else { return }
            await operation(generation)
        }
        restoreTask = task
        await task.value
        if operationGeneration == generation {
            restoreTask = nil
            pendingStamp = nil
        }
    }

    private func restore(existingSeforimDB: URL?, generation: Int, stamp: String,
                         allowsExternalFallback: Bool) async {
        let expectedSource = configurationStamp(existingSeforimDB: existingSeforimDB, includeConfiguredPaths: false)
        torahProviderPreparation = nil
        managedReadSource = nil
        await model.reset()
        guard operationGeneration == generation else { return }

        do {
            if let database = existingSeforimDB {
                let package = await ZayitSearchArtifactService.shared.status(databaseURL: database)
                guard operationGeneration == generation else { return }
                guard expectedSource == configurationStamp(existingSeforimDB: existingSeforimDB, includeConfiguredPaths: false) else {
                    throw ZayitSearchDistributionError.incompatible("database or index changed during validation")
                }
                switch package {
                case .ready:
                    guard let lexical = OtzariaMagicDictionaryManager.shared.validatedDatabaseURL else {
                        if OtzariaDatabaseAccessController.shared.source == .managedInternal {
                            throw ZayitSearchDistributionError.validationFailed("lexical.db אינו זמין; יש לבדוק את נתוני החיפוש.")
                        }
                        break
                    }
                    let storage = try ZayitSearchArtifactStorage()
                    let paths = try ZayitSearchDataValidator.managedPaths(
                        seforimDB: database, lexicalDB: lexical, indexDirectory: storage.finalIndex)
                    #if os(iOS)
                    let effectivePaths = try await configureResolved(paths: paths,
                        existingSeforimDB: existingSeforimDB, generation: generation)
                    #else
                    try await model.configure(paths: paths)
                    let effectivePaths = paths
                    #endif
                    guard operationGeneration == generation else { return }
                    guard expectedSource == configurationStamp(existingSeforimDB: existingSeforimDB, includeConfiguredPaths: false) else {
                        throw ZayitSearchDistributionError.incompatible("database or index changed during configuration")
                    }
                    configuredPaths = effectivePaths
                    configuredStamp = configurationStamp(existingSeforimDB: existingSeforimDB)
                    state = .ready
                    return
                case .incompatible(let detail):
                    if OtzariaDatabaseAccessController.shared.source == .managedInternal {
                        throw ZayitSearchDistributionError.incompatible(detail)
                    }
                case .repairRequired(let detail), .failed(let detail):
                    if OtzariaDatabaseAccessController.shared.source == .managedInternal {
                        throw ZayitSearchDistributionError.validationFailed(detail)
                    }
                default: break
                }
            }
            guard allowsExternalFallback else {
                state = .notConfigured
                return
            }
            guard let folder = try folderAccess.restoreAndActivate() else {
                state = .notConfigured
                return
            }
            try await configure(folder: folder, existingSeforimDB: existingSeforimDB)
            guard operationGeneration == generation else { return }
            guard expectedSource == configurationStamp(existingSeforimDB: existingSeforimDB, includeConfiguredPaths: false) else {
                throw ZayitSearchDistributionError.incompatible("database or index changed during configuration")
            }
            configuredStamp = configurationStamp(existingSeforimDB: existingSeforimDB)
            state = .ready
        } catch {
            guard operationGeneration == generation else { return }
            torahProviderPreparation = nil
            managedReadSource = nil
            await model.reset()
            guard operationGeneration == generation else { return }
            folderAccess.deactivate()
            state = .failed(error.localizedDescription)
        }
    }


    #if os(iOS)
    /// Classify the original resolved triple before a persistent engine can
    /// open. A partial managed triple is never an external configuration.
    private func configureResolved(paths: ZayitSearchDataPaths,
                                   existingSeforimDB: URL?, generation: Int) async throws -> ZayitSearchDataPaths {
        try Task.checkCancellation()
        guard operationGeneration == generation else { throw TorahProviderError.staleSource }
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        let identity = OtzariaDataProfileRegistry.activeIdentity
        let canonical: TorahCorpusPaths
        do {
            canonical = try TorahCorpusPaths.resolveAppGroup(profileID: identity.id,
                                                            profileVersion: identity.version)
        } catch {
            // Failure to classify is not evidence that a source is external.
            throw ZayitSearchDistributionError.incompatible(
                "לא ניתן לזהות את נתיבי המאגר המנוהל; החיפוש לא הוגדר.")
        }
        let database = resolved(URL(fileURLWithPath: paths.seforimDb))
        let lexical = resolved(URL(fileURLWithPath: paths.lexicalDb))
        let index = resolved(URL(fileURLWithPath: paths.indexDir, isDirectory: true))
        let canonicalDatabase = resolved(canonical.databaseURL)
        let canonicalLexical = resolved(canonical.lexicalDatabaseURL)
        let canonicalIndex = resolved(canonical.zayitIndexURL)
        let selectedDatabase = selection.url.map(resolved)
        let touchesManaged = database == canonicalDatabase || lexical == canonicalLexical
            || index == canonicalIndex
            || (selection.source == .managedInternal && selectedDatabase == database)
        let effectivePaths: ZayitSearchDataPaths
        if touchesManaged {
            guard database == canonicalDatabase, lexical == canonicalLexical,
                  index == canonicalIndex else {
                throw ZayitSearchDistributionError.incompatible(
                    "לא ניתן לשלב נתוני חיפוש מנוהלים עם מסד או אינדקס חיצוניים. יש לבחור מקור חיפוש מלא ותואם.")
            }
            guard selection.source == .managedInternal, let selectedDatabase,
                  selectedDatabase == canonicalDatabase else {
                throw ZayitSearchDistributionError.incompatible(
                    "מקור החיפוש המנוהל אינו הבחירה הפעילה; יש לבחור אותו במפורש לפני החיפוש.")
            }
            // Open the admitted canonical paths, not aliases that can change
            // their target after the classification above.
            effectivePaths = .init(seforimDb: canonicalDatabase.path,
                                   lexicalDb: canonicalLexical.path, indexDir: canonicalIndex.path)
        } else {
            effectivePaths = paths
        }
        let expectedSource = configurationStamp(existingSeforimDB: existingSeforimDB,
            includeConfiguredPaths: false, additionalPaths: effectivePaths)
        if touchesManaged {
            try await configureManaged(paths: effectivePaths, canonical: canonical,
                configurationDatabaseURL: existingSeforimDB, selection: selection,
                generation: generation, expectedSource: expectedSource)
        } else {
            // The original wholly external route still owns its ordinary
            // persistent configuration. No managed component enters it.
            try await model.configure(paths: paths)
        }
        try Task.checkCancellation()
        guard operationGeneration == generation,
              selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
              expectedSource == configurationStamp(existingSeforimDB: existingSeforimDB,
                includeConfiguredPaths: false, additionalPaths: effectivePaths) else {
            throw TorahProviderError.staleSource
        }
        return effectivePaths
    }

    private func configureManaged(paths: ZayitSearchDataPaths, canonical: TorahCorpusPaths,
                                  configurationDatabaseURL: URL?,
                                  selection: OtzariaDatabaseAccessController.SelectionObservation,
                                  generation: Int, expectedSource: String) async throws {
        guard selection.source == .managedInternal,
              selection.url.map(resolved) == resolved(canonical.databaseURL),
              matches(paths, canonical) else { throw TorahProviderError.staleSource }
        let corpus = MaktabahTorahCorpusAccess.access(paths: canonical)
        let repository = repository
        try await model.configure(scopedSearch: { [weak self] in
            guard let self else { throw CancellationError() }
            try Task.checkCancellation()
            guard self.operationGeneration == generation,
                  selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
                  expectedSource == self.configurationStamp(existingSeforimDB: configurationDatabaseURL,
                    includeConfiguredPaths: false, additionalPaths: paths) else {
                throw TorahProviderError.staleSource
            }
            let snapshot = try await corpus.withSnapshot { snapshot in
                guard snapshot.paths == canonical else { throw TorahProviderError.staleSource }
                // The SAME original repository opens/validates/closes its
                // native index under Core SH before readiness is published.
                try await repository.validateReadOnly(paths: paths)
                return snapshot
            }
            try Task.checkCancellation()
            guard self.operationGeneration == generation,
                  selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
                  expectedSource == self.configurationStamp(existingSeforimDB: configurationDatabaseURL,
                    includeConfiguredPaths: false, additionalPaths: paths) else {
                throw TorahProviderError.staleSource
            }
            let source = ManagedReadSource(paths: paths, corpus: corpus, snapshot: snapshot,
                selection: selection, sessionGeneration: generation,
                configurationDatabaseURL: configurationDatabaseURL, stamp: expectedSource)
            self.managedReadSource = source
            return { [weak self] request in
                guard let self else { throw CancellationError() }
                return try await self.searchManagedPage(request, source: source)
            }
        })
    }

    private func resolved(_ url: URL) -> URL {
        url.resolvingSymlinksInPath().standardizedFileURL
    }

    private func matches(_ original: ZayitSearchDataPaths, _ paths: TorahCorpusPaths) -> Bool {
        resolved(URL(fileURLWithPath: original.seforimDb)) == resolved(paths.databaseURL)
            && resolved(URL(fileURLWithPath: original.lexicalDb)) == resolved(paths.lexicalDatabaseURL)
            && resolved(URL(fileURLWithPath: original.indexDir, isDirectory: true)) == resolved(paths.zayitIndexURL)
    }

    private func validateManagedReadSource(_ source: ManagedReadSource) throws {
        try Task.checkCancellation()
        guard state == .ready, restoreTask == nil,
              operationGeneration == source.sessionGeneration,
              configuredStamp == source.stamp,
              managedReadSource?.snapshot.generation == source.snapshot.generation,
              let paths = configuredPaths, matches(paths, source.snapshot.paths),
              source.selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
              source.stamp == configurationStamp(existingSeforimDB: source.configurationDatabaseURL) else {
            throw TorahProviderError.staleSource
        }
    }

    private func searchManagedPage(_ request: ZayitSearchRequest,
                                   source: ManagedReadSource) async throws -> ZayitSearchPage {
        try validateManagedReadSource(source)
        let repository = repository
        let page = try await source.corpus.withSnapshot { snapshot in
            guard snapshot.paths == source.snapshot.paths,
                  snapshot.generation == source.snapshot.generation else { throw TorahProviderError.staleSource }
            try await self.validateManagedReadSource(source)
            let page = try await repository.searchReadOnly(paths: source.paths,
                query: request.query, near: request.near, offset: request.offset,
                limit: request.limit, filters: request.filters)
            try await self.validateManagedReadSource(source)
            return page
        }
        try validateManagedReadSource(source)
        return page
    }

    /// Preparation stays outside any caller's Core SH. Original managed
    /// configuration performs its own real scoped validation and closes the
    /// same engine before returning; it never downloads or changes selection.
    func prepareTorahProvider(databaseURL: URL, expected snapshot: TorahCorpusSnapshot) async throws {
        try Task.checkCancellation()
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard selection.source == .managedInternal,
              selection.url.map(resolved) == resolved(databaseURL) else {
            throw TorahProviderError.unavailable("zayit")
        }

        // A provider request never supersedes a user's already-running folder
        // choice/restore/forget. Only its successful, unchanged managed result
        // can be used; failure or an external result is preserved as-is.
        let waitedForExistingOperation: Bool
        if let existingTask = restoreTask {
            let existingGeneration = operationGeneration
            await existingTask.value
            try Task.checkCancellation()
            guard operationGeneration == existingGeneration,
                  selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
                  state == .ready, managedReadSource != nil else {
                throw TorahProviderError.staleSource
            }
            waitedForExistingOperation = true
        } else {
            waitedForExistingOperation = false
        }
        guard state != .ready || managedReadSource != nil else {
            throw TorahProviderError.unavailable("zayit")
        }
        let statusGeneration = operationGeneration
        let package = await ZayitSearchArtifactService.shared.status(databaseURL: databaseURL)
        try Task.checkCancellation()
        guard operationGeneration == statusGeneration, restoreTask == nil,
              selection == OtzariaDatabaseAccessController.shared.selectionObservation() else {
            throw TorahProviderError.staleSource
        }
        guard case .ready = package else { throw TorahProviderError.unavailable("zayit") }
        if let source = managedReadSource, source.snapshot.generation != snapshot.generation {
            guard !waitedForExistingOperation else { throw TorahProviderError.staleSource }
            // The expected snapshot is only a comparison value. Invalidating
            // readiness forces the original live validation, never grants it.
            invalidateSourceReadiness()
        }
        if state != .ready {
            guard !waitedForExistingOperation else { throw TorahProviderError.staleSource }
            let requestedGeneration = operationGeneration + 1
            await restoreIfNeeded(existingSeforimDB: databaseURL, allowsExternalFallback: false)
            try Task.checkCancellation()
            guard operationGeneration == requestedGeneration else { throw TorahProviderError.staleSource }
        }
        // A ready managed UI keeps its original optional observation input and
        // page ledger. A provider's spelling of the DB URL must not reset it.
        guard selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
              state == .ready, let configuredStamp, let source = managedReadSource,
              source.snapshot.paths == snapshot.paths,
              source.snapshot.generation == snapshot.generation else { throw TorahProviderError.staleSource }
        try validateManagedReadSource(source)
        torahProviderPreparation = (operationGeneration, configuredStamp)
    }

    /// The original provider calls this only inside its matching LIVE Core
    /// callback. The snapshot is a comparison value, not permission to read.
    /// The synchronous actor method closes its native handle before returning.
    func searchTorahProvider(query: String, offset: Int, limit: Int,
                             snapshot: TorahCorpusSnapshot) async throws -> ZayitSearchPage {
        try validateTorahProvider(snapshot: snapshot)
        guard let source = managedReadSource else { throw TorahProviderError.staleSource }
        let generation = operationGeneration
        let stamp = configuredStamp
        let page = try await repository.searchReadOnly(paths: source.paths,
            query: query, near: ZayitSearchMatchMode.exact.nearValue,
            offset: offset, limit: limit, filters: .init())
        try Task.checkCancellation()
        guard operationGeneration == generation, configuredStamp == stamp else {
            throw TorahProviderError.staleSource
        }
        try validateTorahProvider(snapshot: snapshot)
        return page
    }

    /// Observation only; the caller holds the matching original corpus lease.
    /// Readiness comes from actual native validation in that generation.
    func validateTorahProvider(snapshot: TorahCorpusSnapshot) throws {
        try Task.checkCancellation()
        guard let source = managedReadSource, let preparation = torahProviderPreparation,
              preparation.generation == operationGeneration, preparation.stamp == configuredStamp,
              source.snapshot.generation == snapshot.generation,
              source.snapshot.paths == snapshot.paths else { throw TorahProviderError.staleSource }
        try validateManagedReadSource(source)
    }

    #else
    /// Uses the same repository as the original visible search. Preparation is
    /// execution-only, outside the shared lease, and never downloads or selects
    /// a different database/folder.
    func prepareTorahProvider(databaseURL: URL) async throws {
        try Task.checkCancellation()
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard selection.source == .managedInternal,
              selection.url?.standardizedFileURL == databaseURL.standardizedFileURL,
              case .ready = await ZayitSearchArtifactService.shared.status(databaseURL: databaseURL) else {
            throw TorahProviderError.unavailable("zayit")
        }
        guard selection == OtzariaDatabaseAccessController.shared.selectionObservation() else {
            throw TorahProviderError.staleSource
        }
        await restoreIfNeeded(existingSeforimDB: databaseURL, allowsExternalFallback: false)
        try Task.checkCancellation()
        guard selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
              state == .ready, let configuredStamp else { throw TorahProviderError.unavailable("zayit") }
        torahProviderPreparation = (operationGeneration, configuredStamp)
    }

    /// Query the original configured actor without changing UI query, filters,
    /// results, scroll position or pagination.
    func searchTorahProvider(query: String, offset: Int, limit: Int,
                             paths: TorahCorpusPaths) async throws -> ZayitSearchPage {
        try validateTorahProvider(paths: paths)
        let generation = operationGeneration
        let stamp = configuredStamp
        let page = try await repository.search(query: query, near: ZayitSearchMatchMode.exact.nearValue,
                                              offset: offset, limit: limit, filters: .init())
        try Task.checkCancellation()
        guard operationGeneration == generation, configuredStamp == stamp else {
            throw TorahProviderError.staleSource
        }
        try validateTorahProvider(paths: paths)
        return page
    }

    /// Observation only; the caller holds the matching canonical corpus lease.
    /// It never opens/resets the engine or acquires original exclusive locks.
    func validateTorahProvider(paths: TorahCorpusPaths) throws {
        try Task.checkCancellation()
        guard state == .ready, restoreTask == nil, let original = configuredPaths,
              let preparation = torahProviderPreparation,
              preparation.generation == operationGeneration, preparation.stamp == configuredStamp,
              URL(fileURLWithPath: original.seforimDb).resolvingSymlinksInPath().standardizedFileURL == paths.databaseURL,
              URL(fileURLWithPath: original.lexicalDb).resolvingSymlinksInPath().standardizedFileURL == paths.lexicalDatabaseURL,
              URL(fileURLWithPath: original.indexDir, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL == paths.zayitIndexURL else {
            throw TorahProviderError.staleSource
        }
    }

    #endif

    func chooseFolder(_ url: URL, existingSeforimDB: URL?) async {
        torahProviderPreparation = nil
        managedReadSource = nil
        configuredStamp = nil
        configuredPaths = nil
        pendingStamp = nil
        state = .restoring
        await enqueue { generation in
            await self.model.reset()
            guard self.operationGeneration == generation else { return }
            do {
                let folder = try self.folderAccess.selectAndActivate(url)
                try await self.configure(folder: folder, existingSeforimDB: existingSeforimDB)
                guard self.operationGeneration == generation else { return }
                self.configuredStamp = self.configurationStamp(existingSeforimDB: existingSeforimDB)
                self.state = .ready
            } catch {
                guard self.operationGeneration == generation else { return }
                await self.model.reset()
                guard self.operationGeneration == generation else { return }
                self.folderAccess.deactivate()
                self.state = .failed(error.localizedDescription)
            }
        }
    }

    func forget() async {
        torahProviderPreparation = nil
        managedReadSource = nil
        configuredStamp = nil
        configuredPaths = nil
        pendingStamp = nil
        state = .notConfigured
        await enqueue { generation in
            await self.model.reset()
            guard self.operationGeneration == generation else { return }
            self.folderAccess.clear()
        }
    }

    /// Revoke the previous library's ready state synchronously. Queued
    /// restores may finish, but their older generation cannot publish it again.
    func invalidateSourceReadiness() {
        torahProviderPreparation = nil
        managedReadSource = nil
        operationGeneration += 1
        configuredStamp = nil
        configuredPaths = nil
        pendingStamp = nil
        state = .notConfigured
    }

    func invalidate() async {
        torahProviderPreparation = nil
        managedReadSource = nil
        configuredStamp = nil
        configuredPaths = nil
        pendingStamp = nil
        state = .notConfigured
        await enqueue { _ in await self.model.reset() }
    }

    private func configurationStamp(
        existingSeforimDB: URL?, includeConfiguredPaths: Bool = true,
        additionalPaths: ZayitSearchDataPaths? = nil
    ) -> String {
        var urls = [existingSeforimDB, OtzariaMagicDictionaryManager.shared.validatedDatabaseURL].compactMap { $0 }
        for paths in [includeConfiguredPaths ? configuredPaths : nil, additionalPaths].compactMap({ $0 }) {
            let index = URL(fileURLWithPath: paths.indexDir, isDirectory: true)
            urls += [URL(fileURLWithPath: paths.seforimDb), URL(fileURLWithPath: paths.lexicalDb),
                     index.appendingPathComponent("meta.json"), index.appendingPathComponent("zayit-index-metadata.json")]
        }
        if let storage = try? ZayitSearchArtifactStorage() {
            urls += [storage.installedManifest, storage.finalIndex.appendingPathComponent("meta.json"),
                     storage.finalIndex.appendingPathComponent("zayit-index-metadata.json")]
        }
        let files = urls.map { url in
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
            // Date's display description drops subsecond precision. Preserve
            // the exact filesystem timestamp so same-size replacements revalidate.
            let modificationStamp = (attributes?[.modificationDate] as? Date).map {
                String($0.timeIntervalSinceReferenceDate.bitPattern)
            } ?? "missing"
            return "\(url.path)|\(attributes?[.size] ?? 0)|\(modificationStamp)"
        }
        return (["zayit-index-schema:\(ZayitSearchArtifactManifest.currentIndexSchemaVersion)",
                 OtzariaDataProfileRegistry.activeProfileID, String(describing: OtzariaDatabaseAccessController.shared.source),
                 String(ZayitSearchDataController.shared.revision),
                 managedDatabaseIdentityStamp(existingSeforimDB: existingSeforimDB)] + files)
            .joined(separator: "\u{1f}")
    }

    private func managedDatabaseIdentityStamp(existingSeforimDB: URL?) -> String {
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard selection.source == .managedInternal else { return "external" }
        guard let database = existingSeforimDB?.standardizedFileURL,
              database == selection.url?.standardizedFileURL else { return "managed-unavailable" }
        let url = database.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        // The complete small receipt participates, so a same-size replacement
        // with a preserved mtime cannot reuse readiness from another release.
        let maximum = 1_048_576
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.uint64Value <= UInt64(maximum),
              let file = try? FileHandle(forReadingFrom: url) else { return "managed-unavailable" }
        defer { try? file.close() }
        guard let data = try? file.read(upToCount: maximum + 1),
              data.count == size.intValue, data.count <= maximum else { return "managed-unavailable" }
        return "\(selection.revision)|\(data.base64EncodedString())"
    }

    private func configure(folder: URL, existingSeforimDB: URL?) async throws {
        let paths = try ZayitSearchDataValidator.paths(
            in: folder,
            existingSeforimDB: existingSeforimDB
        )
        #if os(iOS)
        let generation = operationGeneration
        let effectivePaths = try await configureResolved(paths: paths,
            existingSeforimDB: existingSeforimDB, generation: generation)
        guard operationGeneration == generation else { throw TorahProviderError.staleSource }
        configuredPaths = effectivePaths
        #else
        let expectedSource = configurationStamp(existingSeforimDB: existingSeforimDB,
            includeConfiguredPaths: false, additionalPaths: paths)
        try await model.configure(paths: paths)
        guard expectedSource == configurationStamp(existingSeforimDB: existingSeforimDB,
            includeConfiguredPaths: false, additionalPaths: paths) else {
            await model.reset()
            throw ZayitSearchDistributionError.incompatible("database or index changed during configuration")
        }
        configuredPaths = paths
        #endif
    }
}
