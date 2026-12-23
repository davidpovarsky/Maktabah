import CryptoKit
import Foundation
import Dispatch
import SQLite3
import TorahInspectorCore
import UIKit
import XCTest
@testable import Maktabah

/// Input production inside the genuine application host. This observes the
/// original registered owners before separate OS-surface tests run. It never
/// calls an App Intent, the background facade, Spotlight or a replacement engine.
@MainActor
final class SystemIntegrationRuntimeInputTests: XCTestCase {
    private enum Failure: Error { case unavailable(String) }

    /// These tests read inputs that only Scripts/CI/runtime27_hosted_inputs.py
    /// provides (run ID, source revision, production Otzaria library). A plain
    /// test run has none of them and reports a skip; a present but malformed
    /// run ID still fails below.
    private static func skipOutsideHostedInputsRun(_ environment: [String: String]) throws {
        if environment["SYSTEM_SURFACE_INPUT_RUN_ID"] == nil {
            throw XCTSkip("Needs SYSTEM_SURFACE_INPUT_RUN_ID and the production Otzaria library from Scripts/CI/runtime27_hosted_inputs.py")
        }
    }

    func testExportOriginalBackendInputsForSystemSurfaces() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 1_800 // Includes a genuine missing production index download.
        let environment = ProcessInfo.processInfo.environment
        try Self.skipOutsideHostedInputsRun(environment)
        let runID = try XCTUnwrap(environment["SYSTEM_SURFACE_INPUT_RUN_ID"].flatMap(UUID.init(uuidString:)))
        let backend = try XCTUnwrap(environment["SYSTEM_SURFACE_INPUT_BACKEND"].flatMap(BackendID.init(rawValue:)))
        let revision = try XCTUnwrap(environment["SYSTEM_SURFACE_SOURCE_REVISION"])
        let phase = try XCTUnwrap(environment["SYSTEM_SURFACE_PHASE"])
        try require(["R2", "R3", "R4", "R5", "R6"].contains(phase), "Missing exact shipping phase")
        try require(revision.count == 40 && UIDevice.current.userInterfaceIdiom == .pad,
                    "Require the exact original source on the owned native iPad")
        try require(OtzariaDataProfileRegistry.activeIdentity.id == "production",
                    "Extensions and original host must use the actual production profile")
        try require(UUID(uuidString: UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace") ?? "") != nil,
                    "Original host must receive its isolated workspace before bootstrap")
        try require(!ProcessInfo.processInfo.arguments.contains("-smokeBypassBootstrap"), "No bootstrap bypass")
        try require(Locale.preferredLanguages.first?.hasPrefix("he") == true,
                    "Require actual Hebrew Foundation localization in the original process")
        let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true).appendingPathComponent("SystemSurfaceRuntimeInputs", isDirectory: true)
            .appendingPathComponent(runID.uuidString.lowercased(), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var result: [String: Any] = ["version": 2, "status": "FAIL", "backend": backend.rawValue,
            "runID": runID.uuidString.lowercased(), "sourceRevision": revision,
            "preferredLanguages": Locale.preferredLanguages, "locale": Locale.current.identifier,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "", "bundlePath": Bundle.main.bundlePath,
            "profile": OtzariaDataProfileRegistry.activeIdentity.id,
            "scope": "Original application owner input only; no native system surface has run"]
        do {
            let coordinator = BackendCoordinator.shared
            let deadline = ContinuousClock.now.advanced(by: .seconds(120))
            while !originalSceneReady() && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(50))
            }
            try require(originalSceneReady(), "Original normal bootstrap did not mount its actual scene")
            if backend == .otzaria { result["originalSearchPreparation"] = try await prepareOriginalOtzariaIndex() }
            if backend == .sefariaEmbedded {
                SefariaExpoLifecycleAdapter.shared.ensureHostStarted()
                try await SefariaJSRPCBridge.shared.waitForReady(timeoutSeconds: 60)
                try await SefariaRuntimeManager.shared.ensureReady()
                try await SefariaRuntimeManager.shared.ensureSearchReady()
            }
            try await coordinator.commitCheckedAsync(backend)
            if backend == .sefariaEmbedded { try await SefariaRuntimeManager.shared.ensureReady() }
            try require(coordinator.activeBackendID == backend && !coordinator.isTransitioning,
                        "Original backend transition did not finish")
            let generation = coordinator.generation
            let bridge = OtzariaMaktabahBridge.shared
            let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
            let databaseGeneration = bridge.generationSnapshot()
            let profile = OtzariaDataProfileRegistry.activeIdentity
            let databasePath = bridge.databasePath
            func requireOriginalSource() throws {
                try Task.checkCancellation()
                try require(coordinator.activeBackendID == backend && coordinator.generation == generation
                            && !coordinator.isTransitioning, "Original read-action provider changed")
                if backend == .otzaria {
                    try require(selection == OtzariaDatabaseAccessController.shared.selectionObservation()
                        && databaseGeneration == bridge.generationSnapshot()
                        && databasePath == bridge.databasePath
                        && selection.url?.path == databasePath
                        && profile.id == OtzariaDataProfileRegistry.activeIdentity.id
                        && profile.version == OtzariaDataProfileRegistry.activeIdentity.version,
                        "Original Otzaria identity owner changed during witness production")
                }
            }
            let before = try await embeddedResourceFence(backend)
            try requireOriginalSource()
            let roots = try await coordinator.catalog()
            try requireOriginalSource()
            let works = Self.uniqueWorks(roots)
            let originalBook: BooksData?
            if backend == .otzaria { originalBook = try OtzariaMaktabahBridge.shared.fetchBook(byId: 1) }
            else { originalBook = nil }
            let workKey = backend == .otzaria
                ? try XCTUnwrap(originalBook?.backendLocator?.workKey, "Require the original book's actual stable path identity")
                : "Genesis"
            let matches = works.filter { $0.locator.backend == backend && $0.locator.workKey == workKey }
            try require(matches.count == 1, "Original canonical fixture work is absent or ambiguous")
            let work = try XCTUnwrap(matches.first)
            let navigation = try await coordinator.navigationItems(for: work)
            let first = try LibraryReadingUnitPolicy.resolve(work.locator, navigationItems: navigation)
            let firstSection = try await coordinator.section(at: first)
            try requireOriginalSource()
            let segment = try Self.selectSource(firstSection.segments)
            let text = LibraryPresentationPolicy.text(source: segment.primaryText,
                translation: segment.translation, mode: .source)
            let projected = LibraryStudyTextRanges.DirectionalProjection(text).text
            let query = try Self.searchPhrase(text)
            var request = LibrarySearchRequest(query: query, offset: 0, limit: 25)
            request.options.searchMode = .phrase; request.options.matchMode = .exact
            request.options.wordDistance = 0
            let search = try await coordinator.search(request)
            try requireOriginalSource()
            let sourceHits = try search.hits.filter { hit in
                guard hit.locator.backend == segment.locator.backend,
                      hit.locator.position == segment.locator.position else { return false }
                if let originalBook {
                    // The original search may expose its numeric alias. Resolve
                    // both through the actual owner; retain both raw locators.
                    let fromSource = try OtzariaMaktabahBridge.shared.resolveBook(
                        stableKey: segment.locator.workKey, expectedBookId: 0)
                    let fromSearch = try OtzariaMaktabahBridge.shared.resolveBook(
                        stableKey: hit.locator.workKey, expectedBookId: 0)
                    return fromSource?.id == originalBook.id && fromSearch?.id == originalBook.id
                }
                return hit.locator == segment.locator
            }
            try require(!sourceHits.isEmpty,
                        "The original real global engine cannot find the selected independent source")
            let originalHit = try XCTUnwrap(sourceHits.first)
            try require(search.hits.filter { $0.id == originalHit.id }.count == 1,
                        "Original search identity is duplicated")
            let surfaceHitID: String
            if backend == .sefariaEmbedded {
                guard case .canonicalRef(let ref) = originalHit.locator.position else {
                    throw Failure.unavailable("Original embedded hit lacks its source reference")
                }
                // The published original Embedded ID contract is this tuple,
                // unlike LibrarySearchHit's delimiter form. Its inputs come
                // solely from the independent original provider observation.
                surfaceHitID = String(decoding: try JSONEncoder().encode([
                    backend.rawValue, originalHit.locator.workKey, ref,
                    originalHit.versionTitle ?? "", originalHit.language ?? ""]), as: UTF8.self)
            } else { surfaceHitID = originalHit.id }
            let publicWorkKey = originalBook.map { "book:\($0.id)" } ?? work.locator.workKey
            var source: [String: Any] = ["backend": backend.rawValue, "workKey": publicWorkKey,
                "title": LibraryPresentationPolicy.workTitle(title: work.title, heTitle: work.heTitle),
                "reference": segment.heRef ?? firstSection.displayRef,
                "locator": segment.locator.persistenceKey, "searchQuery": query,
                "searchHitIdentifier": surfaceHitID, "text": text,
                "sourceSHA256": digest(Data(text.utf8)), "projectedText": projected,
                "projectedSHA256": digest(Data(projected.utf8)),
                "rawSourceSHA256": digest(Data(segment.primaryText.utf8))]
            if backend == .otzaria, case .legacyLine(let line) = segment.locator.position {
                source["bookID"] = try XCTUnwrap(originalBook).id; source["lineIndex"] = line
            }
            result["source"] = source
            result["originalWork"] = try object(work)
            result["originalSegment"] = try object(segment)
            result["originalFirstSection"] = try object(firstSection)
            result["originalNavigation"] = try object(navigation)
            result["originalSearchRequest"] = try object(request)
            result["originalSearchPage"] = try object(search)
            result["originalSearchSourceLocators"] = sourceHits.map { $0.locator.persistenceKey }
            result["originalSearchSourceHitIdentifiers"] = sourceHits.map(\.id)
            result["catalogSHA256"] = digest(try JSONEncoder().encode(roots))
            result["catalogWorkCount"] = works.count
            result["readActions"] = try await readActionInputs(roots: roots, work: work, segment: segment,
                bookID: originalBook?.id, backend: backend, coordinator: coordinator, generation: generation,
                catalogSHA256: try XCTUnwrap(result["catalogSHA256"] as? String),
                requireOriginalSource: requireOriginalSource)
            result["generation"] = generation
            // Only original catalog/planner identities are used. No CSSearchableItem
            // or Spotlight projection is consulted to manufacture expected output.
            if phase == "R4" || phase == "R5" || phase == "R6" {
                result["spotlight"] = try await categoryAndBookInput(roots: roots, work: work,
                    first: first, firstSection: firstSection, backend: backend)
            }
            if let before {
                let observed = try await embeddedResourceFence(backend)
                let after = try XCTUnwrap(observed)
                try require(before["sessionEpoch"] as? UInt64 == after["sessionEpoch"] as? UInt64,
                            "Original embedded resource epoch changed during input production")
                result["embeddedResourceBefore"] = before; result["embeddedResourceAfter"] = after
            }
            try require(coordinator.activeBackendID == backend && coordinator.generation == generation
                        && !coordinator.isTransitioning, "Original source changed while exporting inputs")
            let group = try XCTUnwrap(FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: "group.com.davidpovarsky.chavrusatext"))
            result["sharedUserDataRoot"] = group.appendingPathComponent("SystemUserData/v1").path
            try requireOriginalSource()
            result["status"] = "ORIGINAL_OWNER_INPUT_EXPORTED"
            try retain(result, directory: directory)
        } catch {
            result["error"] = String(describing: error)
            try retain(result, directory: directory)
            throw error
        }
    }

    /// These focused methods execute the actual App bridge and original Core
    /// against the already selected production pair. They create no corpus,
    /// installer, alternate reader or index, and never change source files.
    func testCoreAdmittedOriginalBridgeReadAndPublicationFence() async throws {
        let input = try await managedBridgeInput()
        let bridge = OtzariaMaktabahBridge.shared
        let legacy = ManagedBridgeBorrow()
        try bridge.withDatabase { legacy.observed = $0 }
        let generation = bridge.generationSnapshot()
        let observed = ManagedBridgeBorrow()
        let result = try await bridge.withManagedCorpusRead(access: input.access,
            expected: input.snapshot, selection: input.selection, generation: generation) { _, _ in
                let count = try bridge.withDatabase { database in
                    XCTAssertNil(legacy.observed, "The legacy URL-only handle was not closed before Core read")
                    XCTAssertEqual(sqlite3_db_readonly(database.dbPointer, "main"), 1)
                    observed.observed = database
                    return try XCTUnwrap(database.fetch(query: "SELECT COUNT(*) FROM book") {
                        $0.int(at: 0)
                    }.first)
                }
                XCTAssertGreaterThan(count, 0)
                do {
                    _ = try bridge.withManagedCorpusTransition(expected: input.selection) { _ in
                        XCTFail("Publication entered while the original Core read was reserved")
                    }
                    XCTFail("The publication reservation was not refused")
                } catch { XCTAssertTrue(error is CancellationError) }
                do {
                    try bridge.withClosedCorpusRecovery {
                        XCTFail("Recovery entered while the original Core read was reserved")
                    }
                    XCTFail("The recovery reservation was not refused")
                } catch { XCTAssertTrue(error is CancellationError) }
                return count
            }
        XCTAssertGreaterThan(result.value, 0)
        XCTAssertNil(observed.observed, "An admitted SQLite handle escaped the original Core callback")
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    func testCoreAdmittedOriginalBridgeErrorDrainsBorrowedHandle() async throws {
        try await checkManagedBridgeBorrowDrain(cancel: false)
    }

    func testCoreAdmittedOriginalBridgeCancellationDrainsBorrowedHandle() async throws {
        try await checkManagedBridgeBorrowDrain(cancel: true)
    }

    func testCoreAdmittedOriginalBridgeResetDrainsBorrowedHandle() async throws {
        try await checkManagedBridgeBorrowDrain(cancel: false, resetDuringDrain: true)
    }

    func testCoreAdmittedOriginalBridgeDrainsEarlierLegacyBorrow() async throws {
        let input = try await managedBridgeInput()
        let bridge = OtzariaMaktabahBridge.shared
        let borrow = ManagedBridgeBorrow()
        borrow.retained = try bridge.withDatabase { $0 }
        borrow.observed = borrow.retained
        // Exercise a borrower retired by an EARLIER reset, not only the
        // currently cached connection at reservation time.
        bridge.resetConnection()
        _ = try bridge.openIfNeeded()
        let generation = bridge.generationSnapshot()
        let enteredEarly = expectation(description: "Core callback entered before legacy handle closed")
        enteredEarly.isInverted = true
        let pending = Task { @MainActor () -> Result<Int, Error> in
            do {
                let result = try await bridge.withManagedCorpusRead(access: input.access,
                    expected: input.snapshot, selection: input.selection, generation: generation) { _, _ in
                        if borrow.mustRemainPending { enteredEarly.fulfill() }
                        XCTAssertNil(borrow.observed)
                        return try bridge.withDatabase { database in
                            try XCTUnwrap(database.fetch(query: "SELECT COUNT(*) FROM book") { $0.int(at: 0) }.first)
                        }
                    }
                return .success(result.value)
            } catch { return .failure(error) }
        }
        defer { borrow.retained = nil; pending.cancel() }
        try await waitForBridgeRetirement(of: generation)
        await fulfillment(of: [enteredEarly], timeout: 0.1)
        XCTAssertNotNil(borrow.observed)
        // No Core SH is acquired until the previous connection really closes.
        XCTAssertEqual(try ITorahStorageLock.tryWithLock(
            name: "database-mutation-\(input.snapshot.paths.profileID)") { true }, true)
        borrow.mustRemainPending = false
        borrow.retained = nil
        switch await pending.value {
        case .success(let count): XCTAssertGreaterThan(count, 0)
        case .failure(let error): XCTFail("Original admitted read failed: \(error)")
        }
        XCTAssertNil(borrow.observed)
        try await bridge.waitForManagedCorpusRead()
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    func testCoreAdmittedOriginalBridgeCoreFailureReleasesReservation() async throws {
        let input = try await managedBridgeInput()
        let bridge = OtzariaMaktabahBridge.shared
        let missingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("otzaria-core-missing-\(UUID().uuidString)", isDirectory: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: missingRoot.path))
        let paths = try TorahCorpusPaths(rootURL: missingRoot,
            profileID: input.snapshot.paths.profileID, profileVersion: input.snapshot.paths.profileVersion)
        // The same original Core factory and file-lease implementation fail
        // before callback admission. No fake lease or corpus is supplied.
        let unavailable = MaktabahTorahCorpusAccess.access(paths: paths)
        do {
            _ = try await bridge.withManagedCorpusRead(access: unavailable,
                expected: input.snapshot, selection: input.selection,
                generation: bridge.generationSnapshot()) { _, _ in
                    XCTFail("A missing original Core source reached the database callback")
                    return 0
                }
            XCTFail("The original Core file-lease failure did not propagate")
        } catch {
            XCTAssertEqual(error as? TorahCorpusAccessError, .appGroupUnavailable)
        }
        try await bridge.waitForManagedCorpusRead()
        XCTAssertTrue(try bridge.restoreDatabaseIfPossible())
        XCTAssertFalse(FileManager.default.fileExists(atPath: missingRoot.path))
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    func testCoreAdmittedOriginalEarlyRejectionRetiresBeforeLeaseRelease() async throws {
        let input = try await managedBridgeInput()
        let bridge = OtzariaMaktabahBridge.shared
        let borrow = ManagedBridgeBorrow()
        borrow.retained = try bridge.withDatabase { $0 }
        borrow.observed = borrow.retained
        let generation = bridge.generationSnapshot()
        let retirement = ManagedBridgeRetirementProbe()
        let body = ManagedBridgeRetirementProbe()
        let pending = Task { @MainActor () -> Result<Int, Error> in
            do {
                let result = try await bridge.withManagedCorpusRead(access: input.access,
                    expected: input.snapshot, selection: input.selection, generation: generation,
                    retirePreparedResources: {
                        // This hook can run only after ORIGINAL Core admits
                        // its actual callback. The consumer body below must
                        // not have run, and the original EX must still fail.
                        XCTAssertEqual(body.calls, 0)
                        do {
                            XCTAssertNil(try ITorahStorageLock.tryWithLock(
                                name: "database-mutation-\(input.snapshot.paths.profileID)") { true })
                        } catch { XCTFail("Original EX probe failed: \(error)") }
                        retirement.mark()
                    }) { _, _ in
                        body.mark()
                        XCTFail("A reset reservation reached the consumer body")
                        return 0
                    }
                return .success(result.value)
            } catch { return .failure(error) }
        }
        defer { borrow.retained = nil; pending.cancel() }
        // The genuine earlier loan holds the normal reservation before SH.
        // Reset only the original process-local bridge while it is waiting;
        // no file, manifest, selection or Core snapshot is fabricated/changed.
        try await waitForBridgeRetirement(of: generation)
        XCTAssertNotNil(borrow.observed)
        XCTAssertEqual(retirement.calls, 0)
        XCTAssertEqual(body.calls, 0)
        XCTAssertEqual(try ITorahStorageLock.tryWithLock(
            name: "database-mutation-\(input.snapshot.paths.profileID)") { true }, true)
        bridge.resetConnection()
        borrow.retained = nil
        switch await pending.value {
        case .success: XCTFail("The stale reserved generation was accepted")
        case .failure(let error): XCTAssertTrue(error is CancellationError)
        }
        XCTAssertNil(borrow.observed)
        XCTAssertEqual(body.calls, 0)
        XCTAssertEqual(retirement.calls, 1, "Core callback retirement was skipped or repeated")
        try await bridge.waitForManagedCorpusRead()
        XCTAssertEqual(try ITorahStorageLock.tryWithLock(
            name: "database-mutation-\(input.snapshot.paths.profileID)") { true }, true)
        let after = try await input.access.withSnapshot { $0 }
        XCTAssertEqual(after.paths, input.snapshot.paths)
        XCTAssertEqual(after.generation, input.snapshot.generation)
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    func testCoreScopedOriginalZayitProviderBetweenVisiblePages() async throws {
        continueAfterFailure = false
        let input = try await managedBridgeInput()
        let sceneDeadline = ContinuousClock.now.advanced(by: .seconds(120))
        while !originalSceneReady() && ContinuousClock.now < sceneDeadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        func currentMountedOwner() throws -> iOSNavigationManager {
            let contexts = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows).compactMap { MaktabahSystemMenuRegistry.context(in: $0) }
                .filter { $0.source()?.owner() != nil }
            try require(contexts.count == 1, "Require exactly one real mounted original search scene")
            let context = try XCTUnwrap(contexts.first)
            let source = try XCTUnwrap(context.source())
            return try XCTUnwrap(source.owner())
        }
        let manager = try currentMountedOwner()
        try require(BackendCoordinator.shared.activeBackendID == .otzaria,
                    "Require the original selected Otzaria backend")
        let search = manager.unifiedSearchSession
        let zayit = search.zayitSession
        let model = zayit.model
        let query = ProcessInfo.processInfo.environment["SYSTEM_SURFACE_ZAYIT_QUERY"] ?? "ישראל"
        try require(!query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "Require a genuine production query with more than one page")
        search.scope = .zayit
        search.selectedBookIds = []
        search.query = query
        model.matchMode = .exact
        search.runSearch()
        defer { search.cancelSearch() }
        try await waitForOriginalZayitVisiblePage(search, moreThan: 0)
        XCTAssertTrue(try currentMountedOwner() === manager)
        try require(search.hasMore && model.hasMore,
                    "The actual production query must expose a genuine next page")
        let firstVisible = search.results.map(\.id)
        let firstOriginal = model.hits.map(\.id)
        let originalQuery = model.query
        let filterEncoder = JSONEncoder()
        filterEncoder.outputFormatting = [.sortedKeys]
        let originalFilters = try filterEncoder.encode(model.filters)
        let originalTotal = model.totalHits
        let submission = search.submissionRevision
        let pagination = search.paginationRevision

        // Use the SAME controller backing the actual visible first page.
        // This is its original provider-facing method under a real Core
        // callback, not a replacement registry/engine or a supplied response.
        try await zayit.prepareTorahProvider(databaseURL: input.snapshot.paths.databaseURL,
                                           expected: input.snapshot)
        XCTAssertTrue(try currentMountedOwner() === manager)
        let providerPage = try await input.access.withSnapshot { snapshot in
            guard snapshot.paths == input.snapshot.paths,
                  snapshot.generation == input.snapshot.generation else { throw CancellationError() }
            let page = try await zayit.searchTorahProvider(query: query, offset: 0, limit: 3,
                                                          snapshot: snapshot)
            XCTAssertFalse(page.hits.isEmpty)
            XCTAssertNil(try ITorahStorageLock.tryWithLock(
                name: "database-mutation-\(snapshot.paths.profileID)") { true })
            return page
        }
        XCTAssertFalse(providerPage.hits.isEmpty)
        XCTAssertTrue(try currentMountedOwner() === manager)
        XCTAssertTrue(manager.unifiedSearchSession === search && search.zayitSession === zayit)
        XCTAssertEqual(search.results.map(\.id), firstVisible)
        XCTAssertEqual(model.hits.map(\.id), firstOriginal)
        XCTAssertEqual(model.query, originalQuery)
        XCTAssertEqual(try filterEncoder.encode(model.filters), originalFilters)
        XCTAssertEqual(model.totalHits, originalTotal)
        XCTAssertEqual(search.query, query)
        XCTAssertEqual(search.submissionRevision, submission)
        XCTAssertEqual(search.paginationRevision, pagination)
        XCTAssertTrue(model.configured && model.hasMore && search.hasMore)

        // The ordinary visible continuation must still use its original
        // cursor and mapper after the provider has closed the same engine.
        search.loadNextPage()
        try await waitForOriginalZayitVisiblePage(search, moreThan: firstVisible.count)
        XCTAssertEqual(search.paginationRevision, pagination + 1)
        XCTAssertEqual(search.submissionRevision, submission)
        XCTAssertEqual(Array(search.results.prefix(firstVisible.count)).map(\.id), firstVisible)
        XCTAssertEqual(Array(model.hits.prefix(firstOriginal.count)).map(\.id), firstOriginal)
        XCTAssertGreaterThan(model.hits.count, firstOriginal.count)
        XCTAssertNil(search.errorMessage)
        XCTAssertNil(model.errorMessage)
        XCTAssertTrue(try currentMountedOwner() === manager)
        XCTAssertTrue(manager.unifiedSearchSession === search && search.zayitSession === zayit)
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    private func waitForOriginalZayitVisiblePage(_ search: UnifiedSearchSessionController,
                                               moreThan count: Int) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(120))
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            if let message = search.errorMessage, !message.isEmpty { throw Failure.unavailable(message) }
            if let message = search.zayitSession.model.errorMessage, !message.isEmpty {
                throw Failure.unavailable(message)
            }
            if !search.isSearching && !search.isLoadingMore,
               !search.zayitSession.model.isLoading && !search.zayitSession.model.isLoadingMore,
               search.results.count > count { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw Failure.unavailable("The original visible Zayit page did not complete")
    }

    func testCoreAdmittedOriginalPreparedGlobalSearchRetiresEngine() async throws {
        let input = try await managedBridgeInput()
        let coordinator = BackendCoordinator.shared
        let sceneDeadline = ContinuousClock.now.advanced(by: .seconds(120))
        while !originalSceneReady() && ContinuousClock.now < sceneDeadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        try require(originalSceneReady() && coordinator.activeBackendID == .otzaria
                    && !coordinator.isTransitioning, "Require the normal original Otzaria scene")
        let bridge = OtzariaMaktabahBridge.shared
        let repository = OtzariaTantivySearchRepository.shared
        let path = input.snapshot.paths.databaseURL.path
        let observation = repository.resourceObservation(databasePath: path)
        let fingerprint = try XCTUnwrap(observation.fingerprint, "Require the real installed original Tantivy index")
        let deadline = DispatchTime.now().uptimeNanoseconds + 30_000_000_000
        let page = try await repository.withPreparedExistingPageSearch(
            databasePath: path, expectedRevision: observation.revision,
            expectedFingerprint: fingerprint, deadlineUptimeNanoseconds: deadline
        ) { execution in
            try await bridge.withManagedCorpusRead(access: input.access,
                expected: input.snapshot, selection: input.selection,
                generation: bridge.generationSnapshot(),
                retirePreparedResources: { execution.close() }) { _, _ in
                    let roots = try await coordinator.catalog()
                    let book = try XCTUnwrap(bridge.fetchBook(byId: 1))
                    let workKey = try XCTUnwrap(book.backendLocator?.workKey)
                    let matches = Self.uniqueWorks(roots).filter {
                        $0.locator.backend == .otzaria && $0.locator.workKey == workKey
                    }
                    try Self.requireCondition(matches.count == 1, "Original canonical source is absent or ambiguous")
                    let work = try XCTUnwrap(matches.first)
                    let navigation = try await coordinator.navigationItems(for: work)
                    let first = try LibraryReadingUnitPolicy.resolve(work.locator, navigationItems: navigation)
                    let section = try await coordinator.section(at: first)
                    let segment = try Self.selectSource(section.segments)
                    let text = LibraryPresentationPolicy.text(source: segment.primaryText,
                        translation: segment.translation, mode: .source)
                    let query = try Self.searchPhrase(text)
                    var request = LibrarySearchRequest(query: query, offset: 0, limit: 25)
                    request.options.searchMode = .phrase; request.options.matchMode = .exact
                    request.options.wordDistance = 0
                    let page = try await coordinator.searchPreparedOtzaria(request, pageSearch: { databasePath, query in
                        guard databasePath.utf8.elementsEqual(path.utf8) else { throw CancellationError() }
                        return try await execution.search(query)
                    })
                    XCTAssertFalse(page.hits.isEmpty, "The original canonical source query returned no hits")
                    XCTAssertTrue(page.hits.allSatisfy { $0.locator.backend == .otzaria })
                    execution.close()
                    XCTAssertNil(repository.observedOpenIndexDocumentCount(databasePath: path),
                                 "The same prepared native engine was not physically retired")
                    let after = repository.resourceObservation(databasePath: path)
                    XCTAssertEqual(after.revision, observation.revision)
                    XCTAssertEqual(after.fingerprint, fingerprint)
                    XCTAssertNil(try ITorahStorageLock.tryWithLock(
                        name: "database-mutation-\(input.snapshot.paths.profileID)") { true })
                    return page
                }.value
        }
        XCTAssertFalse(page.hits.isEmpty)
        XCTAssertNil(repository.observedOpenIndexDocumentCount(databasePath: path))
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    private struct ManagedBridgeInput: Sendable {
        let access: TorahCorpusAccess
        let snapshot: TorahCorpusSnapshot
        let selection: OtzariaDatabaseAccessController.SelectionObservation
    }

    private final class ManagedBridgeRetirementProbe: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func mark() { lock.withLock { count += 1 } }
        var calls: Int { lock.withLock { count } }
    }

    @MainActor
    private final class ManagedBridgeBorrow {
        var retained: SQLiteDatabase?
        weak var observed: SQLiteDatabase?
        var mustRemainPending = true
    }

    private func managedBridgeInput() async throws -> ManagedBridgeInput {
        executionTimeAllowance = 1_800
        let environment = ProcessInfo.processInfo.environment
        try Self.skipOutsideHostedInputsRun(environment)
        _ = try XCTUnwrap(environment["SYSTEM_SURFACE_INPUT_RUN_ID"].flatMap(UUID.init(uuidString:)))
        let revision = try XCTUnwrap(environment["SYSTEM_SURFACE_SOURCE_REVISION"])
        try require(revision.count == 40, "Require the exact built application revision")
        let profile = OtzariaDataProfileRegistry.activeIdentity
        try require(profile.id == "production", "Require the original selected production pair")
        let bridge = OtzariaMaktabahBridge.shared
        try await bridge.waitForManagedCorpusRead()
        try require(try bridge.restoreDatabaseIfPossible(), "Original managed source is not available")
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        try require(selection.source == .managedInternal, "External selection is not corpus authority")
        let paths = try TorahCorpusPaths.resolveAppGroup(profileID: profile.id, profileVersion: profile.version)
        try require(selection.url?.resolvingSymlinksInPath().standardizedFileURL == paths.databaseURL,
                    "The selected source is not the canonical installed App Group corpus")
        // Reuse the App's original Core factory and verification cache. This
        // snapshot is only an expected description; the tested method acquires
        // another genuine live Core callback for its actual SQLite work.
        let access = MaktabahTorahCorpusAccess.access(paths: paths)
        let snapshot = try await access.withSnapshot { $0 }
        try require(OtzariaDatabaseAccessController.shared.selectionObservation() == selection,
                    "Selection changed before the admitted bridge test")
        return .init(access: access, snapshot: snapshot, selection: selection)
    }

    private func waitForBridgeRetirement(of generation: UInt64) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(30))
        while ContinuousClock.now < deadline {
            if let current = OtzariaMaktabahBridge.shared.tryGenerationSnapshot(), current != generation { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw Failure.unavailable("The original bridge did not reserve and retire its legacy connection")
    }

    private func checkManagedBridgeBorrowDrain(cancel: Bool, resetDuringDrain: Bool = false) async throws {
        let input = try await managedBridgeInput()
        let bridge = OtzariaMaktabahBridge.shared
        let generation = bridge.generationSnapshot()
        let borrow = ManagedBridgeBorrow()
        let retirement = ManagedBridgeRetirementProbe()
        let entered = expectation(description: "Actual original SQLite handle borrowed")
        let returnedEarly = expectation(description: "Core returned before the borrowed handle closed")
        returnedEarly.isInverted = true
        let pending = Task { @MainActor () -> Result<Int, Error> in
            let outcome: Result<Int, Error>
            do {
                let result = try await bridge.withManagedCorpusRead(access: input.access,
                    expected: input.snapshot, selection: input.selection, generation: generation,
                    retirePreparedResources: {
                        // The release hook itself must still be within the
                        // actual original Core lease, even on error/cancel/reset.
                        do {
                            XCTAssertNil(try ITorahStorageLock.tryWithLock(
                                name: "database-mutation-\(input.snapshot.paths.profileID)") { true })
                        } catch { XCTFail("Original EX probe failed: \(error)") }
                        retirement.mark()
                    }) { _, _ in
                        let count = try bridge.withDatabase { database in
                            borrow.retained = database
                            borrow.observed = database
                            return try XCTUnwrap(database.fetch(query: "SELECT COUNT(*) FROM book") {
                                $0.int(at: 0)
                            }.first)
                        }
                        entered.fulfill()
                        if !cancel && !resetDuringDrain {
                            throw Failure.unavailable("Owned callback failure for drain acceptance")
                        }
                        return count
                    }
                outcome = .success(result.value)
            } catch { outcome = .failure(error) }
            if borrow.mustRemainPending { returnedEarly.fulfill() }
            return outcome
        }
        defer {
            borrow.retained = nil
            pending.cancel()
        }
        await fulfillment(of: [entered], timeout: 30)
        if cancel { pending.cancel() }
        if resetDuringDrain { bridge.resetConnection() }
        // The callback has returned/thrown and the original handle is still
        // deliberately borrowed. Cancellation must not skip the actual close.
        await fulfillment(of: [returnedEarly], timeout: 0.1)
        XCTAssertNotNil(borrow.observed)
        // Use the ORIGINAL writer lock to prove that Core still owns SH
        // while the admitted SQLite handle remains borrowed, including reset.
        XCTAssertNil(try ITorahStorageLock.tryWithLock(
            name: "database-mutation-\(input.snapshot.paths.profileID)") { true })
        borrow.mustRemainPending = false
        borrow.retained = nil
        let outcome = await pending.value
        XCTAssertNil(borrow.observed)
        XCTAssertEqual(retirement.calls, 1, "The first Core callback did not retire exactly once")
        switch outcome {
        case .success: XCTFail("A cancelled/failed callback delivered a successful source value")
        case .failure(let error):
            if cancel || resetDuringDrain { XCTAssertTrue(error is CancellationError) }
            else { XCTAssertTrue(error is Failure) }
        }
        try await bridge.waitForManagedCorpusRead()
        XCTAssertEqual(try ITorahStorageLock.tryWithLock(
            name: "database-mutation-\(input.snapshot.paths.profileID)") { true }, true)
        XCTAssertEqual(input.selection, OtzariaDatabaseAccessController.shared.selectionObservation())
    }

    private func originalSceneReady() -> Bool {
        let contexts = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).compactMap { MaktabahSystemMenuRegistry.context(in: $0) }
            .filter { $0.source() != nil }
        return contexts.count == 1 && !BackendCoordinator.shared.isTransitioning
    }

    private func prepareOriginalOtzariaIndex() async throws -> [String: Any] {
        try require(try OtzariaMaktabahBridge.shared.restoreDatabaseIfPossible(), "Original managed database did not restore")
        try require(OtzariaDatabaseAccessController.shared.source == .managedInternal,
                    "Only the original production managed installation is admitted")
        let database = try XCTUnwrap(OtzariaMaktabahBridge.shared.databasePath)
        let changed = try await OtzariaMagicDictionaryManager.shared.refreshIfNeeded(force: false)
        let lexical = try XCTUnwrap(OtzariaMagicDictionaryManager.shared.validatedDatabaseURL)
        if changed { OtzariaTantivySearchRepository.shared.invalidate(databasePath: database) }
        let manager = OtzariaSearchIndexManager.shared
        let count: UInt64
        let action: String
        do { count = try manager.validateCurrentIndex(databasePath: database); action = "REUSED_ORIGINAL_VALIDATED_INDEX" }
        catch {
            // This original service alone chooses/verifies compatible artifacts,
            // checks capacity and publishes the index. No copied corpus/index.
            _ = try await OtzariaSearchArtifactService.shared.checkAvailability(databasePath: database)
            _ = try await OtzariaSearchArtifactService.shared.install(databasePath: database) { _ in }
            count = try manager.validateCurrentIndex(databasePath: database)
            action = "INSTALLED_THROUGH_ORIGINAL_ARTIFACT_SERVICE"
        }
        let profile = OtzariaDataProfileRegistry.activeIdentity
        func sourceManifest() throws -> OtzariaSearchArtifactManifest {
            try ITorahStorageLock.withLock(name: "migration-\(profile.id)") {
                try ITorahStorageLock.withLock(name: "database-mutation-\(profile.id)") {
                    try ITorahStorageLock.withLock(name: "otzaria-search-mutation-\(profile.id)") {
                        try require(OtzariaDataProfileRegistry.activeIdentity.id == profile.id
                            && OtzariaDataProfileRegistry.activeIdentity.version == profile.version,
                            "Original search profile changed")
                        return try XCTUnwrap(manager.validateCurrentIndexSource(databasePath: database))
                    }
                }
            }
        }
        let manifest = try sourceManifest()
        // Managed recovery/fresh engine opening happens OUTSIDE the captured
        // original read locks. Never recursively acquire the mutation locks.
        let revalidatedCount = try manager.validateCurrentIndex(databasePath: database)
        let revalidatedManifest = try sourceManifest()
        try require(count > 0 && count == manifest.lexicalArtifact.documentCount,
                    "Actual production engine count must match its actual source manifest")
        try require(count == revalidatedCount && manifest == revalidatedManifest,
                    "Original index changed while its provenance was captured")
        return ["action": action, "databasePath": database, "lexicalPath": lexical.path,
                "documentCount": count, "manifest": try object(manifest)]
    }

    /// Independent original-owner witnesses for the four additional read actions.
    /// No Action facade, AppIntent result or rendered UI supplies an expectation.
    @MainActor
    private func readActionInputs(roots: [LibraryCatalogNode], work: LibraryWork,
                                  segment: LibraryTextSegment, bookID: Int?,
                                  backend: BackendID, coordinator: BackendCoordinator,
                                  generation: UInt64, catalogSHA256: String,
                                  requireOriginalSource: () throws -> Void) async throws -> [String: Any] {
        let bridge = OtzariaMaktabahBridge.shared
        var identityProofs: [[String: Any]] = []
        var publicRootsBySuppliedKey: [String: TextLocator] = [:]
        var canonicalRootsByPublicKey: [String: TextLocator] = [:]
        func sourceOwnedLocator(_ locator: TextLocator) throws -> TextLocator {
            try requireOriginalSource()
            try require(locator.backend == backend, "Original identity has a foreign backend")
            guard locator.backend == .otzaria else { return locator }
            try require(!locator.workKey.isEmpty && locator.workKey.utf8.count <= 2_048,
                        "Original supplied private key is missing or oversized")
            guard case .legacyLine(let line) = locator.position, line >= 0 else {
                throw Failure.unavailable("Original Otzaria identity has an invalid position")
            }
            if let root = publicRootsBySuppliedKey[locator.workKey] {
                return .init(backend: .otzaria, workKey: root.workKey, position: .legacyLine(line))
            }
            guard let original = try bridge.resolveBook(stableKey: locator.workKey, expectedBookId: 0),
                  original.id > 0,
                  let root = original.backendLocator, root.backend == .otzaria,
                  root.position == .legacyLine(0), !root.workKey.isEmpty, root.workKey.utf8.count <= 2_048,
                  let roundTrip = try bridge.resolveBook(stableKey: root.workKey, expectedBookId: 0),
                  roundTrip.id == original.id, roundTrip.backendLocator == root else {
                throw Failure.unavailable("Original reference/catalog alias has no independent owner proof")
            }
            let publicRoot = TextLocator(backend: .otzaria, workKey: "book:\(original.id)", position: .legacyLine(0))
            guard !locator.workKey.hasPrefix("book:") || locator.workKey == publicRoot.workKey,
                  let numericRoundTrip = try bridge.resolveBook(stableKey: publicRoot.workKey, expectedBookId: 0),
                  numericRoundTrip.id == original.id, numericRoundTrip.backendLocator == root else {
                throw Failure.unavailable("Original numeric public identity has no independent owner round trip")
            }
            try requireOriginalSource()
            try require(canonicalRootsByPublicKey[publicRoot.workKey].map { $0 == root } ?? true,
                        "Conflicting original private roots for one public book")
            try require(canonicalRootsByPublicKey.allSatisfy { $0.value != root || $0.key == publicRoot.workKey },
                        "One original private root cannot identify different public books")
            // Two actual catalog-window keys, the selected numeric source, and
            // at most three original numeric related targets. TOC keys remain
            // the selected catalog key; Otzaria root reads never invent a
            // navigation alias. Every repeated supplied key reuses one proof.
            try require(identityProofs.count < 6, "Original public identity witness exceeds its six-key bound")
            identityProofs.append(["suppliedWorkKey": locator.workKey, "expectedBookIdArgument": 0,
                "bookID": original.id, "canonicalWorkKey": root.workKey, "canonicalRoot": root.persistenceKey,
                "roundTripBookID": roundTrip.id, "roundTripRoot": try XCTUnwrap(roundTrip.backendLocator).persistenceKey,
                "publicWorkKey": publicRoot.workKey, "publicRoot": publicRoot.persistenceKey,
                "numericRoundTripBookID": numericRoundTrip.id,
                "numericRoundTripRoot": try XCTUnwrap(numericRoundTrip.backendLocator).persistenceKey])
            publicRootsBySuppliedKey[locator.workKey] = publicRoot
            canonicalRootsByPublicKey[publicRoot.workKey] = root
            return .init(backend: .otzaria, workKey: publicRoot.workKey, position: .legacyLine(line))
        }
        func identity(_ locator: TextLocator) -> [String: Any] {
            ["backend": locator.backend.rawValue, "workKey": locator.workKey, "locator": locator.persistenceKey]
        }
        func requireOriginalSection(_ section: LibraryTextSection, focus: TextLocator) throws {
            guard backend == .otzaria else { return }
            try requireOriginalSource()
            let locators = [section.locator] + section.segments.map(\.locator)
                + [section.previous, section.next].compactMap { $0 }
            try require(!section.segments.isEmpty && locators.allSatisfy {
                guard $0.backend == .otzaria, $0.workKey == focus.workKey,
                      case .legacyLine(let line) = $0.position else { return false }
                return line >= 0
            }, "Original Otzaria section, segment or adjacent locator left its proved numeric book")
            try require(Set(section.segments.map(\.locator)).count == section.segments.count,
                        "Original section contains ambiguous duplicate segment identities")
        }
        let publicWork = try sourceOwnedLocator(work.locator)
        let publicSource = try sourceOwnedLocator(segment.locator)
        try require(publicSource == segment.locator && publicSource.workKey == publicWork.workKey,
                    "Original numeric source segment and independently proved public work disagree")
        if backend == .otzaria {
            try require(publicWork.position == .legacyLine(0)
                && publicWork.workKey == "book:\(try XCTUnwrap(bookID))"
                && canonicalRootsByPublicKey[publicWork.workKey] == work.locator,
                "Original selected book is not its actual private catalog root")
        }
        // Preserve the published List traversal and actual original catalog.
        var pending = roots, catalog: [LibraryWork] = [], seen = Set<String>(), visited = 0
        while let node = pending.popLast() {
            visited += 1
            try require(visited <= 100_000 && pending.count + node.children.count <= 100_000,
                        "Original catalog witness exceeds the admitted bound")
            if let value = node.work {
                try require(value.locator.backend == backend, "Original catalog contains a foreign work")
                if seen.insert(value.locator.workKey).inserted { catalog.append(value) }
            }
            pending.append(contentsOf: node.children.reversed())
        }
        let index = try XCTUnwrap(catalog.firstIndex { $0.locator.workKey == work.locator.workKey },
                                  "Original source work is absent from its own catalog")
        try require(catalog.count >= 2, "Need two genuine original works to verify catalog pagination")
        let offset = min(max(0, index - 1), catalog.count - 2)
        let window = Array(catalog[offset..<(offset + 2)])
        let publicWindow = try window.map { try sourceOwnedLocator($0.locator) }
        try require(Set(publicWindow.map(\.workKey)).count == 2
            && publicWindow.filter { $0.workKey == publicWork.workKey }.count == 1,
            "The actual catalog window must contain two distinct original public books")
        if backend == .otzaria {
            try require(zip(window, publicWindow).allSatisfy {
                canonicalRootsByPublicKey[$0.1.workKey] == $0.0.locator
            }, "Original catalog window is not made of actual private roots")
        }
        let nodes = try await coordinator.tableOfContents(for: work)
        try requireOriginalSource()
        var tocPending = nodes.reversed().map { ($0, 0) }, entries: [LibraryTOCNode] = []
        while entries.count < 3, let (node, depth) = tocPending.popLast() {
            try require(depth <= 64 && tocPending.count + node.children.count <= 100_000,
                        "Original TOC witness exceeds the admitted bound")
            try require(node.locator.backend == backend && node.locator.workKey == work.locator.workKey,
                        "Original TOC has a foreign identity")
            entries.append(node)
            tocPending.append(contentsOf: node.children.reversed().map { ($0, depth + 1) })
        }
        let firstContents = try XCTUnwrap(entries.first, "No original contents entry for the read-action journey")
        let publicContents = try entries.map { try sourceOwnedLocator($0.locator) }
        func textWitness(_ requested: TextLocator) async throws
            -> (text: [String: Any], section: LibraryTextSection, resolved: TextLocator,
                navigation: [LibraryNavigationItem]) {
            let publicRequested = try sourceOwnedLocator(requested)
            var resolved = requested
            var navigation: [LibraryNavigationItem] = []
            if backend != .otzaria && LibraryReadingUnitPolicy.isWorkRoot(requested) {
                let originalWork = try XCTUnwrap(catalog.first { $0.locator.workKey == requested.workKey })
                navigation = try await coordinator.navigationItems(for: originalWork)
                try requireOriginalSource()
                try require(navigation.allSatisfy {
                    $0.locator.backend == backend && $0.locator.workKey == originalWork.locator.workKey
                }, "Original navigation left its requested work")
                resolved = try LibraryReadingUnitPolicy.resolve(requested, navigationItems: navigation)
            }
            let section = try await coordinator.section(at: resolved)
            try requireOriginalSource()
            // The original Otzaria provider owns firstReadingUnit, including a
            // genuine start at line zero. Do not substitute a TOC entry or line1.
            if backend == .otzaria && LibraryReadingUnitPolicy.isWorkRoot(requested) {
                resolved = section.locator
            }
            let publicResolved = try sourceOwnedLocator(resolved)
            try require(publicResolved.backend == publicRequested.backend
                && publicResolved.workKey == publicRequested.workKey,
                "Original section resolved to a different public work")
            try requireOriginalSection(section, focus: publicResolved)
            let bounded = try LibraryTextSectionWindow.make(section: section, focus: publicResolved, maximumSegments: 1)
            let original = try XCTUnwrap(bounded.segments.first)
            let text = original.sourceText.readerPlainText
            try require(!text.isEmpty && text.utf8.count <= 65_536,
                        "Original selected read-action text is missing or oversized")
            let presentedMode = TextViewState.shared.readerTextMode
            try require(presentedMode == .source,
                        "The original display owner must actually be in source mode for the compact witness")
            let presented = LibraryPresentationPolicy.text(source: original.sourceText,
                translation: original.translation, mode: presentedMode)
            let projected = LibraryStudyTextRanges.DirectionalProjection(presented).text
            let compact: [String: Any] = [
                "locator": original.locator.persistenceKey, "mode": presentedMode.rawValue,
                "rawSourceSHA256": digest(Data(original.sourceText.utf8)),
                "text": presented, "sourceSHA256": digest(Data(presented.utf8)),
                "projectedText": projected, "projectedSHA256": digest(Data(projected.utf8))
            ]
            return (["locator": publicRequested.persistenceKey, "resolvedLocator": publicResolved.persistenceKey,
                     "text": text, "sourceSHA256": digest(Data(text.utf8)), "compact": compact],
                    section, resolved, navigation)
        }
        let contentsWitness = try await textWitness(firstContents.locator)
        let referenceInput: String
        switch segment.locator.position {
        case .legacyLine(let line): referenceInput = "\(try XCTUnwrap(bookID))|\(line)"
        case .canonicalRef(let ref): referenceInput = ref
        }
        let normalized = try await coordinator.normalize(referenceInput)
        try requireOriginalSource()
        if backend == .otzaria {
            try require(normalized == publicSource,
                        "Original numeric normalizer disagrees with its actual source segment")
        }
        // Embedded's trim-only normalizer cannot prove a work identity.
        let resolved = backend == .sefariaEmbedded ? segment.locator : try sourceOwnedLocator(normalized)
        try require(resolved == publicSource,
                    "Original resolver and source segment disagree; do not relabel a fixture")
        let providerInput = backend == .otzaria ? normalized : resolved
        let links = try await coordinator.links(for: providerInput)
        try requireOriginalSource()
        try require(!links.isEmpty && links.count <= 10_000,
                    "Need a nonempty genuine original relationship witness")
        let relatedPrefix = Array(links.prefix(3))
        let relatedLocators = try relatedPrefix.map { try sourceOwnedLocator($0.locator) }
        if backend == .otzaria {
            try require(zip(relatedPrefix, relatedLocators).allSatisfy { $0.0.locator == $0.1 },
                        "Original numeric relationship locators disagree with their public owners")
            try require(relatedLocators.allSatisfy { publicLocator in
                guard let originalRoot = canonicalRootsByPublicKey[publicLocator.workKey] else { return false }
                return catalog.filter { $0.locator == originalRoot }.count == 1
            }, "An original related target has no unique actual private catalog root")
        } else {
            try require(relatedLocators.allSatisfy { $0.backend == backend && seen.contains($0.workKey) },
                        "An original related target is absent from the actual catalog")
        }
        let firstRelated = try XCTUnwrap(relatedPrefix.first)
        let relatedWitness = try await textWitness(firstRelated.locator)
        try requireOriginalSource()
        var rawWitness: [String: Any] = [
            "catalogSHA256": catalogSHA256,
            "catalogWindow": try object(window), "originalTOC": try object(nodes),
            "originalNormalizedLocator": try object(normalized),
            "originalProviderInput": providerInput.persistenceKey,
            "originalRelationships": try object(links), "identityProofs": identityProofs,
            "contentsSection": try object(contentsWitness.section), "relatedSection": try object(relatedWitness.section),
            "contentsRequestedLocator": try object(firstContents.locator),
            "contentsResolvedLocator": try object(contentsWitness.resolved),
            "contentsNavigation": try object(contentsWitness.navigation),
            "relatedRequestedLocator": try object(firstRelated.locator),
            "relatedResolvedLocator": try object(relatedWitness.resolved),
            "relatedNavigation": try object(relatedWitness.navigation)]
        if backend == .otzaria { rawWitness["publicIdentityContract"] = "otzaria-original-book-id-v1" }
        let raw = try JSONSerialization.data(withJSONObject: rawWitness, options: [.sortedKeys])
        return ["version": 1,
            "catalog": ["offset": offset, "limit": 2, "totalWorkCount": catalog.count,
                "workKey": publicWork.workKey, "entries": publicWindow.map(identity)],
            "contents": ["limit": 3, "entries": publicContents.map(identity), "read": contentsWitness.text],
            "reference": ["input": referenceInput, "normalizedLocator": normalized.persistenceKey,
                "expected": identity(resolved)],
            "related": ["limit": 3, "sourceLocator": resolved.persistenceKey,
                "originalProviderInput": providerInput.persistenceKey,
                "entries": relatedLocators.map(identity), "read": relatedWitness.text],
            "rawWitnessJSON": String(decoding: raw, as: UTF8.self), "rawWitnessSHA256": digest(raw)]
    }

    private static func uniqueWorks(_ roots: [LibraryCatalogNode]) -> [LibraryWork] {
        var seen: Set<String> = [], result: [LibraryWork] = []
        func visit(_ nodes: [LibraryCatalogNode]) {
            for node in nodes {
                if let work = node.work, seen.insert(work.locator.persistenceKey).inserted { result.append(work) }
                visit(node.children)
            }
        }
        visit(roots); return result
    }

    private static func words(_ text: String) throws -> [String] {
        let expression = try NSRegularExpression(pattern: "[\\p{L}\\p{M}]+")
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map {
            (text as NSString).substring(with: $0.range)
        }
    }

    private static func selectSource(_ segments: [LibraryTextSegment]) throws -> LibraryTextSegment {
        let candidates = try segments.filter { segment in
            let text = LibraryPresentationPolicy.text(source: segment.primaryText, translation: segment.translation, mode: .source)
            let tokens = try Self.words(text)
            return (30...350).contains(text.utf16.count) && tokens.count >= 6
                && text.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) }
        }
        // A later real native selection must prove the occurrence. This merely
        // chooses source content with an independently observable repeated word.
        for segment in candidates {
            let text = LibraryPresentationPolicy.text(source: segment.primaryText, translation: segment.translation, mode: .source)
            let tokens = try Self.words(text).filter { $0.utf16.count >= 3 }.map { Data($0.utf8) }
            if Set(tokens).count < tokens.count { return segment }
        }
        return try XCTUnwrap(candidates.first, "No bounded actual Hebrew source segment for native acceptance")
    }

    private static func searchPhrase(_ text: String) throws -> String {
        let value = try Self.words(text).prefix(12).joined(separator: " ")
        try Self.requireCondition(!value.isEmpty && value.count <= 512, "Original source search phrase exceeds actual bounds")
        return value
    }

    private func categoryAndBookInput(roots: [LibraryCatalogNode], work: LibraryWork,
                                     first: TextLocator, firstSection: LibraryTextSection,
                                     backend: BackendID) async throws -> [String: Any] {
        let model = LibraryViewModel()
        await model.loadLibrary()
        try require(model.hasLoadedLibrary && model.loadedBackendID == backend, "Original native library owner unavailable")
        let native = try iOSHierarchicalCollectionViewController.nativeRoutingCanonicalCategories(model.rootCategories)
        var categories: [(path: [String], node: LibraryCatalogNode)] = []
        func collect(_ nodes: [LibraryCatalogNode], _ path: [String]) {
            for node in nodes where node.work == nil {
                let next = path + [node.id]; categories.append((next, node)); collect(node.children, next)
            }
        }
        collect(roots, [])
        let labels = Dictionary(grouping: categories) {
            LibraryPresentationPolicy.categoryTitle(title: $0.node.title, heTitle: $0.node.heTitle)
        }
        // Join canonical original source IDs, never translated titles or UUIDs.
        func nodeIDs(_ identity: LibraryTreeItemIdentifier) -> [String]? {
            var result: [String] = []
            for part in identity.path {
                guard part.kind == .category else { return nil }
                if backend == .otzaria { result.append("otzaria-category|\(part.canonicalID)") }
                else {
                    guard let locator = LegacyIdentityRegistry.shared.locator(for: part.canonicalID),
                          locator.backend == backend, locator.workKey.hasPrefix("category:") else { return nil }
                    result.append(String(locator.workKey.dropFirst("category:".count)))
                }
            }
            return result
        }
        for item in categories where item.path.count > 1 {
            let title = LibraryPresentationPolicy.categoryTitle(title: item.node.title, heTitle: item.node.heTitle)
            guard labels[title]?.count == 1, item.node.children.contains(where: { $0.work == nil }) else { continue }
            let matches = native.filter { row in
                guard let ids = nodeIDs(row.identity) else { return false }
                return ids.count == item.path.count && zip(ids, item.path).allSatisfy {
                    $0.utf8.elementsEqual($1.utf8)
                }
            }
            guard matches.count == 1, let original = matches.first else { continue }
            let scoped = try iOSHierarchicalCollectionViewController.nativeRoutingCanonicalCategories([original.category])
            guard let root = scoped.first(where: { $0.identity.path.count == 1 }),
                  let child = scoped.first(where: { $0.identity.path.count == 2 }) else { continue }
            let excluded = native.filter { $0.identity.path.count == 1 }
                .map { $0.identity.accessibilityPathIdentifier }.filter { $0 != root.identity.accessibilityPathIdentifier }
            guard !excluded.isEmpty else { continue }
            let preview = try XCTUnwrap(firstSection.segments.first)
            let previewText = LibraryPresentationPolicy.text(source: preview.primaryText,
                translation: preview.translation, mode: .source)
            let bookTitle = LibraryPresentationPolicy.workTitle(title: work.title, heTitle: work.heTitle)
            let sourceName = backend.displayName // The actual fixture is Hebrew.
            return ["bookQuery": bookTitle + " " + sourceName,
                "bookLabel": bookTitle + " · " + sourceName, "sourceLabel": sourceName,
                "bookOpenedLocator": first.persistenceKey, "previewText": previewText,
                "categoryQuery": title + " " + sourceName, "categoryLabel": title + " · " + sourceName,
                "categorySourcePath": item.path,
                "categoryScopeIdentifier": root.identity.accessibilityPathIdentifier,
                "categoryDescendantIdentifier": child.identity.accessibilityPathIdentifier,
                "excludedRootIdentifiers": excluded]
        }
        throw Failure.unavailable("No unambiguous actual nested category with original descendant")
    }

    private func embeddedResourceFence(_ backend: BackendID) async throws -> [String: Any]? {
        guard backend == .sefariaEmbedded else { return nil }
        let bridge = SefariaJSRPCBridge.shared, nonce = UUID().uuidString
        let epoch = await bridge.sessionEpoch
        let request = try JSONSerialization.data(withJSONObject: ["nonce": nonce], options: [.sortedKeys])
        let response = try await bridge.call(method: "runtime.actionContract",
            paramsJson: String(decoding: request, as: UTF8.self), generation: epoch, timeoutMs: 2_000)
        try require(response.isSuccess && response.backendID == backend.rawValue
                    && response.sessionGeneration == epoch, "Original embedded resource fence failed")
        let raw = try XCTUnwrap(response.resultJson)
        let proof = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        try require(proof["contract"] as? String == "chavrusa.actions.search-fidelity.v1"
                    && proof["searchFidelitySchema"] as? Int == 1 && proof["nonce"] as? String == nonce
                    && proof["resourcesStable"] as? Bool == true, "Original embedded resources are unstable")
        let currentEpoch = await bridge.sessionEpoch
        let stable = await bridge.resourcesAreStable
        try require(currentEpoch == epoch && stable, "Original embedded resources changed after their reply")
        return ["sessionEpoch": epoch, "request": try JSONSerialization.jsonObject(with: request),
                "response": proof, "responseSHA256": digest(Data(raw.utf8))]
    }

    private func require(_ condition: Bool, _ message: String) throws {
        try Self.requireCondition(condition, message)
    }

    private static func requireCondition(_ condition: Bool, _ message: String) throws {
        guard condition else { XCTFail(message); throw Failure.unavailable(message) }
    }
    private func object<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }
    private func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private func retain(_ result: [String: Any], directory: URL) throws {
        let raw = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted])
        try require(raw.count <= 16_777_216, "Original input receipt exceeds its complete-file bound")
        try raw.write(to: directory.appendingPathComponent("RESULT.json"), options: .atomic)
        let attachment = XCTAttachment(data: raw, uniformTypeIdentifier: "public.json")
        attachment.name = "original-owner-system-surface-input"; attachment.lifetime = .keepAlways; add(attachment)
    }
}

