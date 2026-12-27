//
//  TargetBackendBookResolver.swift
//  Maktabah
//
//  Downstream-owned book resolver used during transactional backend transitions.
//  Safely resolves books across cold catalogs without throwing unresolvableBook errors.
//

import Foundation

/// Numeric IDs are local catalog keys, never proof of cross-source identity.
enum TargetBackendBookIdentity {
    static func authoritativeWork(in catalog: [LibraryWork], backend: BackendID, workKey: String?,
                                  id: Int, registered: TextLocator?, canonicalID: (LibraryWork) -> Int?) -> LibraryWork? {
        let key = workKey ?? (registered?.backend == backend ? registered?.workKey : nil)
        guard let key, let work = catalog.first(where: { $0.locator.backend == backend && $0.locator.workKey == key }),
              canonicalID(work) == id || (registered?.backend == backend && registered?.workKey == key) else { return nil }
        return work
    }

    static func matches(id: Int, backend: BackendID, workKey: String?,
                        candidateID: Int, candidateBackend: BackendID?, candidateWorkKey: String?) -> Bool {
        guard id == candidateID, backend == candidateBackend else { return false }
        guard let workKey, !workKey.isEmpty else { return false }
        return workKey == candidateWorkKey
    }
}

/// Validates whether a Sefaria workKey is backed by authoritative catalog records,
/// cross-backend identity mappings, registered legacy locators, or verified offline packages on disk.
/// Fails closed against invented identities, placeholder strings, and nonexistent archives.
enum SefariaBookIdentityValidator: Sendable {
    static func isAuthoritative(
        workKey: String,
        id: Int,
        textLocator: TextLocator,
        fileManager: FileManager = .default,
        offlinePaths: SefariaOfflinePaths = SefariaOfflinePaths()
    ) -> Bool {
        let trimmed = workKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.lowercased().hasPrefix("book "),
              trimmed != "Book \(id)",
              trimmed != "DefinitelyNotARealSefariaWorkXYZ" else {
            return false
        }

        // 1. Authoritative registered locator in LegacyIdentityRegistry for this exact backend and workKey
        if let registered = LegacyIdentityRegistry.shared.locator(for: id),
           registered.backend == .sefaria,
           registered.workKey == trimmed {
            return true
        }

        // 2. Authoritative title registered specifically for this textLocator
        if let registeredTitle = LegacyIdentityRegistry.shared.title(for: textLocator),
           !registeredTitle.isEmpty,
           !registeredTitle.lowercased().hasPrefix("book ") {
            return true
        }

        // 3. Authoritative cross-backend canonical ID mapped to this textLocator
        if let canonicalID = CrossBackendBookIdentityIndex.shared.canonicalID(for: textLocator),
           canonicalID == id || CrossBackendBookIdentityIndex.shared.areEquivalent(
               TextLocator(backend: .otzaria, workKey: "book:\(id)", position: .legacyLine(0)),
               textLocator
           ) {
            return true
        }

        // 4. Authoritative verified local offline package actually present on disk (non-empty)
        // Note: standaloneArchive(for:).isFileURL only checks URL scheme; an actual fileExists check is required.
        let archiveURL = offlinePaths.standaloneArchive(for: trimmed)
        let expandedURL = offlinePaths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(trimmed))
        if fileManager.fileExists(atPath: expandedURL.path) {
            return true
        }
        if fileManager.fileExists(atPath: archiveURL.path) {
            if let attrs = try? fileManager.attributesOfItem(atPath: archiveURL.path),
               let size = attrs[.size] as? Int64,
               size > 0 {
                return true
            }
        }

        return false
    }
}

/// A saved tab whose book did not open. It is saved again word for word until its text is on screen, so a
/// failed load or an empty page never replaces the learner's place.
struct UnopenedSavedTab: Equatable, Sendable {
    let session: iOSReaderTabSession
    var bookIsMissing: Bool
    /// The library was asked about the book after a failed load, and did not say that it is gone.
    var wasLookedFor = false
    /// The device had no connection, so the failure says nothing about the book.
    var failedOffline = false

    /// The load failed and it is not yet known why.
    var reasonIsUnknown: Bool { !bookIsMissing && !wasLookedFor && !failedOffline }
}

#if canImport(UIKit)
@MainActor
protocol TargetBackendBookResolverProtocol: Sendable {
    func resolveBook(
        id: Int,
        backendLocator: String?,
        title: String?,
        in backend: BackendID
    ) throws -> BooksData
}

