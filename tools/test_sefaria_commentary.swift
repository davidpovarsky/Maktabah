import Foundation

// Only text.load is under test. No relationship request should reach another provider.
struct SefariaEmbeddedRelationshipsAdapter {
    static let shared = Self()
    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        throw LibraryBackendError.capabilityUnavailable
    }
}

@main @MainActor
enum CommentaryTests {
    static var failures = 0

    static func check(_ condition: Bool, _ name: String) {
        if !condition { failures += 1 }
        print(condition ? "PASS" : "FAIL", name)
    }

    static func place(_ work: String, _ address: String, _ backend: BackendID = .sefaria) -> TextLocator {
        TextLocator(backend: backend, workKey: work, position: .canonicalRef("\(work) \(address)"))
    }

    static func v3(_ work: String, _ address: String, _ text: String,
                   prev: String? = nil, next: String? = nil, translation: String? = nil, schema: String = "") throws -> LibraryTextSection {
        let other = translation.map { ",{\"versionTitle\":\"English\",\"language\":\"en\",\"text\":\($0)}" } ?? ""
        let json = """
        {\(schema)"indexTitle":"\(work)","ref":"\(work) \(address)","sectionRef":"\(work) \(address)",
         "prev":\(prev.map { "\"\(work) \($0)\"" } ?? "null"),"next":\(next.map { "\"\(work) \($0)\"" } ?? "null"),
         "versions":[{"versionTitle":"Source","language":"he","isSource":true,"text":\(text)}\(other)]}
        """
        let dto = try JSONDecoder().decode(SefariaTextsV3DTO.self, from: Data(json.utf8))
        return dto.section(origin: .remote).asLibrarySection()
    }

    static func open(_ locator: TextLocator, from answers: [LibraryTextSection]) async throws
        -> (section: LibraryTextSection, focus: LibraryRenderedSegment?, reads: [TextLocator]) {
        let destination = ReaderDestinationResolver.resolve(locator: locator).destination
        var reads: [TextLocator] = []
        let section = try await ReaderDestinationResolver.loadSection(for: destination) { target in
            reads.append(target)
            guard let answer = answers.first(where: { $0.locator == target }) else {
                throw LibraryBackendError.unavailableOffline
            }
            return answer
        }
        let model = LibraryReaderRenderModel(section: section, preferredMode: .source, focus: destination.focusLocator)
        return (section, model.renderedSegment(for: destination.focusLocator), reads)
    }

    static func embeddedHit() async throws {
        let transport = MobileFixtureTransport()
        let bridge = SefariaJSRPCBridge.shared
        await bridge.setTransport(transport)
        await bridge.notifyListenersActive(true)
        let event = SefariaRPCEvent(event: "ready", sequence: 1, backendID: "sefariaEmbedded")
        await bridge.handleIncomingEvent(jsonString: String(decoding: try JSONEncoder().encode(event), as: UTF8.self))

        let work = "Rashi on Berakhot"
        let hit = place(work, "15b:21:2", .sefariaEmbedded)
        let destination = ReaderDestinationResolver.resolve(locator: hit).destination
        for origin in ["offline", "remote"] {
            let section = try await ReaderDestinationResolver.loadSection(for: destination) { target in
                // The mobile endpoint answers a bare page with only the first group.
                let body = target == place(work, "15b:21", .sefariaEmbedded)
                    ? #"{"sectionRef":"Rashi on Berakhot 15b:21","content":[{"he":"א"},{"he":"הזרע ומוציא הולד"},{"he":"ג"}]}"#
                    : #"{"sectionRef":"Rashi on Berakhot 15b:1","content":[{"he":"ראשון"}]}"#
                await transport.select(.body("""
                    {"origin":"\(origin)","textContent":\(body)}
                    """))
                return try await SefariaEmbeddedTextAdapter.shared.section(at: target)
            }
            let rendered = LibraryReaderRenderModel(section: section, preferredMode: .source)
            let focus = rendered.renderedSegment(for: destination.focusLocator)
            let methods = await transport.methods()
            check(destination.sectionLocator == place(work, "15b:21", .sefariaEmbedded)
                  && focus?.locator == hit && focus?.segment.primaryText == "הזרע ומוציא הולד"
                  && section.origin.rawValue == origin && methods == ["text.load"], "mobile \(origin) keeps exact hit")
        }
    }

    static let chapterSchema = #""textDepth":3,"sectionNames":["Chapter","Verse","Comment"],"addressTypes":["Perek","Pasuk","Integer"],"isDependant":true,"#
    static let dafSchema = #""textDepth":3,"sectionNames":["Daf","Line","Comment"],"addressTypes":["Talmud","Integer","Integer"],"isDependant":true,"#
    static let mishnahSchema = #""textDepth":3,"sectionNames":["Chapter","Mishnah","Comment"],"addressTypes":["Perek","Mishnah","Integer"],"isDependant":true,"#