/// What a relaunch brings back on the iPhone, and what holds the keyboard after it.
@MainActor
final class RelaunchedReaderStateTests: XCTestCase {
    /// Left on the notes tab, the app came back to a library without its book and without a tab bar: the
    /// book was tied to the tab of that moment, and then the library was selected.
    func testARestoredBookBelongsToTheLibraryWhicheverTabTheAppOpenedOn() {
        for (opened, saved) in [(AppMode.annotations, AppMode.viewer), (.annotations, .annotations), (.viewer, .viewer)] {
            let manager = iOSNavigationManager()
            manager.currentMode = opened
            let tab = iOSReaderTabSession(bookId: 9_100, bookTitle: "Exodus")
            manager.restoreSessionFromData(.init(activeTabId: tab.id, selectedTabModeRaw: saved.rawValue, tabs: [tab]))
            XCTAssertEqual(manager.selectedBook?.id, 9_100)
            XCTAssertEqual(manager.selectedBookPresentationMode, .viewer, "opened on \(opened), saved \(saved)")
            XCTAssertEqual(manager.currentMode, saved)
        }
    }

    /// iOS gives an opened menu a typing helper over the first responder. After a launch that is the app's
    /// invisible menu view, and the software keyboard came up over the reader.
    func testOpeningAMenuBringsNoKeyboardWhileTheMenuViewIsFirstResponder() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let holder = MaktabahSystemMenuRegistrationView()
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 200, width: 100, height: 44)
        button.menu = UIMenu(children: ["One", "Two"].map { UIAction(title: $0) { _ in } })
        button.showsMenuAsPrimaryAction = true
        controller.view.addSubview(holder)
        controller.view.addSubview(button)
        XCTAssertTrue(holder.becomeFirstResponder())
        let keyboard = KeyboardHeight()
        button.performPrimaryAction()
        try await Task.sleep(for: .seconds(2))
        XCTAssertLessThan(keyboard.highest, 100, "the software keyboard came up with the menu")
        button.contextMenuInteraction?.dismissMenu()
        holder.resignFirstResponder()
    }
}

@MainActor
private final class KeyboardHeight: NSObject {
    private(set) var highest: CGFloat = 0
    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(willShow(_:)),
                                               name: UIResponder.keyboardWillShowNotification, object: nil)
    }
    @objc private func willShow(_ note: Notification) {
        highest = max(highest, (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0)
    }
}
