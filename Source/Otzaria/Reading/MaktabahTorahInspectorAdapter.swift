#if os(iOS)
import Foundation
import TorahInspectorCore

@MainActor
final class MaktabahTorahInspectorSession {
    private let coordinator: BackendCoordinator
    private let otzaria: OtzariaMaktabahBridge
    private var resourceGeneration: UInt64
    private var cachedRepository: TorahInspectorRepository?
    private var cachedProviderAdapter: MaktabahTorahProviderAdapter?
    private let preferredMode: LibraryReaderTextMode
    private weak var readerViewModel: ReaderViewModel?
    private var locatorsByReference: [String: TextLocator] = [:]
    private var otzariaUnitsByReference: [String: OtzariaReadingUnit] = [:]
    private var otzariaUnitsLRU: [String] = []
    private let otzariaUnitsCapacity = 20
    private var otzariaUnitLinksByReference: [String: [TorahLinkedSource]] = [:]
    private var otzariaUnitLinksLRU: [String] = []
    private let otzariaUnitLinksCapacity = 30

    /// Read-only identity of the actual retained session/cache owner. Discovery
    /// must never call repository/selection, which refresh or allocate caches.
    struct NativeNavigationSource {
        let generation: UInt64
        let mode: LibraryReaderTextMode
        let repository: TorahInspectorRepository?
        let providerRegistry: TorahProviderRegistry?
    }
    func nativeNavigationSource(for reader: ReaderViewModel) -> NativeNavigationSource? {
        guard readerViewModel === reader, coordinator === BackendCoordinator.shared,
              !coordinator.isTransitioning, resourceGeneration == coordinator.generation,
              preferredMode == reader.currentReaderTextMode else { return nil }
        return .init(generation: resourceGeneration, mode: preferredMode, repository: cachedRepository,
                     providerRegistry: cachedProviderAdapter?.registry)
    }

    convenience init() {
        self.init(
            coordinator: .shared,
            preferredMode: UserDefaults.standard.libraryReaderTextMode
        )
    }

    convenience init(
        viewModel: ReaderViewModel,
        preferredMode: LibraryReaderTextMode = UserDefaults.standard.libraryReaderTextMode
    ) {
        self.init(
            coordinator: .shared,
            otzaria: .shared,
            preferredMode: preferredMode,
            viewModel: viewModel
        )
    }

    init(
        coordinator: BackendCoordinator,
        otzaria: OtzariaMaktabahBridge = .shared,
        preferredMode: LibraryReaderTextMode = UserDefaults.standard.libraryReaderTextMode,
        viewModel: ReaderViewModel? = nil
    ) {
        self.coordinator = coordinator
        self.otzaria = otzaria
        self.resourceGeneration = coordinator.generation
        self.preferredMode = preferredMode
        self.readerViewModel = viewModel
    }

    isolated deinit { cachedProviderAdapter?.retire() }

    /// The workspace owns this session across Inspector host identities. A host
    /// remount must admit its current text mode even when no change is observed.
    /// Keep a matching session so the first open and its caches stay intact.
    func replacementForTextMode(
        _ mode: LibraryReaderTextMode,
        viewModel: ReaderViewModel
    ) -> MaktabahTorahInspectorSession? {
        guard preferredMode != mode else { return nil }
        return MaktabahTorahInspectorSession(
            coordinator: coordinator,
            otzaria: otzaria,
            preferredMode: mode,
            viewModel: viewModel
        )
    }

    /// A workspace retains this session while its Inspector is hidden. Rebind
    /// both cache owners before handing a repository or selection to a new view.
    /// All state is MainActor-owned; no storage/cache locks are acquired here.
    @discardableResult
    func refreshForCurrentGeneration() -> Bool {
        guard resourceGeneration != coordinator.generation else { return false }
        resourceGeneration = coordinator.generation
        cachedProviderAdapter?.retire()
        cachedProviderAdapter = nil
        cachedRepository = nil
        locatorsByReference.removeAll()
        otzariaUnitsByReference.removeAll()
        otzariaUnitsLRU.removeAll()
        otzariaUnitLinksByReference.removeAll()
        otzariaUnitLinksLRU.removeAll()
        return true
    }

    var repository: TorahInspectorRepository {
        refreshForCurrentGeneration()
        if let cachedRepository { return cachedRepository }
        let generation = resourceGeneration
        let repository = TorahInspectorRepository(
            textFetcher: { [weak self] reference, providerID in
                guard let self else { throw TorahError.missingProvider }
                return try await self.document(for: reference, providerID: providerID, generation: generation)
            },
            linksFetcher: { [weak self] reference, providerID in
                guard let self else { throw TorahError.missingProvider }
                return try await self.links(for: reference, providerID: providerID, generation: generation)
            },
            topicsFetcher: { [weak self] reference, providerID in
                guard let self else { throw TorahError.missingProvider }
                return try await self.topics(for: reference, providerID: providerID, generation: generation)
            },
            notesFetcher: { [weak self] selection in
                guard let self else { throw TorahError.missingProvider }
                return try await self.notes(for: selection, generation: generation)
            },
            snippetsFetcher: { [weak self] sources in
                guard let self else { return [:] }
                return try await self.fetchSnippets(for: sources, generation: generation)
            }
        )
        cachedRepository = repository
        return repository
    }


    /// Exposes the registry already attached to this retained reader/session.
    /// The host's original Hanlin consent/tool registry remains the authority.
    var providerRegistry: TorahProviderRegistry? { cachedProviderAdapter?.registry }

    func prepareProviderRegistry(zayit: ZayitSearchSessionController) async {
        refreshForCurrentGeneration()
        if let adapter = cachedProviderAdapter, adapter.uses(zayit) {
            do { try await adapter.install() }
            catch {
                adapter.retire()
                if cachedProviderAdapter === adapter { cachedProviderAdapter = nil }
            }
            return
        }
        cachedProviderAdapter?.retire()
        let adapter = MaktabahTorahProviderAdapter(session: self, repository: repository,
            coordinator: coordinator, bridge: otzaria, zayit: zayit)
        cachedProviderAdapter = adapter
        do { try await adapter.install() }
        catch {
            adapter.retire()
            if cachedProviderAdapter === adapter { cachedProviderAdapter = nil }
        }
    }

