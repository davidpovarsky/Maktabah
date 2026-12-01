import Foundation
import OtzariaActionCore
struct ActionOtzariaWorkIdentity: Sendable {
    let bookID: Int
    let canonicalRoot: TextLocator
}
private enum ActionLiveOtzariaWorkIdentity {
    static func resolve(_ workKey: String, invocation: ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity {
        guard invocation.snapshot.backend == .otzaria, !workKey.isEmpty, workKey.count <= 512 else {
            throw ActionPortError.invalidResponse
        }
        let bridge = OtzariaMaktabahBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let generation = bridge.generationSnapshot()
        guard let path = selection.url?.path, path == bridge.databasePath else { throw ActionPortError.unavailable }
        let validateSource: @Sendable () throws -> Void = {
            try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: .otzaria)
            guard selection == access.selectionObservation(), profile == OtzariaDataProfileRegistry.activeProfileID,
                  generation == bridge.generationSnapshot(), path == bridge.databasePath else {
                throw ActionPortError.staleState
            }
        }
        try validateSource()
        let task = Task.detached(priority: .utility) {
            do {
                try validateSource()
                guard let book = try bridge.resolveBook(stableKey: workKey, expectedBookId: 0),
                      book.id > 0, let canonical = book.backendLocator, canonical.backend == .otzaria,
                      canonical.position == .legacyLine(0), !canonical.workKey.isEmpty, canonical.workKey.count <= 512,
                      let roundTrip = try bridge.resolveBook(stableKey: canonical.workKey, expectedBookId: 0),
                      roundTrip.id == book.id, roundTrip.backendLocator == canonical else {
                    throw ActionPortError.notFound
                }
                try validateSource()
                return ActionOtzariaWorkIdentity(bookID: book.id, canonicalRoot: canonical)
            } catch {
                // Absence is meaningful only while the original source is still
                // current; cancellation and mutation must retain precedence.
                try validateSource()
                throw error
            }
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
}
final class OriginalOtzariaNormalizer: Sendable {
func normalizedLocator(for input: String) async throws -> TextLocator {
        let pieces = input.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let first = pieces.first, let bookID = Int(first), bookID > 0 else { throw LibraryBackendError.invalidLocator }
        let line: Int
        if pieces.count == 2 {
            guard let parsed = Int(pieces[1]), parsed >= 0 else { throw LibraryBackendError.invalidLocator }
            line = parsed
        } else {
            line = 0
        }
        return TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(line))
    }
}
@MainActor final class ActionBackendCoordinatorFacade {
    typealias OtzariaWorkLookup = @Sendable (String, ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity
    private let coordinator: BackendCoordinator
    private let otzariaWorkLookup: OtzariaWorkLookup?
    private let embeddedCatalog: (@Sendable (ActionPortInvocation) async throws -> [LibraryCatalogNode])? = nil
    private let embeddedReferenceProof: (@Sendable (ActionTextRef, ActionPortInvocation) async throws -> Void)? = nil
    init(_ coordinator: BackendCoordinator) {
        self.coordinator = coordinator
        self.otzariaWorkLookup = ActionLiveOtzariaWorkIdentity.resolve
    }
    func snapshot() async throws -> ActionBackendSnapshot {
        .init(backend: ActionAppIdentityBridge.actionBackend(coordinator.backend),
              generation: coordinator.generation, rpcEpoch: nil)
    }
    private func require(_ action: String, backend: ActionBackendID, invocation: ActionPortInvocation) async throws {
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
    }
private func catalogWorks(backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> ActionAppCatalogSnapshot {
        try await require("catalog.resolveWork", backend: backend, invocation: invocation)
        let nodes: [LibraryCatalogNode]
        do {
            if backend == .sefariaEmbedded {
                guard let embeddedCatalog else { throw ActionPortError.notSupported }
                nodes = try await embeddedCatalog(invocation)
            } else { nodes = try await coordinator.catalog(for: ActionAppIdentityBridge.appBackend(backend)) }
        }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard !nodes.isEmpty else { throw ActionPortError.unavailable }
        let task = Task.detached {
            let works = try ActionLibraryProjection.works(nodes, invocation: invocation)
            return ActionAppCatalogSnapshot(works: works, workKeys: Set(works.map { $0.locator.workKey }))
        }
        let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard !result.works.isEmpty else { throw ActionPortError.unavailable }
        return result
    }

func relatedSources(for locator: ActionTextRef,
                        invocation: ActionPortInvocation) async throws -> [ActionRelatedSource] {
        let backend = locator.backend
        try await require("reader.relatedSources", backend: backend, invocation: invocation)
        guard try await validate(locator, invocation: invocation) == locator else { throw ActionPortError.invalidResponse }
        let native = try ActionAppIdentityBridge.appLocator(locator)
        var identities: [String: ActionOtzariaWorkIdentity] = [:]
        let providerLocator = try await originalRelationshipLocator(native, invocation: invocation, identities: &identities)
        let original: [LibraryRelatedSource]
        do { original = try await coordinator.links(for: providerLocator) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard original.count <= 10_000 else { throw ActionPortError.invalidResponse }
        let works = try await catalogWorks(backend: backend, invocation: invocation)
        var result: [ActionRelatedSource] = []
        for (index, link) in original.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            let target = try await canonicalOtzariaLocator(link.locator, invocation: invocation, identities: &identities)
            guard ActionAppIdentityBridge.actionBackend(target.backend) == backend,
                  works.workKeys.contains(target.workKey) else { throw ActionPortError.invalidResponse }
            result.append(.init(locator: try ActionAppIdentityBridge.actionRef(target),
                                displayRef: link.displayRef, category: link.category, relationshipType: link.type))
        }
        try await require("reader.relatedSources", backend: backend, invocation: invocation)
        return result
    }

func commentaryLinks(for baseLocator: ActionTextRef,
                         invocation: ActionPortInvocation) async throws -> [ActionCommentaryLink] {
        let backend = baseLocator.backend
        try await require("reader.openCommentary", backend: backend, invocation: invocation)
        guard try await validate(baseLocator, invocation: invocation) == baseLocator else { throw ActionPortError.invalidResponse }
        let nativeBase = try ActionAppIdentityBridge.appLocator(baseLocator)
        var identities: [String: ActionOtzariaWorkIdentity] = [:]
        let providerLocator = try await originalRelationshipLocator(nativeBase, invocation: invocation, identities: &identities)
        let sources: [LibraryRelatedSource]
        do { sources = try await coordinator.links(for: providerLocator) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard sources.count <= 10_000 else { throw ActionPortError.invalidResponse }
        let canonicalKeys = backend == .otzaria
            ? try await catalogWorks(backend: backend, invocation: invocation).workKeys : nil
        var result: [ActionCommentaryLink] = []
        for (index, source) in sources.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            // The inspector's original classifier distinguishes actual
            // commentary from quoting commentary, translations and other links.
            guard OtzariaRelationshipClassifier.classify(category: source.category, type: source.type).relationshipKind == .commentary else { continue }
            let target = try await canonicalOtzariaLocator(source.locator, invocation: invocation, identities: &identities)
            guard ActionAppIdentityBridge.actionBackend(target.backend) == backend,
                  canonicalKeys?.contains(target.workKey) ?? true else { throw ActionPortError.invalidResponse }
            let original = ReaderDestinationResolver.resolve(locator: target)
            let destination = ActionReaderDestination(sectionLocator: try ActionAppIdentityBridge.actionRef(original.sectionLocator),
                focusLocator: try original.focusLocator.map(ActionAppIdentityBridge.actionRef))
            let names = [source.displayRef, source.heRef, source.collectiveTitle, source.heCollectiveTitle]
                .compactMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let title = names.last ?? source.displayRef
            result.append(.init(baseLocator: baseLocator, destination: destination, title: title, aliases: Array(Set(names)).sorted()))
        }
        try await require("reader.openCommentary", backend: backend, invocation: invocation)
        return result
    }

func referenceCandidates(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        if let work = query.workRef {
            guard work.backend == query.backend, !work.workKey.isEmpty, work.workKey.count <= 512 else {
                throw ActionContractError.invalid("workRef")
            }
            guard work.catalogRevision == nil else { throw ActionPortError.notSupported }
        }
        if let text = query.text, let section = query.section, text != section { throw ActionContractError.invalid("reference") }
        guard (query.text?.count ?? 0) <= 1_000, (query.section?.count ?? 0) <= 500 else { throw ActionContractError.invalid("reference") }
        try await require("catalog.resolveReference", backend: query.backend, invocation: invocation)
        let works = try await catalogWorks(backend: query.backend, invocation: invocation)
        let input = query.text ?? query.section
        guard var input, !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .notFound }
        if query.text == nil, let work = query.workRef {
            guard works.workKeys.contains(work.workKey) else { return .notFound }
            if query.backend == .otzaria {
                if let line = Int64(input) {
                    guard line >= 0, Int(exactly: line) != nil else { return .notFound }
                    let identity: ActionOtzariaWorkIdentity
                    do { identity = try await otzariaIdentity(for: work.workKey, invocation: invocation) }
                    catch ActionPortError.notFound {
                        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                        return .notFound
                    }
                    guard identity.canonicalRoot.workKey == work.workKey else { return .notFound }
                    input = "\(identity.bookID)|\(line)"
                } else {
                    guard let sourceWork = works.works.first(where: { $0.locator.workKey == work.workKey }) else {
                        return .notFound
                    }
                    let nodes: [LibraryTOCNode]
                    do { nodes = try await coordinator.tableOfContents(for: sourceWork) }
                    catch { throw safe(error) }
                    try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                    let section = input
                    let task = Task.detached {
                        let entries = try ActionLibraryProjection.sourceSections(nodes, invocation: invocation)
                        return try CatalogActionResolver.sourceSectionCandidates(section: section, work: work,
                            entries: entries, invocation: invocation)
                    }
                    let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
                    try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                    try await require("catalog.resolveReference", backend: query.backend, invocation: invocation)
                    return result
                }
            } else if input != work.workKey, !input.hasPrefix(work.workKey + " ") {
                input = work.workKey + " " + input
            }
        }
        // Never use Embedded's trim-only normalizer as identity proof. The work
        // must already come from the shared resolver's actual catalog selection.
        if query.backend == .sefariaEmbedded {
            let work: ActionWorkRef
            if let selected = query.workRef { work = selected }
            else {
                let lookupInput = input
                let matchTask = Task.detached {
                    try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: query.backend)
                    return works.workKeys.filter { lookupInput.hasPrefix($0 + " ") }
                }
                let keys = try await withTaskCancellationHandler { try await matchTask.value } onCancel: { matchTask.cancel() }
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                // General alias/ambiguity handling belongs to the shared resolver.
                // Only one exact source-owned canonical work prefix is usable here.
                guard keys.count == 1, let key = keys.first else { throw ActionPortError.notSupported }
                work = .init(backend: query.backend, workKey: key)
            }
            guard works.workKeys.contains(work.workKey) else { throw ActionPortError.notFound }
            let value = input == work.workKey || input.hasPrefix(work.workKey + " ") ? input : work.workKey + " " + input
            let ref = ActionTextRef(backend: query.backend, workKey: work.workKey, position: .canonicalRef(value))
            return .unique(try await validate(ref, invocation: invocation))
        }
        var normalized: TextLocator
        do { normalized = try await coordinator.normalize(input) }
        catch LibraryBackendError.invalidLocator { return .notFound }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        var identities: [String: ActionOtzariaWorkIdentity] = [:]
        do { normalized = try await canonicalOtzariaLocator(normalized, invocation: invocation, identities: &identities) }
        catch ActionPortError.notFound {
            // Preserve the resolver's absence value so its original named-work
            // fallback remains available. A stale or cancelled source wins.
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
            return .notFound
        }
        guard ActionAppIdentityBridge.actionBackend(normalized.backend) == query.backend,
              works.workKeys.contains(normalized.workKey),
              query.workRef == nil || query.workRef?.workKey == normalized.workKey else { return .notFound }
        let ref = try ActionAppIdentityBridge.actionRef(normalized)
        return .unique(try await validate(ref, invocation: invocation))
    }

func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        let native = try ActionAppIdentityBridge.appLocator(ref)
        try await require("catalog.resolveReference", backend: ref.backend, invocation: invocation)
        try await requireSourceWork(for: native, invocation: invocation)
        if ref.backend == .sefariaEmbedded {
            guard case .canonicalRef(let value) = ref.position, value != ref.workKey else { throw ActionPortError.notSupported }
            guard let embeddedReferenceProof else { throw ActionPortError.notSupported }
            do { try await embeddedReferenceProof(ref, invocation) }
            catch { throw safe(error) }
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: ref.backend)
            return ref
        }
        _ = try await provenSection(at: native, invocation: invocation)
        return ref
    }

