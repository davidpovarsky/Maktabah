import Foundation

@main
struct EditionRegression {
    struct Check: Codable { let name: String; let passed: Bool; let detail: String }
    @MainActor static func main() async throws {
        let coordinator = BackendCoordinator.shared
        let boundary = coordinator.boundary
        let a = LibraryTextVersionSelection(title: "Edition A | exact", language: "en")
        let b = LibraryTextVersionSelection(title: "Edition B", language: "en")
        var checks: [Check] = []
        func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            checks.append(.init(name: name, passed: passed, detail: detail))
        }
        func ref(_ value: String, work: String = "Genesis") -> TextLocator {
            TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(value))
        }
        let section = ref("Genesis 1")
        let hit = ref("Genesis 1:3")
        let destination = ReaderDestinationResolver.resolve(locator: hit).destination
        func prepare() async -> BooksData {
            await boundary.reset()
            coordinator.generation += 1
            coordinator.activeBackendID = .sefaria
            TextViewState.shared.readerTextMode = .source
            BookPageCache.shared.removeAll()
            let book = BooksData(locator: ref("Genesis"))
            LibraryDataManager.shared.books = [book]
            return book
        }
        func item(_ locator: TextLocator, version: LibraryTextVersionSelection?) -> SearchResultItem {
            SearchResultItem(archive: "sefaria", tableName: "B1", bookId: 1, bookTitle: "Genesis",
                page: 1, part: 1, backendLocator: locator, highlightTerms: ["original"],
                versionTitle: version?.title, resultLanguage: version?.language, backendHitID: "exact-hit")
        }
        func settle(_ reader: ReaderViewModel) async {
            for _ in 0..<6 {
                guard let task = reader.backendLoadTask else { return }
                await task.value
            }
        }
        func versions() async -> [String] {
            await boundary.requests.map { ($0.version?.title ?? "DEFAULT") + "/" + ($0.version?.language ?? "") }
        }
        func selected(_ value: some Encodable) throws -> LibraryTextVersionSelection? {
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
            guard let version = object["selectedTextVersion"] else { return nil }
            return try JSONDecoder().decode(LibraryTextVersionSelection.self, from: JSONSerialization.data(withJSONObject: version))
        }
        func withVersion<T: Codable>(_ value: T, _ version: LibraryTextVersionSelection?) throws -> T {
            var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
            if let version { object["selectedTextVersion"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(version)) }
            else { object.removeValue(forKey: "selectedTextVersion") }
            return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: object))
        }
        func options(_ intent: LibraryTextVersionIntent, id: Int?) -> OpenBookOptions {
            var value = OpenBookOptions(contentId: id)
            #if EDITION_CANDIDATE
            value.textVersionIntent = intent
            #else
            _ = intent
            // Baseline has no request-edition field; preserve its actual input.
            value.recordHistory = false
            #endif
            return value
        }
        func open(_ session: UnifiedSearchSessionController, _ manager: iOSNavigationManager,
                  _ locator: TextLocator, _ version: LibraryTextVersionSelection?) async -> ReaderViewModel {
            let count = manager.presentations + 1
            session.openResult(item(locator, version: version), using: manager)
            await manager.waitForPresentation(count)
            let reader = manager.openTabs[0].viewModel
            await settle(reader)
            return reader
        }

        // Entire original Search -> OpenBookOptions -> presentReader -> content chain.
        let book = await prepare()
        let manager = iOSNavigationManager()
        let search = UnifiedSearchSessionController()
        let reader = await open(search, manager, hit, a)
        let requestSnapshot1 = await boundary.requests
        check("exact_search_carrier_reaches_versioned_service", requestSnapshot1.first?.version == a, "\(await versions())")
        check("edition_search_preserves_exact_segment_focus", reader.currentDestination == destination && reader.selectedSegmentLocator == hit)
        check("edition_search_preserves_original_query_highlights", reader.searchText == "original-query" && reader.highlightTerms == ["original"] && reader.nearDistance == 7)
        check("request_selection_owned_by_reader", reader.selectedTextVersion == a)

        // Use the exact same canonical section/content ID to exercise original reuse.
        manager.regressionPresent(book, options: options(.exact(b), id: reader.currentContentId))
        await settle(reader)
        let requestSnapshot2 = await boundary.requests
        check("same_section_id_new_edition_reloads", requestSnapshot2.count == 2 && boundaryLastVersion(requestSnapshot2) == b,
              "\(await versions())")
        manager.regressionPresent(book, options: options(.providerDefault, id: reader.currentContentId))
        await settle(reader)
        let requestSnapshot3 = await boundary.requests
        check("same_section_id_explicit_default_reloads", requestSnapshot3.count == 3 && boundaryLastVersion(requestSnapshot3) == nil,
              "\(await versions())")
        let beforePreserve = await boundary.requests.count
        manager.regressionPresent(book, options: options(.preserve, id: reader.currentContentId))
        await settle(reader)
        let requestSnapshot4 = await boundary.requests
        check("same_id_preserve_does_not_reload", requestSnapshot4.count == beforePreserve)
        manager.regressionPresent(book, options: options(.exact(a), id: nil))
        await settle(reader)
        let requestSnapshot5 = await boundary.requests
        check("changed_edition_without_content_id_reloads_current_destination", reader.selectedTextVersion == a && boundaryLastVersion(requestSnapshot5) == a)
        check("no_content_id_reload_retains_destination_focus", reader.currentDestination == destination, "actual=\(String(describing: reader.currentDestination)); expected=\(destination)")

        // Same-work navigation and explicit default semantics from real in-reader search.
        reader.navigationItems = [LibraryNavigationItem(locator: ref("Genesis 2"), title: "2", index: 0)]
        reader.navigateToNavigationItem(at: 0)
        await settle(reader)
        let requestSnapshot6 = await boundary.requests
        check("same_work_next_navigation_keeps_selected_edition", boundaryLastVersion(requestSnapshot6) == a
              && reader.backendSection?.locator == ref("Genesis 2"))
        reader.didSelectSearch(result: item(hit, version: b), query: "inside")
        await settle(reader)
        let requestSnapshot7 = await boundary.requests
        check("in_reader_result_forwards_exact_edition", boundaryLastVersion(requestSnapshot7) == b && reader.selectedSegmentLocator == hit)
        reader.didSelectSearch(result: item(hit, version: nil), query: "inside-default")
        await settle(reader)
        let requestSnapshot8 = await boundary.requests
        check("in_reader_unversioned_result_explicitly_clears_choice", reader.selectedTextVersion == nil && boundaryLastVersion(requestSnapshot8) == nil)
        _ = reader.applyTextVersion(.exact(a))
        reader.currentBook = BooksData(id: 2, locator: ref("Exodus", work: "Exodus"))
        check("different_work_resets_per_reader_choice", reader.selectedTextVersion == nil)
        reader.loadBackendContent(ref("Exodus 1", work: "Exodus"))
        await settle(reader)
        let requestSnapshot9 = await boundary.requests
        check("different_work_uses_provider_default", boundaryLastVersion(requestSnapshot9) == nil)

        // A change must retire the original request even before a replacement is issued.
        let book2 = await prepare()
        let initial = ReaderViewModel(book: book2)
        _ = initial.applyTextVersion(.exact(a))
        await boundary.holdNext(.navigation, name: "initial-A")
        initial.loadInitialContent()
        await boundary.wait("initial-A")
        let initialTask = initial.backendLoadTask!
        _ = initial.applyTextVersion(.exact(b))
        _ = initial.applyTextVersion(.exact(a))
        await boundary.release("initial-A")
        await initialTask.value
        await settle(initial)
        let requestSnapshot10 = await boundary.requests
        check("a_b_a_before_section_token_retires_original_initial_request", requestSnapshot10.isEmpty && initial.contentText.isEmpty)

        // Deliberately return old A after cancellation, while the second A is pending.
        for fails in [false, true] {
            let owner = ReaderViewModel(book: await prepare())
            _ = owner.applyTextVersion(.exact(a))
            await boundary.holdNext(.section, name: "old-A", fails: fails)
            owner.loadBackendContent(destination)
            await boundary.wait("old-A")
            let oldTask = owner.backendLoadTask!
            _ = owner.applyTextVersion(.exact(b))
            owner.loadBackendContent(destination)
            await settle(owner)
            let bText = owner.contentText
            _ = owner.applyTextVersion(.exact(a))
            await boundary.holdNext(.section, name: "new-A")
            owner.loadBackendContent(destination)
            await boundary.wait("new-A")
            let newToken = owner.contentLoadCoordinator.currentRequestToken()
            await boundary.release("old-A")
            await oldTask.value
            check("a_b_a_late_\(fails ? "error" : "body")_cannot_publish_or_clear_new_task",
                  owner.contentText == bText && owner.state == .loading && owner.backendLoadTask != nil
                    && owner.contentLoadCoordinator.currentRequestToken() == newToken)
            await boundary.release("new-A")
            await settle(owner)
            let calls = await boundary.requests
            check("a_b_a_\(fails ? "error" : "body")_captures_exact_tuple_per_request",
                  calls.map(\.version) == [a,b,a] && owner.selectedTextVersion == a
                    && owner.contentText.contains(a.title) && owner.hasCurrentBackendContent)
        }

        // Exact original NSCache + actual original raw getter, across three owners.
        let rawBook = await prepare()
        let defaultOwner = ReaderViewModel(book: rawBook)
        defaultOwner.loadBackendContent(destination)
        await settle(defaultOwner)
        let defaultText = defaultOwner.contentText
        let ownerA = ReaderViewModel(book: rawBook)
        _ = ownerA.applyTextVersion(.exact(a))
        ownerA.loadBackendContent(destination)
        await settle(ownerA)
        let aText = ownerA.contentText
        let ownerB = ReaderViewModel(book: rawBook)
        _ = ownerB.applyTextVersion(.exact(b))
        ownerB.loadBackendContent(destination)
        await settle(ownerB)
        check("explicit_readers_use_own_loaded_raw_content", ownerA.currentBookContent?.nash == aText && ownerB.currentBookContent?.nash == ownerB.contentText)
        check("explicit_loads_do_not_replace_default_shared_raw_cache", defaultOwner.currentBookContent?.nash == defaultText)
        check("diacritics_read_own_selected_edition", ownerA.diacriticsText == aText && ownerA.diacriticsText != ownerB.diacriticsText)
        let beforeModeRequests = await boundary.requests.count
        MaktabahBackendAdapter.setReaderTextMode(.translation, reader: ownerA)
        await settle(ownerA)
        let requestSnapshot11 = await boundary.requests
        check("mode_toggle_uses_original_local_renderer_without_refetch", requestSnapshot11.count == beforeModeRequests && ownerA.backendRenderModel?.mode == .translation)
        check("mode_toggle_retains_exact_edition_raw_and_publication", ownerA.currentBookContent?.nash == ownerA.contentText
              && ownerA.loadedBackendTextVersion == a && ownerA.hasCurrentBackendContent
              && ownerA.contentText.contains("translation "+a.title))
        check("mode_toggle_keeps_independent_default_cache", defaultOwner.currentBookContent?.nash == defaultText)
        await boundary.holdNext(.render, name: "mode-A")
        MaktabahBackendAdapter.setReaderTextMode(.both, reader: ownerA)
        await boundary.wait("mode-A")
        let modeTask = ownerA.backendLoadTask!
        _ = ownerA.applyTextVersion(.exact(b))
        ownerA.loadBackendContent(destination)
        await settle(ownerA)
        let afterB = ownerA.contentText
        await boundary.release("mode-A")
        await modeTask.value
        check("late_a_mode_completion_cannot_overwrite_b_selection", ownerA.contentText == afterB && ownerA.loadedBackendTextVersion == b && ownerA.hasCurrentBackendContent)
        check("late_mode_completion_cannot_contaminate_default_raw", defaultOwner.currentBookContent?.nash == defaultText)

        // Real old/new Codable snapshots and every changed original manual copy.
        let persistenceBook = await prepare()
        let oldTab = iOSReaderTabSession(bookId: persistenceBook.id, bookTitle: persistenceBook.title,
            backendLocator: persistenceBook.backendLocator, contentId: LegacyIdentityRegistry.shared.id(for: hit), locator: hit)
        let oldRound = try JSONDecoder().decode(iOSReaderTabSession.self, from: JSONEncoder().encode(oldTab))
        check("old_tab_json_decodes_with_default_choice", try selected(oldRound) == nil)
        let exactTab = try withVersion(oldTab, a)
        check("new_tab_json_retains_exact_tuple", try selected(exactTab) == a)
        let restored = iOSNavigationManager()
        restored.regressionRestore(.init(activeTabId: exactTab.id, tabs: [exactTab]))
        let restoredReader = restored.openTabs[0].viewModel
        await settle(restoredReader)
        let requestSnapshot12 = await boundary.requests
        check("session_restore_installs_tuple_before_first_request", restoredReader.selectedTextVersion == a && boundaryLastVersion(requestSnapshot12) == a)
        check("session_capture_forwards_optional_choice", try selected(restored.regressionCapture()[0]) == a)
        var currentState = ReaderState()
        currentState.currentBook = persistenceBook
        currentState.currentLocator = hit
        currentState.currentID = LegacyIdentityRegistry.shared.id(for: hit)
        let oldStateRound = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(currentState))
        check("old_reader_state_decodes_without_new_field", try selected(oldStateRound) == nil)
        let newState = try withVersion(currentState, a)
        check("new_reader_state_roundtrips_optional_choice", try selected(newState) == a)
        check("reader_state_equality_distinguishes_editions", try withVersion(currentState, a) != withVersion(currentState, b))
        restoredReader.saveCurrentState()
        check("ios_state_capture_retains_reader_selection", try selected(restoredReader.readerState) == a)
        let groupOwner = StudyWorkspaceNavigationAdapter()
        let documents = groupOwner.regressionCapture(restored.openTabs, backend: .sefaria)
        check("group_capture_retains_edition", try selected(documents[0].session) == a)
        let hydrated = try groupOwner.regressionHydrate(documents[0])
        check("group_hydration_keeps_choice_before_deferred_load", hydrated.viewModel.selectedTextVersion == a && hydrated.viewModel.backendLoadTask == nil)
        groupOwner.regressionLoad(documents[0], tab: hydrated)
        await settle(hydrated.viewModel)
        let requestSnapshot13 = await boundary.requests
        check("hydrated_group_original_load_uses_exact_edition", boundaryLastVersion(requestSnapshot13) == a && hydrated.viewModel.currentDestination?.focusLocator == hit)
        let duplicate = documents[0].reidentified()
        check("tab_duplication_changes_id_but_retains_exact_choice", try duplicate.id != documents[0].id && selected(duplicate.session) == a)
        let staged = OriginalStagedForwarding.stage(exactTab, resolvedBook: persistenceBook)
        #if EDITION_CANDIDATE
        check("backend_staged_metadata_retains_choice", staged.selectedTextVersion == a)
        let otherStaged = OriginalStagedForwarding.stage(try withVersion(oldTab, b), resolvedBook: persistenceBook)
        check("backend_staged_equality_distinguishes_editions", staged != otherStaged)
        #else
        check("backend_staged_metadata_retains_choice", false, "original model has no edition field")
        check("backend_staged_equality_distinguishes_editions", false, "original equality omits edition")
        #endif
        let transition = PreparedBackendTransition(transitionToken: 1, outgoingBackend: .otzaria, incomingBackend: .sefaria,
            outgoingSnapshotData: nil, incomingSnapshotData: nil, isCleanDestination: false, stagedTabs: [staged], targetActiveTabId: exactTab.id)
        let published = OriginalStagedForwarding.publish(transition)
        await settle(published[0].viewModel)
        let requestSnapshot14 = await boundary.requests
        check("backend_staged_publication_restores_exact_selection", published[0].viewModel.selectedTextVersion == a && boundaryLastVersion(requestSnapshot14) == a)
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("edition-legacy-"+UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false)
        let legacyURL = temporary.appendingPathComponent("reader-state.json")
        try JSONEncoder().encode(newState).write(to: legacyURL)
        let migrated = iOSReaderSessionManager(legacyURL: legacyURL).regressionMigrate()
        check("legacy_state_migration_forwards_edition_into_original_session", try migrated?.tabs.first.map { try selected($0) } == a)
        try FileManager.default.removeItem(at: temporary)
        var macState = ReaderState()
        restoredReader.updateState(&macState)
        check("legacy_state_update_forwards_edition", try selected(macState) == a)
        let compat = ReaderViewModel(book: persistenceBook)
        let beforeCompatibility = await boundary.requests.count
        let compatibilityContent = compat.restore(from: newState)
        let afterCompatibility = await boundary.requests.count
        check("macos_metadata_compatibility_keeps_original_synchronous_restore",
              compatibilityContent == nil && compat.backendLoadTask == nil && beforeCompatibility == afterCompatibility)


        // Actual Study controller method: equal text does not erase edition/request identity.
        let studyBook = await prepare()
        await boundary.useSameBody(true)
        let studyReader = ReaderViewModel(book: studyBook)
        _ = studyReader.applyTextVersion(.exact(a))
        studyReader.loadBackendContent(destination)
        await settle(studyReader)
        let study = LibraryStudyLayoutController()
        await study.load(studyReader)
        let oldStudyKey = LibraryStudyLayoutController.key(for: studyReader)
        check("study_key_is_stable_for_unchanged_exact_publication", (0..<64).allSatisfy { _ in LibraryStudyLayoutController.key(for: studyReader) == oldStudyKey })
        check("study_control_uses_published_original_source_ranges", study.blocks.count == 1 && study.blocks[0].readerRange != nil)
        _ = studyReader.applyTextVersion(.exact(b))
        await boundary.holdNext(.section, name: "study-B")
        studyReader.loadBackendContent(destination)
        await boundary.wait("study-B")
        let pendingKey = LibraryStudyLayoutController.key(for: studyReader)
        await study.load(studyReader)
        check("study_does_not_label_previous_body_as_pending_edition", study.blocks.isEmpty && study.isLoading && oldStudyKey != pendingKey)
        await boundary.release("study-B")
        await settle(studyReader)
        let readyKey = LibraryStudyLayoutController.key(for: studyReader)
        check("identical_body_publication_changes_study_task_identity", readyKey != pendingKey && readyKey != oldStudyKey)
        await study.load(studyReader)
        check("study_resumes_with_same_text_exact_published_edition", study.blocks.count == 1 && study.isCurrent(studyReader) && studyReader.loadedBackendTextVersion == b, "blocks=\(study.blocks.count); isCurrent=\(study.isCurrent(studyReader)); ready=\(studyReader.hasCurrentBackendContent); version=\(String(describing: studyReader.loadedBackendTextVersion)); error=\(String(describing: study.error)); key=\(study.requestKey); actual=\(LibraryStudyLayoutController.key(for: studyReader)); sourceEqual=\(study.sourceText == studyReader.contentText)")
        _ = studyReader.applyTextVersion(.exact(.init(title: "UNAVAILABLE", language: "en")))
        studyReader.loadBackendContent(destination)
        await settle(studyReader)
        await study.load(studyReader)
        let requestSnapshot16 = await boundary.requests
        check("exact_unavailable_edition_does_not_call_default_service", requestSnapshot16.last?.version?.title == "UNAVAILABLE" && {
            if case .error = studyReader.state { return true }; return false
        }())
        check("study_reports_failed_selected_source_without_old_blocks", study.blocks.isEmpty && !study.isLoading && study.error != nil)

        // Repository source cache partitions are independent of target selection.
        var graphLoads = 0
        var textSelections: [LibraryTextVersionSelection?] = []
        let repository = LibraryStudyRepository(generation: { 1 },
            graphLoader: { section in graphLoads += 1; return .init(sectionLocator: section.locator, links: [], unanchoredSources: []) },
            textLoader: { link, version in textSelections.append(version); return [.init(locator: link.source.locator, heRef: nil, primaryText: "target", translation: nil)] })
        let originalSection = try await coordinator.section(at: section, version: a)
        #if EDITION_CANDIDATE
        _ = try await repository.graph(for: originalSection, sourceVersion: a)
        _ = try await repository.graph(for: originalSection, sourceVersion: b)
        _ = try await repository.graph(for: originalSection, sourceVersion: a)
        #else
        _ = try await repository.graph(for: originalSection)
        _ = try await repository.graph(for: originalSection)
        _ = try await repository.graph(for: originalSection)
        #endif
        check("study_graph_cache_partitions_source_choice_only", graphLoads == 2)
        check("source_graph_requests_do_not_send_editions_to_commentary_text", textSelections.isEmpty)

        LegacyIdentityRegistry.shared.flush()
        UserDefaults(suiteName: RegressionStorage.suite)?.removePersistentDomain(forName: RegressionStorage.suite)
        let data = try JSONEncoder().encode(checks)
        print(String(data: data, encoding: .utf8)!)
        let passed = checks.filter(\.passed).count
        print("SUMMARY \(passed) PASS \(checks.count-passed) FAIL")
        exit(passed == checks.count ? 0 : 1)
    }
    static func boundaryLastVersion(_ calls: [SectionCall]) -> LibraryTextVersionSelection? { calls.last?.version }
}