    func validateProviderSource(repository: TorahInspectorRepository, generation: UInt64) throws {
        try requireCurrentGeneration(generation)
        guard cachedRepository === repository, !coordinator.isTransitioning,
              readerViewModel.map({ $0.currentReaderTextMode == preferredMode }) ?? true else {
            throw TorahProviderError.staleProvider(coordinator.activeBackendID.rawValue)
        }
    }

    private func requireCurrentGeneration(_ generation: UInt64) throws {
        try Task.checkCancellation()
        guard resourceGeneration == generation, coordinator.generation == generation else {
            throw CancellationError()
        }
    }

    func selection(
        sefariaLocator: TextLocator?,
        otzariaLine: OtzariaLineAnchor?
    ) -> TorahInspectorSelection? {
        refreshForCurrentGeneration()
        if coordinator.activeBackendID == .sefaria || coordinator.activeBackendID == .sefariaEmbedded {
            if let locator = sefariaLocator,
               locator.backend == coordinator.activeBackendID,
               let sectionLocator = readerViewModel?.backendSection?.locator,
               sectionLocator.backend == locator.backend,
               sectionLocator.workKey == locator.workKey,
               locator != sectionLocator {
                let reference = Self.reference(for: locator)
                let sectionReference = Self.reference(for: sectionLocator)
                remember(locator, for: reference)
                remember(sectionLocator, for: sectionReference)
                return TorahInspectorSelection(
                    providerID: locator.backend.rawValue,
                    canonicalRef: sectionReference,
                    preferredSegmentRef: reference,
                    scope: .segment
                )
            }
            return currentUnitSelection()
        }

        guard coordinator.activeBackendID == .otzaria else { return nil }

        // Prefer explicit otzaria line anchor if available
        if let line = otzariaLine {
            let mode = otzaria.currentReadingUnitMode
            if let unit = otzaria.cachedReadingUnit(
                bookId: line.bookId,
                contentId: line.lineIndex,
                mode: mode
            ) {
                return otzariaSelection(unit: unit, selectedLineIndex: line.lineIndex)
            }
            let lineLocator = TextLocator(
                backend: .otzaria,
                workKey: "book:\(line.bookId)",
                position: .legacyLine(line.lineIndex)
            )
            let lineReference = Self.reference(for: lineLocator)
            let unitRequestRef = "otzaria:unit-request:v1:\(line.bookId):\(line.lineIndex):\(mode.storageValue)"
            remember(lineLocator, for: lineReference)
            remember(lineLocator, for: unitRequestRef)
            return TorahInspectorSelection(
                providerID: BackendID.otzaria.rawValue,
                canonicalRef: unitRequestRef,
                preferredSegmentRef: lineReference,
                scope: .segment
            )
        }

        // Check if incoming locator contains an Otzaria line (e.g. from renderedSegment(at:))
        if let locator = sefariaLocator, locator.backend == .otzaria,
           let bookID = MaktabahTorahInspectorFormatting.otzariaBookID(from: locator.workKey),
           case .legacyLine(let lineIndex) = locator.position {
            let mode = otzaria.currentReadingUnitMode
            if let unit = otzaria.cachedReadingUnit(
                bookId: bookID,
                contentId: lineIndex,
                mode: mode
            ) {
                return otzariaSelection(unit: unit, selectedLineIndex: lineIndex)
            }
            let lineReference = Self.reference(for: locator)
            let unitRequestRef = "otzaria:unit-request:v1:\(bookID):\(lineIndex):\(mode.storageValue)"
            remember(locator, for: lineReference)
            remember(locator, for: unitRequestRef)
            return TorahInspectorSelection(
                providerID: BackendID.otzaria.rawValue,
                canonicalRef: unitRequestRef,
                preferredSegmentRef: lineReference,
                scope: .segment
            )
        }

        return currentUnitSelection()
    }

    func locator(for selection: TorahInspectorSelection) -> TextLocator? {
        refreshForCurrentGeneration()
        return locator(
            for: selection.preferredSegmentRef ?? selection.canonicalRef,
            providerID: selection.providerID
        )
    }

    private func currentUnitSelection() -> TorahInspectorSelection? {
        guard let viewModel = readerViewModel else { return nil }
        if (coordinator.activeBackendID == .sefaria || coordinator.activeBackendID == .sefariaEmbedded),
           let locator = viewModel.backendSection?.locator,
           locator.backend == coordinator.activeBackendID {
            let reference = Self.reference(for: locator)
            remember(locator, for: reference)
            return TorahInspectorSelection(
                providerID: locator.backend.rawValue,
                canonicalRef: reference,
                scope: .section
            )
        }
        guard coordinator.activeBackendID == .otzaria,
              let bookID = viewModel.currentBook?.id else { return nil }
        let currentLine: Int = {
            if let loc = LegacyIdentityRegistry.shared.locator(for: viewModel.currentContentId),
               case .legacyLine(let line) = loc.position {
                return line
            }
            return viewModel.currentContentId
        }()
        let mode = otzaria.currentReadingUnitMode
        if let unit = otzaria.cachedReadingUnit(
            bookId: bookID,
            contentId: currentLine,
            mode: mode
        ) {
            return otzariaSelection(unit: unit, selectedLineIndex: nil)
        }
        let unitRequestRef = "otzaria:unit-request:v1:\(bookID):\(currentLine):\(mode.storageValue)"
        let sectionLocator = TextLocator(
            backend: .otzaria,
            workKey: "book:\(bookID)",
            position: .legacyLine(currentLine)
        )
        remember(sectionLocator, for: unitRequestRef)
        return TorahInspectorSelection(
            providerID: BackendID.otzaria.rawValue,
            canonicalRef: unitRequestRef,
            preferredSegmentRef: nil,
            scope: .section
        )
    }