private func requireSourceWork(for locator: TextLocator, invocation: ActionPortInvocation) async throws {
        let backend = ActionAppIdentityBridge.actionBackend(locator.backend)
        let works = try await catalogWorks(backend: backend, invocation: invocation)
        guard works.workKeys.contains(locator.workKey) else { throw ActionPortError.notFound }
        if backend != .otzaria {
            guard case .canonicalRef(let value) = locator.position,
                  value == locator.workKey || value.hasPrefix(locator.workKey + " ") else {
                throw ActionPortError.notFound
            }
        }
    }

private func provenSection(at native: TextLocator,
                               invocation: ActionPortInvocation) async throws -> LibraryTextSection {
        let backend = ActionAppIdentityBridge.actionBackend(native.backend)
        let section: LibraryTextSection
        do { section = try await coordinator.section(at: native) }
        catch LibraryBackendError.invalidLocator { throw ActionPortError.notFound }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard !section.segments.isEmpty,
              section.locator.backend == native.backend, section.locator.workKey == native.workKey,
              section.locator == native || section.segments.contains(where: { $0.locator == native }) else {
            throw ActionPortError.notFound
        }
        return section
    }

private func safe(_ error: any Error) -> any Error {
        if error is CancellationError { return CancellationError() }
        if let error = error as? ActionPortError { return error }
        if let error = error as? LibraryBackendError, error == .staleRequest { return ActionPortError.staleState }
        return ActionPortError.unavailable
    }

