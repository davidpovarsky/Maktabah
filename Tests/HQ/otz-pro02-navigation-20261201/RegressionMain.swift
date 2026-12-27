import Foundation

@main
struct NavigationFocusRegression {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let detail: String
    }
    @MainActor static func main() async throws {
        let coordinator = BackendCoordinator.shared
        let boundary = coordinator.boundary
        var checks: [Check] = []
        func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            checks.append(Check(name: name, passed: passed, detail: detail))
        }
        func ref(_ value: String, backend: BackendID = .sefaria, work: String = "Genesis") -> TextLocator {
            TextLocator(backend: backend, workKey: work, position: .canonicalRef(value))
        }
        func prepare(_ hit: TextLocator) async -> (BooksData, ReaderViewModel) {
            await boundary.reset()
            coordinator.activeBackendID = hit.backend
            coordinator.generation += 1
            let root: TextLocator
            if hit.backend == .otzaria {
                root = TextLocator(backend: .otzaria, workKey: hit.workKey, position: .legacyLine(0))
            } else {
                root = TextLocator(backend: hit.backend, workKey: hit.workKey, position: .canonicalRef(hit.workKey))
            }
            let book = BooksData(locator: root)
            LibraryDataManager.shared.books = [book]
            return (book, ReaderViewModel(book: book))
        }
        func result(_ hit: TextLocator) -> SearchResultItem {
            SearchResultItem(archive: hit.backend.rawValue, tableName: "B1", bookId: 1,
                bookTitle: hit.workKey, page: 1, part: 1, backendLocator: hit,
                highlightTerms: ["original"], backendHitID: hit.persistenceKey)
        }
        func captureOpen(_ hit: TextLocator) -> iOSNavigationManager.OpenCall? {
            let session = UnifiedSearchSessionController()
            let manager = iOSNavigationManager()
            session.openResult(result(hit), using: manager)
            return manager.calls.count == 1 ? manager.calls[0] : nil
        }
        func settle(_ reader: ReaderViewModel) async -> Bool {
            for _ in 0..<5 {
                guard let task = reader.backendLoadTask else { return reader.state == .loaded }
                await task.value
            }
            return false
        }
        func detail(_ reader: ReaderViewModel) -> String {
            "section=" + (reader.currentDestination?.sectionLocator.persistenceKey ?? "nil")
                + "; focus=" + (reader.currentDestination?.focusLocator?.persistenceKey ?? "nil")
                + "; selected=" + (reader.selectedSegmentLocator?.persistenceKey ?? "nil")
        }

        let hit = ref("Genesis 1:3")
        let expected = ReaderDestinationResolver.resolve(locator: hit).destination
        check("original_resolver_distinguishes_section_and_segment",
              expected.sectionLocator == ref("Genesis 1") && expected.focusLocator == hit)

        _ = await prepare(hit)
        let call = captureOpen(hit)
        let registered = call?.contentID.flatMap { LegacyIdentityRegistry.shared.locator(for: $0) }
        check("search_caller_registers_exact_sefaria_hit", registered == hit,
              "registered=" + (registered?.persistenceKey ?? "nil"))
        check("search_caller_retains_original_query_and_highlight_options",
              call?.searchText == "original-query" && call?.nearDistance == 7 && call?.highlightTerms == ["original"])

        let embeddedHit = ref("Genesis 1:4", backend: .sefariaEmbedded)
        _ = await prepare(embeddedHit)
        let embeddedCall = captureOpen(embeddedHit)
        let embeddedRegistered = embeddedCall?.contentID.flatMap { LegacyIdentityRegistry.shared.locator(for: $0) }
        check("search_caller_registers_exact_embedded_hit", embeddedRegistered == embeddedHit,
              "registered=" + (embeddedRegistered?.persistenceKey ?? "nil"))

        let (_, direct) = await prepare(hit)
        direct.loadBackendContent(expected)
        let directFinished = await settle(direct)
        let directRequests = await boundary.requests
        check("existing_typed_reader_service_preserves_focus_control",
              directFinished && direct.currentDestination == expected && direct.selectedSegmentLocator == hit
                && directRequests == [expected.sectionLocator], detail(direct))

        let (_, initial) = await prepare(hit)
        let exactID = try LegacyIdentityRegistry.shared.id(for: hit)
        initial.loadInitialContent(initialContentId: exactID)
        let initialFinished = await settle(initial)
        let initialRequests = await boundary.requests
        check("initial_handoff_does_not_overwrite_registered_focus_with_nil",
              initialFinished && initial.currentDestination == expected && initial.selectedSegmentLocator == hit
                && initialRequests == [expected.sectionLocator], detail(initial))

        let (_, combined) = await prepare(hit)
        let combinedCall = captureOpen(hit)
        combined.loadInitialContent(initialContentId: combinedCall?.contentID)
        let combinedFinished = await settle(combined)
        check("original_search_to_initial_reader_preserves_exact_hit",
              combinedFinished && combined.currentDestination == expected && combined.selectedSegmentLocator == hit, detail(combined))

        let (_, embedded) = await prepare(embeddedHit)
        let expectedEmbedded = ReaderDestinationResolver.resolve(locator: embeddedHit).destination
        embedded.loadInitialContent(initialContentId: captureOpen(embeddedHit)?.contentID)
        let embeddedFinished = await settle(embedded)
        check("original_embedded_search_to_reader_preserves_exact_hit",
              embeddedFinished && embedded.currentDestination == expectedEmbedded && embedded.selectedSegmentLocator == embeddedHit,
              detail(embedded))

        for (title, address) in [("Genesis", "3:5"), ("Berakhot", "2a:1"), ("Mishnah Berakhot", "1:2"), ("Comment on Book", "1:2")] {
            let key = "sefaria:" + title
            let source = LibrarySearchHit.ArchiveSource(catalogSHA256: "catalog", editionID: "edition",
                segmentsSHA256: "segments", revision: "revision", title: title, ordinal: 42)
            var row = ref(title + " " + address, backend: .sefariaEmbedded, work: key)
            row.archiveSelection = .init(source: source, versionTitle: "edition", language: "he")
            let book = ref(key, backend: .sefariaEmbedded, work: key)
            let resolved = ReaderDestinationResolver.resolve(contentID: -42, in: book, registeredLocator: row)
            let reloaded = resolved.map { ReaderDestinationResolver.resolve(locator: $0.sectionLocator) }
            var loads = [TextLocator]()
            let opened = try await ReaderDestinationResolver.loadSection(for: reloaded!.destination) { target in
                loads.append(target)
                return LibraryTextSection(locator: target, body: "fixture")
            }
            check("signed_archive_only_loads_selected_edition_" + title, loads == [row] && opened.locator == row)
            check("signed_archive_row_and_focus_" + title,
                  resolved?.sectionLocator == row && resolved?.focusLocator == row
                    && resolved?.isSegmentLevelFocus == true && reloaded == resolved)
        }

        let commentary = ref("Rashi on Berakhot 15b:3:1", work: "Rashi on Berakhot")
        let (_, nested) = await prepare(commentary)
        let expectedNested = ReaderDestinationResolver.resolve(locator: commentary).destination
        nested.loadInitialContent(initialContentId: captureOpen(commentary)?.contentID)
        let nestedFinished = await settle(nested)
        check("nested_commentary_hit_retains_full_segment_depth",
              nestedFinished && nested.currentDestination == expectedNested && nested.selectedSegmentLocator == commentary, detail(nested))

        let section = ref("Genesis 1")
        let (_, sectionReader) = await prepare(section)
        sectionReader.currentDestination = expected
        sectionReader.selectedSegmentLocator = hit
        sectionReader.loadInitialContent(initialContentId: try LegacyIdentityRegistry.shared.id(for: section))
        let sectionFinished = await settle(sectionReader)
        check("section_request_does_not_inherit_previous_segment_focus",
              sectionFinished && sectionReader.currentDestination == LibraryReaderDestination(sectionLocator: section, focusLocator: nil)
                && sectionReader.selectedSegmentLocator == nil, detail(sectionReader))

        let (_, duplicate) = await prepare(hit)
        let duplicateRequest = duplicate.makeInitialContentRequest(initialContentId: exactID)!
        duplicate.loadInitialContent(initialContentId: exactID, continuing: duplicateRequest)
        duplicate.loadInitialContent(initialContentId: exactID, continuing: duplicateRequest)
        let duplicateFinished = await settle(duplicate)
        let duplicateRequests = await boundary.requests
        check("same_initial_request_is_consumed_only_once",
              duplicateFinished && duplicateRequests == [expected.sectionLocator]
                && duplicateRequest.state?.phase == .completed && duplicateRequest.issuedToken != nil)

        let (_, cancelled) = await prepare(hit)
        cancelled.loadInitialContent(initialContentId: exactID)
        let cancelledTask = cancelled.backendLoadTask!
        cancelledTask.cancel()
        await cancelledTask.value
        let cancelledRequests = await boundary.requests
        check("pre_cancelled_initial_task_cannot_dispatch_content", cancelledRequests.isEmpty && cancelled.publishedBodies.isEmpty)

        let (_, replaced) = await prepare(hit)
        await boundary.holdNextSection()
        replaced.loadInitialContent(initialContentId: exactID)
        await boundary.waitUntilHeld()
        let oldTask = replaced.backendLoadTask!
        let replacementHit = ref("Genesis 1:8")
        let replacementID = try LegacyIdentityRegistry.shared.id(for: replacementHit)
        replaced.loadInitialContent(initialContentId: replacementID)
        let replacementFinished = await settle(replaced)
        await boundary.releaseHeld()
        await oldTask.value
        let replacementRequests = await boundary.requests
        let cancellation = await boundary.cancellationObserved
        check("superseded_same_section_fetch_cannot_publish_late_content",
              replacementFinished && replaced.publishedBodies.count == 1
                && replaced.publishedBodies[0].hasPrefix("body#2:")
                && replacementRequests == [section, section] && cancellation == [false, true])
        check("same_section_replacement_retains_new_exact_focus",
              replaced.currentDestination == ReaderDestinationResolver.resolve(locator: replacementHit).destination
                && replaced.selectedSegmentLocator == replacementHit, detail(replaced))

        let (_, staleBackend) = await prepare(hit)
        await boundary.holdNextSection()
        staleBackend.loadInitialContent(initialContentId: exactID)
        await boundary.waitUntilHeld()
        let staleTask = staleBackend.backendLoadTask!
        coordinator.generation += 1
        await boundary.releaseHeld()
        await staleTask.value
        check("backend_generation_change_rejects_pending_content", staleBackend.publishedBodies.isEmpty)

        let (_, foreign) = await prepare(hit)
        let foreignID = try LegacyIdentityRegistry.shared.id(for: ref("Exodus 1:2", work: "Exodus"))
        foreign.loadInitialContent(initialContentId: foreignID)
        await foreign.backendLoadTask?.value
        let foreignRequests = await boundary.requests
        check("foreign_work_registered_id_cannot_replace_reader_owner", foreignRequests.isEmpty && foreign.publishedBodies.isEmpty)

        let zero = TextLocator(backend: .otzaria, workKey: "book:8042", position: .legacyLine(0))
        let (_, zeroReader) = await prepare(zero)
        zeroReader.loadInitialContent(initialContentId: 0)
        let zeroFinished = await settle(zeroReader)
        let zeroRequests = await boundary.requests
        check("original_otzaria_line_zero_remains_exact_content",
              zeroFinished && zeroReader.currentDestination == LibraryReaderDestination(sectionLocator: zero, focusLocator: zero)
                && zeroRequests == [zero], detail(zeroReader))

        LegacyIdentityRegistry.shared.flush()
        UserDefaults(suiteName: RegressionStorage.suite)?.removePersistentDomain(forName: RegressionStorage.suite)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(data: try! encoder.encode(checks), encoding: .utf8)!)
        let passed = checks.filter(\.passed).count
        print("SUMMARY passed=\(passed) failed=\(checks.count - passed) total=\(checks.count)")
        if passed != checks.count { exit(1) }
    }
}
