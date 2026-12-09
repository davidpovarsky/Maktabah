import Foundation
import OtzariaActionCore

@main struct NoteSourceIdentityAcceptance {
    @MainActor static func main() async {
        let database = CommandLine.arguments[1]
        var rows: [[String: String]] = []
        @MainActor func require(_ value: Bool, _ message: String) throws {
            if !value { throw ReadingControlError.assertion(message) }
        }
        @MainActor func run(_ name: String, _ body: @MainActor () async throws -> Void) async {
            do {
                try ReadingSourceFixture.reset(databasePath: database)
                MaktabahBackgroundNoteDraftFactory.calls = 0
                try await body()
                rows.append(["name": name, "status": "PASS"])
            } catch { rows.append(["name": name, "status": "FAIL", "error": String(describing: error)]) }
        }
        @MainActor func rejects(_ body: @MainActor () async throws -> Void) async throws {
            do { try await body() } catch {
                try require(MaktabahBackgroundNoteDraftFactory.calls == 0, "Rejected source reached annotation factory")
                return
            }
            throw ReadingControlError.assertion("Unproven source was accepted")
        }
        @MainActor func prepare(_ key: String, _ line: Int) async throws -> MaktabahBackgroundNoteDraft {
            try await MaktabahBackgroundUserDataService.shared.prepareNote(
                at: .init(backend: .otzaria, workKey: key, position: .legacyLine(line)), note: "הערה")
        }
        @MainActor func checkDraft(_ draft: MaktabahBackgroundNoteDraft, key: String, line: Int, text: String) throws {
            try require(draft.segment.locator.workKey == key && draft.work.locator.workKey == key,
                        "Annotation factory did not receive one original public work identity")
            try require(draft.segment.locator.position == .legacyLine(line), "Exact source line changed")
            try require(draft.segment.primaryText == text, "Original source bytes changed")
            try require(MaktabahBackgroundNoteDraftFactory.calls == 1, "Factory entry must occur once")
        }
        await run("public book ID with canonical filename prepares exact later line") {
            try checkDraft(try await prepare("book:31", 7), key: "book:31", line: 7, text: "תוכן מקורי 31:7")
        }
        await run("canonical filename from native selection prepares the same public note source") {
            try checkDraft(try await prepare("תנ״ך/ספר.txt", 7), key: "book:31", line: 7, text: "תוכן מקורי 31:7")
        }
        await run("public work root uses original first reading line without guessing") {
            try checkDraft(try await prepare("book:31", 0), key: "book:31", line: 3, text: "תוכן מקורי 31:3")
        }
        await run("numeric canonical no-TOC source preserves real line zero") {
            try checkDraft(try await prepare("book:32", 0), key: "book:32", line: 0, text: "תוכן מקורי 32:0")
        }
        await run("unproven canonical key is rejected before annotation factory") {
            try await rejects { _ = try await prepare("forged/book.txt", 7) }
            try require(ReadingSourceFixture.sectionCalls == 0, "Unproven source reached original provider")
        }
        await run("same-line foreign book cannot become the requested note") {
            ReadingSourceFixture.transform = { source in
                let original = source.segments[0]
                let other = LibraryTextSegment(locator: .init(backend: .otzaria, workKey: "book:35",
                    position: original.locator.position), heRef: original.heRef,
                    primaryText: original.primaryText, translation: original.translation)
                return .init(locator: source.locator, displayRef: source.displayRef, heRef: source.heRef,
                    segments: [other], previous: source.previous, next: source.next,
                    versions: source.versions, links: source.links, origin: source.origin)
            }
            try await rejects { _ = try await prepare("book:31", 7) }
        }
        await run("unavailable exact line cannot silently select another passage") {
            try await rejects { _ = try await prepare("book:31", 999) }
        }
        await run("source generation replacement rejects a prepared selection") {
            ReadingSourceFixture.afterSection = { OtzariaMaktabahBridge.shared.bumpGeneration() }
            try await rejects { _ = try await prepare("book:31", 7) }
        }
        await run("source profile replacement rejects a prepared selection") {
            ReadingSourceFixture.afterSection = { ReadingProfileFixture.shared.reset() }
            try await rejects { _ = try await prepare("book:31", 7) }
        }
        await run("native compact preview retains canonical filename and original text") {
            let value = try await MaktabahBackgroundLibraryService.shared.textPreview(
                at: .init(backend: .otzaria, workKey: "book:31", position: .legacyLine(7)), maximumSegments: 1)
            try require(value.section.segments.count == 1, "Preview window changed")
            let segment = value.section.segments[0]
            try require(segment.locator.workKey == "תנ״ך/ספר.txt" &&
                        segment.locator.position == .legacyLine(7) &&
                        segment.primaryText == "תוכן מקורי 31:7", "Native canonical preview changed")
        }
        let failed = rows.filter { $0["status"] != "PASS" }.count
        let result: [String: Any] = ["controls": rows, "passed": rows.count - failed, "failed": failed,
            "original_sqlite_and_source_service": true, "native_extension_or_ui": false,
            "annotation_persistence": false]
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