private func otzariaIdentity(for workKey: String, invocation: ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity {
        guard invocation.snapshot.backend == .otzaria, !workKey.isEmpty, workKey.count <= 512,
              let otzariaWorkLookup else { throw ActionPortError.notSupported }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
        let identity: ActionOtzariaWorkIdentity
        do { identity = try await otzariaWorkLookup(workKey, invocation) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
        guard identity.bookID > 0, identity.canonicalRoot.backend == .otzaria,
              identity.canonicalRoot.position == .legacyLine(0),
              !identity.canonicalRoot.workKey.isEmpty, identity.canonicalRoot.workKey.count <= 512 else {
            throw ActionPortError.invalidResponse
        }
        return identity
    }

private func canonicalOtzariaLocator(_ locator: TextLocator, invocation: ActionPortInvocation,
                                         identities: inout [String: ActionOtzariaWorkIdentity]) async throws -> TextLocator {
        guard locator.backend == .otzaria else { return locator }
        guard case .legacyLine(let line) = locator.position, line >= 0 else { throw ActionPortError.invalidResponse }
        let identity: ActionOtzariaWorkIdentity
        if let retained = identities[locator.workKey] {
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
            identity = retained
        } else {
            identity = try await otzariaIdentity(for: locator.workKey, invocation: invocation)
            identities[locator.workKey] = identity
        }
        return .init(backend: .otzaria, workKey: identity.canonicalRoot.workKey, position: .legacyLine(line))
    }

private func originalRelationshipLocator(_ locator: TextLocator, invocation: ActionPortInvocation,
                                             identities: inout [String: ActionOtzariaWorkIdentity]) async throws -> TextLocator {
        guard locator.backend == .otzaria else { return locator }
        guard case .legacyLine(let line) = locator.position, line >= 0 else { throw ActionPortError.invalidResponse }
        let identity = try await otzariaIdentity(for: locator.workKey, invocation: invocation)
        // Keep this invocation's source identity for repeated targets only. No
        // lookup result survives the original source/deadline checks or the call.
        identities[locator.workKey] = identity
        return .init(backend: .otzaria, workKey: "book:\(identity.bookID)", position: .legacyLine(line))
    }
}