    private func otzariaSelection(
        unit: OtzariaReadingUnit,
        selectedLineIndex: Int?
    ) -> TorahInspectorSelection {
        let sectionLocator = TextLocator(
            backend: .otzaria,
            workKey: "book:\(unit.bookId)",
            position: .legacyLine(unit.startLineIndex)
        )
        let sectionReference = Self.unitReference(for: unit)
        remember(sectionLocator, for: sectionReference)
        remember(unit, for: sectionReference)

        if let selectedLine = selectedLineIndex {
            let selectedLocator = TextLocator(
                backend: .otzaria,
                workKey: "book:\(unit.bookId)",
                position: .legacyLine(selectedLine)
            )
            let selectedReference = Self.reference(for: selectedLocator)
            remember(selectedLocator, for: selectedReference)
            return TorahInspectorSelection(
                providerID: BackendID.otzaria.rawValue,
                canonicalRef: sectionReference,
                preferredSegmentRef: selectedReference,
                scope: .segment
            )
        } else {
            return TorahInspectorSelection(
                providerID: BackendID.otzaria.rawValue,
                canonicalRef: sectionReference,
                preferredSegmentRef: nil,
                scope: .section
            )
        }
    }

    private func document(for reference: String, providerID: String?, generation: UInt64) async throws -> TorahTextDocument {
        try requireCurrentGeneration(generation)
        let locator = try activeLocator(for: reference, providerID: providerID)
        switch locator.backend {
        case .sefaria, .sefariaEmbedded:
            do {
                let section = try await coordinator.section(at: locator)
                try requireCurrentGeneration(generation)
                return try map(section, requestedReference: reference)
            } catch LibraryBackendError.unavailableOffline {
                throw TorahError.storage(String(localized: "This source is unavailable offline."))
            }
        case .otzaria:
            return try await mapOtzariaDocument(locator: locator, requestedReference: reference)
        }
    }