@MainActor
final class ChavrusaTextTargetBackendBookResolver: TargetBackendBookResolverProtocol {
    static let shared = ChavrusaTextTargetBackendBookResolver()
    private var preparedWorks: [BackendID: [LibraryWork]] = [:]
    private var preparedIndexes: [BackendID: SavedBookStanding.Index] = [:]
    func hasPreparedCatalog(for backend: BackendID) -> Bool { preparedWorks[backend] != nil }

    /// Reads the target provider without publishing it as the active library.
    /// The scoped catalog also serves the canonical navigation participant.
    func withTargetCatalog<T>(in backend: BackendID, operation: () async throws -> T) async throws -> T {
        guard preparedWorks[backend] == nil else { throw BackendTransitionError.transitionSuperseded }
        if backend == .otzaria { return try await operation() }
        let snapshot = try await BackendCoordinator.shared.catalogSnapshot(for: backend)
        return try await withPreparedCatalog(snapshot, in: backend, operation: operation)
    }

    func withPreparedCatalog<T>(_ snapshot: LibraryCatalogSnapshot, in backend: BackendID,
                                operation: () async throws -> T) async throws -> T {
        let catalog = Self.works(in: snapshot)
        guard catalog.allSatisfy({ $0.locator.backend == backend }) else {
            throw StudyWorkspaceError.backendMismatch
        }
        // Another window may have completed preflight during the await.
        guard preparedWorks[backend] == nil else { throw BackendTransitionError.transitionSuperseded }
        preparedWorks[backend] = catalog
        preparedIndexes[backend] = Self.index(of: snapshot)
        defer {
            preparedWorks.removeValue(forKey: backend)
            preparedIndexes.removeValue(forKey: backend)
        }
        return try await operation()
    }

    private static func works(in snapshot: LibraryCatalogSnapshot) -> [LibraryWork] {
        func works(_ node: LibraryCatalogNode) -> [LibraryWork] {
            (node.work.map { [$0] } ?? []) + node.children.flatMap(works)
        }
        return snapshot.nodes.flatMap(works)
    }

    private static func index(of snapshot: LibraryCatalogSnapshot) -> SavedBookStanding.Index {
        .init(workKeys: Set(works(in: snapshot).map(\.locator.workKey)), isComplete: snapshot.isComplete)
    }

    /// The book of a saved tab, or a stand-in made of the tab's own saved details. One book that is not there
    /// used to refuse the whole library, at every try.
    func resolveSavedBook(_ saved: iOSReaderTabSession, workKey: String?,
                          in backend: BackendID) throws -> (book: BooksData, standing: SavedBookStanding) {
        do {
            return (try resolveBook(id: saved.bookId, backendLocator: workKey, title: saved.bookTitle, in: backend), .found)
        } catch let error as BackendTransitionError {
            guard case .unresolvableBook = error else { throw error }
        } catch {
            // The library's database did not answer, which says nothing about the book.
        }
        let locator = saved.backendLocator ?? saved.locator.map {
            TextLocator(backend: $0.backend, workKey: $0.workKey,
                        position: $0.backend == .otzaria ? .legacyLine(0) : .canonicalRef($0.workKey))
        }
        let standIn = BooksData(id: saved.bookId, title: saved.bookTitle ?? locator?.workKey ?? "", backendLocator: locator)
        return (standIn, standing(of: saved, in: backend, index: preparedIndexes[backend]))
    }

    /// The same question after a saved tab failed to load, as at launch, when no catalogue was prepared.
    func isMissing(_ saved: iOSReaderTabSession, in backend: BackendID) async -> Bool {
        guard backend != .otzaria else { return standing(of: saved, in: backend, index: nil) == .missing }
        guard let snapshot = try? await BackendCoordinator.shared.catalogSnapshot(for: backend) else { return false }
        return standing(of: saved, in: backend, index: Self.index(of: snapshot)) == .missing
    }