    static func structureChecks() async throws {
        for (work, address, next, schema) in [
            ("Rashi on Shabbat", "2a", "2b", dafSchema),
            ("Tosafot on Berakhot", "2a", "2b", dafSchema),
            ("Ramban on Genesis", "1", "2", #""isComplex":true,"# + chapterSchema),
            ("Ibn Ezra on Exodus", "1", "2", chapterSchema),
            ("Rashi on Exodus", "1", "2", chapterSchema),
            ("Bartenura on Mishnah Berakhot", "1", "2", mishnahSchema),
            ("New Commentary on Mishnah Peah", "1", "2", mishnahSchema)
        ] {
            let page = try v3(work, address, #"[["first","second"],["last"]]"#, next: next + ":1", schema: schema)
            let group = try v3(work, address + ":1", #"["first","second"]"#, schema: schema)
            let hit = place(work, address + ":1:1")
            let result = try await open(hit, from: [group, page])
            check(result.reads == [page.locator] && result.focus?.locator == hit &&
                  result.section.segments.map(\.primaryText) == ["first", "second", "last"] &&
                  result.section.next == place(work, next), "\(work) verified single page read")
            let contents = try await open(group.locator, from: [group, page])
            check(contents.section.locator == page.locator && contents.focus?.locator == hit,
                  "\(work) group in contents opens the page")
        }
        let meiri = "Meiri on Berakhot"
        let line = place(meiri, "2a:2")
        let flat = try v3(meiri, "2a", #"["first","second"]"#, next: "2b",
            schema: #""textDepth":2,"sectionNames":["Talmud","Integer"],"addressTypes":["Talmud","Integer"],"isComplex":true,"#)
        var passageReads = [TextLocator]()
        let opened = try await ReaderDestinationResolver.loadSection(for: ReaderDestinationResolver.resolve(locator: line).destination) {
            passageReads.append($0)
            return flat
        }
        check(passageReads == [line] && opened.next == place(meiri, "2b") && opened.segments.last?.locator == line,
              "Meiri depth two keeps its original passage read")

        let work = "Study on Literature"
        let child = try v3(work, "1:2", #"["correct"]"#)
        for (kind, schema) in [
            ("non-commentary", #""textDepth":3,"sectionNames":["Volume","Chapter","Paragraph"],"#),
            ("depth four", #""textDepth":4,"#),
            ("wrong address types", #""textDepth":3,"addressTypes":["Perek","Pasuk","Talmud"],"#),
            ("independent work", #""isDependant":false,"#)
        ] {
            let page = try v3(work, "1", #"[["first"],["wrong"]]"#, next: "1:3", schema: schema)
            let result = try await open(place(work, "1:2:1"), from: [page, child])
            check(result.reads == [page.locator, child.locator] && result.focus?.segment.primaryText == "correct"
                  && page.next == place(work, "1:3"), "\(kind) falls back and retains original neighbors")
        }
        let comma = "Commentary on Exodus, Appendix"
        let appendix = try v3(comma, "1:2", #"["correct"]"#)
        let direct = try await open(place(comma, "1:2:1"), from: [appendix])
        check(direct.reads == [appendix.locator], "comma title keeps original group")
        let ordinary = try v3("Collected Works", "1:2", #"["correct"]"#)
        let other = try await open(place("Collected Works", "1:2:1"), from: [ordinary])
        check(other.reads == [ordinary.locator], "unrelated depth three work keeps original group")

        let candidate = place(work, "1")
        let wrong = try v3(work, "2", #"[["wrong"]]"#, schema: chapterSchema)
        var reads = [TextLocator]()
        let destination = ReaderDestinationResolver.resolve(locator: place(work, "1:2:1")).destination
        let result = try await ReaderDestinationResolver.loadSection(for: destination) { ref in
            reads.append(ref)
            return ref == candidate ? wrong : child
        }
        check(result.locator == child.locator && reads == [candidate, child.locator], "wrong page is never accepted")

        let earlier = try v3("Rashi on Genesis", "1", #"[["א",""]]"#,
            translation: #"[["one","hidden"]]"#, schema: chapterSchema)
        let quiet = LibraryReaderRenderModel(section: earlier, preferredMode: .source)
        check(!quiet.text.contains("hidden"), "source mode keeps holes in a group with source text")
        let mixed = try v3("Bartenura on Mishnah Berakhot", "1", #"[["א","",""],[]]"#,
            translation: #"[["one","two","three"],["four"]]"#, schema: mishnahSchema)
        let hit = place(mixed.locator.workKey, "1:1:2")
        for mode in [LibraryReaderTextMode.source, .translation, .both] {
            let page = LibraryReaderRenderModel(section: mixed, preferredMode: mode, focus: hit)
            let visible = page.renderedSegments.map(\.locator)
            let expected = (mode == .source ? ["1:1:1","1:1:2","1:2:1"] : ["1:1:1","1:1:2","1:1:3","1:2:1"])
            check(visible == expected.map { place(mixed.locator.workKey, $0) } && page.renderedSegment(for: hit) != nil,
                  "only the hit overrides group language in \(mode)")
        }
        let cachedGroup = try v3(mixed.locator.workKey, "1:1", #"["א","",""]"#,
            translation: #"["one","two","three"]"#, schema: mishnahSchema)
        let offline = LibraryReaderRenderModel(section: cachedGroup, preferredMode: .source, focus: hit)
        check(offline.commentaryFocus(in: cachedGroup.locator, requested: hit) == hit &&
              offline.text.contains("two") && !offline.text.contains("three"), "cached group retains only its hit")
        let normal = LibraryReaderRenderModel(section: mixed, preferredMode: .source)
        check(normal.renderedSegments.map(\.segment.primaryText) == ["א", ""] && normal.text.contains("four"),
              "ordinary source mode substitutes only a whole missing group")
    }

    static func publicationChecks() async throws {
        let work = "Rashi on Genesis"
        let page = try v3(work, "1", #"[["before"],["שלום שלום","end"]]"#)
        let group = try v3(work, "1:2", #"["שלום שלום","end"]"#)
        let hit = place(work, "1:2:1")
        let model = LibraryReaderRenderModel(section: page, preferredMode: .source)
        let old = LibraryReaderRenderModel(section: group, preferredMode: .source)
        let legacy = LibraryReaderDestination(sectionLocator: group.locator, focusLocator: hit)
        let request = ReaderDestinationResolver.resolve(locator: hit).destination
        check(ReaderDestinationResolver.witnessedSection(page, model: model, destination: legacy) == group.locator &&
              ReaderDestinationResolver.witnessedSection(group, model: old, destination: request) == page.locator,
              "route receipts retain the authorized spelling in both directions")
        check(ReaderDestinationResolver.inheritedFocus(for: page.locator, current: request, model: model) == nil,
              "explicit page selection leaves the old hit")
        check(ReaderDestinationResolver.inheritedFocus(for: page.locator, current: request, model: old) == nil,
              "explicit page selection clears focus even with only a group cached")
        let missing = place(work, "1:2:3")
        let leaf = try v3(work, "1:2:3", #"["reachable"]"#)
        let retry = try await open(missing, from: [group, leaf])
        let target = ReaderDestinationResolver.resolve(locator: missing).destination
        check(retry.reads == [page.locator, group.locator, missing] && retry.section.locator == missing &&
              ReaderDestinationResolver.verifiedFallback(retry.section, requested: page.locator, destination: target),
              "an incomplete parent retries and publishes the exact passage")
        let parent = try await open(missing, from: [group])
        check(ReaderDestinationResolver.verifiedFallback(parent.section, requested: page.locator, destination: target) &&
              ReaderDestinationResolver.witnessedSection(parent.section, model: old, destination: target) == group.locator,
              "exhausted retry displays its own parent without witnessing a missing comment")
        var state = ReaderState()
        state.currentID = -99
        state.currentLocator = place("Deep on Work", "1:2:1")
        state.scrollPosition = .init(x: 0, y: 100)
        state.selectedRange = NSRange(location: 5, length: 1)
        let restored = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(state))
        check(restored == state && restored.coordinateOwner == -99, "unverified depth keeps saved coordinates")
        state.currentID = nil
        let noID = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(state))
        check(noID == state, "unverified depth without a content ID retains both coordinates")
        let rows = ["1","1:2","1:3"].enumerated().map {
            LibraryNavigationItem(locator: place("Deep on Work", $0.element), title: "row", index: $0.offset)
        }
        check(ReaderBackendPagingCoordinator.findCurrentIndex(currentLocator: state.currentLocator!, in: rows) == 0,
              "unverified depth keeps original contents matching")

        func mark(_ range: NSRange, _ context: String, owner: Int = -42) -> Annotation {
            Annotation(id: 10, bkId: -7, contentId: owner, range: range, rangeDiacritics: range,
                colorHex: "#ffffff", type: .highlight, note: "note", createdAt: 1, context: context,
                page: 1, part: 1, backendLocator: hit)
        }
        let hole = try v3(work, "1:2", #"["","שלום שלום"]"#, translation: #"["X",""]"#)
        let full = try v3(work, "1", #"[["before"],["","שלום שלום"]]"#, translation: #"[[],["X",""]]"#)
        let plain = LibraryReaderRenderModel(section: hole, preferredMode: .source)
        let savedRange = (plain.text as NSString).range(of: "שלום", options: .backwards)
        var saved = mark(savedRange, "שלום")
        saved.backendLocator = place(work, "1:2:2")
        for unit in [hole, full] {
            let focused = LibraryReaderRenderModel(section: unit, preferredMode: .source, focus: hit)
            let marks = CrossBackendAnnotationResolver.annotations(forBookID: -7, contentID: unit.isCommentaryPage ? -9 : -42,
                text: focused.text, locator: unit.locator, renderModel: focused, repository: .init(rows: [saved]))
            let secondWord = (focused.text as NSString).range(of: "שלום", options: .backwards)
            check(marks.count == 1 && marks.first?.rangeDiacritics == secondWord,
                  "inserted fallback cannot move the second word to the first in \(unit.displayRef)")
            let jump = CrossBackendAnnotationResolver.scrollTarget(saved, model: focused, pageID: unit.isCommentaryPage ? -9 : -42)
            check(jump?.rangeDiacritics == secondWord, "jump targets the same repeated word in \(unit.displayRef)")
            if unit.isCommentaryPage {
                let normal = LibraryReaderRenderModel(section: full, preferredMode: .source)
                let raw = (normal.text as NSString).range(of: "שלום", options: .backwards)
                var pageMark = mark(raw, "שלום", owner: -9)
                pageMark.backendLocator = saved.backendLocator
                check(CrossBackendAnnotationResolver.commentaryMark(pageMark, page: full.locator, pageID: -9,
                      model: focused, registered: full.locator) == nil, "hide an ambiguous page offset after a focus insertion")
            }
            var edit = saved
            edit.range = secondWord
            edit.rangeDiacritics = secondWord
            edit.note = "draft"
            var synced = saved
            synced.lastModified = 500
            synced.tags = ["new"]
            let store = CommentaryEditStore(synced)
            let reader = CommentaryEditReader(annotationStore: store, currentBook: .init(id: -7, book: work),
                backendSection: unit, backendRenderModel: focused, currentContentId: unit.isCommentaryPage ? -9 : -42,
                contentText: focused.text)
            try reader.updateAnnotation(edit)
            check(store.sent?.range == saved.range && store.sent?.rangeDiacritics == saved.rangeDiacritics &&
                  store.sent?.note == edit.note, "reader delivers original coordinates for \(unit.displayRef)")
            let result = CrossBackendAnnotationResolver.commentaryEdit(edit, original: synced)
            check(result?.note == edit.note && result?.range == saved.range && result?.rangeDiacritics == saved.rangeDiacritics,
                  "a sync during an edit retains the draft and stored ranges in \(unit.displayRef)")
        }
        var foreign = mark(savedRange, "שלום שלום", owner: 42)
        foreign.backendLocator = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(42))
        let recovered = CrossBackendAnnotationResolver.annotations(forBookID: -7, contentID: -9,
            text: model.text, locator: page.locator, renderModel: model, repository: .init(rows: [foreign]))
        check(recovered.first?.rangeDiacritics == model.renderedSegments[1].visualRange,
              "verified equivalent work retains a unique cross-library highlight")
        let cleaned = mark(NSRange(location: 0, length: 7), "See § 3")
        check(CrossBackendAnnotationResolver.canDraw(cleaned, at: NSRange(location: 0, length: 6), in: "See  3"),
              "the drawing check uses the same cleaning as the renderer")
        let second = (old.text as NSString).range(of: "שלום", options: .backwards)
        let spanning = NSUnionRange(old.renderedSegments[0].visualRange, old.renderedSegments[1].visualRange)
        for range in [second, spanning] {
            let quote = (old.text as NSString).substring(with: range)
            let stored = mark(range, quote)
            let shown = CrossBackendAnnotationResolver.commentaryMark(stored, page: page.locator, pageID: -9,
                model: model, registered: group.locator)
            let expected = NSRange(location: model.renderedSegments[1].range.location + range.location, length: range.length)
            check(shown?.rangeDiacritics == expected && shown?.contentId == -42,
                  "group-relative selection survives repeated or spanning quote \(range)")
            let jump = CrossBackendAnnotationResolver.scrollTarget(stored, model: model, pageID: -9)
            check(jump?.rangeDiacritics == expected && jump?.contentId == -9 && stored.contentId == -42,
                  "global note jump uses display coordinates only \(range)")
        }
        for context in ["", "   ", "\u{202B}"] {
            let stored = mark(second, context)
            let visible = CrossBackendAnnotationResolver.commentaryMark(stored, page: page.locator, pageID: -9,
                model: model, registered: group.locator)
            check((visible != nil) == context.isEmpty, "empty context retains offsets, blank context draws nothing")
        }
        let sparse = try v3(work, "1", #"[["א",""],["target!"]]"#, translation: #"[["one","ABC"],[]]"#)
        let source = LibraryReaderRenderModel(section: sparse, preferredMode: .source)
        let shifted = LibraryReaderRenderModel(section: sparse, preferredMode: .source, focus: place(work,"1:1:2"))
        let pm = mark((source.text as NSString).range(of: "target"), "target", owner: -9)
        let events: [AnnotationEvent] = [.added(pm), .updated(pm), .batchAdded([pm]), .batchUpdated([pm])]
        let safe = CrossBackendAnnotationResolver.commentaryMark(pm, page: sparse.locator, pageID: -9,
            model: shifted, registered: sparse.locator)
        check(!CrossBackendAnnotationResolver.canDraw(pm, at: pm.range, in: shifted.text) &&
              CrossBackendAnnotationResolver.canDraw(pm, at: pm.range, in: source.text),
              "the final drawing boundary rejects a stale range over ABC")
        check(events.allSatisfy(\.requiresCommentaryRefresh) &&
              safe?.rangeDiacritics == (shifted.text as NSString).range(of: "target") && pm.range != safe?.range,
              "tag, edit and sync events require projection into the current display")
    }

    static func mixedPageCredits() throws {
        let work = "Bartenura on Mishnah Berakhot"
        let ref = work + " 1"
        guard let rule = DefaultEditionPolicy.choices(for: place(work, "1:1")).first(where: { $0.role == .source })
        else { throw LibraryBackendError.invalidResponse("Missing source rule for " + ref) }
        // The first group passes. The short second group keeps its source and a different translation.
        let versions: [[String: Any]] = [
            ["versionTitle": rule.selection.title, "language": "he", "license": rule.license,
             "text": [Array(repeating: "חדש", count: rule.expectedCount), ["חסר"]]],
            ["versionTitle": "Current", "language": "he", "license": "Copyright", "text": [["א"], ["ב"]]],
            ["versionTitle": "First", "language": "en", "license": "CC0", "text": [["one"], []]],
            ["versionTitle": "Second", "language": "en", "license": "CC-BY", "text": [[], ["two"]]]
        ]
        let data = try JSONSerialization.data(withJSONObject: versions)
        let section = SefariaSection(ref: ref, heRef: nil, sectionRef: ref, indexTitle: work, next: nil, prev: nil,
            versions: try JSONDecoder().decode([SefariaVersion].self, from: data), linksBySegment: [],
            origin: .remote)
        let chosen = section.asLibrarySection(selected: .init(title: "Current", language: "he"))
        check(chosen.segments.map(\.primaryText) == ["א", "ב"]
              && chosen.segments.compactMap(\.translation) == ["one", "two"]
              && chosen.segments.last?.translationCredit?.title == "Second",
              "a chosen source keeps the first nonempty translation in each group")
        let page = section.asLibrarySection()
        let model = LibraryReaderRenderModel(section: page, preferredMode: .both)
        let sources = [rule.selection.title, "Current"]
        let translations = ["First", "Second"]
        check(page.segments.count == rule.expectedCount + 1 && page.segments.last?.primaryText == "ב"
              && page.segments.dropLast().allSatisfy { $0.sourceCredit?.title == rule.selection.title }
              && page.segments.last?.sourceCredit?.rawLicense == "Copyright",
              "every source segment credits its verified or retained edition")
        check(page.credits(mode: .source).compactMap(\.title) == sources
              && page.credits(mode: .translation).compactMap(\.title) == translations
              && page.credits(mode: .both).map(\.title) == (sources + translations).map(Optional.some)
              && page.credits(mode: .both).map(\.rawLicense) == [rule.license, "Copyright", "CC0", "CC-BY"],
              "two groups name both sources and both translations once with their own licences")
        for index in 0...1 {
            let locator = place(work, "1:\(index + 1):1")
            let row = model.renderedSegment(for: locator)?.segment
            let correction = page.displayedTextVersion(for: locator, in: model)
            check(row?.sourceCredit?.title == sources[index] && row?.translationCredit?.title == translations[index]
                  && correction?.title == sources[index] && correction?.credit == row?.sourceCredit,
                  "correction uses the displayed source for group \(index + 1)")
        }
        var missing = page.segments
        missing[0].translationCredit = nil
        let incomplete = LibraryTextSection(locator: page.locator, displayRef: ref, heRef: nil, segments: missing,
            previous: nil, next: nil, versions: page.versions, links: [], origin: .diskCache)
        check(incomplete.credits(mode: .translation).map(\.title) == [nil, "Second"],
              "an absent segment credit cannot borrow another translation from the page")
    }

    static func editionChecks() async throws {
        try mixedPageCredits()
        let malbim = "Malbim on Jonah"
        let bartenura = "Bartenura on Mishnah Berakhot"
        let ibnEzra = "Ibn Ezra on Leviticus"
        func page(_ work: String, counts: [Int], selected: LibraryTextVersionSelection? = nil,
                  license: String? = nil) throws -> LibraryTextSection {
            let locator = place(work, "1")
            guard let rule = DefaultEditionPolicy.pageChoices(for: locator).first else {
                throw LibraryBackendError.invalidResponse("Missing bundled rule for " + work)
            }
            let language = rule.selection.language
            let current = counts.map { _ in [language == "he" ? "ישן" : "present"] }
            let listed = counts.map { Array(repeating: language == "he" ? "חדש" : "listed", count: $0) }
            let versions: [[String: Any]] = [
                ["versionTitle": rule.selection.title, "language": language, "license": license ?? rule.license, "text": listed],
                ["versionTitle": "Current", "language": language, "license": "Copyright", "text": current]
            ]
            let data = try JSONSerialization.data(withJSONObject: versions)
            return SefariaSection(ref: work + " 1", heRef: nil, sectionRef: work + " 1", indexTitle: work,
                next: work + " 2:1", prev: nil, versions: try JSONDecoder().decode([SefariaVersion].self, from: data),
                linksBySegment: [], origin: .remote).asLibrarySection(selected: selected)
        }

        let counts = [10, 5, 4, 8, 3]
        let all = try page(bartenura, counts: counts)
        check(all.segments.count == 30 && all.segments.allSatisfy { $0.primaryText == "חדש" }
            && DefaultEditionPolicy.isPreferred(all) && all.next == place(bartenura, "2"),
            "five Bartenura groups pass independently and turn by chapter")
        let partial = try page(bartenura, counts: [10, 4, 4, 8, 3])
        check(!DefaultEditionPolicy.isPreferred(partial) && partial.segments.count == 26
            && partial.segments[10].primaryText == "ישן" && partial.segments[11].locator == place(bartenura, "1:3:1")
            && partial.credits(mode: .source).map(\.title) == ["On Your Way", "Current"],
            "a short group keeps only its own present source and credit")
        let changed = try page(bartenura, counts: counts, license: "Copyright")
        check(!DefaultEditionPolicy.isPreferred(changed) && changed.segments.allSatisfy { $0.primaryText == "ישן" },
              "licence drift fails every affected group")
        let chosen = try page(bartenura, counts: counts, selected: .init(title: "Current", language: "he"))
        check(chosen.segments.count == 5 && chosen.credits(mode: .source).map(\.title) == ["Current"],
              "the selected edition owns every group")
        let english = try page(ibnEzra, counts: [1, 2, 4])
        check(english.segments.compactMap(\.translation) == ["listed", "listed", "listed", "present"]
            && english.segments.last?.translationCredit?.rawLicense == "Copyright",
            "Ibn Ezra uses each verse's translation count")
        let jonah = try page(malbim, counts: Array(repeating: 1, count: 15))
        let model = LibraryReaderRenderModel(section: jonah, preferredMode: .translation)
        check(jonah.segments.compactMap(\.translation) == ["listed"] + Array(repeating: "present", count: 14)
            && jonah.credits(mode: .translation).map(\.title) == ["Sefaria Community Translation", "Current"]
            && DefaultEditionPolicy.isPreferred(jonah), "one audited and fourteen unchanged Malbim groups credit both translations once")
        let search = LibraryTextVersionIntent(searchBackend: .sefaria, title: "Current", language: "en", workKey: malbim)
        let hit = try await open(place(malbim, "1:1:1"), from: [jonah])
        let groupHit = try await open(place(malbim, "1:1"), from: [jonah])
        check(search == .providerDefault && hit.focus?.segment.translation == "listed"
              && hit.reads == [jonah.locator] && groupHit.reads == hit.reads,
              "a listed hit keeps its address even when the indexed words are absent")
        let mixed = try v3(malbim, "1", #"[["א",""],["ב"]]"#, translation: #"[["one","two"],["three"]]"#)
        let focus = LibraryReaderRenderModel(section: mixed, preferredMode: .source, focus: place(malbim, "1:1:2"))
        check(mixed.credits(mode: .source).map(\.title) == ["Source"]
            && mixed.credits(mode: .source, rendered: focus).map(\.title) == ["Source", "English"],
            "only visible translations appear in the focused page credits")
        let sparse = #"""
        [{"versionTitle":"Current","language":"en","text":[["old","gap","more"]]},
         {"versionTitle":"Sefaria Community Translation","language":"en","license":"CC0","text":[[null,"listed"]]}]
        """#
        let versions = try JSONDecoder().decode([SefariaVersion].self, from: Data(sparse.utf8))
        let holes = SefariaSection(ref: malbim + " 1", heRef: nil, sectionRef: malbim + " 1", indexTitle: malbim,
            next: nil, prev: nil, versions: versions, linksBySegment: [], origin: .remote).asLibrarySection()
        check(holes.segments.map(\.locator) == [place(malbim, "1:1:2")] && holes.segments.first?.translation == "listed",
            "verified translation holes stay empty at their original addresses")
        let range = NSRange(location: 100, length: 7)
        func mark(_ id: Int64, _ ref: String, _ quote: String) -> Annotation {
            Annotation(id: id, bkId: -7, contentId: -8, range: range, rangeDiacritics: range,
                colorHex: "#ffff00", type: .highlight, note: "saved", createdAt: 1, context: quote,
                page: 1, part: 1, backendLocator: place(malbim, ref))
        }
        let stored = mark(1, "1:2:1", "present")
        let wrong = mark(2, "1:1:1", "present")
        let marks = CrossBackendAnnotationResolver.resolution(forBookID: -7, contentID: -9, text: model.text,
            locator: jonah.locator, renderedSegments: model.renderedSegments, renderModel: model,
            repository: .init(rows: [stored, wrong, mark(3, "1:1", "listed"), mark(4, "2:1:1", "listed")]))
        check(marks.placed.map(\.id) == [1] && marks.unplaced.map(\.id) == [2, 3]
            && CrossBackendAnnotationResolver.scrollTarget(wrong, model: model, pageID: -9) == nil,
            "count withheld group notes on this page without following their words to another verse")
        let group = try v3(malbim, "1:1", #"["א"]"#, translation: #"["listed"]"#)
        for unit in [jonah, group] {
            let rendered = LibraryReaderRenderModel(section: unit, preferredMode: .translation)
            let chapter = mark(7, unit.isCommentaryPage ? "1" : "1:1", unit.isCommentaryPage ? "\u{202B}" : " ")
            let repository = AnnotationRepository(rows: [chapter, wrong])
            for text in [rendered.text, "stale"] {
                let result = CrossBackendAnnotationResolver.resolution(forBookID: -7, contentID: -8, text: text,
                    locator: unit.locator, renderedSegments: rendered.renderedSegments, renderModel: rendered, repository: repository)
                check(result.placed.isEmpty && result.unplaced == [wrong],
                    "only the unmatched quote counts on \(unit.displayRef) with \(text == rendered.text ? "current" : "stale") text")
            }
            let saved = try repository.getAnnotations(bkId: -7, contentId: -8)
            check(saved == [chapter, wrong], "both notes retain saved text and coordinates on \(unit.displayRef)")
        }
        guard var edit = marks.placed.first else { throw LibraryBackendError.invalidLocator }
        edit.note = "edited"
        let store = CommentaryEditStore(stored)
        let book = BooksData(id: -7, book: malbim, backendLocator: jonah.locator)
        var reader = CommentaryEditReader(annotationStore: store, currentBook: book,
            backendSection: jonah, backendRenderModel: model, currentContentId: -9, contentText: model.text)
        try reader.updateAnnotation(edit)
        check(store.sent?.range == range && store.sent?.rangeDiacritics == range && store.sent?.context == stored.context
              && store.sent?.note == "edited", "editing a listed group on a joined page retains both stored ranges")
        let target = place(malbim, "1:1:1")
        check(reader.searchTextVersion(for: target, title: "Hit", language: "en") == .providerDefault,
              "in-tab search without a choice keeps the audited default")
        reader.selectedTextVersion = .init(title: "Reader", language: "en")
        check(reader.searchTextVersion(for: target, title: "Hit", language: "en").resolved(preserving: reader.selectedTextVersion)
              == reader.selectedTextVersion, "a search in the same tab keeps the explicit edition")
        check(reader.searchTextVersion(for: place(ibnEzra, "1:1:1"), title: "Hit", language: "en") == .providerDefault
            && reader.searchTextVersion(for: place(malbim, "1:1:1", .sefariaEmbedded), title: "Hit", language: "en") == .providerDefault,
              "a different work or backend does not inherit a tab edition")

        func globalIntent(_ hit: TextLocator, id: Int = -7) -> LibraryTextVersionIntent {
            let search = CommentaryGlobalSearch(item: (hit, "Hit", "en"), manager: .init(openTabs: [(book, reader)]))
            return search.textVersionIntent(for: .init(id: id, book: hit.workKey, backendLocator: hit))
        }
        check(globalIntent(target).resolved(preserving: reader.selectedTextVersion) == reader.selectedTextVersion,
              "global search reopens the listed tab with its chosen or restored edition")
        check(globalIntent(target, id: -99).resolved(preserving: nil) == nil,
              "a new tab does not inherit the active tab's edition or the listed hit's version")
        check(globalIntent(place(ibnEzra, "1:1:1")).resolved(preserving: reader.selectedTextVersion) == nil
            && globalIntent(place(malbim, "1:1:1", .sefariaEmbedded)).resolved(preserving: reader.selectedTextVersion) == nil,
              "a shared numeric book ID cannot transfer an edition to another work or backend")
        check(globalIntent(place("Rashi on Genesis", "1:1:1")) == .exact(.init(title: "Hit", language: "en"))
            && globalIntent(place("Rashi on Genesis", "1:1:1", .sefariaEmbedded)) == .providerDefault,
              "global search keeps the previous search intents outside the table")

        let partialTranslation = try v3(malbim, "1", #"[["א"],["ב"]]"#, translation: #"[["one"],[]]"#)
        let translated = LibraryReaderRenderModel(section: partialTranslation, preferredMode: .translation)
        check(translated.mode == .translation && translated.text.contains("ב")
            && partialTranslation.displayedTextVersion(for: place(malbim, "1:2:1"), in: translated)?.title == "Source"
            && partialTranslation.displayedTextVersion(for: target, in: translated) == nil,
              "translation mode reports the source only where the source is drawn")

        let folio = try v3("Berakhot", "2a", #"["שלום"]"#)
        let rendered = LibraryReaderRenderModel(section: folio, preferredMode: .source)
        var empty = mark(5, "1:1:1", "")
        empty.backendLocator = place("Berakhot", "2a:1")
        var punctuation = mark(6, "1:1:1", "׃")
        punctuation.backendLocator = empty.backendLocator
        let unresolved = CrossBackendAnnotationResolver.resolution(forBookID: -7, contentID: -8, text: rendered.text,
            locator: folio.locator, renderedSegments: rendered.renderedSegments, renderModel: rendered,
            repository: .init(rows: [empty, punctuation]))
        check(unresolved.placed.isEmpty, "a listed segment without words cannot use saved offsets")
        check(unresolved.unplaced.isEmpty, "empty and punctuation-only contexts do not count as unmatched quotes")

        let mishnah = try v3("Mishnah Berakhot", "1", #"["שלום"]"#)
        let lines = LibraryReaderRenderModel(section: mishnah, preferredMode: .source)
        empty.backendLocator = place("Mishnah Berakhot", "1:1")
        punctuation.backendLocator = empty.backendLocator
        let anchored = CrossBackendAnnotationResolver.resolveSegments([empty, punctuation], in: lines.text,
            renderedSegments: lines.renderedSegments)
        check(anchored.placed.isEmpty && anchored.unplaced.isEmpty,
              "unquoted Mishnah notes are neither drawn nor counted")
    }

    static func otzariaMarkChecks() {
        func line(_ number: Int, at offset: Int, credit: LibraryTextCredit?) -> LibraryRenderedSegment {
            let locator = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(number))
            let segment = LibraryTextSegment(locator: locator, heRef: nil, primaryText: "שלום", translation: nil, sourceCredit: credit)
            return LibraryRenderedSegment(rangeLocation: offset, rangeLength: 4, segment: segment)
        }
        let credit = LibraryTextCredit(title: MishnahEditionPolicy.edition.title, language: "he", role: .source)
        let first = line(10, at: 0, credit: credit)
        let second = line(11, at: 5, credit: credit)
        let range = first.range
        let mark = Annotation(id: 51, bkId: 7, contentId: 10, range: range, rangeDiacritics: range,
            colorHex: "#ffff00", type: .highlight, note: "saved", createdAt: 1, context: "",
            page: 1, part: 1, backendLocator: second.locator)
        func resolve(_ rows: [LibraryRenderedSegment]) -> CrossBackendAnnotationResolver.Resolution {
            CrossBackendAnnotationResolver.resolution(forBookID: 7, contentID: 10, text: "שלום\nשלום",
                locator: first.locator, renderedSegments: rows, repository: .init(rows: [mark]))
        }
        let mishnah = resolve([first, second])
        check(mishnah.placed.isEmpty && mishnah.unplaced.isEmpty,
              "an unquoted Otzaria Mishnah mark on line 11 cannot draw at saved offsets on line 10 or count")
        let ordinary = resolve([line(10, at: 0, credit: nil), line(11, at: 5, credit: nil)])
        check(ordinary.placed == [mark] && ordinary.unplaced.isEmpty,
              "ordinary Otzaria text keeps its original legacy offset placement")
    }

    static func interruptedReads() async throws {
        let work = "Rashi on Genesis"
        let page = try v3(work, "1", #"[["other"]]"#)
        let group = try v3(work, "1:2", #"["other"]"#)
        let hit = place(work, "1:2:2")
        let destination = ReaderDestinationResolver.resolve(locator: hit).destination
        for target in [group.locator, hit] {
            for stale in [true, false] {
                do {
                    _ = try await ReaderDestinationResolver.loadSection(for: destination) { locator in
                        if locator == target {
                            if stale { throw LibraryBackendError.staleRequest }
                            throw CancellationError()
                        }
                        return locator == page.locator ? page : group
                    }
                    check(false, "swallowed \(stale ? "stale request" : "cancellation") at \(target.position)")
                } catch LibraryBackendError.staleRequest {
                    check(stale, "stale request propagates at \(target.position)")
                } catch is CancellationError {
                    check(!stale, "cancellation propagates at \(target.position)")
                }
            }
        }
    }

    static func main() async throws {
        otzariaMarkChecks()
        try await interruptedReads()
        try await editionChecks()
        try await structureChecks()
        try await publicationChecks()
        let work = "Rashi on Berakhot"
        let hit = LibrarySearchHit(locator: place(work, "15b:21:2"), displayRef: "Rashi on Berakhot 15b:21:2",
                                   heRef: nil, snippet: "הזרע ומוציא הולד", score: nil)
        let group = #"["ראשון","הזרע ומוציא הולד","שלישי"]"#
        let inner = try v3(work, "15b:21", group, prev: "15b:20", next: "15b:22")
        let page = try v3(work, "15b", """
            [["א"],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],[],["לפני"],\(group),["אחרי"],[],[],[],[],[],[],["סוף"]]
            """, prev: "15a:25", next: "16a:1")
        let result = try await open(hit.locator, from: [inner, page])
        check(result.reads == [page.locator] && result.section.segments.map(\.primaryText) ==
              ["א", "לפני", "ראשון", hit.snippet, "שלישי", "אחרי", "סוף"], "one read opens 15b in order")
        check(result.focus?.locator == hit.locator && result.focus?.segment.primaryText == hit.snippet
              && result.section.segments.firstIndex { $0.locator == hit.locator } == 3, "exact hit within the page")
        check(result.section.segments.dropFirst(2).prefix(3).map(\.locator) == inner.segments.map(\.locator)
              && inner.segments.map(\.locator) == (1...3).map { place(work, "15b:21:\($0)") },
              "same annotation locators before and after grouping")
        for (direction, address, scroll) in [(ReaderPagingDirection.previous, "15a", ReaderScrollTarget.bottom),
                                             (.next, "16a", .top)] {
            let action = ReaderBackendPagingCoordinator.resolvePagingAction(direction: direction, isBackendBook: true,
                currentLocator: page.locator, backendSectionNext: page.next, backendSectionPrevious: page.previous,
                navigationItems: [])
            check(action == .loadBackendLocator(place(work, address), scrollTarget: scroll), "turn to whole \(address)")
        }

        let book = "Rashi on Genesis"
        let chapter = try v3(book, "1", #"[["א"],[],["ב","ג"]]"#, next: "2:2")
        let verse = try v3(book, "1:3", #"["ב","ג"]"#, schema: chapterSchema)
        let rashi = try await open(place(book, "1:3:2"), from: [verse, chapter])
        check(rashi.reads == [chapter.locator] && rashi.focus?.segment.primaryText == "ג"
              && rashi.section.next == place(book, "2"), "Rashi chapter, sparse verses and next chapter")

        for (title, address, next) in [("Genesis", "1", "2"), ("Berakhot", "15b", "16a")] {
            let flat = try v3(title, address, #"["א","ב"]"#, next: next)
            let line = try await open(place(title, address + ":2"), from: [flat])
            check(line.reads == [flat.locator] && line.focus?.segment.primaryText == "ב"
                  && line.section.next == place(title, next), "\(title) depth two unchanged")
        }
        let toc = ["1:1", "1:3", "2:2", "2:4"].enumerated().map { index, address in
            LibraryNavigationItem(locator: place(book, address), title: address, index: index)
        }
        func nextFromContents(_ address: String) -> ReaderPagingAction {
            ReaderBackendPagingCoordinator.resolvePagingAction(direction: .next, isBackendBook: true,
                currentLocator: place(book, address), backendSectionNext: nil, backendSectionPrevious: nil,
                navigationItems: toc, isCommentaryPage: chapter.isCommentaryPage)
        }
        check(nextFromContents("1") == .loadBackendLocator(place(book, "2"), scrollTarget: .top)
              && nextFromContents("2") == .noOpBoundaryReached, "contents fallback skips groups and stops at last page")

        let selfLink = ReaderBackendPagingCoordinator.resolvePagingAction(direction: .next, isBackendBook: true,
            currentLocator: chapter.locator, backendSectionNext: chapter.locator, backendSectionPrevious: nil,
            navigationItems: toc, isCommentaryPage: chapter.isCommentaryPage)
        check(selfLink == .loadBackendLocator(place(book, "2"), scrollTarget: .top), "self-link uses next chapter")
        let wholeComment = try await open(verse.locator, from: [verse, chapter])
        check(wholeComment.section.locator == chapter.locator && wholeComment.focus?.locator == place(book, "1:3:1"),
              "inner contents entry opens chapter at the first line of that comment")

        let meiri = "Meiri on Berakhot"
        let flat = try v3(meiri, "2a", #"["א","ב"]"#)
        let line = try await open(place(meiri, "2a:2"), from: [flat])
        check(line.focus?.segment.primaryText == "ב", "Meiri line")
        let tosafot = "Tosafot on Berakhot"
        let comment = try v3(tosafot, "2a:7", #"["א","ב"]"#)
        let narrowed = try v3(tosafot, "2a", #"["other"]"#)
        let fallback = try await open(comment.locator, from: [narrowed, comment])
        check(fallback.section.locator == comment.locator && fallback.focus?.locator == place(tosafot, "2a:7:1"),
              "Tosafot whole comment when the page lacks its lines")
        do {
            let cached = try await open(hit.locator, from: [inner])
            check(cached.focus?.locator == hit.locator, "older cached group remains readable offline")
        } catch { check(false, "older cached group remains readable offline") }
        let legacy = LibraryReaderDestination(sectionLocator: inner.locator, focusLocator: hit.locator)
        let requested = ReaderDestinationResolver.resolve(locator: hit.locator).destination
        let wrong = LibraryReaderDestination(sectionLocator: place(work, "15b:2"), focusLocator: hit.locator)
        let routed = try await ReaderDestinationResolver.loadSection(for: legacy) { $0 == page.locator ? page : inner }
        check(routed.locator == page.locator && ReaderDestinationResolver.normalized(legacy) == requested &&
              !ReaderDestinationResolver.isResolved(ReaderDestinationResolver.normalized(wrong)),
              "only a verified historical parent plus focus normalizes")
        let cached = try await open(hit.locator, from: [inner])
        let missing = LibraryReaderDestination(sectionLocator: page.locator, focusLocator: place(work, "15b:21:4"))
        check(ReaderDestinationResolver.verifiedFallback(cached.section, requested: page.locator, destination: requested)
              && !ReaderDestinationResolver.verifiedFallback(cached.section, requested: page.locator, destination: missing)
              && !ReaderDestinationResolver.verifiedFallback(verse, requested: page.locator, destination: requested),
              "reader accepts only the cached group containing the requested hit")
        var state = ReaderState()
        state.currentLocator = hit.locator
        state.selectedRange = NSRange(location: 2, length: 3)
        state.scrollPosition = CGPoint(x: 0, y: 200)
        let restored = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(state))
        check(restored.currentLocator == hit.locator && page.replacesSavedGroup(restored.unownedCoordinateGroup),
              "old group offsets cannot override canonical focus")
        state.currentLocator = place("Genesis", "1:3")
        let ordinary = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(state))
        check(ordinary == state, "ordinary saved offsets survive")

        let sparse = try v3(book, "1", #"[["א"],[],[]]"#, translation: #"[[],[],["only English"]]"#)
        for mode in [LibraryReaderTextMode.source, .translation, .both] {
            let model = LibraryReaderRenderModel(section: sparse, preferredMode: mode)
            check(model.renderedSegment(for: place(book, "1:3:1")) != nil &&
                  model.renderedSegment(for: place(book, "1:1:1")) != nil, "sparse bilingual focus in \(mode)")
        }
        let model = LibraryReaderRenderModel(section: page, preferredMode: .source)
        let history = model.commentaryFocus(in: page.locator, requested: requested.focusLocator) ?? page.locator
        let entries = [page.locator, place(work, "15b:2"), inner.locator].enumerated().map {
            LibraryNavigationItem(locator: $0.element, title: "group", index: $0.offset)
        }
        check(history == hit.locator && ReaderBackendPagingCoordinator.findCurrentIndex(
            currentLocator: history, in: entries, verifiedPage: model.commentaryPage) == 2, "history and slider follow the exact rendered hit")

        let deep = "Deep on Work"
        let volume = try v3(deep, "1", #"[[["a"]],[["b"]]]"#, next: "1:2:1")
        let part = try v3(deep, "1:2", #"[["b"]]"#, next: "1:3:1")
        let deepHit = try await open(place(deep, "1:2:1"), from: [volume, part])
        check(deepHit.section.locator == part.locator && part.next == place(deep, "1:3:1"),
              "depth four group and neighbors unchanged")
        check(line.reads.first == place(meiri, "2a:2") && fallback.reads == [comment.locator],
              "unknown depth keeps passage-first Meiri and Tosafot reads")
        let repeated = try v3(book, "1", #"[["שלום"],["שָׁלוֹם","אחר"],["שלום שלום"]]"#)
        let display = LibraryReaderRenderModel(section: repeated, preferredMode: .source)
        let offset = NSRange(location: 1, length: 4)
        func mark(_ id: Int64, _ anchor: TextLocator?, _ context: String = "שלום") -> Annotation {
            Annotation(id: id, bkId: -7, contentId: id == 2 ? -42 : -8, range: offset, rangeDiacritics: offset,
                colorHex: "#ffff00", type: .highlight, note: "saved", createdAt: 1, context: context,
                page: 1, part: 1, backendLocator: anchor)
        }
        let original = mark(1, place(book, "1:2:1"))
        let marks = [original, mark(2, nil, "אחר"), mark(3, place(book, "1:3:1")),
                     mark(4, place(book, "1:2:2")), mark(5, place(book, "2:2")), mark(6, hit.locator)]
        let visible = CrossBackendAnnotationResolver.annotations(forBookID: -7, contentID: -9,
            text: display.text, locator: repeated.locator, renderModel: display, repository: .init(rows: marks))
        var expected = original
        expected.rangeDiacritics = display.renderedSegments[1].visualRange
        expected.range = NSRange(location: expected.rangeDiacritics.location, length: 4)
        check(visible.first == expected && visible.last?.rangeDiacritics == display.renderedSegments[2].visualRange
              && visible.compactMap(\.id) == [1, 2] && original.range == offset,
              "old highlights and notes use only their own segment or group and keep durable identity")
        var edit = expected
        edit.note = "edited"
        let saved = CrossBackendAnnotationResolver.commentaryEdit(edit, original: original)
        check(saved?.note == edit.note && saved?.rangeDiacritics == original.rangeDiacritics &&
              saved?.contentId == original.contentId && saved?.backendLocator == original.backendLocator,
              "editing a page copy preserves the stored group coordinates")
        try await embeddedHit()
        if failures > 0 { exit(1) }
    }
}