    private func links(for reference: String, providerID: String?, generation: UInt64) async throws -> [TorahLinkedSource] {
        try requireCurrentGeneration(generation)
        let locator = try activeLocator(for: reference, providerID: providerID)
        let preferredMode = self.preferredMode
        let key = cacheKey(providerID: locator.backend.rawValue, reference: reference)
        if locator.backend == .otzaria, let cached = otzariaUnitLinksByReference[key] {
            return cached
        }

        if locator.backend == .sefaria || locator.backend == .sefariaEmbedded {
            let sources = try await coordinator.links(for: locator)
            try requireCurrentGeneration(generation)
            let mappedSources: [TorahLinkedSource] = sources.map { source in
                let sourceReference = Self.reference(for: source.locator)
                remember(source.locator, for: sourceReference)
                let collectiveTitle = source.collectiveTitle
                let hebrewCollectiveTitle = source.heCollectiveTitle
                let commentatorID: String?
                let commentatorName: String?
                let hebrewCommentatorName: String?
                if let collective = source.collectiveTitle ?? source.heCollectiveTitle, !collective.isEmpty {
                    commentatorID = "author:\(collective.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current))"
                    commentatorName = source.heCollectiveTitle ?? source.collectiveTitle
                    hebrewCommentatorName = source.heCollectiveTitle
                } else {
                    commentatorID = nil
                    commentatorName = nil
                    hebrewCommentatorName = nil
                }
                return TorahLinkedSource(
                    sourceRef: sourceReference,
                    sourceHebrewRef: preferredMode != .translation ? source.heRef : nil,
                    category: source.category,
                    type: source.type,
                    collectiveTitle: collectiveTitle,
                    hebrewCollectiveTitle: hebrewCollectiveTitle,
                    commentatorID: commentatorID,
                    commentatorName: commentatorName,
                    hebrewCommentatorName: hebrewCommentatorName,
                    workTitle: source.heRef ?? source.versionTitle ?? source.displayRef,
                    hebrewWorkTitle: source.heRef,
                    hebrewText: source.primaryText?.readerPlainText,
                    englishText: source.translation?.readerPlainText,
                    versionTitle: source.versionTitle,
                    hebrewVersionTitle: source.heVersionTitle,
                    license: source.license,
                    canonicalBookID: "\(source.locator.backend.rawValue):\(source.locator.workKey)",
                    anchorRefs: source.anchorRefs,
                    relationshipKind: Self.relationshipKind(category: source.category, type: source.type),
                    semanticCategory: Self.semanticCategory(category: source.category, type: source.type),
                    rawProviderPayload: source.locator.persistenceKey
                )
            }
            return mappedSources
        }

        let interval = OtzariaPerformanceTelemetry.shared.begin("Inspector.links")
        defer { interval.end(extra: "ref=\(reference)") }

        // Otzaria backend: execute heavy SQLite queries, author lookup, and mapping off MainActor
        let initialGeneration = coordinator.generation
        let bridge = self.otzaria
        let currentMode = bridge.currentReadingUnitMode

        var resolvedBookID: Int?
        var resolvedLineIndices: [Int]?
        var resolvedUnit: OtzariaReadingUnit?
        var requestMode = currentMode

        if reference.hasPrefix("otzaria:range:") {
            let address = try OtzariaCorpusAddress(reference: reference)
            resolvedBookID = address.bookID
            resolvedLineIndices = Array(address.startLine...address.endLine)
        } else if reference.hasPrefix("otzaria:unit:") {
            if let cached = otzariaUnitsByReference[key] {
                resolvedUnit = cached
            } else if let bookID = MaktabahTorahInspectorFormatting.otzariaBookID(from: locator.workKey),
                      case .legacyLine(let lineIndex) = locator.position {
                resolvedUnit = bridge.cachedReadingUnit(bookId: bookID, contentId: lineIndex, mode: currentMode)
                resolvedBookID = bookID
                resolvedLineIndices = [lineIndex]
            }
        } else if reference.hasPrefix("otzaria:unit-request:") {
            let parts = reference.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count >= 5, let bookID = Int(parts[3]), let lineIndex = Int(parts[4]) {
                resolvedBookID = bookID
                resolvedLineIndices = [lineIndex]
                if parts.count >= 6 {
                    requestMode = OtzariaUnitMode(storageValue: String(parts[5]))
                }
                resolvedUnit = bridge.cachedReadingUnit(bookId: bookID, contentId: lineIndex, mode: requestMode)
            }
        } else if let bookID = MaktabahTorahInspectorFormatting.otzariaBookID(from: locator.workKey),
                  case .legacyLine(let lineIndex) = locator.position {
            resolvedBookID = bookID
            resolvedLineIndices = [lineIndex]
        }

        let isUnitRef = reference.hasPrefix("otzaria:unit:") || reference.hasPrefix("otzaria:unit-request:")
        let cachedUnit = resolvedUnit
        let effectiveMode = requestMode

        let backgroundTask = Task.detached(priority: .userInitiated) { () -> (sources: [TorahLinkedSource], locators: [(String, TextLocator)], unitToRemember: OtzariaReadingUnit?) in
            try Task.checkCancellation()

            let rawSources: [OtzariaLinkedSource]
            var builtUnit: OtzariaReadingUnit? = cachedUnit

            if isUnitRef {
                let unit: OtzariaReadingUnit?
                if let built = builtUnit {
                    unit = built
                } else if let bkid = resolvedBookID, let lineIndex = resolvedLineIndices?.first {
                    unit = bridge.getReadingUnit(bookId: bkid, containingLineIndex: lineIndex, mode: effectiveMode)
                    builtUnit = unit
                } else {
                    unit = nil
                }

                guard let unit else {
                    throw TorahError.storage("Reading unit could not be resolved for \(reference)")
                }
                rawSources = try bridge.getLinksMetadataForReadingUnit(unit, includeContent: false)
            } else if let bkid = resolvedBookID, let lines = resolvedLineIndices {
                rawSources = try bridge.getLinksMetadataForLineIndices(bookID: bkid, sourceLineIndices: lines, includeContent: false)
            } else {
                throw TorahError.invalidReference
            }

            try Task.checkCancellation()

            let librarySources = rawSources.map(OtzariaInspectorRelationshipsProvider.map)
            let bookIds = Array(Set(librarySources.compactMap { source -> Int? in
                guard source.locator.backend == .otzaria else { return nil }
                return MaktabahTorahInspectorFormatting.otzariaBookID(from: source.locator.workKey)
            }))
            let authorNamesByBookId = bridge.authorNames(forBookIds: bookIds)

            try Task.checkCancellation()

            var locatorsToRemember: [(String, TextLocator)] = []
            let mapped = librarySources.map { source -> TorahLinkedSource in
                let sourceReference = MaktabahTorahInspectorFormatting.reference(for: source.locator)
                locatorsToRemember.append((sourceReference, source.locator))

                let usesHebrewReference = preferredMode != .translation
                let bookID = MaktabahTorahInspectorFormatting.otzariaBookID(from: source.locator.workKey)
                let authorFromDB = bookID.flatMap { authorNamesByBookId[$0] }
                let identity = OtzariaCommentatorResolver.resolve(
                    bookID: bookID,
                    bookTitle: source.displayRef,
                    heRef: source.heRef,
                    authorNameFromDB: authorFromDB
                )

                return TorahLinkedSource(
                    sourceRef: sourceReference,
                    sourceHebrewRef: usesHebrewReference ? source.heRef : nil,
                    category: source.category,
                    type: source.type,
                    collectiveTitle: identity.collectiveTitle,
                    hebrewCollectiveTitle: identity.hebrewCollectiveTitle,
                    commentatorID: identity.commentatorID,
                    commentatorName: identity.commentatorName,
                    hebrewCommentatorName: identity.hebrewCommentatorName,
                    workTitle: identity.workTitle,
                    hebrewWorkTitle: identity.hebrewWorkTitle,
                    hebrewText: source.primaryText?.readerPlainText,
                    englishText: source.translation?.readerPlainText,
                    versionTitle: source.versionTitle,
                    hebrewVersionTitle: source.heVersionTitle,
                    license: source.license,
                    canonicalBookID: "\(source.locator.backend.rawValue):\(source.locator.workKey)",
                    anchorRefs: source.anchorRefs,
                    relationshipKind: MaktabahTorahInspectorFormatting.relationshipKind(category: source.category, type: source.type),
                    semanticCategory: MaktabahTorahInspectorFormatting.semanticCategory(category: source.category, type: source.type),
                    rawProviderPayload: source.locator.persistenceKey
                )
            }

            return (mapped, locatorsToRemember, builtUnit)
        }

        let backgroundResult = try await withTaskCancellationHandler(
            operation: { try await backgroundTask.value },
            onCancel: { backgroundTask.cancel() }
        )

        guard !Task.isCancelled, coordinator.generation == initialGeneration else {
            throw CancellationError()
        }

        for (sourceReference, loc) in backgroundResult.locators {
            remember(loc, for: sourceReference)
        }
        if let unit = backgroundResult.unitToRemember {
            remember(unit, for: reference)
        }
        remember(links: backgroundResult.sources, for: key)
        return backgroundResult.sources
    }

    private func fetchSnippets(for sources: [TorahLinkedSource], generation: UInt64) async throws -> [TorahLinkedSource.ID: String] {
        try requireCurrentGeneration(generation)
        if coordinator.activeBackendID == .sefaria || coordinator.activeBackendID == .sefariaEmbedded {
            var snippets: [TorahLinkedSource.ID: String] = [:]
            for source in sources {
                if let text = source.hebrewText ?? source.englishText, !text.isEmpty {
                    snippets[source.id] = text
                }
            }
            return snippets
        }

        guard coordinator.activeBackendID == .otzaria else { return [:] }
        let initialGeneration = coordinator.generation
        let bridge = self.otzaria

        let backgroundTask = Task.detached(priority: .userInitiated) { () -> [TorahLinkedSource.ID: String] in
            try Task.checkCancellation()
            return try bridge.fetchSnippets(for: sources)
        }

        let results = try await withTaskCancellationHandler(
            operation: { try await backgroundTask.value },
            onCancel: { backgroundTask.cancel() }
        )

        guard !Task.isCancelled, coordinator.generation == initialGeneration else {
            throw CancellationError()
        }
        return results
    }

