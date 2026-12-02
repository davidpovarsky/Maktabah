import Foundation
import Dispatch
import OtzariaActionCore

@main struct ReadingConsumerAcceptance {
    @MainActor static func main() async {
        var rows: [[String: String]] = []
        let path = CommandLine.arguments[1]
        let selected = Set(CommandLine.arguments.dropFirst(2))
        @MainActor func check(_ condition: Bool, _ message: String) throws {
            if !condition { throw ReadingControlError.assertion(message) }
        }
        @MainActor func run(_ name: String, _ body: @MainActor () async throws -> Void) async {
            guard selected.isEmpty || selected.contains(name) else { return }
            do {
                try ReadingSourceFixture.reset(databasePath: path)
                try await body()
                rows.append(["name": name, "status": "PASS"])
            } catch {
                rows.append(["name": name, "status": "FAIL", "error": String(describing: error)])
            }
        }
        @MainActor func rejects(_ expected: (any Error) -> Bool = { _ in true },
                                _ body: @MainActor () async throws -> Void) async throws {
            do {
                try await body()
            } catch {
                try check(expected(error), "unexpected error: \(error)")
                return
            }
            throw ReadingControlError.assertion("unexpected successful publication")
        }
        @MainActor func preview(_ book: Int, line: Int? = nil, limit: Int = 32) async throws -> MaktabahBackgroundTextPreview {
            let root = try ReadingSourceFixture.work(book).locator
            let locator = TextLocator(backend: root.backend, workKey: root.workKey,
                                      position: line.map(TextPosition.legacyLine) ?? root.position)
            return try await MaktabahBackgroundLibraryService.shared.textPreview(at: locator, maximumSegments: limit)
        }
        @MainActor func invocation(deadline: UInt64? = nil) -> ActionPortInvocation {
            .init(requestId: UUID(), snapshot: .init(backend: .otzaria, generation: CatalogProviderFixture.generation),
                  deadlineUptimeNanoseconds: deadline ?? DispatchTime.now().uptimeNanoseconds + 10_000_000_000)
        }

        await run("original SQLite units and mapper retain canonical/numeric distinction") {
            let work = try ReadingSourceFixture.work(31)
            let source = try await OtzariaGenericBackendAdapter().section(at: work.locator)
            try check(work.locator.workKey == "תנ״ך/ספר.txt", "original catalog canonical path changed")
            try check(source.locator.workKey == "book:31", "original mapper must remain numeric")
            try check(source.segments.map(\.locator.position) == [.legacyLine(3), .legacyLine(7), .legacyLine(11)],
                      "original SQLite unit was not preserved")
            let noTOC = try ReadingSourceFixture.work(32)
            let items = try await OtzariaGenericBackendAdapter().navigationItems(for: noTOC)
            let zero = try await OtzariaGenericBackendAdapter().section(at: noTOC.locator)
            try check(items.isEmpty && zero.locator.position == .legacyLine(0), "original no-TOC zero not produced")
            try check(zero.segments[0].primaryText == "תוכן מקורי 32:0", "real source text unavailable")
        }
        await run("canonical filepath Quick Look displays original mapped text") {
            let value = try await preview(31)
            try check(value.section.locator.workKey == "תנ״ך/ספר.txt", "canonical key lost")
            try check(value.section.segments.map(\.primaryText) == ["תוכן מקורי 31:3", "תוכן מקורי 31:7", "תוכן מקורי 31:11"],
                      "source payload changed")
            try check(value.totalSegments == 3 && !value.isTruncated, "source bounds lost")
        }
        await run("readable no-TOC zero-start book previews its actual line zero") {
            let value = try await preview(32)
            try check(value.section.locator.position == .legacyLine(0), "real zero replaced")
            try check(value.section.segments[0].locator.position == .legacyLine(0), "segment zero replaced")
            try check(value.section.next?.position == .legacyLine(4), "original next line changed")
            try check(ReadingSourceFixture.navigationCalls == 0, "TOC still blocks original first unit")
        }
        await run("readable no-TOC nonzero-start book uses actual line seventeen") {
            let value = try await preview(34)
            try check(value.section.locator.position == .legacyLine(17), "first source position guessed")
            try check(value.section.segments[0].primaryText == "תוכן מקורי 34:17", "wrong source row")
        }

        #if FIXED_READING_UNIT
        await run("first source line zero reaches original resolver and Action bridge with focus zero") {
            let work = try ReadingSourceFixture.work(32)
            let first = try await MaktabahOriginalReadingUnit.firstLocator(for: work,
                coordinator: BackendCoordinator(initialBackend: .otzaria), invocation: invocation()) {}
            let original = ReaderDestinationResolver.resolve(locator: first)
            let section = try ActionAppIdentityBridge.actionRef(original.sectionLocator)
            let focus = try original.focusLocator.map(ActionAppIdentityBridge.actionRef)
            try check(original.isSegmentLevelFocus && original.sectionLocator == first && original.focusLocator == first,
                      "original reader destination dropped zero focus")
            try check(section.position == .legacyLine(0) && focus?.position == .legacyLine(0), "action destination changed zero")
            try check(section.workKey == "book:32" && focus?.workKey == "book:32", "public work identity changed")
        }
        await run("filepath identity plus no-TOC zero preserves both original properties") {
            let value = try await preview(33)
            try check(value.section.locator.workKey == "תנ״ך/בלי-תוכן.txt"
                      && value.section.locator.position == .legacyLine(0), "canonical first location changed")
            try check(value.section.next?.workKey == value.section.locator.workKey
                      && value.section.next?.position == .legacyLine(8), "next source location changed")
        }
        await run("exact later focus survives bounded preview after identity join") {
            let value = try await preview(31, line: 7, limit: 1)
            try check(value.section.segments.count == 1 && value.section.segments[0].locator.position == .legacyLine(7),
                      "requested focus replaced by first row")
            try check(value.section.segments[0].primaryText == "תוכן מקורי 31:7"
                      && value.totalSegments == 3 && value.isTruncated, "window metadata changed")
        }
        await run("unproven key never receives positive numeric fallback") {
            let locator = TextLocator(backend: .otzaria, workKey: "forged/file.txt", position: .legacyLine(3))
            try await rejects {
                _ = try await MaktabahBackgroundLibraryService.shared.textPreview(at: locator)
            }
            try check(ReadingSourceFixture.sectionCalls == 0, "unproven request reached provider")
        }
        await run("same-line foreign returned book is rejected") {
            ReadingSourceFixture.transform = { source in
                var segments = source.segments
                let original = segments[0]
                segments[0] = LibraryTextSegment(locator: .init(backend: .otzaria, workKey: "book:35", position: original.locator.position),
                    heRef: original.heRef, primaryText: original.primaryText, translation: original.translation)
                return LibraryTextSection(locator: source.locator, displayRef: source.displayRef, heRef: source.heRef,
                    segments: segments, previous: source.previous, next: source.next, versions: source.versions,
                    links: source.links, origin: source.origin)
            }
            try await rejects { _ = try await preview(31) }
        }
        await run("foreign adjacent locator is rejected instead of relabelled") {
            ReadingSourceFixture.transform = { source in
                LibraryTextSection(locator: source.locator, displayRef: source.displayRef, heRef: source.heRef,
                    segments: source.segments, previous: source.previous,
                    next: .init(backend: .otzaria, workKey: "book:35", position: .legacyLine(3)),
                    versions: source.versions, links: source.links, origin: source.origin)
            }
            try await rejects { _ = try await preview(31) }
        }
        await run("selection ABA retires provider result") {
            ReadingSourceFixture.afterSection = {
                let access = OtzariaDatabaseAccessController.shared
                let old = access.selectionObservation().url
                access.select(URL(fileURLWithPath: path + ".other")); access.select(old)
            }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) { _ = try await preview(31) }
        }
        await run("profile change retires provider result") {
            ReadingSourceFixture.afterSection = { ReadingProfileFixture.shared.reset() }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) { _ = try await preview(31) }
        }
        await run("same-path database generation change retires provider result") {
            ReadingSourceFixture.afterSection = { OtzariaMaktabahBridge.shared.bumpGeneration() }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) { _ = try await preview(31) }
        }
        await run("source path change retires provider result") {
            ReadingSourceFixture.afterSection = { OtzariaMaktabahBridge.shared.changePath() }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) { _ = try await preview(31) }
        }
        await run("caller window guard spans actual provider await") {
            ReadingSourceFixture.afterSection = { ReadingSourceFixture.windowIsCurrent = false }
            try await rejects({ $0 is CancellationError }) {
                _ = try await MaktabahOriginalReadingUnit.firstLocator(for: ReadingSourceFixture.work(31),
                    coordinator: BackendCoordinator(initialBackend: .otzaria), invocation: invocation()) {
                    guard ReadingSourceFixture.windowIsCurrent else { throw CancellationError() }
                }
            }
        }
        await run("expired original invocation cannot read or publish") {
            try await rejects({ $0 is CancellationError }) {
                _ = try await MaktabahOriginalReadingUnit.firstLocator(for: ReadingSourceFixture.work(31),
                    coordinator: BackendCoordinator(initialBackend: .otzaria), invocation: invocation(deadline: 0)) {}
            }
            try check(ReadingSourceFixture.sectionCalls == 0, "expired provider executed")
        }
        await run("cancellation after actual source load prevents publication") {
            ReadingSourceFixture.afterSection = { withUnsafeCurrentTask { $0?.cancel() } }
            let operation = Task { @MainActor in try await preview(31) }
            try await rejects({ $0 is CancellationError }) { _ = try await operation.value }
        }
        await run("existing result byte bound still applies to original source text") {
            try await rejects({
                if case MaktabahBackgroundLibraryError.resultTooLarge = $0 { return true }
                return false
            }) { _ = try await preview(36) }
        }
        await run("book with no actual source lines stays unavailable") {
            try await rejects { _ = try await preview(37) }
        }
        await run("translation metadata and real previous-zero survive canonicalization") {
            var original: LibraryTextSection?
            ReadingSourceFixture.transform = { source in
                let translated = source.segments.map {
                    LibraryTextSegment(locator: $0.locator, heRef: $0.heRef, primaryText: $0.primaryText,
                                       translation: "translation boundary " + $0.primaryText)
                }
                let value = LibraryTextSection(locator: source.locator, displayRef: source.displayRef,
                    heRef: source.heRef, segments: translated, previous: source.previous, next: source.next,
                    versions: source.versions, links: source.links, origin: source.origin)
                original = value
                return value
            }
            let result = try await preview(33, line: 8).section
            guard let original else { throw ReadingControlError.assertion("no source payload") }
            try check(result.segments.map(\.translation) == original.segments.map(\.translation), "translation altered")
            try check(result.displayRef == original.displayRef && result.heRef == original.heRef
                      && result.versions == original.versions && result.origin == original.origin, "metadata altered")
            try check(result.previous?.position == .legacyLine(0)
                      && result.previous?.workKey == "תנ״ך/בלי-תוכן.txt", "previous real zero altered")
        }
        await run("public catalog entities retain source order and numeric original identity") {
            let values = try await MaktabahBackgroundLibraryService.shared.books(in: .otzaria, limit: 100)
            let original = try OtzariaMaktabahBridge.shared.fetchAllBooks()
            let source = try await BackendCoordinator(initialBackend: .otzaria).catalog(for: .otzaria)
            let sourceWorks = try ActionLibraryProjection.works(source, invocation: invocation())
            let ownerIDs = Dictionary(uniqueKeysWithValues: original.map { ($0.backendLocator!.workKey, $0.id) })
            let expected = try sourceWorks.map { work -> String in
                guard let id = ownerIDs[work.locator.workKey] else { throw ReadingControlError.assertion("source owner missing") }
                return "book:" + String(id)
            }
            try check(values.map(\.locator.workKey) == expected, "public catalog identity/original projection order changed")
            try check(values.map(\.title) == sourceWorks.map(\.title), "original catalog titles changed")
            let paged = try await MaktabahBackgroundLibraryService.shared.books(in: .otzaria, offset: 1, limit: 2)
            try check(paged.map(\.locator) == Array(values.dropFirst().prefix(2)).map(\.locator), "public paging changed")
        }
        await run("public work search and selected numeric book rejoin actual private source") {
            let values = try await MaktabahBackgroundLibraryService.shared.books(matching: "ספר 31", backend: .otzaria)
            try check(values.count == 1 && values[0].locator.workKey == "book:31", "public search failed actual canonical book")
            let value = try await MaktabahBackgroundLibraryService.shared.work(for: .init(backend: .otzaria, workKey: "book:31"))
            try check(value.locator.workKey == "book:31" && value.title == "ספר 31", "selected public book did not rejoin source")
        }
        await run("public numeric sourceText retains exact later focus and actual source text") {
            let result = try await MaktabahBackgroundLibraryService.shared.sourceText(
                at: .init(backend: .otzaria, workKey: "book:31", position: .legacyLine(7)), maximumSegments: 1)
            try check(result.segments.count == 1 && result.segments[0].locator.workKey == "book:31"
                      && result.segments[0].locator.position == .legacyLine(7), "public exact focus changed")
            try check(result.segments[0].sourceText == "תוכן מקורי 31:7", "public source text changed")
        }
        await run("public numeric no-TOC sourceText uses actual canonical first zero") {
            let result = try await MaktabahBackgroundLibraryService.shared.sourceText(
                at: .init(backend: .otzaria, workKey: "book:33", position: .legacyLine(0)))
            try check(result.sectionLocator.workKey == "book:33" && result.sectionLocator.position == .legacyLine(0)
                      && result.segments.first?.sourceText == "תוכן מקורי 33:0", "public first zero lost")
        }
        await run("public numeric compact preview rejoins actual canonical filepath") {
            let value = try await MaktabahBackgroundLibraryService.shared.textPreview(
                at: .init(backend: .otzaria, workKey: "book:31", position: .legacyLine(7)), maximumSegments: 1)
            try check(value.section.locator.workKey == "תנ״ך/ספר.txt"
                      && value.section.segments[0].locator.position == .legacyLine(7), "compact public ingress lost private proof/focus")
        }
        await run("root absence after fresh empty-source admission preserves outer stale precedence") {
            let empty = URL(fileURLWithPath: path).deletingLastPathComponent()
                .appendingPathComponent("empty-reading-source.sqlite").path
            ReadingRestoreAdmissionFixture.shared.install(atCall: 2) {
                try OtzariaMaktabahBridge.shared.admit(empty)
                OtzariaDatabaseAccessController.shared.select(URL(fileURLWithPath: empty))
            }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) { _ = try await preview(32) }
            try check(ReadingSourceFixture.lastCatalogCount == 0,
                      "fresh inner catalog did not complete with actual empty source before outer rejection")
        }
        await run("public sourceText default bound accepts actual shorter focused suffix") {
            let result = try await MaktabahBackgroundLibraryService.shared.sourceText(
                at: .init(backend: .otzaria, workKey: "book:31", position: .legacyLine(7)))
            try check(result.truncated && result.sectionLocator.position == .legacyLine(3)
                      && result.segments.map(\.locator.position) == [.legacyLine(7), .legacyLine(11)]
                      && result.segments.map(\.sourceText) == ["תוכן מקורי 31:7", "תוכן מקורי 31:11"],
                      "default read lost original focused suffix")
        }
        await run("sourceText outer witness rejects change after successful original inner section") {
            var completedOriginalInnerAction = false
            ReadingSourceFixture.afterActionSection = {
                completedOriginalInnerAction = true
                OtzariaMaktabahBridge.shared.bumpGeneration()
            }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) {
                _ = try await MaktabahBackgroundLibraryService.shared.sourceText(
                    at: .init(backend: .otzaria, workKey: "book:31", position: .legacyLine(7)), maximumSegments: 1)
            }
            try check(completedOriginalInnerAction, "original inner section did not complete before injected change")
        }
        await run("matching books outer witness rejects change after original resolve action") {
            var completedOriginalInnerAction = false
            ReadingSourceFixture.afterResolvedWorks = {
                completedOriginalInnerAction = true
                ReadingProfileFixture.shared.reset()
            }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) {
                _ = try await MaktabahBackgroundLibraryService.shared.books(matching: "ספר 31", backend: .otzaria)
            }
            try check(completedOriginalInnerAction, "original resolve did not complete before injected change")
        }
        await run("selected work outer witness rejects ABA after original resolve action") {
            var completedOriginalInnerAction = false
            ReadingSourceFixture.afterResolvedWorks = {
                completedOriginalInnerAction = true
                let access = OtzariaDatabaseAccessController.shared
                let original = access.selectionObservation().url
                access.select(URL(fileURLWithPath: path + ".other")); access.select(original)
            }
            try await rejects({ ($0 as? ActionPortError) == .staleState }) {
                _ = try await MaktabahBackgroundLibraryService.shared.work(for: .init(backend: .otzaria, workKey: "book:31"))
            }
            try check(completedOriginalInnerAction, "original selected resolve did not complete before injected ABA")
        }
        await run("other engines retain existing navigation policy") {
            let root = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis"))
            let first = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1"))
            let work = LibraryWork(locator: root, title: "Genesis", heTitle: nil, categories: [], description: nil)
            ReadingSourceFixture.otherNavigation = [.init(locator: root, title: "root", index: 0),
                                                    .init(locator: first, title: "first", index: 1)]
            let result = try await MaktabahOriginalReadingUnit.firstLocator(for: work,
                coordinator: BackendCoordinator(initialBackend: .sefaria), invocation: invocation()) {}
            try check(result == first && ReadingSourceFixture.navigationCalls == 1
                      && ReadingSourceFixture.sectionCalls == 0, "other provider policy changed")
        }
        #endif

        CatalogProviderFixture.cleanup()
        let failed = rows.filter { $0["status"] == "FAIL" }.count
        let result: [String: Any] = ["passed": rows.count - failed, "failed": failed, "controls": rows,
                                    "scope": "original SQLite reading/provider/mapper/identity consumers; explicit platform boundaries",
                                    "native_runtime_executed": false, "public_route_presented": false]
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        if failed > 0 { exit(1) }
    }
}
