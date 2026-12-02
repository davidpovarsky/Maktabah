import Foundation
import Testing
import OtzariaSharedCorpus
import OtzariaSharedZayit
import TorahInspectorCore

@Suite("Original shared Zayit bindings")
struct OtzariaSharedZayitTests {
    @Test("No artifact means no production runtime or provider",
          .enabled(if: !OtzariaSharedZayitRuntime.isNativeArtifactAvailable))
    func absentArtifactFailsClosed() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZayitUnavailable-\(UUID().uuidString)", isDirectory: true)
        let paths = try TorahCorpusPaths(rootURL: root, profileID: "miniTest10")
        await #expect(throws: OtzariaSharedZayitError.nativeArtifactUnavailable) {
            _ = try await OtzariaSharedZayitRuntime(paths: paths, attribution: [.init(title: "Fixture")])
        }
        #expect(!FileManager.default.fileExists(atPath: paths.otzariaRootURL.path))
    }

    /// Root supplies the retained ORIGINAL paired fixture and its expected
    /// source. This test never synthesizes a Tantivy index or replaces the FFI.
    /// Skipping it provides no original-engine or iOS acceptance evidence.
    @Test("Original iOS binary searches and reopens an actual paired fixture",
          .enabled(if: OtzariaSharedZayitRuntime.isNativeArtifactAvailable
                   && ProcessInfo.processInfo.environment["OTZARIA_ZAYIT_TEST_CORPUS_ROOT"] != nil))
    func actualOriginalSearchAndRead() async throws {
        let environment = ProcessInfo.processInfo.environment
        let root = try #require(environment["OTZARIA_ZAYIT_TEST_CORPUS_ROOT"])
        let profile = try #require(environment["OTZARIA_ZAYIT_TEST_PROFILE"])
        let version = try #require(environment["OTZARIA_ZAYIT_TEST_PROFILE_VERSION"].flatMap(Int.init))
        let query = try #require(environment["OTZARIA_ZAYIT_TEST_QUERY"])
        let stableBook = try #require(environment["OTZARIA_ZAYIT_TEST_BOOK"])
        let lineIndex = try #require(environment["OTZARIA_ZAYIT_TEST_LINE"].flatMap(Int.init))
        let expectedText = try #require(environment["OTZARIA_ZAYIT_TEST_TEXT"])
        let paths = try TorahCorpusPaths(rootURL: URL(fileURLWithPath: root, isDirectory: true),
                                         profileID: profile, profileVersion: version)
        let runtime = try await OtzariaSharedZayitRuntime(
            paths: paths, attribution: [.init(title: "Original paired native fixture")]
        )
        let registry = TorahProviderRegistry()
        for registration in try runtime.providerRegistrations() {
            try await registry.register(registration)
        }
        let page = try await registry.search(.init(query: query, providerIDs: ["zayit"], limitPerProvider: 25))
        #expect(page.failures.isEmpty)
        let hit = try #require(page.hits.first {
            $0.source.stableBookID.utf8.elementsEqual(stableBook.utf8) && $0.source.startLine == lineIndex
        })
        let resolved = try await registry.read(.init(source: hit.source), providerID: "otzaria")
        #expect(resolved.source == hit.source)
        #expect(resolved.source.editionID == OtzariaCorpusEdition.baseLineContent.rawValue)
        #expect(Data(resolved.document.segments.map(\.text).joined(separator: "\n").utf8)
                == Data(expectedText.utf8))
        let book = try await runtime.reader.book(stableBookID: stableBook)
        let read = try await runtime.reader.read(book, startingAtLineIndex: lineIndex,
                                                endingAtLineIndex: lineIndex, limit: 1)
        #expect(read.source == hit.source)
        #expect(Data(try read.citation().text.utf8) == Data(expectedText.utf8))
        await runtime.retire()
        await #expect(throws: OtzariaSharedZayitError.inactive) {
            _ = try await runtime.search(.init(query: query, limit: 1))
        }
    }
}