    private func topics(for reference: String, providerID: String?, generation: UInt64) async throws -> [TorahLinkedTopic] {
        try requireCurrentGeneration(generation)
        let locator = try activeLocator(for: reference, providerID: providerID)
        let topics = try await coordinator.topics(for: locator)
        try requireCurrentGeneration(generation)
        return topics.map {
            TorahLinkedTopic(slug: $0.slug, titleHe: $0.titleHe, titleEn: $0.titleEn)
        }
    }

    private func notes(for selection: TorahInspectorSelection, generation: UInt64) async throws -> [TorahInspectorNote] {
        try requireCurrentGeneration(generation)
        guard let viewModel = readerViewModel,
              let selectedLocator = locator(for: selection),
              selectedLocator.backend == coordinator.activeBackendID else { return [] }
        let initialGeneration = coordinator.generation
        let bookID = viewModel.currentBook?.id
        // Keep the range fallback tied to this request across selection changes.
        let selectedRange = viewModel.selectedSegmentRange
        let persistedAnnotations: [Annotation]
        if let bookID {
            let backgroundTask = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                let annotations = AnnotationManager.shared.loadAnnotations(bkId: bookID)
                try Task.checkCancellation()
                return annotations
            }
            persistedAnnotations = try await withTaskCancellationHandler(
                operation: { try await backgroundTask.value },
                onCancel: { backgroundTask.cancel() }
            )
        } else {
            persistedAnnotations = []
        }
        guard !Task.isCancelled, coordinator.generation == initialGeneration,
              selectedLocator.backend == coordinator.activeBackendID,
              viewModel.currentBook?.id == bookID else { throw CancellationError() }
        var allByID: [Int64: Annotation] = [:]
        var unpersisted: [Annotation] = []
        for ann in viewModel.currentAnnotations {
            if let id = ann.id {
                allByID[id] = ann
            } else {
                unpersisted.append(ann)
            }
        }
        for ann in persistedAnnotations {
            if let id = ann.id {
                allByID[id] = ann
            }
        }
        let candidateAnnotations = Array(allByID.values) + unpersisted
        var draftIndex = 0
        return candidateAnnotations.compactMap { annotation in
            // Draft display identities must never parse as persisted mutation targets.
            let noteID = annotation.id.map(String.init) ?? "draft:\(annotation.createdAt):\(draftIndex)"
            if annotation.id == nil { draftIndex += 1 }
            let annLoc = annotation.backendLocator
                ?? (annotation.bkId < 0 ? LegacyIdentityRegistry.shared.locator(for: annotation.bkId) : nil)
                ?? (annotation.bkId == viewModel.currentBook?.id ? viewModel.currentBook?.backendLocator : nil)

            let hasMatchingLocator: Bool
            if let annLoc {
                let annRef = Self.reference(for: annLoc)
                let matchesDirect = annLoc.persistenceKey == selectedLocator.persistenceKey
                    || (annLoc.backend == selectedLocator.backend && annLoc.workKey == selectedLocator.workKey && annLoc.position == selectedLocator.position)
                let matchesPreferred = selection.preferredSegmentRef.map { pref in
                    annLoc.position == .canonicalRef(pref) || annRef == pref
                } ?? false
                let matchesCanonical = (annRef == selection.canonicalRef)
                let matchesWorkKey = (annLoc.backend == selectedLocator.backend && annLoc.workKey == selectedLocator.workKey)
                hasMatchingLocator = matchesWorkKey && (matchesDirect || matchesPreferred || matchesCanonical)
            } else {
                hasMatchingLocator = false
            }
            let isInsideSelectedUnit = annLoc.map {
                $0.backend == selectedLocator.backend && $0.workKey == selectedLocator.workKey
                    && contains($0, in: selection)
            } ?? false
            let isSameBookOrBackend = (annLoc?.backend == selectedLocator.backend && annLoc?.workKey == selectedLocator.workKey)
                || (annLoc == nil && annotation.bkId == viewModel.currentBook?.id)
            let overlapsSelectedRange = isSameBookOrBackend && (selectedRange.map {
                NSIntersectionRange(annotation.range, $0).length > 0
                    || NSIntersectionRange(annotation.rangeDiacritics, $0).length > 0
            } ?? false)
            guard hasMatchingLocator || isInsideSelectedUnit || overlapsSelectedRange,
                  let noteBody = annotation.note?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !noteBody.isEmpty else { return nil }
            return TorahInspectorNote(
                id: noteID,
                selectedText: annotation.context.isEmpty ? (selection.preferredSegmentRef ?? selection.canonicalRef) : annotation.context,
                note: noteBody,
                tag: annotation.tags.first
            )
        }
    }

    private func contains(
        _ locator: TextLocator,
        in selection: TorahInspectorSelection
    ) -> Bool {
        guard selection.scope == .section,
              locator.backend.rawValue == selection.providerID else { return false }
        switch (locator.backend, locator.position) {
        case (.otzaria, .legacyLine(let lineIndex)):
            guard let unit = otzariaUnitsByReference[cacheKey(
                providerID: selection.providerID,
                reference: selection.canonicalRef
            )] else { return false }
            return locator.workKey == "book:\(unit.bookId)"
                && unit.sourceLineIndices.contains(lineIndex)
        case (.sefaria, .canonicalRef(let reference)), (.sefariaEmbedded, .canonicalRef(let reference)):
            let section = SefariaRef.canonicalInput(selection.canonicalRef)
            let candidate = SefariaRef.canonicalInput(reference)
            return candidate == section || candidate.hasPrefix(section + ":")
                || section == candidate || section.hasPrefix(candidate + ":")
        default:
            return false
        }
    }

    private func map(
        _ section: LibraryTextSection,
        requestedReference: String,
        hebrewSectionRef: String? = nil,
        rawProviderPayload: String? = nil
    ) throws -> TorahTextDocument {
        let mappedSegments = section.segments.enumerated().compactMap { index, segment -> TorahTextSegment? in
            let text = LibraryPresentationPolicy.text(
                source: segment.primaryText,
                translation: segment.translation,
                mode: preferredMode
            )
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let reference = Self.reference(for: segment.locator)
            remember(segment.locator, for: reference)
            let heRef = preferredMode == .translation ? nil : (segment.heRef?.isEmpty == false ? segment.heRef : "שורה \(index + 1)")
            return TorahTextSegment(
                canonicalRef: reference,
                hebrewRef: heRef,
                text: text.readerPlainText,
                ordinal: index + 1
            )
        }
        guard !mappedSegments.isEmpty else { throw TorahError.noText }
        if let previous = section.previous { remember(previous, for: Self.reference(for: previous)) }
        if let next = section.next { remember(next, for: Self.reference(for: next)) }
        let version = preferredMode == .translation
            ? section.versions.first(where: {
                LibraryTextDirection.inferred(from: $0.actualLanguage ?? $0.language) == .leftToRight
            }) ?? section.versions.first(where: \.isPrimary) ?? section.versions.first
            : section.versions.first(where: \.isPrimary) ?? section.versions.first
        let sectionReference = Self.reference(for: section.locator)
        remember(section.locator, for: sectionReference)
        return TorahTextDocument(
            providerID: section.locator.backend.rawValue,
            requestedRef: requestedReference,
            canonicalRef: sectionReference,
            hebrewRef: preferredMode == .translation ? nil : section.heRef,
            sectionRef: sectionReference,
            hebrewSectionRef: preferredMode == .translation ? nil : (hebrewSectionRef ?? section.heRef),
            segments: mappedSegments,
            previousSectionRef: section.previous.map { Self.reference(for: $0) },
            nextSectionRef: section.next.map { Self.reference(for: $0) },
            version: TorahTextVersionMetadata(
                language: version?.language ?? "he",
                actualLanguage: version?.actualLanguage,
                versionTitle: version?.title ?? section.locator.backend.displayName,
                license: version?.license,
                direction: (version?.actualLanguage ?? version?.language) == "he" ? "rtl" : "ltr"
            ),
            rawProviderPayload: rawProviderPayload ?? "{\"origin\":\"\(section.origin.rawValue)\"}"
        )
    }

    private func mapOtzariaDocument(
        locator: TextLocator,
        requestedReference: String
    ) async throws -> TorahTextDocument {
        guard let bookID = MaktabahTorahInspectorFormatting.otzariaBookID(from: locator.workKey),
              case .legacyLine(let lineIndex) = locator.position else {
            throw TorahError.invalidReference
        }

        let interval = OtzariaPerformanceTelemetry.shared.begin("Inspector.mapOtzariaDocument")
        defer { interval.end(extra: "ref=\(requestedReference)") }

        let initialGeneration = coordinator.generation
        let bridge = self.otzaria
        let currentMode = bridge.currentReadingUnitMode
        let preferredMode = self.preferredMode

        var requestMode = currentMode
        if requestedReference.hasPrefix("otzaria:unit-request:") {
            let parts = requestedReference.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count >= 6 {
                requestMode = OtzariaUnitMode(storageValue: String(parts[5]))
            }
        }
        let effectiveMode = requestMode
        let isUnitRef = requestedReference.hasPrefix("otzaria:unit:") || requestedReference.hasPrefix("otzaria:unit-request:")

        let backgroundTask = Task.detached(priority: .userInitiated) { () -> (document: TorahTextDocument, locators: [(String, TextLocator)], unitToRemember: OtzariaReadingUnit?) in
            try Task.checkCancellation()

            var locatorsToRemember: [(String, TextLocator)] = []

            if requestedReference.hasPrefix("otzaria:range:") {
                let address = try OtzariaCorpusAddress(reference: requestedReference)
                guard address.bookID == bookID, address.startLine == lineIndex else {
                    throw TorahError.invalidReference
                }
                // Reuse the original prepared reader's bounded batch query.
                // This runs outside the provider's shared snapshot scope, just
                // like existing point/unit reads; its original lock is retained.
                let rows = try bridge.fetchStudyText(
                    bookID: bookID, lineIndices: Array(address.startLine...address.endLine)
                )
                try Task.checkCancellation()
                guard rows.first?.lineIndex == address.startLine,
                      rows.last?.lineIndex == address.endLine,
                      zip(rows, rows.dropFirst()).allSatisfy({ pair in pair.0.lineIndex < pair.1.lineIndex }) else {
                    throw TorahError.invalidReference
                }
                let segments = rows.enumerated().map { ordinal, row in
                    let reference = OtzariaCorpusIdentity.lineReference(bookID: bookID, lineIndex: row.lineIndex)
                    let item = TextLocator(backend: .otzaria, workKey: "book:\(bookID)",
                                           position: .legacyLine(row.lineIndex))
                    locatorsToRemember.append((reference, item))
                    return TorahTextSegment(canonicalRef: reference, hebrewRef: row.heRef,
                                            text: row.content.otsariaPlainText, ordinal: ordinal + 1)
                }
                locatorsToRemember.append((requestedReference, locator))
                let document = TorahTextDocument(
                    providerID: BackendID.otzaria.rawValue, requestedRef: requestedReference,
                    canonicalRef: requestedReference, hebrewRef: rows.first?.heRef,
                    sectionRef: requestedReference, hebrewSectionRef: rows.first?.heRef,
                    segments: segments,
                    version: .init(language: "he", actualLanguage: "he",
                                   versionTitle: bridge.bookMetadata(for: bookID)?.title ?? "Otzaria local library",
                                   direction: "rtl")
                )
                return (document, locatorsToRemember, nil)
            }

            // Fast on-demand commentary expansion for single-line segments without loading the full chapter
            if !isUnitRef {
                if let lineData = try bridge.fetchLineContent(bookId: bookID, lineIndex: lineIndex) {
                    try Task.checkCancellation()
                    let plain = lineData.content.otsariaPlainText
                    let segment = TorahTextSegment(
                        canonicalRef: requestedReference,
                        hebrewRef: lineData.heRef,
                        text: plain,
                        ordinal: 1
                    )
                    locatorsToRemember.append((requestedReference, locator))
                    let bookTitle = bridge.bookMetadata(for: bookID)?.title ?? "Commentary"
                    let doc = TorahTextDocument(
                        providerID: BackendID.otzaria.rawValue,
                        requestedRef: requestedReference,
                        canonicalRef: requestedReference,
                        hebrewRef: lineData.heRef ?? bookTitle,
                        sectionRef: requestedReference,
                        hebrewSectionRef: lineData.heRef ?? bookTitle,
                        segments: [segment],
                        previousSectionRef: nil,
                        nextSectionRef: nil,
                        version: TorahTextVersionMetadata(
                            language: "he",
                            actualLanguage: "he",
                            versionTitle: bookTitle,
                            license: nil,
                            direction: "rtl"
                        ),
                        rawProviderPayload: "{\"bookId\":\(bookID),\"lineIndex\":\(lineIndex)}"
                    )
                    return (doc, locatorsToRemember, nil)
                }
            }

            try Task.checkCancellation()

            guard let unit = bridge.getReadingUnit(
                bookId: bookID,
                containingLineIndex: lineIndex,
                mode: effectiveMode
            ) else { throw TorahError.invalidReference }

            try Task.checkCancellation()

            let previous = bridge.getPreviousReadingUnitDescriptor(
                bookId: bookID,
                beforeLineIndex: unit.startLineIndex,
                mode: effectiveMode
            )
            let next = bridge.getNextReadingUnitDescriptor(
                bookId: bookID,
                afterLineIndex: unit.endLineIndex,
                mode: effectiveMode
            )
            let section = OtzariaInspectorDocumentMapper.section(from: unit, previous: previous, next: next)

            try Task.checkCancellation()

            let mappedSegments = section.segments.enumerated().compactMap { index, segment -> TorahTextSegment? in
                let text = LibraryPresentationPolicy.text(
                    source: segment.primaryText,
                    translation: segment.translation,
                    mode: preferredMode
                )
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let reference = MaktabahTorahInspectorFormatting.reference(for: segment.locator)
                locatorsToRemember.append((reference, segment.locator))
                let heRef = preferredMode == .translation ? nil : (segment.heRef?.isEmpty == false ? segment.heRef : "שורה \(index + 1)")
                return TorahTextSegment(
                    canonicalRef: reference,
                    hebrewRef: heRef,
                    text: text.readerPlainText,
                    ordinal: index + 1
                )
            }
            guard !mappedSegments.isEmpty else { throw TorahError.noText }

            if let previous = section.previous {
                locatorsToRemember.append((MaktabahTorahInspectorFormatting.reference(for: previous), previous))
            }
            if let next = section.next {
                locatorsToRemember.append((MaktabahTorahInspectorFormatting.reference(for: next), next))
            }

            let version = preferredMode == .translation
                ? section.versions.first(where: {
                    LibraryTextDirection.inferred(from: $0.actualLanguage ?? $0.language) == .leftToRight
                }) ?? section.versions.first(where: \.isPrimary) ?? section.versions.first
                : section.versions.first(where: \.isPrimary) ?? section.versions.first
            let sectionReference = MaktabahTorahInspectorFormatting.reference(for: section.locator)
            locatorsToRemember.append((sectionReference, section.locator))

            let doc = TorahTextDocument(
                providerID: section.locator.backend.rawValue,
                requestedRef: requestedReference,
                canonicalRef: sectionReference,
                hebrewRef: preferredMode == .translation ? nil : section.heRef,
                sectionRef: sectionReference,
                hebrewSectionRef: preferredMode == .translation ? nil : (unit.title ?? unit.heRef ?? section.heRef),
                segments: mappedSegments,
                previousSectionRef: section.previous.map { MaktabahTorahInspectorFormatting.reference(for: $0) },
                nextSectionRef: section.next.map { MaktabahTorahInspectorFormatting.reference(for: $0) },
                version: TorahTextVersionMetadata(
                    language: version?.language ?? "he",
                    actualLanguage: version?.actualLanguage,
                    versionTitle: version?.title ?? section.locator.backend.displayName,
                    license: version?.license,
                    direction: (version?.actualLanguage ?? version?.language) == "he" ? "rtl" : "ltr"
                ),
                rawProviderPayload: "{\"bookId\":\(bookID),\"unitId\":\"\(unit.id)\"}"
            )
            return (doc, locatorsToRemember, unit)
        }

        let backgroundResult = try await withTaskCancellationHandler(
            operation: { try await backgroundTask.value },
            onCancel: { backgroundTask.cancel() }
        )

        guard !Task.isCancelled, coordinator.generation == initialGeneration else {
            throw CancellationError()
        }

        for (ref, loc) in backgroundResult.locators {
            remember(loc, for: ref)
        }
        if let unit = backgroundResult.unitToRemember {
            remember(unit, for: requestedReference)
        }
        return backgroundResult.document
    }

    private func activeLocator(for reference: String, providerID: String?) throws -> TextLocator {
        try requireCurrentGeneration(resourceGeneration)
        guard let providerID,
              let backend = BackendID(rawValue: providerID),
              backend == coordinator.activeBackendID else {
            throw TorahError.missingProvider
        }
        guard let locator = locator(for: reference, providerID: providerID), locator.backend == backend else {
            throw TorahError.invalidReference
        }
        return locator
    }

    private func locator(for reference: String, providerID: String) -> TextLocator? {
        if let remembered = locatorsByReference[cacheKey(providerID: providerID, reference: reference)] {
            return remembered
        }
        switch BackendID(rawValue: providerID) {
        case .sefaria, .sefariaEmbedded:
            let backend: BackendID = (providerID == BackendID.sefariaEmbedded.rawValue) ? .sefariaEmbedded : .sefaria
            let knownTitles = LibraryDataManager.shared.booksById.values.map(\.book)
            let workKey: String
            if let resolved = SefariaRef.workKey(from: reference, knownTitles: knownTitles) {
                workKey = resolved
            } else if let match = reference.range(of: #"\s+\d+.*$"#, options: .regularExpression) {
                workKey = String(reference[..<match.lowerBound])
            } else {
                workKey = reference
            }
            return TextLocator(backend: backend, workKey: workKey, position: .canonicalRef(reference))
        case .otzaria:
            if reference.hasPrefix("otzaria:range:") {
                guard let address = try? OtzariaCorpusAddress(reference: reference) else { return nil }
                return TextLocator(backend: .otzaria, workKey: "book:\(address.bookID)",
                                   position: .legacyLine(address.startLine))
            }
            let parts = reference.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count >= 6, parts[0] == "otzaria", parts[1] == "unit", parts[2] == "v1",
               let bookID = Int(parts[3]),
               let startLine = Int(parts[parts.count - 2]) {
                return TextLocator(
                    backend: .otzaria,
                    workKey: "book:\(bookID)",
                    position: .legacyLine(startLine)
                )
            }
            if parts.count >= 5, parts[0] == "otzaria", parts[1] == "unit-request", parts[2] == "v1",
               let bookID = Int(parts[3]),
               let lineIndex = Int(parts[4]) {
                return TextLocator(
                    backend: .otzaria,
                    workKey: "book:\(bookID)",
                    position: .legacyLine(lineIndex)
                )
            }
            guard parts.count == 4, parts[0] == "otzaria", parts[1] == "v1",
                  let bookID = Int(parts[2]), let lineIndex = Int(parts[3]) else { return nil }
            return TextLocator(
                backend: .otzaria,
                workKey: "book:\(bookID)",
                position: .legacyLine(lineIndex)
            )
        case nil:
            return nil
        }
    }

    private func remember(_ locator: TextLocator, for reference: String) {
        locatorsByReference[cacheKey(providerID: locator.backend.rawValue, reference: reference)] = locator
    }

    private func remember(_ unit: OtzariaReadingUnit, for reference: String) {
        let key = cacheKey(providerID: BackendID.otzaria.rawValue, reference: reference)
        otzariaUnitsByReference[key] = unit
        otzariaUnitsLRU.removeAll { $0 == key }
        otzariaUnitsLRU.append(key)
        while otzariaUnitsLRU.count > otzariaUnitsCapacity {
            let oldest = otzariaUnitsLRU.removeFirst()
            otzariaUnitsByReference.removeValue(forKey: oldest)
        }
    }

    private func remember(links: [TorahLinkedSource], for key: String) {
        otzariaUnitLinksByReference[key] = links
        otzariaUnitLinksLRU.removeAll { $0 == key }
        otzariaUnitLinksLRU.append(key)
        while otzariaUnitLinksLRU.count > otzariaUnitLinksCapacity {
            let oldest = otzariaUnitLinksLRU.removeFirst()
            otzariaUnitLinksByReference.removeValue(forKey: oldest)
        }
    }

    private func cacheKey(providerID: String, reference: String) -> String {
        "\(providerID):\(reference)"
    }

    nonisolated static func reference(for locator: TextLocator) -> String {
        MaktabahTorahInspectorFormatting.reference(for: locator)
    }

    nonisolated static func unitReference(for unit: OtzariaReadingUnit) -> String {
        MaktabahTorahInspectorFormatting.unitReference(for: unit)
    }

    nonisolated static func otzariaBookID(from workKey: String) -> Int? {
        MaktabahTorahInspectorFormatting.otzariaBookID(from: workKey)
    }

    nonisolated static func relationshipKind(
        category: String,
        type: String
    ) -> TorahRelationshipKind {
        MaktabahTorahInspectorFormatting.relationshipKind(category: category, type: type)
    }

    nonisolated static func semanticCategory(
        category: String,
        type: String
    ) -> TorahSourceCategory {
        MaktabahTorahInspectorFormatting.semanticCategory(category: category, type: type)
    }
}