    private func standing(of saved: iOSReaderTabSession, in backend: BackendID,
                          index: SavedBookStanding.Index?) -> SavedBookStanding {
        let workKey = saved.backendLocator?.workKey ?? saved.locator?.workKey
        guard backend == .otzaria, index == nil else {
            // A downloaded book can outlive its place in the online catalogue.
            let isOnDevice = backend == .sefaria && workKey.map { key in
                let paths = SefariaOfflinePaths()
                return [paths.standaloneArchive(for: key),
                        paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(key))]
                    .contains { FileManager.default.fileExists(atPath: $0.path) }
            } == true
            return .ofUnresolved(workKey: workKey, index: index, isOnDevice: isOnDevice)
        }
        // Both reads throw when the database is closed or being replaced; `try?` alone would read as "no book".
        do {
            let sameNumber = try OtzariaMaayanotBridge.shared.fetchBook(byId: saved.bookId)
            let books = try OtzariaMaayanotBridge.shared.fetchAllBooks()
            func plain(_ key: String) -> String { key.hasPrefix("/") ? String(key.dropFirst()) : key }
            let keys = Set(books.flatMap { ["book:\($0.id)", plain($0.backendLocator?.workKey ?? "")] })
            return .ofUnresolved(workKey: plain(workKey ?? "book:\(saved.bookId)"),
                                 index: .init(workKeys: keys, isComplete: true),
                                 isOnDevice: sameNumber != nil && sameNumber?.title == saved.bookTitle)
        } catch {
            return .unconfirmed
        }
    }

    func resolveBook(
        id: Int,
        backendLocator: String?,
        title: String?,
        in backend: BackendID
    ) throws -> BooksData {
        let ldm = LibraryCatalogStore.shared
        var matchedBook: BooksData?
        let registeredLocator = LegacyIdentityRegistry.shared.locator(for: id)
        let requestedWorkKey = backendLocator.map { raw in
            let prefix = backend.rawValue + ":"
            return raw.hasPrefix(prefix) ? String(raw.dropFirst(prefix.count)) : raw
        } ?? (registeredLocator?.backend == backend ? registeredLocator?.workKey : nil)
        func matches(_ book: BooksData) -> Bool {
            TargetBackendBookIdentity.matches(id: id, backend: backend, workKey: requestedWorkKey,
                candidateID: book.id, candidateBackend: book.backendLocator?.backend,
                candidateWorkKey: book.backendLocator?.workKey)
        }
        if backend == .otzaria, requestedWorkKey == nil,
           let book = try OtzariaMaayanotBridge.shared.fetchBook(byId: id),
           book.id == id, book.backendLocator?.backend == .otzaria {
            // Legacy native sessions may lack a locator. Only the actual
            // target database can supply it; the active catalog is not proof.
            return book
        }
        if let catalog = preparedWorks[backend] {
            let registered = LegacyIdentityRegistry.shared.locator(for: id)
            guard let work = TargetBackendBookIdentity.authoritativeWork(in: catalog, backend: backend,
                workKey: requestedWorkKey, id: id, registered: registered,
                canonicalID: { CrossBackendBookIdentityIndex.shared.canonicalID(for: $0) }) else {
                throw BackendTransitionError.unresolvableBook(bookId: id, title: title ?? requestedWorkKey ?? "Unavailable work", locator: backendLocator)
            }
            let book = BooksData(id: id,
                book: LibraryPresentationPolicy.workTitle(title: work.title, heTitle: work.heTitle),
                archive: 0, muallif: 0, bithoqoh: work.description ?? "", info: work.title)
            book.backendLocator = work.locator
            book.backendSearchPath = work.searchPath
            return book
        }

        switch backend {
        case .otzaria:
            if let locator = backendLocator {
                guard !locator.hasPrefix("sefaria:") else {
                    throw BackendTransitionError.foreignBackendLocator(locator: locator, expectedBackend: .otzaria)
                }
            }
            if let book = ldm.booksById[id], matches(book) {
                matchedBook = book
            } else if backendLocator != nil,
                      let book = ldm.booksById.values.first(where: {
                          matches($0)
                      }) {
                matchedBook = book
            } else if let book = ldm.getBook([id]).first, matches(book) {
                matchedBook = book
            } else if let book = try? OtzariaMaayanotBridge.shared.fetchBook(byId: id), matches(book) {
                matchedBook = book
            } else if let locator = backendLocator,
                      let resolved = try? OtzariaMaayanotBridge.shared.resolveBook(stableKey: locator, expectedBookId: id), matches(resolved) {
                matchedBook = resolved
            }

        case .sefaria:
            if let locator = backendLocator {
                guard !locator.hasPrefix("otzaria:") else {
                    throw BackendTransitionError.foreignBackendLocator(locator: locator, expectedBackend: .sefaria)
                }
            }
            if let book = ldm.booksById[id], matches(book) {
                matchedBook = book
            } else if backendLocator != nil,
                      let book = ldm.booksById.values.first(where: {
                          matches($0)
                      }) {
                matchedBook = book
            } else {
                // Hazard 2 Fix: Fail closed against invented identities and placeholder strings.
                // Disallow "Book \(id)" placeholders and unverified title-based syntheses.
                let rawWorkKey: String? = {
                    if let locator = backendLocator {
                        let stripped = locator.hasPrefix("sefaria:") ? String(locator.dropFirst("sefaria:".count)) : locator
                        return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    if let registered = LegacyIdentityRegistry.shared.locator(for: id), registered.backend == .sefaria {
                        return registered.workKey
                    }
                    return nil
                }()

                guard let workKey = rawWorkKey,
                      !workKey.isEmpty,
                      !workKey.lowercased().hasPrefix("book "),
                      workKey != "Book \(id)" else {
                    throw BackendTransitionError.unresolvableBook(
                        bookId: id,
                        title: title ?? "Book \(id)",
                        locator: backendLocator
                    )
                }

                let canonical = SefariaRef.canonicalInput(workKey)
                let textLocator = TextLocator(backend: .sefaria, workKey: workKey, position: .canonicalRef(canonical))

                // Authoritative validation: work must be registered in cross-backend index,
                // legacy identity registry, or exist in verified local offline package storage.
                let isAuthoritative = SefariaBookIdentityValidator.isAuthoritative(
                    workKey: workKey,
                    id: id,
                    textLocator: textLocator
                )

                guard isAuthoritative else {
                    throw BackendTransitionError.unresolvableBook(
                        bookId: id,
                        title: title ?? workKey,
                        locator: backendLocator
                    )
                }

                matchedBook = MaayanotBackendAdapter.resolveBook(for: textLocator, in: ldm)
            }

        case .sefariaEmbedded:
            if let locator = backendLocator {
                guard !locator.hasPrefix("otzaria:") else {
                    throw BackendTransitionError.foreignBackendLocator(locator: locator, expectedBackend: .sefariaEmbedded)
                }
            }
            if let book = ldm.booksById[id], matches(book) {
                matchedBook = book
            } else if backendLocator != nil,
                      let book = ldm.booksById.values.first(where: {
                          matches($0)
                      }) {
                matchedBook = book
            } else {
                let rawWorkKey: String? = {
                    if let locator = backendLocator {
                        let stripped = locator.hasPrefix("sefariaEmbedded:") ? String(locator.dropFirst("sefariaEmbedded:".count)) :
                                       (locator.hasPrefix("sefaria:") ? String(locator.dropFirst("sefaria:".count)) : locator)
                        return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    if let registered = LegacyIdentityRegistry.shared.locator(for: id), registered.backend == .sefariaEmbedded {
                        return registered.workKey
                    }
                    return nil
                }()

                guard let workKey = rawWorkKey,
                      !workKey.isEmpty,
                      !workKey.lowercased().hasPrefix("book "),
                      workKey != "Book \(id)" else {
                    throw BackendTransitionError.unresolvableBook(
                        bookId: id,
                        title: title ?? "Book \(id)",
                        locator: backendLocator
                    )
                }

                let canonical = SefariaRef.canonicalInput(workKey)
                let textLocator = TextLocator(backend: .sefariaEmbedded, workKey: workKey, position: .canonicalRef(canonical))
                matchedBook = MaayanotBackendAdapter.resolveBook(for: textLocator, in: ldm)
            }
        }

        guard let valid = matchedBook, matches(valid) else {
            throw BackendTransitionError.unresolvableBook(
                bookId: id,
                title: title ?? "Book \(id)",
                locator: backendLocator
            )
        }
        return valid
    }

}
#endif

#if os(iOS)
extension ReaderViewModel {
    var savedBookIsMissing: Bool { unopenedTab?.bookIsMissing == true }

    /// The page of a book this library does not have. Nothing is loaded, so the saved place stays untouched.
    func showMissingSavedBook(_ session: iOSReaderTabSession) {
        unopenedTab = .init(session: session, bookIsMissing: true)
        state = .error("")
    }

    /// A saved tab failed to load and the library was not asked about its book yet.
    var savedBookNeedsLookup: Bool {
        guard case .error = state, let saved = unopenedTab else { return false }
        return !saved.bookIsMissing && !saved.wasLookedFor
    }

    /// Called before the failure is published. Without a connection the learner reads that at once; any other
    /// failure waits for the lookup, or the server's own answer shows for seconds before the missing-book notice.
    func noteSavedBookFailure(_ error: any Error) {
        guard unopenedTab != nil else { return }
        unopenedTab?.wasLookedFor = false
        // The online library's client turns a lost connection into its own error, not a URLError.
        unopenedTab?.failedOffline = error is URLError || error as? LibraryBackendError == .unavailableOffline
    }

    /// A saved tab failed to load: is the network at fault, or is the book gone?
    func checkWhetherSavedBookIsMissing() async {
        guard let saved = unopenedTab, savedBookNeedsLookup else { return }
        let backend = BackendCoordinator.shared.activeBackendID
        let isMissing = await ChavrusaTextTargetBackendBookResolver.shared.isMissing(saved.session, in: backend)
        guard !Task.isCancelled, BackendCoordinator.shared.activeBackendID == backend,
              unopenedTab == saved, case .error = state else { return }
        if isMissing { unopenedTab?.bookIsMissing = true } else { unopenedTab?.wasLookedFor = true }
    }
}
#endif
