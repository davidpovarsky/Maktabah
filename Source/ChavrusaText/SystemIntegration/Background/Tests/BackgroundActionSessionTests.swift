import Foundation
import Testing
import OtzariaActionCore
@testable import MaktabahBackgroundCore

@Suite struct BackgroundActionSessionTests {
    @Test func identitiesRetainBackendWorkPositionAndRevisions() throws {
        for backend in ActionBackendID.allCases {
            let work = ActionWorkRef(backend: backend, workKey: "בראשית|Book/א", catalogRevision: "source-17")
            #expect(try BackgroundEntityIdentity.decodeWork(BackgroundEntityIdentity.work(work)) == work)
            let reference = ActionTextRef(backend: backend, workKey: work.workKey,
                position: backend == .otzaria ? .legacyLine(42) : .canonicalRef("בראשית 1:2"),
                catalogRevision: work.catalogRevision, dataRevision: "edition-3")
            #expect(try BackgroundEntityIdentity.decodeLocation(BackgroundEntityIdentity.location(reference)) == reference)
        }
    }

    @Test func malformedAndWrongKindIdentitiesFail() throws {
        let work = try BackgroundEntityIdentity.work(.init(backend: .otzaria, workKey: "12"))
        #expect(throws: BackgroundActionFailure.self) { try BackgroundEntityIdentity.decodeLocation(work) }
        #expect(throws: BackgroundActionFailure.self) { try BackgroundEntityIdentity.decodeWork(work + "\n") }
        #expect(throws: BackgroundActionFailure.self) {
            try BackgroundEntityIdentity.location(.init(backend: .otzaria, workKey: "12", position: .legacyLine(-1)))
        }
        #expect(throws: BackgroundActionFailure.self) {
            try BackgroundEntityIdentity.location(.init(backend: .sefaria, workKey: "Genesis", position: .legacyLine(1)))
        }
    }

    @Test func readWorksWithNoSceneOrUISink() async throws {
        let ports = SourcePorts()
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        let works = try await session.resolveWorks(query: "Fixture")
        #expect(works.map(\.reference.workKey) == ["fixture"])
        let references = try await session.resolveReference("Fixture 1")
        let section = try await session.section(at: references[0].reference, maximumSegments: 1)
        #expect(section.segments.map(\.sourceText) == ["Original source text"])
        #expect(section.truncated)
        let toc = try await session.tableOfContents(for: works[0].reference, limit: 1)
        #expect(toc.values.count == 1)
        #expect(toc.truncated)
    }

    @Test func retainedProcessSessionSupportsMoreThanOneLedgerCapacity() async throws {
        let ports = SourcePorts()
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        // One long-lived extension may receive many independent Shortcuts or
        // picker requests. The original executor's capacity is 256, not a
        // process lifetime cap on completed trusted invocations.
        for attempt in 0..<300 {
            let works = try await session.resolveWorks(query: "Fixture \(attempt)")
            #expect(works.map(\.reference.workKey) == ["fixture"])
        }
    }

    @Test func navigationAndMutationsNeverReachPorts() async throws {
        let ports = SourcePorts()
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        for action in ["reader.open", "search.openResults", "notes.prepareDraft", "notes.create", "unknown"] {
            await #expect(throws: BackgroundActionFailure.self) {
                try await session.execute(action: action)
            }
        }
        #expect(await ports.snapshotCalls == 0)
    }

    @Test func sourceSearchOptionsAndPaginationSurvive() async throws {
        let ports = SourcePorts()
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        let query = ActionSearchQuery(backend: .otzaria, text: "תורה", searchMode: .near,
            matchMode: .exact, wordDistance: 3, sortOrder: .canonical, offset: 20, limit: 2)
        let page = try await session.search(query)
        #expect(await ports.lastQuery == query)
        #expect(page.hits[0].snippet == "Original search excerpt")
        #expect(page.nextOffset == 21)
        #expect(page.precision == .lowerBound)
        #expect(page.total == 80)
    }

    @Test func staleSourceFailsInsteadOfPublishingOldResult() async throws {
        let ports = SourcePorts(staleOnSearch: true)
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        do {
            _ = try await session.search(.init(backend: .otzaria, text: "תורה"))
            Issue.record("Stale source unexpectedly completed")
        } catch BackgroundActionFailure.actionFailed(let result) {
            #expect(result.status == .staleState)
        }
    }

    @Test func foreignBackendIsRejectedBeforeExecution() async throws {
        let ports = SourcePorts()
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        await #expect(throws: BackgroundActionFailure.self) {
            try await session.search(.init(backend: .sefaria, text: "Torah"))
        }
        #expect(await ports.snapshotCalls == 0)
    }

    @Test func unavailableSourceDoesNotBecomeEmptySuccess() async throws {
        let ports = SourcePorts(available: false)
        let session = try BackgroundActionSession(backend: .otzaria, state: ports, resolver: ports, search: ports)
        do {
            _ = try await session.search(.init(backend: .otzaria, text: "תורה"))
            Issue.record("Unavailable source unexpectedly completed")
        } catch BackgroundActionFailure.actionFailed(let result) {
            #expect(result.status == .unavailable)
            #expect(result.data == nil)
        }
    }
}

private actor SourcePorts: ActionBackendStatePort, ActionResolverPort, ActionSearchPort,
    ActionSourceTextPort, ActionTableOfContentsPort {
    private var generation: UInt64 = 1
    let staleOnSearch: Bool
    let available: Bool
    private(set) var snapshotCalls = 0
    private(set) var lastQuery: ActionSearchQuery?

    init(staleOnSearch: Bool = false, available: Bool = true) {
        self.staleOnSearch = staleOnSearch; self.available = available
    }

    func snapshot() async throws -> ActionBackendSnapshot {
        snapshotCalls += 1
        return .init(backend: .otzaria, generation: generation)
    }

    func report(for backend: ActionBackendID) async throws -> ActionBackendReport {
        .init(id: backend, operations: [:])
    }

    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: available)
    }

    func resolveWork(_ query: ActionResolveWorkQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionWorkRef> {
        .unique(.init(backend: .otzaria, workKey: "fixture"))
    }

    func resolveReference(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        .unique(.init(backend: .otzaria, workKey: "fixture", position: .legacyLine(1)))
    }

    func validateDestination(_ destination: ActionReaderDestination, invocation: ActionPortInvocation) async throws -> ActionReaderDestination {
        throw ActionPortError.notSupported
    }

    func section(at locator: ActionTextRef, maximumSegments: Int, invocation: ActionPortInvocation) async throws -> ActionSourceTextSection {
        .init(sectionLocator: locator, displayRef: "Fixture 1",
              segments: [.init(locator: locator, sourceText: "Original source text")], truncated: true)
    }

    func tableOfContents(for work: ActionWorkRef, maximumEntries: Int, invocation: ActionPortInvocation) async throws -> [ActionSourceSectionEntry] {
        (1...min(maximumEntries, 3)).map {
            .init(locator: .init(backend: work.backend, workKey: work.workKey, position: .legacyLine(Int64($0))),
                  title: "Section \($0)")
        }
    }

    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage {
        lastQuery = query
        if staleOnSearch { generation += 1 }
        return .init(hits: [.init(id: "source-hit-1",
            locator: .init(backend: .otzaria, workKey: "fixture", position: .legacyLine(1)),
            title: "Fixture", snippet: "Original search excerpt")],
            total: 80, precision: .lowerBound, nextOffset: query.offset + 1)
    }
}
