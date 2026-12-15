import Foundation

@main
struct StudyLayoutPreferencesChecks {
    @MainActor static func main() throws {
        var checks = 0
        func expect(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
            guard try condition() else { throw CheckFailure(message: message) }
            checks += 1
        }
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        func decode(_ json: String) throws -> LibraryStudyLayoutPreferences {
            try decoder.decode(LibraryStudyLayoutPreferences.self, from: Data(json.utf8))
        }
        let source = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(12))
        let sameWork = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(25))
        let otherSource = TextLocator(backend: .sefaria, workKey: "book:7", position: .canonicalRef("Genesis 1:1"))
        let embedded = TextLocator(backend: .sefariaEmbedded, workKey: "book:7", position: .canonicalRef("Genesis 1:1"))

        let initial = LibraryStudyLayoutPreferences()
        try expect(initial.mode == .book && initial.columns == 0 && initial.syncEnabled, "Safe built-in mode")
        try expect(try decode("{}") == initial, "Missing preference fields decode with defaults")
        let unknownMode = try decode(#"{"mode":"future-mode","commentaryFontSize":26}"#)
        try expect(unknownMode.mode == .book && unknownMode.commentaryFontSize == 26, "Unknown mode preserves known preferences")
        try expect(try decode(#"{"selectedGroupIDs":[]}"#).selectedGroupIDs == [], "Explicit empty selection is retained")
        try expect(try decode("{}").selectedGroupIDs == nil, "Absent selection means automatic defaults")
        let emptySelection = LibraryStudyLayoutPreferences(selectedGroupIDs: [])
        try expect(try decoder.decode(LibraryStudyLayoutPreferences.self, from: encoder.encode(emptySelection)).selectedGroupIDs == [], "Empty selection survives roundtrip")
        let bounded = try decode(#"{"commentaryFontSize":500,"columns":99,"sideFraction":-3}"#)
        try expect(bounded.commentaryFontSize == 48 && bounded.columns == 3 && bounded.sideFraction == 0.16, "Persisted dimensions are clamped")
        let finite = LibraryStudyLayoutPreferences(commentaryFontSize: .nan, sideFraction: .infinity)
        try expect(finite.commentaryFontSize == 20 && finite.sideFraction == 0.23, "Nonfinite runtime values use safe defaults")
        _ = try encoder.encode(finite)
        let deduplicated = LibraryStudyLayoutPreferences(selectedGroupIDs: ["a", "b", "a", "", "c"])
        try expect(deduplicated.selectedGroupIDs == ["a", "b", "c"], "Selection order survives deduplication")
        let composed = "provider|\u{e9}"
        let decomposed = "provider|e\u{301}"
        let aliases = LibraryStudyLayoutPreferences(selectedGroupIDs: [composed, decomposed, composed],
                                                    rightGroupID: composed, leftGroupID: decomposed)
        let decodedAliases = try decoder.decode(LibraryStudyLayoutPreferences.self, from: encoder.encode(aliases))
        try expect(decodedAliases.selectedGroupIDs?.map { Data($0.utf8) } == [Data(composed.utf8), Data(decomposed.utf8)],
                   "Persist both byte-distinct group IDs in order, eliminating exact duplicates only")
        var changed = aliases
        changed.selectedGroupIDs = [decomposed, composed]
        try expect(changed != aliases, "Reordering byte-distinct groups changes presentation")
        changed = aliases
        changed.rightGroupID = decomposed
        try expect(changed != aliases, "Right pane uses exact group identity")
        changed = aliases
        changed.leftGroupID = composed
        try expect(changed != aliases, "Left pane uses exact group identity")
        try expect(initial != emptySelection, "Automatic and intentionally empty selection remain distinct")
        let capped = LibraryStudyLayoutPreferences(selectedGroupIDs: (0..<150).map(String.init),
            collapsedSourceIDs: Set((0..<2200).map(String.init)))
        try expect(capped.selectedGroupIDs?.count == 128 && capped.collapsedSourceIDs.count == 2048, "Session collections are bounded")
        let transient = LibraryStudyLayoutPreferences(mode: .page, selectedGroupIDs: ["otzaria|rashi"],
            activeSourceLocator: source, collapsedSourceIDs: [source.persistenceKey], entrySourceCharacterIndex: 37)
        let restored = try decoder.decode(LibraryStudyLayoutPreferences.self, from: encoder.encode(transient))
        try expect(restored.entrySourceCharacterIndex == nil && restored.activeSourceLocator == source,
            "Only canonical location persists; raw entry character does not")
        try expect(LibraryStudyLayoutPreferences(entrySourceCharacterIndex: -1).entrySourceCharacterIndex == nil, "Negative entry index rejected")
        try expect(transient.normalized(for: otherSource).activeSourceLocator == nil, "Cross-backend active source is removed")
        try expect(transient.normalized(for: sameWork).activeSourceLocator == source, "Same-work position survives section navigation")
        let foreignWork = TextLocator(backend: .otzaria, workKey: "book:8", position: .legacyLine(12))
        try expect(transient.normalized(for: foreignWork).activeSourceLocator == nil, "Cross-work active source is removed")

        let oldSession = try decoder.decode(iOSReaderTabSession.self,
            from: Data(#"{"id":"01010101-0101-0101-0101-010101010101","bookId":7}"#.utf8))
        try expect(oldSession.studyLayout == nil, "Original tab JSON remains compatible")
        let session = iOSReaderTabSession(bookId: 7, backendLocator: source, locator: source, studyLayout: transient)
        let sessionRoundtrip = try decoder.decode(iOSReaderTabSession.self, from: encoder.encode(session))
        try expect(sessionRoundtrip.studyLayout?.mode == .page && sessionRoundtrip.studyLayout?.selectedGroupIDs == transient.selectedGroupIDs,
            "New tab JSON retains layout and selected commentaries")
        let document = ReaderDocumentTab(backend: .otzaria, session: session)
        let copy = document.reidentified()
        try expect(copy.id != document.id && copy.session.studyLayout == session.studyLayout, "Duplicated workspace tab retains independent layout state")
        let foreignSession = iOSReaderTabSession(bookId: 7, backendLocator: otherSource, locator: otherSource,
            studyLayout: .init(mode: .parallel, activeSourceLocator: otherSource))
        let repaired = BackendSessionIntegrityRepair().repairSessionSnapshot(
            session: .init(tabs: [session, foreignSession]), targetBackend: .otzaria)
        try expect(repaired.sanitizedSession.tabs.count == 1 && repaired.sanitizedSession.tabs[0].studyLayout == session.studyLayout,
            "Backend quarantine retains matching layout state")

        let suite = "StudyLayoutPreferencesChecks.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { throw CheckFailure(message: "Cannot create isolated defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "study-checks"
        let store = LibraryStudyLayoutDefaults(defaults: defaults, storageKey: key)
        let groupKey = key + ".groups"
        LibraryStudyLayoutDefaults(defaults: defaults, storageKey: groupKey).saveWork(aliases, work: embedded)
        let restoredGroups = LibraryStudyLayoutDefaults(defaults: defaults, storageKey: groupKey)
            .resolve(work: embedded, categoryID: nil)
        try expect(restoredGroups == aliases, "A fresh work preset preserves both group identities and sides")
        store.saveGlobal(.init(mode: .integrated, selectedGroupIDs: ["foreign"], commentaryFontSize: 18,
            activeSourceLocator: source, collapsedSourceIDs: [source.persistenceKey]))
        try expect(store.resolve(work: source, categoryID: nil).mode == .integrated, "Global preset applies to new tabs")
        try expect(store.resolve(work: source, categoryID: nil).activeSourceLocator == nil &&
            store.resolve(work: source, categoryID: nil).selectedGroupIDs == nil, "Global defaults never carry another book's anchors or groups")
        // Both keys render alike and compare equal as Swift strings, but providers
        // can use different UTF-8 sequences as distinct work identifiers.
        let first = TextLocator(backend: .sefaria, workKey: "caf\u{E9}", position: .canonicalRef("1"))
        let second = TextLocator(backend: .sefaria, workKey: "cafe\u{301}", position: .canonicalRef("1"))
        try expect(first.workKey == second.workKey && !first.workKey.utf8.elementsEqual(second.workKey.utf8),
            "Fixture must distinguish opaque IDs from display equality")
        let anchor = LibraryStudyLayoutPreferences(mode: .page, activeSourceLocator: first, entrySourceCharacterIndex: 23)
        let switched = anchor.normalized(for: second)
        try expect(switched.activeSourceLocator == nil && switched.entrySourceCharacterIndex == nil,
            "Switching byte-distinct works clears both source anchors")
        store.saveWork(.init(mode: .page, selectedGroupIDs: ["first"]), work: first)
        try expect(store.resolve(work: second, categoryID: nil).mode == .integrated,
            "Work presets cannot leak through Unicode equivalence")
        store.saveWork(.init(mode: .parallel, selectedGroupIDs: ["second"]), work: second)
        let reloaded = LibraryStudyLayoutDefaults(defaults: defaults, storageKey: key)
        try expect(reloaded.resolve(work: first, categoryID: nil).selectedGroupIDs == ["first"] &&
            reloaded.resolve(work: second, categoryID: nil).selectedGroupIDs == ["second"],
            "Both original spellings survive persistence without overwriting one another")
        store.removeWork(first)
        try expect(store.resolve(work: second, categoryID: nil).selectedGroupIDs == ["second"],
            "Removing one work leaves the other intact")
        store.removeWork(second)
        store.saveCategory(.init(mode: .page, commentaryFontSize: 22), backend: .otzaria, categoryID: 3)
        try expect(store.resolve(work: source, categoryID: 3).mode == .page, "Category overrides global")
        store.saveWork(.init(mode: .parallel, selectedGroupIDs: ["otzaria|rashi"], commentaryFontSize: 24), work: source)
        try expect(store.resolve(work: sameWork, categoryID: 3).mode == .parallel, "Work overrides category independently of section position")
        try expect(store.resolve(tab: .init(mode: .book), work: source, categoryID: 3).mode == .book, "Explicit tab overrides every preset")
        try expect(store.resolve(work: otherSource, categoryID: 3).mode == .integrated &&
            store.resolve(work: embedded, categoryID: 3).mode == .integrated, "Work/category identities are isolated across all three backends")
        let freshStore = LibraryStudyLayoutDefaults(defaults: defaults, storageKey: key)
        try expect(freshStore.resolve(work: source, categoryID: 3).selectedGroupIDs == ["otzaria|rashi"], "Work preset survives a fresh store instance")
        store.removeWork(source)
        try expect(store.resolve(work: source, categoryID: 3).mode == .page, "Removing a work override reveals category preference")
        for index in 0..<132 {
            store.saveWork(.init(mode: .integrated), work: .init(backend: .otzaria,
                workKey: "book:\(index)", position: .legacyLine(0)))
        }
        for index in 0..<68 { store.saveCategory(.init(mode: .page), backend: .otzaria, categoryID: index) }
        let stored = try JSONSerialization.jsonObject(with: defaults.data(forKey: key)!) as! [String: Any]
        try expect((stored["works"] as? [Any])?.count == 128 && (stored["categories"] as? [Any])?.count == 64,
            "Preset storage has finite work/category budgets")
        defaults.set(Data("not-json".utf8), forKey: "invalid")
        let invalidStore = LibraryStudyLayoutDefaults(defaults: defaults, storageKey: "invalid")
        try expect(invalidStore.resolve(work: source, categoryID: 3) == initial, "Unreadable optional defaults preserve a usable reader")
        print("PASS \(checks) study layout preference/session checks")
    }
    struct CheckFailure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }
}