enum MaktabahTorahInspectorFormatting {
    static func reference(for locator: TextLocator) -> String {
        switch (locator.backend, locator.position) {
        case (.sefaria, .canonicalRef(let reference)), (.sefariaEmbedded, .canonicalRef(let reference)):
            return reference
        case (.otzaria, .legacyLine(let lineIndex)):
            return OtzariaCorpusIdentity.lineReference(
                bookID: otzariaBookID(from: locator.workKey) ?? 0, lineIndex: lineIndex
            )
        default:
            return locator.persistenceKey
        }
    }

    static func unitReference(for unit: OtzariaReadingUnit) -> String {
        let safeUnitId = unit.id.replacingOccurrences(of: ":", with: "_")
        return "otzaria:unit:v1:\(unit.bookId):\(safeUnitId):\(unit.startLineIndex):\(unit.endLineIndex)"
    }

    static func otzariaBookID(from workKey: String) -> Int? {
        guard workKey.hasPrefix("book:") else { return nil }
        return Int(workKey.dropFirst("book:".count))
    }

    static func relationshipKind(
        category: String,
        type: String
    ) -> TorahRelationshipKind {
        OtzariaRelationshipClassifier.classify(category: category, type: type).relationshipKind
    }

    static func semanticCategory(
        category: String,
        type: String
    ) -> TorahSourceCategory {
        OtzariaRelationshipClassifier.classify(category: category, type: type).semanticCategory
    }
}
#endif
