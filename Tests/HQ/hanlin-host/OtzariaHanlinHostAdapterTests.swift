import XCTest
import Foundation
import HanlinPlatformContracts
import HanlinHostContracts
import HanlinAgentCore
import OtzariaActionCore
import TorahInspectorCore
@testable import OtzariaHanlinHostAdapter

// These fixtures project the SAME original test reader through the real shared
// registry. They do not stand in for an installed corpus or physical app proof.
private actor SharedTorahHandoffObservation {
    private var released = false
    func release() { released = true }
    func completedBeforeRelease() -> Bool { !released }
}

extension OtzariaHanlinHostAdapterTests {
    private static var sharedSource: TorahSourceReference {
        .init(providerID: "otzaria", stableBookID: "original/path/book-one.txt",
            editionID: "Fixture edition", profileID: "miniTest10", generationID: "actual-fixture-generation",
            canonicalRef: "otzaria:v1:1:0", sectionRef: "otzaria:v1:1:0", startLine: 0, endLine: 0)
    }

    private func sharedTorahSetup(grant: Bool = true, searchGrant: Bool = true) async throws
        -> (CurrentWorkReaderFixture, OtzariaHanlinHostAdapter, HanlinHostSession, HanlinHostCatalog) {
        let sharedRegistry = TorahProviderRegistry()
        return try await currentWorkReaderSetup(grant: grant, searchGrant: searchGrant) { fixture, host, session in
            try await sharedRegistry.register(.init(descriptor: .init(id: "otzaria", displayName: "Original fixture reader",
                connectivity: .local, capabilities: [.text], attribution: .init(title: "Fixture source"), corpusID: "otzaria"),
                read: { request in
                    guard request.reference == Self.sharedSource.canonicalRef,
                          let admitted = OtzariaHanlinTorahAdmission.current else { throw ActionPortError.unavailable }
                    let section = try await fixture.section(at: admitted.input.sectionLocator,
                        maximumSegments: admitted.input.maximumSegments, invocation: admitted.input.portInvocation)
                    guard section.sectionLocator.workKey == "book:1", section.segments.count == 1,
                          let segment = section.segments.first, segment.locator == section.sectionLocator else {
                        throw ActionPortError.invalidResponse
                    }
                    return TorahResolvedText(source: Self.sharedSource, document: .init(providerID: "otzaria",
                        requestedRef: request.reference, canonicalRef: Self.sharedSource.canonicalRef,
                        sectionRef: Self.sharedSource.canonicalRef,
                        segments: [.init(canonicalRef: Self.sharedSource.canonicalRef, text: segment.sourceText, ordinal: 0)],
                        version: .init(language: "he", versionTitle: Self.sharedSource.editionID, license: "Fixture")))
                }))
            let installation = try OtzariaHanlinTorahInstallation(registry: sharedRegistry,
                workRef: .init(backend: .otzaria, workKey: "book:1"), validateSource: {}, resolveReference: { reference in
                    guard reference.utf8.elementsEqual(Self.sharedSource.canonicalRef.utf8) else { throw HanlinHostError.denied }
                    return try .init(locator: .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(0)),
                        maximumSegments: 1, stableBookID: Self.sharedSource.stableBookID)
                })
            try await host.installReadOnlyTorah(installation, for: session)
        }
    }

    private func sharedReadArguments(reference: String? = nil) throws -> Data {
        try HanlinJSONValue.object(["providerID": .string("otzaria"),
            "reference": .string(reference ?? Self.sharedSource.canonicalRef)]).canonicalJSONData()
    }

    private func sharedInvocation(_ session: HanlinHostSession, catalog: HanlinHostCatalog,
                                  arguments: Data, alias: String = "torah_get_section") throws -> HanlinHostInvocation {
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.alias == alias })
        return .init(request: .init(id: try .init(validating: "shared-" + UUID().uuidString.lowercased()),
            logicalToolID: tool.route.logicalToolID, aliasUsed: alias, descriptorRevision: tool.route.descriptorRevision,
            routingTableRevision: catalog.revision, arguments: try HanlinJSONValue.decodeCanonicalJSON(arguments),
            origin: .assistantModel, deadline: Date().addingTimeInterval(30), limits: try .init(maximumOutputBytes: 65_536)),
            session: session, runID: UUID(), step: 0, providerCallID: "original-shared-source",
            writeGuarantee: .readOnly, expectedRevision: nil, originalArgumentsJSON: arguments)
    }

    private func sharedPayload<T: Decodable>(_ type: T.Type, result: HanlinHostExecutionResult) throws -> T {
        guard case .completed(let contents) = result.result.outcome,
              contents.count == 1, case .text(let text) = contents[0] else { throw HanlinHostError.resultMismatch }
        return try JSONDecoder().decode(type, from: Data(text.utf8))
    }

    func testSharedTorahUsesOriginalDispatcherCoreAndSingleReader() async throws {
        struct ReadOutput: Decodable { let source: TorahSourceReference; let segments: [TorahTextSegment] }
        let (fixture, host, session, catalog) = try await sharedTorahSetup()
        let aliases = Set(catalog.tools.map(\.route.alias))
        XCTAssertTrue(aliases.contains("torah_get_section")); XCTAssertTrue(aliases.contains("torah_cite"))
        XCTAssertTrue(aliases.contains("otzaria_search_query"))
        XCTAssertFalse(aliases.contains("otzaria_reader_get_section"))
        XCTAssertFalse(aliases.contains("torah_search_text")); XCTAssertFalse(aliases.contains("torah_insert_quote"))
        let dispatcher = HanlinHostDispatcher(host: host)
        let readEvent = try await dispatcher.dispatchEvent(alias: "torah_get_section",
            argumentsJSON: String(decoding: sharedReadArguments(), as: UTF8.self),
            providerCallID: "shared-reader", runID: UUID(), step: 0, session: session, catalog: catalog,
            limits: .init(maximumOutputBytes: 65_536))
        let read = readEvent.result
        let output = try sharedPayload(ReadOutput.self, result: read)
        XCTAssertEqual(output.source, Self.sharedSource)
        XCTAssertNotEqual(output.source.stableBookID, "book:1", "Corpus identity must not become a work permission key")
        XCTAssertEqual(output.segments.map(\.text), ["בראשית ברא אלהים"])
        XCTAssertEqual(read.effectState, .confirmedNoEffect)
        let arguments = try HanlinJSONValue.object([
            "source": HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(output.source))]).canonicalJSONData()
        let citeEvent = try await dispatcher.dispatchEvent(alias: "torah_cite", argumentsJSON: String(decoding: arguments, as: UTF8.self),
            providerCallID: "shared-citation", runID: UUID(), step: 0, session: session, catalog: catalog,
            limits: .init(maximumOutputBytes: 65_536))
        let citation = try sharedPayload(TorahCitation.self, result: citeEvent.result)
        XCTAssertEqual(citation.source, output.source)
        XCTAssertEqual(citation.text, "בראשית ברא אלהים")
        XCTAssertEqual(citation.segmentReferences, [output.source.canonicalRef])
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection", "reader.getSection"], "One original reader call per shared operation")
        let binding = await fixture.binding
        let expected = ActionTextRef(backend: .otzaria, workKey: "book:1", position: .legacyLine(0))
        for event in [readEvent, citeEvent] {
            XCTAssertEqual(try OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: binding), expected)
        }
        let missingOriginalProjection = try changedSourceJSON(readEvent) { $0["otzariaOriginalSource"] = nil }
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: missingOriginalProjection,
            session: session, binding: binding))
        let staleOriginalProjection = try changedSourceJSON(citeEvent) { value in
            var projection = try XCTUnwrap(value["otzariaOriginalSource"] as? [String: Any])
            projection["backendGeneration"] = 94
            value["otzariaOriginalSource"] = projection
        }
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: staleOriginalProjection,
            session: session, binding: binding))
        await fixture.replaceReaderContext(nil)
        let revoked = await fixture.binding
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: readEvent, session: session, binding: revoked))
    }

    func testSharedTorahDoesNotInferBookConsentOrAcceptForeignReference() async throws {
        let (ungranted, _, _, metadata) = try await sharedTorahSetup(grant: false)
        XCTAssertFalse(metadata.tools.contains { $0.route.alias.hasPrefix("torah_") })
        XCTAssertTrue(metadata.tools.contains { $0.route.alias == "otzaria_search_query" })
        let ungrantedReads = await ungranted.readerCalls
        XCTAssertTrue(ungrantedReads.isEmpty)
        let (fixture, host, session, catalog) = try await sharedTorahSetup()
        let call = try sharedInvocation(session, catalog: catalog, arguments: sharedReadArguments(reference: "otzaria:v1:2:0"))
        do { _ = try await host.execute(call) { _ in }; XCTFail("Foreign book entered the shared provider") }
        catch { XCTAssertEqual(error as? HanlinHostError, .denied) }
        let calls = await fixture.readerCalls
        XCTAssertTrue(calls.isEmpty)
        await fixture.replaceReaderContext(nil)
        do {
            _ = try await host.execute(sharedInvocation(session, catalog: catalog, arguments: sharedReadArguments())) { _ in }
            XCTFail("The shared registry supplied missing native consent")
        } catch { XCTAssertEqual(error as? HanlinHostError, .unknownTool) }
    }

    func testSharedTorahRetirementJoinsOriginalLateReaderAndKeepsAdapterHistory() async throws {
        let (fixture, host, session, catalog) = try await sharedTorahSetup(searchGrant: false)
        await fixture.suspendSection()
        let call = try sharedInvocation(session, catalog: catalog, arguments: sharedReadArguments())
        let work = Task { try await host.execute(call) { _ in } }
        do { try await fixture.waitForSection() }
        catch { work.cancel(); await fixture.releaseSection(); throw error }
        await host.cancel(call.request.id)
        let returned = await work.result
        if case .success(let result) = returned, case .completed = result.result.outcome { XCTFail("Cancelled source text escaped") }
        let premature = expectation(description: "Original late reader must finish before ownership transfer")
        premature.isInverted = true
        let observation = SharedTorahHandoffObservation()
        let retirement = Task {
            try await host.drainRetiredSession(session)
            if await observation.completedBeforeRelease() { premature.fulfill() }
        }
        await fulfillment(of: [premature], timeout: 0.05)
        await observation.release()
        await fixture.releaseSection()
        try await retirement.value
        try await host.drainRetiredSession(session)
        do { _ = try await host.context(for: session); XCTFail("Retired original session became current") }
        catch { XCTAssertEqual(error as? HanlinHostError, .staleContext) }
        let observedCancellation = await fixture.sectionObservedCancellation
        XCTAssertTrue(observedCancellation)
        await fixture.replaceReaderContext(nil)
        let successor = HanlinHostSession(conversationID: session.conversationID, context: session.context)
        _ = try await host.context(for: successor)
        let nextCatalog = try await host.catalog(for: successor.context)
        XCTAssertFalse(nextCatalog.tools.contains { $0.route.alias.hasPrefix("torah_") })
        let replay = HanlinHostInvocation(request: call.request, session: successor, runID: call.runID,
            step: call.step, providerCallID: call.providerCallID,
            writeGuarantee: call.writeGuarantee, expectedRevision: call.expectedRevision,
            originalArgumentsJSON: call.originalArgumentsJSON, resultID: call.resultID)
        do { _ = try await host.execute(replay) { _ in }; XCTFail("New session reset the original adapter's replay ledger") }
        catch { XCTAssertEqual(error as? HanlinHostError, .duplicateInvocation) }
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection"])
    }
}

// The reader fixture supplies source data only. All authorization, validation,
// discovery, result bounds, cancellation and dispatch remain the original Core.
private actor CurrentWorkReaderFixture: ActionBackendStatePort, ActionResolverPort, ActionSearchPort,
    ActionSourceTextPort, ActionTableOfContentsPort, ActionNavigationStructurePort,
    ActionNavigationItemsPort, ActionVersionListPort, ActionRelatedSourcesPort, OtzariaHanlinHostAuthority {
    var binding: OtzariaHanlinBinding
    var readerCalls: [String] = []
    var reportReads = 0
    var unavailableActions = Set<String>()
    var wrongResultWork = false
    var oversizedResult = false
    var sectionEntered = false
    var holdSection = false
    var blockedSection: CheckedContinuation<Void, Never>?
    var sectionObservedCancellation = false

    init(binding: OtzariaHanlinBinding) { self.binding = binding }
    func current(for session: HanlinHostSession) async throws -> OtzariaHanlinBinding { binding }
    func current(for context: HanlinHostContext) async throws -> OtzariaHanlinBinding { binding }
    func snapshot() async throws -> ActionBackendSnapshot { binding.backend }
    func report(for backend: ActionBackendID) async throws -> ActionBackendReport {
        reportReads += 1
        return .init(id: backend, operations: Dictionary(uniqueKeysWithValues: ActionRegistry.implemented.map {
            ($0, .init(registered: true, supported: true, availableNow: !unavailableActions.contains($0)))
        }))
    }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: !unavailableActions.contains(action))
    }
    func resolveWork(_ query: ActionResolveWorkQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionWorkRef> {
        .unique(query.workRef ?? .init(backend: query.backend, workKey: "book:1"))
    }
    func resolveReference(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        .unique(.init(backend: query.backend, workKey: query.workRef?.workKey ?? "book:1", position: .legacyLine(0)))
    }
    func validateDestination(_ destination: ActionReaderDestination, invocation: ActionPortInvocation) async throws -> ActionReaderDestination {
        throw ActionPortError.unavailable
    }
    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage {
        .init(hits: [], total: 0, precision: .exact, nextOffset: nil)
    }
    func open(_ destination: HanlinHostDestination, binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationResult {
        throw HanlinHostError.denied
    }
    func section(at locator: ActionTextRef, maximumSegments: Int,
                 invocation: ActionPortInvocation) async throws -> ActionSourceTextSection {
        readerCalls.append("reader.getSection")
        sectionEntered = true
        if holdSection { await withCheckedContinuation { blockedSection = $0 } }
        sectionObservedCancellation = Task.isCancelled
        let output = ActionTextRef(backend: locator.backend,
            workKey: wrongResultWork ? "book:2" : locator.workKey, position: locator.position,
            catalogRevision: locator.catalogRevision, dataRevision: locator.dataRevision)
        let text = oversizedResult ? String(repeating: "x", count: 32_769)
            : (wrongResultWork ? "FORBIDDEN_READER_WORK" : "בראשית ברא אלהים")
        return .init(sectionLocator: output, displayRef: "Fixture book 1",
            segments: [.init(locator: output, sourceText: text)], truncated: false)
    }
    func tableOfContents(for work: ActionWorkRef, maximumEntries: Int,
                         invocation: ActionPortInvocation) async throws -> [ActionSourceSectionEntry] {
        readerCalls.append("reader.getTOC")
        return [.init(locator: .init(backend: work.backend, workKey: work.workKey, position: .legacyLine(0)),
                      title: "Fixture chapter")]
    }
    func navigationStructures(for work: ActionWorkRef, invocation: ActionPortInvocation) async throws -> [ActionNavigationStructure] {
        readerCalls.append("reader.getNavigationStructures")
        return [.init(id: "fixture-chapters", title: "Chapters")]
    }
    func navigationItems(for work: ActionWorkRef, structureID: String?, maximumEntries: Int,
                         invocation: ActionPortInvocation) async throws -> [ActionSourceSectionEntry] {
        readerCalls.append("reader.navigationItems")
        return [.init(locator: .init(backend: work.backend, workKey: work.workKey, position: .legacyLine(0)),
                      title: "Fixture navigation item")]
    }
    func versions(for work: ActionWorkRef, invocation: ActionPortInvocation) async throws -> [ActionTextVersion] {
        readerCalls.append("reader.listVersions")
        return [.init(title: "Fixture edition", language: "he", isPrimary: true)]
    }
    func relatedSources(for locator: ActionTextRef, invocation: ActionPortInvocation) async throws -> [ActionRelatedSource] {
        readerCalls.append("reader.relatedSources")
        // Return the original provider's unfiltered relationships. The real Core
        // must apply this exact grant before any Hanlin-visible result escapes.
        return [
            .init(locator: .init(backend: locator.backend, workKey: "book:2", position: .legacyLine(1)),
                  displayRef: "FORBIDDEN_RELATED_WORK", category: "Commentary", relationshipType: "commentary"),
            .init(locator: .init(backend: locator.backend, workKey: locator.workKey, position: .legacyLine(1)),
                  displayRef: "Fixture related source", category: "Commentary", relationshipType: "commentary"),
        ]
    }
    func replaceReaderContext(_ context: ActionExecutionContext?) {
        binding = .init(context: binding.context, executionContext: binding.executionContext, backend: binding.backend,
            catalogRevision: binding.catalogRevision, availableReadActions: binding.availableReadActions,
            searchExecutionContext: binding.searchExecutionContext, readerExecutionContext: context)
    }
    func setUnavailable(_ actions: Set<String>) { unavailableActions = actions }
    func setWrongResultWork() { wrongResultWork = true }
    func setOversizedResult() { oversizedResult = true }
    func suspendSection() { holdSection = true }
    func releaseSection() { blockedSection?.resume(); blockedSection = nil }
    func waitForSection() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !sectionEntered {
            guard ContinuousClock.now < deadline else { throw NSError(domain: "ReaderWasNotEntered", code: 1) }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}

private actor Fixture: ActionBackendStatePort, ActionResolverPort, ActionSearchPort,
    ActionCatalogAuthorsPort, ActionTableOfContentsPort, OtzariaHanlinNavigationAuthority {
    var binding: OtzariaHanlinBinding
    var reads = 0
    var searchReads = 0
    var metadataReads = 0
    var serveReadActions = false
    var wrongSearchWork = false
    var searchHold = false
    var searchEntered = false
    var searchBlocked: CheckedContinuation<Void, Never>?
    var searchObservedCancellation = false
    var lastSearchQuery: ActionSearchQuery?
    var authorityRevoked = false
    var unavailableActions = Set<String>()
    var hold = false
    var entered = false
    var blocked: CheckedContinuation<Void, Never>?
    var wrongReceipt = false
    var navigationCount = 0
    var queuedTransition = false
    var holdTransition = false
    var transitionEntered = false
    var transitionBlocked: CheckedContinuation<Void, Never>?
    var staleSuccessor = false
    var holdAuthority = false
    var authorityEntered = false
    var authorityBlocked: CheckedContinuation<Void, Never>?
    init(binding: OtzariaHanlinBinding) { self.binding = binding }
    func current(for session: HanlinHostSession) async throws -> OtzariaHanlinBinding {
        if holdAuthority {
            holdAuthority = false; authorityEntered = true
            await withCheckedContinuation { authorityBlocked = $0 }
        }
        guard !authorityRevoked else { throw HanlinHostError.staleContext }
        return binding
    }
    func current(for context: HanlinHostContext) async throws -> OtzariaHanlinBinding {
        guard !authorityRevoked else { throw HanlinHostError.staleContext }
        return binding
    }
    func snapshot() async throws -> ActionBackendSnapshot { binding.backend }
    func report(for backend: ActionBackendID) async throws -> ActionBackendReport {
        reads += 1
        if hold {
            hold = false; entered = true
            await withCheckedContinuation { blocked = $0 }
        }
        let names = ActionRegistry.implemented.union(["notes.save", "search.countOccurrences"])
        return .init(id: backend, operations: Dictionary(uniqueKeysWithValues: names.map {
            ($0, .init(registered: true, supported: true, availableNow: !unavailableActions.contains($0)))
        }))
    }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: true)
    }
    func resolveWork(_ query: ActionResolveWorkQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionWorkRef> {
        guard serveReadActions else { throw ActionPortError.unavailable }
        metadataReads += 1
        return .unique(query.workRef ?? .init(backend: query.backend, workKey: "book:2"))
    }
    func resolveReference(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        guard serveReadActions else { throw ActionPortError.unavailable }
        metadataReads += 1
        return .unique(.init(backend: query.backend, workKey: query.workRef?.workKey ?? "book:2", position: .legacyLine(0)))
    }
    func catalogAuthors(backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogAuthor] {
        metadataReads += 1
        return [.init(id: "fixture-author", name: "Fixture author")]
    }
    func tableOfContents(for work: ActionWorkRef, maximumEntries: Int,
                         invocation: ActionPortInvocation) async throws -> [ActionSourceSectionEntry] {
        metadataReads += 1
        return [.init(locator: .init(backend: work.backend, workKey: work.workKey, position: .legacyLine(0)),
                      title: "Fixture chapter")]
    }
    func validateDestination(_ destination: ActionReaderDestination, invocation: ActionPortInvocation) async throws -> ActionReaderDestination { throw ActionPortError.unavailable }
    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage {
        guard serveReadActions else { throw ActionPortError.unavailable }
        searchReads += 1; lastSearchQuery = query; searchEntered = true
        if searchHold { await withCheckedContinuation { searchBlocked = $0 } }
        searchObservedCancellation = Task.isCancelled
        let work = wrongSearchWork ? "book:2" : (query.scopeWorkRefs.first?.workKey ?? "book:1")
        return .init(hits: [.init(id: "fixture-hit", locator: .init(backend: query.backend, workKey: work, position: .legacyLine(0)),
            title: "Fixture work", snippet: wrongSearchWork ? "FORBIDDEN_OTHER_WORK" : "Allowed fixture excerpt")],
            total: 1, precision: .exact, nextOffset: nil)
    }
    func enableReadActions() { serveReadActions = true }
    func setSearchHold() { searchHold = true }
    func setWrongSearchWork() { wrongSearchWork = true }
    func releaseSearch() { searchBlocked?.resume(); searchBlocked = nil }
    func revokeAuthority() { authorityRevoked = true }
    func replaceSearchContext(_ context: ActionExecutionContext) {
        binding = .init(context: binding.context, executionContext: binding.executionContext, backend: binding.backend,
            catalogRevision: binding.catalogRevision, availableReadActions: binding.availableReadActions,
            searchExecutionContext: context)
    }
    func removeSearchGrant() {
        binding = .init(context: binding.context, executionContext: binding.executionContext, backend: binding.backend,
            catalogRevision: binding.catalogRevision, availableReadActions: binding.availableReadActions)
    }
    func waitForSearch() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !searchEntered {
            guard ContinuousClock.now < deadline else { throw NSError(domain: "SearchWasNotEntered", code: 1) }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
    func open(_ destination: HanlinHostDestination, binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationResult {
        if wrongReceipt { return .presented(requestID: UUID(), context: destination.context,
            objectReference: destination.objectReference, blockReference: destination.blockReference) }
        return .queued(requestID: destination.requestID, context: destination.context)
    }
    func openWithContextTransition(_ destination: HanlinHostDestination,
        session: HanlinHostSession, binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationReceipt {
        navigationCount += 1
        if queuedTransition {
            return .init(originalSession: session,
                result: .queued(requestID: destination.requestID, context: destination.context))
        }
        if holdTransition {
            transitionEntered = true
            await withCheckedContinuation { transitionBlocked = $0 }
        }
        changeGeneration()
        let successor = HanlinHostSession(conversationID: session.conversationID, context: self.binding.context)
        let receipt = HanlinHostNavigationReceipt(originalSession: session,
            result: .presented(requestID: wrongReceipt ? UUID() : destination.requestID,
                context: destination.context, objectReference: destination.objectReference,
                blockReference: destination.blockReference), successorSession: successor)
        if staleSuccessor { changeGeneration() }
        return receipt
    }
    func setQueuedTransition() { queuedTransition = true }
    func setStaleSuccessor() { staleSuccessor = true }
    func setTransitionHold() { holdTransition = true }
    func waitForTransition() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !transitionEntered {
            guard ContinuousClock.now < deadline else { throw NSError(domain: "TransitionNotEntered", code: 1) }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
    func releaseTransition() { transitionBlocked?.resume(); transitionBlocked = nil }
    func resetReads() { reads = 0 }
    func setUnavailable(_ actions: Set<String>) { unavailableActions = actions }
    func setHold() { hold = true }
    func setAuthorityHold() { holdAuthority = true }
    func waitForAuthority() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !authorityEntered {
            guard ContinuousClock.now < deadline else {
                throw NSError(domain: "AuthorityWasNotEntered", code: 1)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
    func releaseAuthority() { authorityBlocked?.resume(); authorityBlocked = nil }
    func waitForRead() async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !entered {
            guard ContinuousClock.now < deadline else {
                throw NSError(domain: "CorePortWasNotEntered", code: 1)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
    func release() { blocked?.resume(); blocked = nil }
    func setWrongReceipt() { wrongReceipt = true }
    func changeGeneration() {
        let old = binding.context
        let context = HanlinHostContext(namespace: old.namespace, sceneID: old.sceneID, generation: UUID(),
            objectReference: old.objectReference, selectionReferences: old.selectionReferences,
            sourceRevision: old.sourceRevision)
        binding = .init(context: context, executionContext: binding.executionContext, backend: binding.backend,
            catalogRevision: binding.catalogRevision, availableReadActions: binding.availableReadActions,
            searchExecutionContext: binding.searchExecutionContext)
    }
}

// The XCTest instance has no stored mutable test state; every fixture is an actor.
// No UI/main-thread work occurs in this portable contract suite.
final class OtzariaHanlinHostAdapterTests: XCTestCase, @unchecked Sendable {
    private func setup(rights: Bool = true, foreground: Bool = true, nativeSceneID: String? = nil,
                       additionalReadTools: Set<String> = []) async throws
        -> (Fixture, OtzariaHanlinHostAdapter, HanlinHostSession, HanlinHostCatalog) {
        let scene = UUID()
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "fixture-only",
            workspace: "fixture-workspace", space: "fixture-space"), sceneID: scene, generation: UUID(),
            objectReference: "otzaria|book:1", sourceRevision: "source-1")
        let execution = ActionExecutionContext(subjectID: "fixture-only", origin: .internalAI,
            allowedBackends: [.otzaria], contentRights: rights ? [.otzaria] : [],
            scopes: [.discovery, .contentRead, .navigation],
            foregroundSceneID: foreground ? (nativeSceneID ?? scene.uuidString) : nil, maxResultBytes: 65_536)
        let binding = OtzariaHanlinBinding(context: context, executionContext: execution,
            backend: .init(backend: .otzaria, generation: 9_007_199_254_740_993),
            catalogRevision: .init(7), availableReadActions: ActionRegistry.implemented
                .subtracting(["catalog.listAuthors", "reader.getTOC"])
                .union(["notes.save"]).union(additionalReadTools))
        let fixture = Fixture(binding: binding)
        let core = try ActionExecutor(state: fixture, resolver: fixture, search: fixture)
        let adapter = try OtzariaHanlinHostAdapter(core: core, authority: fixture)
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let catalog = try await adapter.catalog(for: context)
        // Admission/discovery is observed separately from the execution-count
        // assertions below; those still prove malformed/replayed calls do not execute.
        await fixture.resetReads()
        return (fixture, adapter, session, catalog)
    }
    private func invocation(_ session: HanlinHostSession, _ catalog: HanlinHostCatalog,
                            raw: String? = "{}", outputLimit: Int = 65_536,
                            guarantee: HanlinHostWriteGuarantee = .readOnly,
                            provider: String? = nil, revision: UInt64? = nil,
                            deadline: Date? = nil, toolID: String = "system.list-backends") throws -> HanlinHostInvocation {
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.logicalToolID.localToolID.rawValue == toolID })
        let logical = HanlinLogicalToolID(providerInstanceID: try provider.map { try .init(validating: $0) }
            ?? tool.route.logicalToolID.providerInstanceID, localToolID: tool.route.logicalToolID.localToolID)
        let request = HanlinToolInvocationRequest(id: try .init(validating: "inv-" + UUID().uuidString.lowercased()),
            logicalToolID: logical, aliasUsed: tool.route.alias, descriptorRevision: tool.route.descriptorRevision,
            routingTableRevision: revision.map(HanlinCatalogRevision.init) ?? catalog.revision,
            arguments: .object([:]), origin: .assistantModel, deadline: deadline,
            limits: try .init(maximumOutputBytes: outputLimit))
        return .init(request: request, session: session, runID: UUID(), step: 0, providerCallID: "fixture",
            writeGuarantee: guarantee, expectedRevision: session.context.sourceRevision,
            originalArgumentsJSON: raw.map { Data($0.utf8) })
    }

    func testCatalogIsExactReadOnlyProjectionAndBackendQualified() async throws {
        let (_, _, _, catalog) = try await setup()
        XCTAssertEqual(catalog.tools.count, 4)
        XCTAssertTrue(catalog.tools.allSatisfy { $0.writeGuarantee == .readOnly })
        XCTAssertTrue(catalog.tools.allSatisfy { $0.route.logicalToolID.providerInstanceID.rawValue == "otzaria.actioncore.otzaria" })
        XCTAssertFalse(catalog.tools.contains { $0.route.logicalToolID.localToolID.rawValue.contains("reader") })
        XCTAssertTrue(catalog.tools.allSatisfy { $0.originalInputSchemaJSON != nil })
    }
    func testContentRightsHideSearchButPreserveCanonicalMetadataActions() async throws {
        let (_, _, _, catalog) = try await setup(rights: false)
        // ActionCore declares both catalog actions risk tier zero. Content
        // rights protect search content, not the original public work metadata.
        XCTAssertEqual(Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue }),
                       ["system.list-backends", "catalog.resolve-work", "catalog.resolve-reference"])
    }

    func testAuthorizedAuthorDiscoveryUsesSameOriginalCatalogWithoutContentRights() async throws {
        let (fixture, adapter, session, catalog) = try await setup(rights: false,
            additionalReadTools: ["catalog.listAuthors", "reader.getTOC"])
        let names = Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
        XCTAssertTrue(names.contains("catalog.list-authors"))
        XCTAssertFalse(names.contains("reader.get-toc"))
        let request = try invocation(session, catalog, toolID: "catalog.list-authors")
        let response = try await adapter.execute(request) { _ in }
        let reads = await fixture.metadataReads
        XCTAssertEqual(reads, 1)
        guard case .completed(let output) = response.result.outcome,
              case .text(let json) = output.first else { return XCTFail("The original author query did not complete") }
        XCTAssertTrue(json.contains("Fixture author"))
    }

    func testExplicitContentRightsUnlockNativeTableOfContentsWithTypedWorkReference() async throws {
        let (fixture, adapter, session, catalog) = try await setup(additionalReadTools: ["reader.getTOC"])
        let request = try invocation(session, catalog,
            raw: #"{"workRef":{"backend":"otzaria","workKey":"book:2"}}"#, toolID: "reader.get-toc")
        let response = try await adapter.execute(request) { _ in }
        let reads = await fixture.metadataReads
        XCTAssertEqual(reads, 1)
        guard case .completed(let output) = response.result.outcome,
              case .text(let json) = output.first else { return XCTFail("The original table of contents did not complete") }
        XCTAssertTrue(json.contains("Fixture chapter"))
        XCTAssertTrue(json.contains("book:2"))
    }

    func testCatalogUsesSamePolicyAsOriginalCoreWithoutContentRights() async throws {
        let (fixture, _, session, catalog) = try await setup(rights: false)
        let core = try ActionExecutor(state: fixture, resolver: fixture, search: fixture)
        let binding = try await fixture.current(for: session)
        let original = await core.advertisedActions(for: binding.backend.backend, context: binding.executionContext)
        let names = ["system.listBackends": "system.list-backends",
                     "catalog.resolveWork": "catalog.resolve-work",
                     "catalog.resolveReference": "catalog.resolve-reference",
                     "search.query": "search.query"]
        let expected = Set(original.compactMap { names[$0.id] })
        XCTAssertEqual(expected, ["system.list-backends", "catalog.resolve-work", "catalog.resolve-reference"])
        XCTAssertEqual(Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue }), expected)
    }

    func testCatalogUsesCanonicalAvailabilityAndDoesNotExposeMetadataOnlyActions() async throws {
        let (fixture, adapter, session, _) = try await setup()
        await fixture.setUnavailable(["catalog.resolveWork", "catalog.resolveReference", "search.query"])
        let catalog = try await adapter.catalog(for: session.context)
        XCTAssertEqual(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue }, ["system.list-backends"])
        XCTAssertFalse(catalog.tools.contains { $0.route.logicalToolID.localToolID.rawValue.contains("save") })
        XCTAssertFalse(catalog.tools.contains { $0.route.logicalToolID.localToolID.rawValue.contains("count") })
    }

    func testCanonicalCatalogReadRevalidatesOriginalHostAfterAwait() async throws {
        let (fixture, adapter, session, _) = try await setup()
        await fixture.setHold()
        let work = Task { try await adapter.catalog(for: session.context) }
        do { try await fixture.waitForRead() }
        catch { work.cancel(); await fixture.release(); throw error }
        await fixture.changeGeneration()
        await fixture.release()
        do { _ = try await work.value; XCTFail("Revoked catalog escaped the original host authority") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
    }
    func testRealCoreExecutionPreservesGenerationBeyondDoublePrecision() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let call = try invocation(session, catalog)
        let result = try await adapter.execute(call) { _ in }
        guard case .completed(let content) = result.result.outcome, case .text(let text) = content.first else {
            return XCTFail("Actual ActionCore result was not returned")
        }
        let core = try JSONDecoder().decode(ActionResult.self, from: Data(text.utf8))
        XCTAssertEqual(core.requestId, call.resultID)
        XCTAssertEqual(core.backendGeneration, 9_007_199_254_740_993)
        XCTAssertEqual(core.action, "system.listBackends")
        XCTAssertEqual(core.status, .completed)
        XCTAssertEqual(result.effectState, .confirmedNoEffect)
        let count = await fixture.reads; XCTAssertEqual(count, 1)
    }
    func testMissingOriginalArgumentsAndDuplicateKeysNeverReachCorePorts() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        for raw: String? in [nil, "{\"includeReadiness\":true,\"includeReadiness\":false}"] {
            do { _ = try await adapter.execute(invocation(session, catalog, raw: raw)) { _ in }; XCTFail("Invalid raw input accepted") }
            catch {}
        }
        let count = await fixture.reads; XCTAssertEqual(count, 0)
    }
    func testCanonicalSchemaRejectionNeverBecomesCompleted() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let result = try await adapter.execute(invocation(session, catalog, raw: "{\"unexpected\":true}")) { _ in }
        guard case .failed = result.result.outcome else { return XCTFail("Canonical failure was relabeled success") }
        let count = await fixture.reads; XCTAssertEqual(count, 0)
    }
    func testForeignProviderAndStaleCatalogAreRejected() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let calls = [try invocation(session, catalog, provider: "foreign.provider"),
                     try invocation(session, catalog, revision: 8)]
        for call in calls {
            do { _ = try await adapter.execute(call) { _ in }; XCTFail("Foreign/stale request accepted") }
            catch let error as HanlinHostError { XCTAssertEqual(error, .unknownTool) }
        }
        let count = await fixture.reads; XCTAssertEqual(count, 0)
    }
    func testMutationGuaranteeIsRejectedBeforeDispatch() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        do { _ = try await adapter.execute(invocation(session, catalog, guarantee: .hostManagedMutation)) { _ in }; XCTFail("Mutation accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .unsupportedConditionalWrite) }
        let count = await fixture.reads; XCTAssertEqual(count, 0)
    }
    func testExternalReadAliasesPreserveEntireGrantWithoutAddingWrites() async throws {
        let (_, _, session, original) = try await setup()
        let prototype = try XCTUnwrap(original.tools.first)
        func tool(_ index: Int, guarantee: HanlinHostWriteGuarantee = .readOnly) throws -> HanlinHostTool {
            let logical = HanlinLogicalToolID(providerInstanceID: prototype.route.logicalToolID.providerInstanceID,
                localToolID: try HanlinToolID(validating: "fixture.read-\(index)"))
            let revision = prototype.route.descriptorRevision
            let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision,
                owner: .system, title: .init(["en": "Fixture"]), summary: .init(["en": "Catalog fixture"]),
                inputSchema: prototype.descriptor.inputSchema, risk: .read, presentation: .init())
            return .init(route: .init(alias: "fixture_\(index)", logicalToolID: logical, descriptorRevision: revision),
                descriptor: descriptor, writeGuarantee: guarantee)
        }
        func aliases(_ tools: [HanlinHostTool]) throws -> Set<String> {
            try OtzariaHanlinHostAdapter.externalReadAliases(in: .init(apiVersion: .init(major: 1, minor: 2),
                revision: original.revision, context: session.context, tools: tools))
        }
        let reads = try (0..<129).map { try tool($0) }
        let write = try tool(129, guarantee: .hostManagedMutation)
        XCTAssertEqual(try aliases(reads + [write]), Set(reads.map(\.route.alias)))
        XCTAssertThrowsError(try aliases([write]))
        XCTAssertThrowsError(try aliases(reads + [reads[0]]))
    }

    func testContinuousDispatcherRetainsOriginalProviderReplay() async throws {
        let (fixture, host, session, catalog) = try await setup()
        let dispatcher = HanlinHostDispatcher(host: host), run = UUID()
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.logicalToolID.localToolID.rawValue == "system.list-backends" })
        func read(_ index: Int) async throws -> UUID {
            let value = try await dispatcher.dispatch(alias: tool.route.alias, argumentsJSON: "{}",
                providerCallID: "read-\(index)", runID: run, step: index, session: session,
                catalog: catalog, limits: .init(maximumOutputBytes: 65_536))
            guard case .completed(let content) = value.result.outcome, case .text(let text) = content.first else {
                throw HanlinHostError.resultMismatch
            }
            let result = try JSONDecoder().decode(ActionResult.self, from: Data(text.utf8))
            XCTAssertEqual(result.status, .completed)
            XCTAssertEqual(result.action, "system.listBackends")
            return result.requestId
        }
        let first = try await read(0)
        var ids: Set<UUID> = [first]
        for index in 1...256 { ids.insert(try await read(index)) }
        XCTAssertEqual(ids.count, 257)
        let replay = try await read(0)
        XCTAssertEqual(replay, first)
        let reads = await fixture.reads
        XCTAssertEqual(reads, 257)
    }

    func testContinuousAuthorizedHostReadsKeepReplayProtection() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let first = try invocation(session, catalog)
        for index in 0..<257 {
            let call = try index == 0 ? first : invocation(session, catalog)
            let result = try await adapter.execute(call) { _ in }
            guard case .completed(let content) = result.result.outcome, case .text(let text) = content.first else {
                return XCTFail("Missing canonical result at invocation \(index + 1)")
            }
            let core = try JSONDecoder().decode(ActionResult.self, from: Data(text.utf8))
            XCTAssertEqual(core.status, .completed)
            XCTAssertEqual(core.requestId, call.resultID)
            XCTAssertEqual(core.action, "system.listBackends")
        }
        do { _ = try await adapter.execute(first) { _ in }; XCTFail("Old invocation replayed") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .duplicateInvocation) }
        try await adapter.drainRetiredSession(session)
        do { _ = try await adapter.execute(invocation(session, catalog)) { _ in }; XCTFail("Retired grant accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
        let reads = await fixture.reads
        XCTAssertEqual(reads, 257)
    }

    func testReplayDoesNotExecuteAgain() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let call = try invocation(session, catalog)
        _ = try await adapter.execute(call) { _ in }
        do { _ = try await adapter.execute(call) { _ in }; XCTFail("Replay accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .duplicateInvocation) }
        let count = await fixture.reads; XCTAssertEqual(count, 1)
    }
    func testContextRevocationDuringReadSuppressesResult() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let call = try invocation(session, catalog)
        await fixture.setHold()
        let work = Task { try await adapter.execute(call) { _ in } }
        try await fixture.waitForRead(); await fixture.changeGeneration(); await fixture.release()
        do { _ = try await work.value; XCTFail("Stale result exposed") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
    }
    func testExplicitCancellationReachesOriginalCoreTask() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let call = try invocation(session, catalog)
        await fixture.setHold()
        let work = Task { try await adapter.execute(call) { _ in } }
        try await fixture.waitForRead(); await adapter.cancel(call.request.id); await fixture.release()
        let result = try await work.value
        guard case .failed(let error) = result.result.outcome else { return XCTFail("Cancellation became success") }
        XCTAssertEqual(error.code, .cancelled)
    }
    func testCancellationDuringAuthorityLookupNeverReachesCore() async throws {
        let (fixture, adapter, session, catalog) = try await setup()
        let call = try invocation(session, catalog)
        await fixture.setAuthorityHold()
        let work = Task { try await adapter.execute(call) { _ in } }
        try await fixture.waitForAuthority()
        await adapter.cancel(call.request.id)
        await fixture.releaseAuthority()
        do { _ = try await work.value; XCTFail("Cancelled admission reached execution") }
        catch is CancellationError {}
        let count = await fixture.reads; XCTAssertEqual(count, 0)
    }
    func testOutputLimitAndExpiredDeadlineAreEnforced() async throws {
        let (_, adapter, session, catalog) = try await setup()
        do { _ = try await adapter.execute(invocation(session, catalog, outputLimit: 1)) { _ in }; XCTFail("Oversized output accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .outputLimitExceeded) }
        do { _ = try await adapter.execute(invocation(session, catalog, deadline: .distantPast)) { _ in }; XCTFail("Expired request accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .deadlineExceeded) }
    }
    func testQueuedNavigationIsNotPresentedAndForeignReceiptIsRejected() async throws {
        let (fixture, adapter, session, _) = try await setup()
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        let queued = try await adapter.open(destination)
        XCTAssertFalse(queued.presentationAcknowledged)
        await fixture.setWrongReceipt()
        do { _ = try await adapter.open(destination); XCTFail("Foreign receipt accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .resultMismatch) }
    }
    func testOpaqueNativeSceneIDIsNotReinterpretedAsSDKSceneUUID() async throws {
        let (_, adapter, session, _) = try await setup(nativeSceneID: "original-native-scene-owner")
        let result = try await adapter.open(.init(context: session.context, objectReference: "native.history"))
        // Exact same authority seam returns queued, never an invented UI receipt.
        XCTAssertFalse(result.presentationAcknowledged)
        guard case .queued(_, let context) = result else { return XCTFail("Unexpected presentation receipt") }
        XCTAssertEqual(context, session.context)
    }

    func testEmptyNativeForegroundIdentityIsDenied() async throws {
        let (_, adapter, session, _) = try await setup(nativeSceneID: "")
        do {
            _ = try await adapter.open(.init(context: session.context, objectReference: "native.history"))
            XCTFail("Empty native scene identity accepted")
        } catch let error as HanlinHostError { XCTAssertEqual(error, .denied) }
    }

    func testBackgroundNavigationIsDenied() async throws {
        let (_, adapter, session, _) = try await setup(foreground: false)
        do { _ = try await adapter.open(.init(context: session.context, objectReference: "native.history")); XCTFail("Background navigation accepted") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .denied) }
    }
    func testAPI12TransitionReturnsLiveCorrelatedSuccessor() async throws {
        let (fixture, adapter, session, _) = try await setup()
        XCTAssertEqual(adapter.apiVersion.minor, 2)
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        let receipt = try await adapter.openWithContextTransition(destination, session: session)
        try receipt.validate(for: destination, session: session)
        XCTAssertTrue(receipt.presentationAcknowledged)
        let successor = try XCTUnwrap(receipt.successorSession)
        XCTAssertNotEqual(successor.id, session.id)
        XCTAssertNotEqual(successor.context.generation, session.context.generation)
        let current = try await adapter.context(for: successor)
        XCTAssertEqual(current, successor.context)
        let count = await fixture.navigationCount; XCTAssertEqual(count, 1)
    }

    func testAPI12QueuedReceiptNeverIssuesSuccessorOrRepeats() async throws {
        let (fixture, adapter, session, _) = try await setup()
        await fixture.setQueuedTransition()
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        let receipt = try await adapter.openWithContextTransition(destination, session: session)
        XCTAssertFalse(receipt.presentationAcknowledged)
        XCTAssertNil(receipt.successorSession)
        do { _ = try await adapter.openWithContextTransition(destination, session: session); XCTFail("Queued route repeated") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .duplicateInvocation) }
        let count = await fixture.navigationCount; XCTAssertEqual(count, 1)
    }

    func testAPI12RejectsMismatchedNativeAcknowledgement() async throws {
        let (fixture, adapter, session, _) = try await setup()
        await fixture.setWrongReceipt()
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        do { _ = try await adapter.openWithContextTransition(destination, session: session); XCTFail("Foreign acknowledgement escaped") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .resultMismatch) }
        let retained = await adapter.navigationReceipt(for: destination.requestID, session: session)
        XCTAssertNil(retained)
    }

    func testAPI12RetainsReceiptWhenSuccessorWasRevoked() async throws {
        let (fixture, adapter, session, _) = try await setup()
        await fixture.setStaleSuccessor()
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        do { _ = try await adapter.openWithContextTransition(destination, session: session); XCTFail("Stale successor escaped") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
        let retained = await adapter.navigationReceipt(for: destination.requestID, session: session)
        XCTAssertTrue(try XCTUnwrap(retained).presentationAcknowledged)
    }

    func testAPI12CancellationBeforeAuthorityReturnHasNoNativeEffect() async throws {
        let (fixture, adapter, session, _) = try await setup()
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        await fixture.setAuthorityHold()
        let work = Task { try await adapter.openWithContextTransition(destination, session: session) }
        try await fixture.waitForAuthority(); work.cancel(); await fixture.releaseAuthority()
        do { _ = try await work.value; XCTFail("Cancelled navigation entered") }
        catch is CancellationError {}
        let count = await fixture.navigationCount; XCTAssertEqual(count, 0)
    }

    func testAPI12CancellationAfterEntryRetainsReceiptWithoutClaimingRollback() async throws {
        let (fixture, adapter, session, _) = try await setup()
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        await fixture.setTransitionHold()
        let work = Task { try await adapter.openWithContextTransition(destination, session: session) }
        try await fixture.waitForTransition(); work.cancel(); await fixture.releaseTransition()
        do { _ = try await work.value; XCTFail("Cancelled result was delivered") }
        catch is CancellationError {}
        let retained = await adapter.navigationReceipt(for: destination.requestID, session: session)
        XCTAssertTrue(try XCTUnwrap(retained).presentationAcknowledged)
        let count = await fixture.navigationCount; XCTAssertEqual(count, 1)
    }

    func testAPI12DeniesBackgroundBeforeNativeEffect() async throws {
        let (fixture, adapter, session, _) = try await setup(foreground: false)
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        do { _ = try await adapter.openWithContextTransition(destination, session: session); XCTFail("Background route entered") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .denied) }
        let count = await fixture.navigationCount; XCTAssertEqual(count, 0)
    }

    func testSDKDispatcherAcceptsHostTransitionAndRetiresOriginalSession() async throws {
        let (fixture, adapter, session, _) = try await setup()
        let dispatcher = HanlinHostDispatcher(host: adapter)
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        let receipt = try await dispatcher.openWithContextTransition(destination, session: session)
        let successor = try XCTUnwrap(receipt.successorSession)
        XCTAssertTrue(receipt.presentationAcknowledged)
        let current = try await adapter.context(for: successor)
        XCTAssertEqual(current, successor.context)
        do { _ = try await dispatcher.open(destination, session: session); XCTFail("Retired original session reused") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
        let retained = await dispatcher.navigationReceipts(for: session)
        XCTAssertEqual(retained, [receipt])
        let count = await fixture.navigationCount; XCTAssertEqual(count, 1)
    }

    func testSDKDispatcherDoesNotRepeatQueuedHostTransition() async throws {
        let (fixture, adapter, session, _) = try await setup()
        await fixture.setQueuedTransition()
        let dispatcher = HanlinHostDispatcher(host: adapter)
        let destination = HanlinHostDestination(context: session.context, objectReference: "native.history")
        let receipt = try await dispatcher.openWithContextTransition(destination, session: session)
        XCTAssertFalse(receipt.presentationAcknowledged)
        do { _ = try await dispatcher.openWithContextTransition(destination, session: session); XCTFail("Queued source click was repeated") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .duplicateInvocation) }
        let count = await fixture.navigationCount; XCTAssertEqual(count, 1)
    }

    // The following tests execute the original Core, actual downstream issuer /
    // adapter, and where named the unmodified original SDK dispatcher. Backend
    // contents and native source observations are explicit fixture doubles.
    private func scopedSetup() async throws
        -> (Fixture, OtzariaHanlinHostAdapter, HanlinHostSession, HanlinHostCatalog, ActionExecutionContext) {
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "fixture-profile",
            workspace: "fixture-group", space: "otzaria"), sceneID: UUID(), generation: UUID(),
            objectReference: "fixture-original-reader", sourceRevision: "fixture-source-and-configuration")
        let metadata = ActionExecutionContext(subjectID: "fixture-native-owner", origin: .internalAI,
            allowedBackends: [.otzaria], scopes: [.discovery, .navigation], foregroundSceneID: "fixture-native-scene")
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture book")
        let binding = OtzariaHanlinBinding(context: context, executionContext: metadata,
            backend: .init(backend: .otzaria, generation: 73), catalogRevision: .init(73),
            availableReadActions: ["system.listBackends", "catalog.resolveWork", "catalog.resolveReference", "search.query"],
            searchExecutionContext: try scope.searchContext(from: metadata))
        let fixture = Fixture(binding: binding)
        await fixture.enableReadActions()
        let core = try ActionExecutor(state: fixture, resolver: fixture, search: fixture)
        let adapter = try OtzariaHanlinHostAdapter(core: core, authority: fixture)
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let catalog = try await adapter.catalog(for: context)
        await fixture.resetReads()
        return (fixture, adapter, session, catalog, metadata)
    }

    private var scopedQuery: String {
        #"{"backend":"otzaria","text":"fixture","scopeWorkRefs":[{"backend":"otzaria","workKey":"book:1"}],"limit":2}"#
    }

    private func completedAction(_ result: HanlinHostExecutionResult) throws -> ActionResult {
        guard case .completed(let blocks) = result.result.outcome, case .text(let value) = blocks.first else {
            XCTFail("Expected actual Core completion"); throw HanlinHostError.invalidRecord
        }
        return try JSONDecoder().decode(ActionResult.self, from: Data(value.utf8))
    }

    func testScopedReadIssuerRejectsUnknownBackendAndNoncanonicalWork() throws {
        for backend in [ActionBackendID.sefaria, .sefariaEmbedded] {
            XCTAssertThrowsError(try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: backend, workKey: "book:1"), title: "Fixture"))
        }
        for key in ["book:0", "book:-1", "book:01", "book:1extra", "Genesis", ""] {
            XCTAssertThrowsError(try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: key), title: "Fixture"))
        }
        XCTAssertThrowsError(try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1", catalogRevision: "guessed"), title: "Fixture"))
        XCTAssertThrowsError(try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: " "))
    }

    func testScopedReadIssuerKeepsMetadataContextAndBoundsOnlySearch() async throws {
        let (fixture, _, session, _, originalMetadata) = try await scopedSetup()
        let binding = try await fixture.current(for: session)
        XCTAssertEqual(binding.executionContext, originalMetadata)
        XCTAssertTrue(binding.executionContext.contentRights.isEmpty)
        XCTAssertNil(binding.executionContext.allowedWorkKeys)
        let read = try XCTUnwrap(binding.searchExecutionContext)
        XCTAssertEqual(read.contentRights, [.otzaria])
        XCTAssertEqual(read.allowedBackends, [.otzaria])
        XCTAssertEqual(read.allowedWorkKeys, [.otzaria: ["book:1"]])
        XCTAssertEqual(read.scopes, [.discovery, .contentRead])
        XCTAssertEqual(read.foregroundSceneID, originalMetadata.foregroundSceneID)
        XCTAssertEqual(read.maxActions, binding.executionContext.maxActions)
        XCTAssertEqual(read.maxResultBytes, 32_768)
    }

    func testScopedReadIssuerRejectsMissingForegroundOrForeignOrigin() throws {
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture")
        for context in [
            ActionExecutionContext(subjectID: "fixture", origin: .internalAI, allowedBackends: [.otzaria], scopes: [.discovery]),
            ActionExecutionContext(subjectID: "fixture", origin: .mcp, allowedBackends: [.otzaria], scopes: [.discovery], foregroundSceneID: "scene"),
            ActionExecutionContext(subjectID: "fixture", origin: .internalAI, allowedBackends: [.otzaria, .sefaria], scopes: [.discovery], foregroundSceneID: "scene")
        ] { XCTAssertThrowsError(try scope.searchContext(from: context)) }
    }

    func testAllowedScopedSearchExecutesOriginalCoreAndPreservesExactQuery() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        XCTAssertEqual(Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue }),
            ["system.list-backends", "catalog.resolve-work", "catalog.resolve-reference", "search.query"])
        let value = try await adapter.execute(invocation(session, catalog, raw: scopedQuery, toolID: "search.query")) { _ in }
        let result = try completedAction(value)
        XCTAssertEqual(result.action, "search.query")
        XCTAssertEqual(result.status, .completed)
        XCTAssertEqual(result.backendGeneration, 73)
        XCTAssertEqual(value.effectState, .confirmedNoEffect)
        let observed = await fixture.lastSearchQuery
        XCTAssertEqual(observed?.scopeWorkRefs, [.init(backend: .otzaria, workKey: "book:1")])
        XCTAssertEqual(observed?.limit, 2)
        let count = await fixture.searchReads; XCTAssertEqual(count, 1)
    }

    func testScopedSearchRejectsMissingAndBroaderScopeBeforeBackendRead() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        for raw in [
            #"{"backend":"otzaria","text":"fixture"}"#,
            #"{"backend":"otzaria","text":"fixture","scopeWorkRefs":[]}"#,
            #"{"backend":"otzaria","text":"fixture","scopeWorkRefs":[{"backend":"otzaria","workKey":"book:2"}]}"#,
            #"{"backend":"otzaria","text":"fixture","scopeWorkRefs":[{"backend":"otzaria","workKey":"book:1"},{"backend":"otzaria","workKey":"book:2"}]}"#
        ] {
            let value = try await adapter.execute(invocation(session, catalog, raw: raw, toolID: "search.query")) { _ in }
            guard case .failed = value.result.outcome else { return XCTFail("Out-of-scope search completed") }
        }
        let count = await fixture.searchReads; XCTAssertEqual(count, 0)
    }

    func testModelArgumentsCannotChooseContentContextOrBackend() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        for raw in [
            #"{"backend":"sefaria","text":"fixture","scopeWorkRefs":[{"backend":"sefaria","workKey":"book:1"}]}"#,
            #"{"backend":"otzaria","text":"fixture","scopeWorkRefs":[{"backend":"otzaria","workKey":"book:1"}],"contentRights":["otzaria"]}"#,
            #"{"backend":"otzaria","text":"fixture","scopeWorkRefs":[{"backend":"otzaria","workKey":"book:1"}],"searchExecutionContext":"unrestricted"}"#
        ] {
            let value = try await adapter.execute(invocation(session, catalog, raw: raw, toolID: "search.query")) { _ in }
            guard case .failed = value.result.outcome else { return XCTFail("Model supplied host authority") }
        }
        let count = await fixture.searchReads; XCTAssertEqual(count, 0)
    }

    func testRevokedReadGrantIsHiddenAndForcedOldToolCannotRead() async throws {
        let (fixture, adapter, session, oldCatalog, _) = try await scopedSetup()
        await fixture.removeSearchGrant()
        let current = try await adapter.catalog(for: session.context)
        XCTAssertEqual(Set(current.tools.map { $0.route.logicalToolID.localToolID.rawValue }),
            ["system.list-backends", "catalog.resolve-work", "catalog.resolve-reference"])
        let value = try await adapter.execute(invocation(session, oldCatalog, raw: scopedQuery, toolID: "search.query")) { _ in }
        guard case .failed = value.result.outcome else { return XCTFail("Removed read authority accepted an old descriptor") }
        let count = await fixture.searchReads; XCTAssertEqual(count, 0)
    }

    func testScopedSearchUsesActualCoreAvailabilityWithoutHidingOldMetadata() async throws {
        let (fixture, adapter, session, _, _) = try await scopedSetup()
        await fixture.setUnavailable(["search.query"])
        let current = try await adapter.catalog(for: session.context)
        XCTAssertEqual(Set(current.tools.map { $0.route.logicalToolID.localToolID.rawValue }),
            ["system.list-backends", "catalog.resolve-work", "catalog.resolve-reference"])
    }

    func testScopedReadDoesNotRestrictOriginalMetadataForAnotherWork() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        let requests: [(String, String)] = [
            ("system.list-backends", "{}"),
            ("catalog.resolve-work", #"{"backend":"otzaria","workRef":{"backend":"otzaria","workKey":"book:2"}}"#),
            ("catalog.resolve-reference", #"{"backend":"otzaria","workRef":{"backend":"otzaria","workKey":"book:2"},"section":"fixture"}"#)
        ]
        for (name, raw) in requests {
            let value = try await adapter.execute(invocation(session, catalog, raw: raw, toolID: name)) { _ in }
            XCTAssertEqual(try completedAction(value).status, .completed, name)
        }
        let metadata = await fixture.metadataReads; XCTAssertEqual(metadata, 2)
        let searches = await fixture.searchReads; XCTAssertEqual(searches, 0)
    }

    func testOriginalCoreRejectsBackendResponseOutsideAuthorizedWork() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        await fixture.setWrongSearchWork()
        let value = try await adapter.execute(invocation(session, catalog, raw: scopedQuery, toolID: "search.query")) { _ in }
        guard case .failed = value.result.outcome else { return XCTFail("Foreign work excerpt escaped") }
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(value), as: UTF8.self).contains("FORBIDDEN_OTHER_WORK"))
        let count = await fixture.searchReads; XCTAssertEqual(count, 1)
    }

    func testGrantRevocationDuringSearchSuppressesEvenCompletedBackendResult() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        await fixture.setSearchHold()
        let call = try invocation(session, catalog, raw: scopedQuery, toolID: "search.query")
        let work = Task { try await adapter.execute(call) { _ in } }
        do { try await fixture.waitForSearch() }
        catch { work.cancel(); await fixture.releaseSearch(); throw error }
        await fixture.removeSearchGrant()
        await fixture.releaseSearch()
        do { _ = try await work.value; XCTFail("Revoked read result escaped") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
    }

    func testScopedSearchCancellationReachesOriginalCoreWorker() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        await fixture.setSearchHold()
        let call = try invocation(session, catalog, raw: scopedQuery, toolID: "search.query")
        let work = Task { try await adapter.execute(call) { _ in } }
        do { try await fixture.waitForSearch() }
        catch { work.cancel(); await fixture.releaseSearch(); throw error }
        await adapter.cancel(call.request.id)
        await fixture.releaseSearch()
        let value = try await work.value
        guard case .failed(let error) = value.result.outcome else { return XCTFail("Cancelled search completed") }
        XCTAssertEqual(error.code, .cancelled)
        let cancelled = await fixture.searchObservedCancellation; XCTAssertTrue(cancelled)
    }

    func testOriginalSDKDispatcherConsumesScopedSearchWithoutSDKChanges() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.logicalToolID.localToolID.rawValue == "search.query" })
        let dispatcher = HanlinHostDispatcher(host: adapter)
        let value = try await dispatcher.dispatch(alias: tool.route.alias, argumentsJSON: scopedQuery,
            providerCallID: "fixture-scoped-call", runID: UUID(), step: 0, session: session, catalog: catalog,
            limits: .init(maximumOutputBytes: 65_536))
        XCTAssertEqual(try completedAction(value).status, .completed)
        let count = await fixture.searchReads; XCTAssertEqual(count, 1)
    }

    func testOriginalSDKInvalidationCancelsAndSuppressesInFlightScopedRead() async throws {
        let (fixture, adapter, session, catalog, _) = try await scopedSetup()
        await fixture.setSearchHold()
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.logicalToolID.localToolID.rawValue == "search.query" })
        let dispatcher = HanlinHostDispatcher(host: adapter)
        let query = scopedQuery
        let work = Task {
            try await dispatcher.dispatch(alias: tool.route.alias, argumentsJSON: query,
                providerCallID: "fixture-revoked-call", runID: UUID(), step: 0, session: session, catalog: catalog,
                limits: .init(maximumOutputBytes: 65_536))
        }
        do { try await fixture.waitForSearch() }
        catch { work.cancel(); await fixture.releaseSearch(); throw error }
        await fixture.revokeAuthority()
        await dispatcher.invalidate(session)
        await fixture.releaseSearch()
        do { _ = try await work.value; XCTFail("Retired SDK session exposed content") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
        let cancelled = await fixture.searchObservedCancellation; XCTAssertTrue(cancelled)
    }

    // Actual consent state uses the full native observation; this explicit
    // portable witness tests lifecycle without claiming UIKit/scene execution.
    private struct ConsentSource: Equatable {
        var backendGeneration = 7
        var rpcEpoch = 3
        var profile = "profile"
        var group = "group"
        var source = "original-source"
        var sourceRevision = 8
        var tab = "original-tab"
        var work = "book:1"
        var selection = "none"
    }

    @MainActor
    func testConsentConsumesOnlyOnceForExactDismissalSourceAndConfiguration() async throws {
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "fixture", workspace: "group", space: "otzaria"),
            sceneID: UUID(), generation: UUID())
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture")
        let id = UUID(), source = ConsentSource()
        let consent = OtzariaHanlinCurrentWorkReadConsent(session: session, scope: scope, configurationID: id, source: source)
        XCTAssertEqual(try consent.consume(dismissedSessionID: session.id, currentSource: source,
            namespace: context.namespace, configurationID: id), scope)
        XCTAssertThrowsError(try consent.consume(dismissedSessionID: session.id, currentSource: source,
            namespace: context.namespace, configurationID: id))
    }

    @MainActor
    func testConsentRejectsEveryChangedSourceDimensionWithoutGrant() async throws {
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "fixture", workspace: "group", space: "otzaria"),
            sceneID: UUID(), generation: UUID())
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture")
        let id = UUID(), source = ConsentSource()
        var changed: [ConsentSource] = []
        var v = source; v.backendGeneration += 1; changed.append(v)
        v = source; v.rpcEpoch += 1; changed.append(v)
        v = source; v.profile = "other"; changed.append(v)
        v = source; v.group = "other"; changed.append(v)
        v = source; v.source = "replacement"; changed.append(v)
        v = source; v.sourceRevision += 1; changed.append(v)
        v = source; v.tab = "other"; changed.append(v)
        v = source; v.work = "book:2"; changed.append(v)
        v = source; v.selection = "changed"; changed.append(v)
        for candidate in changed {
            let consent = OtzariaHanlinCurrentWorkReadConsent(session: session, scope: scope, configurationID: id, source: source)
            XCTAssertThrowsError(try consent.consume(dismissedSessionID: session.id, currentSource: candidate,
                namespace: context.namespace, configurationID: id))
            XCTAssertThrowsError(try consent.consume(dismissedSessionID: session.id, currentSource: source,
                namespace: context.namespace, configurationID: id), "Rejected witness must not become usable after a later source restoration")
        }
    }

    @MainActor
    func testConsentRejectsChangedConfigurationOrNamespaceAndRevocation() async throws {
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "fixture", workspace: "group", space: "otzaria"),
            sceneID: UUID(), generation: UUID())
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture")
        let id = UUID(), source = ConsentSource()
        let foreign = try HanlinConversationNamespace(app: "otzaria", account: "other-account", workspace: "group", space: "otzaria")
        for mode in 0..<3 {
            let consent = OtzariaHanlinCurrentWorkReadConsent(session: session, scope: scope, configurationID: id, source: source)
            if mode == 2 { consent.revoke() }
            XCTAssertThrowsError(try consent.consume(dismissedSessionID: session.id, currentSource: source,
                namespace: mode == 1 ? foreign : context.namespace, configurationID: mode == 0 ? UUID() : id))
        }
    }

    @MainActor
    func testSupersededDismissalCannotConsumeCurrentConsentEvenWhileDismissing() async throws {
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "fixture", workspace: "group", space: "otzaria"),
            sceneID: UUID(), generation: UUID())
        let current = HanlinHostSession(conversationID: UUID(), context: context)
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture")
        let id = UUID(), source = ConsentSource()
        let consent = OtzariaHanlinCurrentWorkReadConsent(session: current, scope: scope, configurationID: id, source: source)
        XCTAssertThrowsError(try consent.consume(dismissedSessionID: UUID(), currentSource: source,
            namespace: context.namespace, configurationID: id))
        XCTAssertEqual(try consent.consume(dismissedSessionID: current.id, currentSource: source,
            namespace: context.namespace, configurationID: id), scope)
    }

    func testSeparateReadContextWithoutContentRightsStaysClosed() async throws {
        let (fixture, adapter, session, oldCatalog, metadata) = try await scopedSetup()
        let denied = ActionExecutionContext(subjectID: metadata.subjectID, correlationID: metadata.correlationID,
            origin: .internalAI, allowedBackends: [.otzaria], contentRights: [], scopes: [.discovery, .contentRead],
            allowedWorkKeys: [.otzaria: ["book:1"]], foregroundSceneID: metadata.foregroundSceneID)
        await fixture.replaceSearchContext(denied)
        let current = try await adapter.catalog(for: session.context)
        XCTAssertEqual(current.tools.count, 3)
        XCTAssertFalse(current.tools.contains { $0.route.logicalToolID.localToolID.rawValue == "search.query" })
        let value = try await adapter.execute(invocation(session, oldCatalog, raw: scopedQuery, toolID: "search.query")) { _ in }
        guard case .failed(let error) = value.result.outcome else { return XCTFail("Missing content rights were inferred") }
        XCTAssertEqual(error.details, .object(["actionStatus": .string("failed"), "actionCode": .string("content_rights_required")]))
        let count = await fixture.searchReads; XCTAssertEqual(count, 0)
    }

    func testSeparateReadContextCannotBelongToAnotherSceneOrSubject() async throws {
        for foreignScene in [false, true] {
            let (fixture, adapter, session, _, metadata) = try await scopedSetup()
            let foreign = ActionExecutionContext(subjectID: foreignScene ? metadata.subjectID : "foreign-subject",
                correlationID: metadata.correlationID, origin: .internalAI, allowedBackends: [.otzaria],
                contentRights: [.otzaria], scopes: [.discovery, .contentRead], allowedWorkKeys: [.otzaria: ["book:1"]],
                foregroundSceneID: foreignScene ? "foreign-scene" : metadata.foregroundSceneID)
            await fixture.replaceSearchContext(foreign)
            do { _ = try await adapter.catalog(for: session.context); XCTFail("Foreign content context accepted") }
            catch let error as HanlinHostError { XCTAssertEqual(error, .denied) }
            let count = await fixture.searchReads; XCTAssertEqual(count, 0)
        }
    }

}


/// Explicit capability-owner double for composition integrity only. Native MCP,
/// Skills, provider and application acceptance remain separate original tests.
private actor CapabilityCompositionFixture: HanlinHostIntegration, HanlinHostCapabilitySource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 1)
    let identity: HanlinHostSession
    var tools: [HanlinHostTool]
    var revision: UInt64 = 101
    var activeAliases: [String]?
    var received: [HanlinHostInvocation] = []
    var cancelled = Set<HanlinToolInvocationID>()
    var catalogHeld = false
    var catalogEntered = false
    var catalogContinuation: CheckedContinuation<Void, Never>?
    var executionHeld = false
    var executionEntered = false
    var executionContinuation: CheckedContinuation<Void, Never>?

    init(identity: HanlinHostSession) throws {
        self.identity = identity
        let logical = try HanlinLogicalToolID(providerInstanceID: .init(validating: "fixture.original-mcp"),
                                              localToolID: .init(validating: "echo"))
        let schemaBytes = Data(#"{"type":"object","properties":{"value":{"type":"string"}}}"#.utf8)
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(schemaBytes, defaultDialect: .draft2020_12)
        let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: .init(3),
            owner: .system, title: .init(["en": "Original fixture capability"]),
            summary: .init(["en": "Explicit component double"]), inputSchema: schema, risk: .read, presentation: .init())
        tools = [.init(route: .init(alias: "mcp__fixture__echo", logicalToolID: logical, descriptorRevision: descriptor.descriptorRevision),
                       descriptor: descriptor, writeGuarantee: .hostManagedMutation, originalInputSchemaJSON: schemaBytes)]
    }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        guard session == identity else { throw HanlinHostError.staleContext }
        return identity.context
    }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        guard context == identity.context else { throw HanlinHostError.staleContext }
        if catalogHeld {
            catalogHeld = false; catalogEntered = true
            await withCheckedContinuation { catalogContinuation = $0 }
        }
        return .init(apiVersion: apiVersion, revision: .init(revision), context: context, tools: tools)
    }
    func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        _ = try await context(for: session)
        return .init(activeAliases: activeAliases ?? tools.map(\.route.alias),
                     skillIDs: ["original.skill"], instructions: ["Original instruction bytes"])
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        guard invocation.session == identity, invocation.request.routingTableRevision == .init(revision) else {
            throw HanlinHostError.staleContext
        }
        received.append(invocation)
        if executionHeld {
            executionHeld = false; executionEntered = true
            await withCheckedContinuation { executionContinuation = $0 }
        }
        let uncertain = cancelled.contains(invocation.request.id)
        return .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
            outcome: uncertain ? .failed(.init(code: .nativeFailure, userMessage: "Original uncertain outcome"))
                               : .completed([.text("Original capability result")]),
            completedAt: .now), effectState: uncertain ? .uncertain : .confirmedCommitted,
            context: identity.context, reconciliationReference: "original-owner-receipt")
    }
    func cancel(_ invocation: HanlinToolInvocationID) async { cancelled.insert(invocation) }
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func replaceTools(_ value: [HanlinHostTool]) { tools = value }
    func bumpRevision() { revision += 1 }
    func setActiveAliases(_ value: [String]) { activeAliases = value }
    func holdCatalog() { catalogHeld = true }
    func releaseCatalog() { catalogContinuation?.resume(); catalogContinuation = nil }
    func holdExecution() { executionHeld = true }
    func releaseExecution() { executionContinuation?.resume(); executionContinuation = nil }
    func waitForEntry(catalog: Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while catalog ? !catalogEntered : !executionEntered {
            guard ContinuousClock.now < deadline else { throw HanlinHostError.deadlineExceeded }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}

extension OtzariaHanlinHostAdapterTests {
    private func compositionSetup() async throws ->
        (Fixture, OtzariaHanlinHostAdapter, CapabilityCompositionFixture, OtzariaHanlinComposedHost,
         HanlinHostSession, HanlinHostCatalog) {
        let (native, library, identity, _) = try await setup()
        let assistant = try CapabilityCompositionFixture(identity: identity)
        let composed = OtzariaHanlinComposedHost(identity: identity, library: library, assistant: assistant)
        let catalog = try await composed.catalog(for: identity.context)
        return (native, library, assistant, composed, identity, catalog)
    }

    private func compositionInvocation(_ identity: HanlinHostSession, _ catalog: HanlinHostCatalog) throws -> HanlinHostInvocation {
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.alias == "mcp__fixture__echo" })
        let request = HanlinToolInvocationRequest(id: try .init(validating: "composition-" + UUID().uuidString.lowercased()),
            logicalToolID: tool.route.logicalToolID, aliasUsed: tool.route.alias, descriptorRevision: tool.route.descriptorRevision,
            routingTableRevision: catalog.revision, arguments: .object(["value": .string("9007199254740993")]),
            origin: .assistantModel, appSessionID: try .init(validating: "original-app-session"),
            runtimeSessionID: try .init(validating: "original-runtime-session"),
            grantIDs: [try .init(validating: "original-grant")], idempotencyKey: "original-idempotency",
            deadline: Date(timeIntervalSinceNow: 30), limits: try .init(maximumOutputBytes: 65536))
        return .init(request: request, session: identity, runID: UUID(), step: 4,
            providerCallID: "original-provider-call", writeGuarantee: tool.writeGuarantee,
            originalArgumentsJSON: Data("{ \"value\" : \"9007199254740993\" }\n".utf8), resultID: UUID())
    }

    func testCapabilityCompositionKeepsExactInputIdentityAndOriginalReceipt() async throws {
        let (_, library, assistant, composed, identity, catalog) = try await compositionSetup()
        let libraryCatalog = try await library.catalog(for: identity.context)
        XCTAssertEqual(catalog.tools.count, libraryCatalog.tools.count + 1)
        let stable = try await composed.catalog(for: identity.context)
        XCTAssertEqual(stable.revision, catalog.revision)
        let call = try compositionInvocation(identity, catalog)
        let result = try await composed.execute(call) { _ in }
        let calls = await assistant.received
        let forwarded = try XCTUnwrap(calls.first)
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(forwarded.request.routingTableRevision, .init(101))
        XCTAssertNotEqual(forwarded.request.routingTableRevision, call.request.routingTableRevision)
        XCTAssertEqual(forwarded.request.id, call.request.id)
        XCTAssertEqual(forwarded.request.logicalToolID, call.request.logicalToolID)
        XCTAssertEqual(forwarded.request.aliasUsed, call.request.aliasUsed)
        XCTAssertEqual(forwarded.request.descriptorRevision, call.request.descriptorRevision)
        XCTAssertEqual(forwarded.request.arguments, call.request.arguments)
        XCTAssertEqual(forwarded.request.origin, call.request.origin)
        XCTAssertEqual(forwarded.request.appSessionID, call.request.appSessionID)
        XCTAssertEqual(forwarded.request.runtimeSessionID, call.request.runtimeSessionID)
        XCTAssertEqual(forwarded.request.grantIDs, call.request.grantIDs)
        XCTAssertEqual(forwarded.request.idempotencyKey, call.request.idempotencyKey)
        XCTAssertEqual(forwarded.request.deadline, call.request.deadline)
        XCTAssertEqual(forwarded.request.limits, call.request.limits)
        XCTAssertEqual(forwarded.originalArgumentsJSON, call.originalArgumentsJSON)
        XCTAssertEqual(forwarded.session, call.session)
        XCTAssertEqual(forwarded.runID, call.runID)
        XCTAssertEqual(forwarded.resultID, call.resultID)
        XCTAssertEqual(forwarded.providerCallID, call.providerCallID)
        XCTAssertEqual(forwarded.step, call.step)
        XCTAssertEqual(forwarded.writeGuarantee, call.writeGuarantee)
        XCTAssertEqual(forwarded.expectedRevision, call.expectedRevision)
        XCTAssertEqual(result.effectState, .confirmedCommitted)
        XCTAssertEqual(result.reconciliationReference, "original-owner-receipt")
    }

    func testCapabilityCompositionKeepsLibraryExecutionInOriginalCore() async throws {
        let (_, _, assistant, composed, identity, catalog) = try await compositionSetup()
        let result = try await composed.execute(invocation(identity, catalog)) { _ in }
        let original = try completedAction(result)
        XCTAssertEqual(original.status, .completed)
        let calls = await assistant.received
        XCTAssertTrue(calls.isEmpty)
        XCTAssertEqual(result.effectState, .confirmedNoEffect)
    }

    func testCapabilityCompositionRejectsChangedConstituentRevisionBeforeDispatch() async throws {
        let (_, _, assistant, composed, identity, catalog) = try await compositionSetup()
        let call = try compositionInvocation(identity, catalog)
        await assistant.bumpRevision()
        do { _ = try await composed.execute(call) { _ in }; XCTFail("Stale aggregate route dispatched") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
        let calls = await assistant.received
        XCTAssertTrue(calls.isEmpty)
    }

    func testCapabilityCompositionRejectsDuplicateAliasAndLogicalIdentity() async throws {
        for duplicateAlias in [true, false] {
            let (_, library, assistant, composed, identity, _) = try await compositionSetup()
            let local = try await library.catalog(for: identity.context)
            let first = try XCTUnwrap(local.tools.first)
            let route = HanlinToolRoute(alias: duplicateAlias ? first.route.alias : "different_fixture_alias",
                logicalToolID: first.route.logicalToolID, descriptorRevision: first.route.descriptorRevision)
            await assistant.replaceTools([.init(route: route, descriptor: first.descriptor,
                writeGuarantee: first.writeGuarantee, originalInputSchemaJSON: first.originalInputSchemaJSON)])
            do { _ = try await composed.catalog(for: identity.context); XCTFail("Duplicate original authority accepted") }
            catch let error as HanlinHostError { XCTAssertEqual(error, .duplicateAlias) }
        }
    }

    func testCapabilityCompositionRevocationCannotDispatchAnAssistantCall() async throws {
        for revokeNative in [true, false] {
            let (native, _, assistant, composed, identity, catalog) = try await compositionSetup()
            let call = try compositionInvocation(identity, catalog)
            if revokeNative { await native.revokeAuthority() } else { await composed.revoke() }
            do { _ = try await composed.execute(call) { _ in }; XCTFail("Revoked owner dispatched") }
            catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
            let calls = await assistant.received
            XCTAssertTrue(calls.isEmpty)
        }
    }

    func testCapabilityCompositionRetainsOriginalStepExposureAndRejectsUnknownAlias() async throws {
        let (_, library, assistant, composed, identity, _) = try await compositionSetup()
        let local = try await library.catalog(for: identity.context)
        let prepared = try await composed.prepareStep(2, session: identity)
        XCTAssertEqual(Set(prepared.activeAliases), Set(local.tools.map(\.route.alias) + ["mcp__fixture__echo"]))
        XCTAssertEqual(prepared.skillIDs, ["original.skill"])
        XCTAssertEqual(prepared.instructions, ["Original instruction bytes"])
        await assistant.setActiveAliases(local.tools.map(\.route.alias) + ["mcp__fixture__echo"])
        let combinedExposure = try await composed.prepareStep(3, session: identity)
        XCTAssertEqual(combinedExposure.activeAliases, prepared.activeAliases)
        XCTAssertEqual(Set(combinedExposure.activeAliases).count, combinedExposure.activeAliases.count)
        await assistant.setActiveAliases(["unknown_alias"])
        do { _ = try await composed.prepareStep(4, session: identity); XCTFail("Unadvertised capability exposed") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .unknownTool) }
    }

    func testCapabilityCompositionCancellationDuringAdmissionNeverEntersOwner() async throws {
        let (_, _, assistant, composed, identity, catalog) = try await compositionSetup()
        let call = try compositionInvocation(identity, catalog)
        await assistant.holdCatalog()
        let task = Task { try await composed.execute(call) { _ in } }
        try await assistant.waitForEntry(catalog: true)
        await composed.cancel(call.request.id)
        await assistant.releaseCatalog()
        do { _ = try await task.value; XCTFail("Cancelled admission dispatched") }
        catch is CancellationError { }
        let calls = await assistant.received
        XCTAssertTrue(calls.isEmpty)
    }

    func testCapabilityCompositionCancellationRetainsOriginalUncertainReceipt() async throws {
        let (_, _, assistant, composed, identity, catalog) = try await compositionSetup()
        let call = try compositionInvocation(identity, catalog)
        await assistant.holdExecution()
        let task = Task { try await composed.execute(call) { _ in } }
        try await assistant.waitForEntry(catalog: false)
        await composed.cancel(call.request.id)
        await assistant.releaseExecution()
        let result = try await task.value
        XCTAssertEqual(result.effectState, .uncertain)
        XCTAssertEqual(result.reconciliationReference, "original-owner-receipt")
        XCTAssertEqual(result.result.invocationID, call.request.id)
        let cancellations = await assistant.cancelled
        XCTAssertEqual(cancellations, [call.request.id])
    }
}

extension OtzariaHanlinHostAdapterTests {
    private var currentWorkReaderRoutes: [(wire: String, action: String, marker: String)] {
        [("reader.get-section", "reader.getSection", "בראשית ברא אלהים"),
         ("reader.get-toc", "reader.getTOC", "Fixture chapter"),
         ("reader.get-navigation-structures", "reader.getNavigationStructures", "fixture-chapters"),
         ("reader.navigation-items", "reader.navigationItems", "Fixture navigation item"),
         ("reader.list-versions", "reader.listVersions", "Fixture edition"),
         ("reader.related-sources", "reader.relatedSources", "Fixture related source")]
    }

    private func currentWorkReaderArguments(_ wire: String, work: String = "book:1") -> String {
        if wire == "reader.get-section" {
            return "{\"sectionLocator\":{\"backend\":\"otzaria\",\"workKey\":\"" + work
                + "\",\"position\":{\"kind\":\"legacyLine\",\"value\":0}},\"maxSegments\":2}"
        }
        if wire == "reader.related-sources" {
            return "{\"sourceLocator\":{\"backend\":\"otzaria\",\"workKey\":\"" + work
                + "\",\"position\":{\"kind\":\"legacyLine\",\"value\":0}},\"limit\":25}"
        }
        return "{\"workRef\":{\"backend\":\"otzaria\",\"workKey\":\"" + work + "\"}}"
    }

    private func currentWorkReaderSetup(grant: Bool = true, searchGrant: Bool = true,
        beforeCatalog: (@Sendable (CurrentWorkReaderFixture, OtzariaHanlinHostAdapter, HanlinHostSession) async throws -> Void)? = nil) async throws
        -> (CurrentWorkReaderFixture, OtzariaHanlinHostAdapter, HanlinHostSession, HanlinHostCatalog) {
        let context = HanlinHostContext(namespace: try .init(app: "otzaria", account: "reader-fixture",
            workspace: "reader-workspace", space: "otzaria"), sceneID: UUID(), generation: UUID(),
            objectReference: "original-reader-owner", sourceRevision: "original-book-and-configuration")
        let metadata = ActionExecutionContext(subjectID: "reader-fixture", origin: .internalAI,
            allowedBackends: [.otzaria], scopes: [.discovery, .navigation], foregroundSceneID: "reader-native-scene")
        let scope = try OtzariaHanlinCurrentWorkReadScope(workRef: .init(backend: .otzaria, workKey: "book:1"), title: "Fixture book")
        let binding = OtzariaHanlinBinding(context: context, executionContext: metadata,
            backend: .init(backend: .otzaria, generation: 93), catalogRevision: .init(93),
            availableReadActions: OtzariaHanlinHostAdapter.metadataReadActions.union(OtzariaHanlinHostAdapter.currentWorkReadActions),
            searchExecutionContext: searchGrant ? try scope.searchContext(from: metadata) : nil,
            readerExecutionContext: grant ? try scope.readContext(from: metadata) : nil)
        let fixture = CurrentWorkReaderFixture(binding: binding)
        let core = try ActionExecutor(state: fixture, resolver: fixture, search: fixture)
        let adapter = try OtzariaHanlinHostAdapter(core: core, authority: fixture)
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        try await beforeCatalog?(fixture, adapter, session)
        return (fixture, adapter, session, try await adapter.catalog(for: context))
    }

    func testCurrentWorkReaderRequiresSeparateExplicitContentGrant() async throws {
        for searchGrant in [false, true] {
            let (fixture, _, _, catalog) = try await currentWorkReaderSetup(grant: false, searchGrant: searchGrant)
            let names = Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
            XCTAssertTrue(names.isDisjoint(with: Set(currentWorkReaderRoutes.map(\.wire))))
            XCTAssertEqual(names.contains("search.query"), searchGrant)
            let calls = await fixture.readerCalls
            XCTAssertTrue(calls.isEmpty)
        }
    }

    func testCurrentWorkReaderGrantPreservesRiskAndExactOriginalScope() async throws {
        let (fixture, _, session, catalog) = try await currentWorkReaderSetup()
        let binding = try await fixture.current(for: session)
        let read = try XCTUnwrap(binding.readerExecutionContext)
        XCTAssertEqual(read, binding.searchExecutionContext)
        XCTAssertEqual(read.allowedWorkKeys, [.otzaria: ["book:1"]])
        XCTAssertEqual(read.scopes, [.discovery, .contentRead])
        XCTAssertFalse(read.scopes.contains(.navigation))
        XCTAssertEqual(read.maxResultBytes, 32_768)
        XCTAssertEqual(read.maxActions, binding.executionContext.maxActions)
        XCTAssertTrue(binding.executionContext.contentRights.isEmpty)
        XCTAssertNil(binding.executionContext.allowedWorkKeys)
        XCTAssertEqual(OtzariaHanlinHostAdapter.currentWorkReaderActions, Set(currentWorkReaderRoutes.map(\.action)))
        let registry = try ActionRegistry()
        for route in currentWorkReaderRoutes {
            let descriptor = try XCTUnwrap(registry.descriptor(for: route.action))
            XCTAssertEqual(descriptor.riskTier, 1)
            XCTAssertFalse(descriptor.mutatesUserData)
            XCTAssertFalse(OtzariaHanlinHostAdapter.metadataReadActions.contains(route.action))
        }
        let names = Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
        XCTAssertEqual(names, Set(currentWorkReaderRoutes.map(\.wire)).union([
            "system.list-backends", "catalog.resolve-work", "catalog.resolve-reference", "search.query"]))
        XCTAssertTrue(catalog.tools.allSatisfy { $0.writeGuarantee == .readOnly })
    }

    func testCurrentWorkReaderDiscoveryReusesOnlyItsExactSharedContext() async throws {
        let (searchOnly, _, _, _) = try await currentWorkReaderSetup(grant: false)
        let (reader, _, _, _) = try await currentWorkReaderSetup()
        let originalReads = await searchOnly.reportReads
        let readerReads = await reader.reportReads
        XCTAssertGreaterThan(originalReads, 0)
        XCTAssertEqual(readerReads, originalReads, "Reader consent must not consume a third discovery action")
    }

    func testCurrentWorkReaderOnlyGrantDoesNotAuthorizeSearch() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup(searchGrant: false)
        let names = Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
        XCTAssertFalse(names.contains("search.query"))
        XCTAssertTrue(Set(currentWorkReaderRoutes.map(\.wire)).isSubset(of: names))
        let value = try await adapter.execute(invocation(session, catalog,
            raw: currentWorkReaderArguments("reader.get-section"), toolID: "reader.get-section")) { _ in }
        XCTAssertEqual(try completedAction(value).status, .completed)
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection"])
    }

    func testCurrentWorkReaderCatalogSchemaBytesStayStableAcrossDiscovery() async throws {
        let (_, adapter, session, initial) = try await currentWorkReaderSetup()
        for _ in 0..<5 {
            let current = try await adapter.catalog(for: session.context)
            XCTAssertEqual(current.revision, initial.revision)
            XCTAssertEqual(current.tools.map(\.route), initial.tools.map(\.route))
            XCTAssertEqual(current.tools.map(\.descriptor), initial.tools.map(\.descriptor))
            XCTAssertEqual(current.tools.map(\.originalInputSchemaJSON), initial.tools.map(\.originalInputSchemaJSON))
        }
    }

    func testCurrentWorkReaderContextWithoutRightsCannotRead() async throws {
        let (fixture, adapter, session, oldCatalog) = try await currentWorkReaderSetup()
        let binding = try await fixture.current(for: session)
        let original = try XCTUnwrap(binding.readerExecutionContext)
        let withoutRights = ActionExecutionContext(subjectID: original.subjectID, correlationID: original.correlationID,
            origin: original.origin, allowedBackends: original.allowedBackends, contentRights: [], scopes: original.scopes,
            allowedWorkKeys: original.allowedWorkKeys, foregroundSceneID: original.foregroundSceneID,
            maxActions: original.maxActions, maxResultBytes: original.maxResultBytes)
        await fixture.replaceReaderContext(withoutRights)
        let catalog = try await adapter.catalog(for: session.context)
        XCTAssertTrue(Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
            .isDisjoint(with: Set(currentWorkReaderRoutes.map(\.wire))))
        let value = try await adapter.execute(invocation(session, oldCatalog,
            raw: currentWorkReaderArguments("reader.get-section"), toolID: "reader.get-section")) { _ in }
        guard case .failed = value.result.outcome else { return XCTFail("Missing content rights were inferred") }
        let calls = await fixture.readerCalls
        XCTAssertTrue(calls.isEmpty)
    }

    func testCurrentWorkReaderExecutesAllSixOriginalCorePorts() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        for route in currentWorkReaderRoutes {
            let value = try await adapter.execute(invocation(session, catalog,
                raw: currentWorkReaderArguments(route.wire), toolID: route.wire)) { _ in }
            let result = try completedAction(value)
            XCTAssertEqual(result.action, route.action)
            XCTAssertEqual(result.status, .completed)
            XCTAssertEqual(result.backendGeneration, 93)
            XCTAssertEqual(value.effectState, .confirmedNoEffect)
            XCTAssertTrue(String(decoding: try JSONEncoder().encode(result), as: UTF8.self).contains(route.marker))
        }
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, currentWorkReaderRoutes.map(\.action))
    }

    func testCurrentWorkReaderRelatedSourcesFiltersLinkedWorksWithoutCreatingNavigationAuthority() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        let route = try XCTUnwrap(catalog.tools.first {
            $0.route.logicalToolID.localToolID.rawValue == "reader.related-sources"
        })
        let original = try XCTUnwrap(ActionRegistry().descriptor(for: "reader.relatedSources"))
        let originalSchema = try JSONDecoder().decode(ActionJSON.self, from: try XCTUnwrap(route.originalInputSchemaJSON))
        XCTAssertEqual(originalSchema, original.argumentsSchema, "The original schema is the only input contract")
        let dispatcher = HanlinHostDispatcher(host: adapter)
        let event = try await dispatcher.dispatchEvent(alias: route.route.alias,
            argumentsJSON: currentWorkReaderArguments("reader.related-sources"),
            providerCallID: "original-related-source", runID: UUID(), step: 0,
            session: session, catalog: catalog, limits: .init(maximumOutputBytes: 32_768))
        let result = try completedAction(event.result)
        let links = try XCTUnwrap(result.data?["sources"]).decoded(as: [ActionRelatedSource].self)
        XCTAssertEqual(links.map(\.locator.workKey), ["book:1"])
        XCTAssertEqual(links.map(\.displayRef), ["Fixture related source"])
        XCTAssertEqual(event.result.effectState, .confirmedNoEffect)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(event.result), as: UTF8.self)
            .contains("FORBIDDEN_RELATED_WORK"))
        let binding = await fixture.binding
        XCTAssertNil(try OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: binding),
            "A relationship list is not a selected-source navigation receipt")
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.relatedSources"])
    }

    func testCurrentWorkReaderRejectsOtherWorkBeforeEveryOriginalPort() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        for route in currentWorkReaderRoutes {
            let value = try await adapter.execute(invocation(session, catalog,
                raw: currentWorkReaderArguments(route.wire, work: "book:2"), toolID: route.wire)) { _ in }
            guard case .failed = value.result.outcome else { return XCTFail("Reader escaped authorized work: " + route.action) }
        }
        let calls = await fixture.readerCalls
        XCTAssertTrue(calls.isEmpty)
    }

    func testCurrentWorkReaderModelCannotSelectBackendOrAuthority() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        let original = currentWorkReaderArguments("reader.get-section")
        for raw in [
            original.replacingOccurrences(of: "otzaria", with: "sefaria"),
            String(original.dropLast()) + ",\"readerExecutionContext\":\"unrestricted\"}",
            String(original.dropLast()) + ",\"contentRights\":[\"otzaria\"]}",
            String(original.dropLast()) + ",\"allowedWorkKeys\":{\"otzaria\":[\"book:2\"]}}"
        ] {
            let value = try await adapter.execute(invocation(session, catalog, raw: raw, toolID: "reader.get-section")) { _ in }
            guard case .failed = value.result.outcome else { return XCTFail("Model supplied reader authority") }
        }
        let calls = await fixture.readerCalls
        XCTAssertTrue(calls.isEmpty)
    }

    func testCurrentWorkReaderRevocationHidesRoutesAndRejectsOldDescriptor() async throws {
        let (fixture, adapter, session, oldCatalog) = try await currentWorkReaderSetup()
        await fixture.replaceReaderContext(nil)
        let catalog = try await adapter.catalog(for: session.context)
        let names = Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
        XCTAssertTrue(names.isDisjoint(with: Set(currentWorkReaderRoutes.map(\.wire))))
        XCTAssertTrue(names.contains("search.query"))
        for route in currentWorkReaderRoutes {
            let value = try await adapter.execute(invocation(session, oldCatalog,
                raw: currentWorkReaderArguments(route.wire), toolID: route.wire)) { _ in }
            guard case .failed = value.result.outcome else { return XCTFail("Revoked reader descriptor executed") }
        }
        let calls = await fixture.readerCalls
        XCTAssertTrue(calls.isEmpty)
    }

    func testCurrentWorkReaderAvailabilityRemainsOriginalCoreDecision() async throws {
        let (fixture, adapter, session, _) = try await currentWorkReaderSetup()
        await fixture.setUnavailable(["reader.getSection", "reader.getTOC"])
        let catalog = try await adapter.catalog(for: session.context)
        let names = Set(catalog.tools.map { $0.route.logicalToolID.localToolID.rawValue })
        XCTAssertFalse(names.contains("reader.get-section"))
        XCTAssertFalse(names.contains("reader.get-toc"))
        XCTAssertTrue(names.contains("reader.list-versions"))
        XCTAssertTrue(names.contains("catalog.resolve-work"))
        let calls = await fixture.readerCalls
        XCTAssertTrue(calls.isEmpty)
    }

    func testCurrentWorkReaderRejectsResultFromAnotherWork() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        await fixture.setWrongResultWork()
        let value = try await adapter.execute(invocation(session, catalog,
            raw: currentWorkReaderArguments("reader.get-section"), toolID: "reader.get-section")) { _ in }
        guard case .failed = value.result.outcome else { return XCTFail("Foreign source text escaped") }
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(value), as: UTF8.self).contains("FORBIDDEN_READER_WORK"))
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection"])
    }

    func testCurrentWorkReaderRetainsOriginal32KiBResultBudget() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        await fixture.setOversizedResult()
        let value = try await adapter.execute(invocation(session, catalog,
            raw: currentWorkReaderArguments("reader.get-section"), toolID: "reader.get-section")) { _ in }
        guard case .failed = value.result.outcome else { return XCTFail("Oversized source text escaped") }
        let encoded = try JSONEncoder().encode(value)
        XCTAssertLessThan(encoded.count, 32_768)
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection"])
    }

    func testCurrentWorkReaderRevocationDuringReadSuppressesResult() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        await fixture.suspendSection()
        let call = try invocation(session, catalog, raw: currentWorkReaderArguments("reader.get-section"), toolID: "reader.get-section")
        let work = Task { try await adapter.execute(call) { _ in } }
        do { try await fixture.waitForSection() }
        catch { work.cancel(); await fixture.releaseSection(); throw error }
        await fixture.replaceReaderContext(nil)
        await fixture.releaseSection()
        do { _ = try await work.value; XCTFail("Revoked reader result escaped") }
        catch let error as HanlinHostError { XCTAssertEqual(error, .staleContext) }
    }

    func testCurrentWorkReaderCancellationReachesOriginalCoreWorker() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        await fixture.suspendSection()
        let call = try invocation(session, catalog, raw: currentWorkReaderArguments("reader.get-section"), toolID: "reader.get-section")
        let work = Task { try await adapter.execute(call) { _ in } }
        do { try await fixture.waitForSection() }
        catch { work.cancel(); await fixture.releaseSection(); throw error }
        await adapter.cancel(call.request.id)
        await fixture.releaseSection()
        let value = try await work.value
        guard case .failed(let error) = value.result.outcome else { return XCTFail("Cancelled reader call completed") }
        XCTAssertEqual(error.code, .cancelled)
        let cancelled = await fixture.sectionObservedCancellation
        XCTAssertTrue(cancelled)
    }

    func testCurrentWorkReaderRejectsForeignIdentityBeforeSourceAccess() async throws {
        for changedField in ["subject", "correlation", "origin", "scene", "backend"] {
            let (fixture, adapter, session, _) = try await currentWorkReaderSetup()
            let binding = try await fixture.current(for: session)
            let original = try XCTUnwrap(binding.readerExecutionContext)
            let foreign = ActionExecutionContext(
                subjectID: changedField == "subject" ? "other-subject" : original.subjectID,
                correlationID: changedField == "correlation" ? UUID() : original.correlationID,
                origin: changedField == "origin" ? .mcp : original.origin,
                allowedBackends: changedField == "backend" ? [.otzaria, .sefaria] : original.allowedBackends,
                contentRights: original.contentRights, scopes: original.scopes,
                allowedWorkKeys: original.allowedWorkKeys,
                foregroundSceneID: changedField == "scene" ? "other-native-scene" : original.foregroundSceneID,
                maxActions: original.maxActions, maxResultBytes: original.maxResultBytes)
            await fixture.replaceReaderContext(foreign)
            do { _ = try await adapter.catalog(for: session.context); XCTFail("Foreign reader identity accepted: " + changedField) }
            catch let error as HanlinHostError { XCTAssertEqual(error, .denied) }
            let calls = await fixture.readerCalls
            XCTAssertTrue(calls.isEmpty)
        }
    }

    func testCurrentWorkReaderOriginalSDKDispatcherKeepsSourceAndReadOnlyReceipt() async throws {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup()
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.logicalToolID.localToolID.rawValue == "reader.get-section" })
        let dispatcher = HanlinHostDispatcher(host: adapter)
        let value = try await dispatcher.dispatch(alias: tool.route.alias,
            argumentsJSON: currentWorkReaderArguments("reader.get-section"), providerCallID: "fixture-reader-call",
            runID: UUID(), step: 0, session: session, catalog: catalog, limits: .init(maximumOutputBytes: 65_536))
        XCTAssertEqual(try completedAction(value).status, .completed)
        XCTAssertEqual(value.effectState, .confirmedNoEffect)
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection"])
    }
}

extension OtzariaHanlinHostAdapterTests {
    private func sourceReceiptFixture(wire: String = "reader.get-section", grant: Bool = true) async throws
        -> (CurrentWorkReaderFixture, HanlinHostSession, HanlinHostResultEvent) {
        let (fixture, adapter, session, catalog) = try await currentWorkReaderSetup(grant: grant, searchGrant: grant)
        let tool = try XCTUnwrap(catalog.tools.first { $0.route.logicalToolID.localToolID.rawValue == wire })
        let arguments = wire == "catalog.resolve-reference" ? #"{"text":"Fixture reference"}"#
            : currentWorkReaderArguments(wire)
        let event = try await HanlinHostDispatcher(host: adapter).dispatchEvent(alias: tool.route.alias,
            argumentsJSON: arguments, providerCallID: "original-source-call", runID: UUID(), step: 1,
            session: session, catalog: catalog, limits: .init(maximumOutputBytes: 65_536))
        return (fixture, session, event)
    }

    /// Hostile receipt fixtures alter one boundary after a real original Core
    /// execution. They are rejection controls, not a simulated source engine.
    private func changedSourceEvent(_ original: HanlinHostResultEvent,
        call: HanlinHostCallIdentity? = nil, outcome: HanlinToolOutcome? = nil,
        effect: HanlinHostEffectState? = nil) throws -> HanlinHostResultEvent {
        let call = call ?? original.call
        return try .init(resultID: original.resultID, call: call,
            result: .init(result: .init(invocationID: call.invocationID, logicalToolID: call.logicalToolID,
                outcome: outcome ?? original.result.result.outcome, completedAt: .now),
                effectState: effect ?? original.result.effectState, context: call.session.context))
    }

    private func changedSourceJSON(_ original: HanlinHostResultEvent,
                                   change: (inout [String: Any]) throws -> Void) throws -> HanlinHostResultEvent {
        guard case .completed(let contents) = original.result.result.outcome,
              case .text(let text) = try XCTUnwrap(contents.first) else { throw HanlinHostError.resultMismatch }
        var value = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        try change(&value)
        let raw = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        return try changedSourceEvent(original, outcome: .completed([.text(String(decoding: raw, as: UTF8.self))]))
    }

    func testSourceReceiptGetSectionUsesOriginalCoreLocatorAndDispatcherIdentity() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        let locator = try XCTUnwrap(OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: binding))
        XCTAssertEqual(locator, .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(0)))
        XCTAssertEqual(event.call.providerCallID, "original-source-call")
        XCTAssertEqual(try completedAction(event.result).requestId, event.resultID)
        let calls = await fixture.readerCalls
        XCTAssertEqual(calls, ["reader.getSection"])
    }

    func testSourceReceiptOriginalResolverRemainsAvailableWithoutContentGrant() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let binding = await fixture.binding
        XCTAssertNotNil(try OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: binding))
        XCTAssertNil(binding.readerExecutionContext)
    }

    func testSourceReceiptDoesNotInventDestinationForOtherReaderResults() async throws {
        for route in currentWorkReaderRoutes where route.wire != "reader.get-section" {
            let (fixture, session, event) = try await sourceReceiptFixture(wire: route.wire)
            let binding = await fixture.binding
            XCTAssertEqual(try completedAction(event.result).status, .completed)
            XCTAssertNil(try OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: binding), route.wire)
        }
    }

    func testSourceReceiptRejectsForeignProviderWithSameToolName() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        let call = HanlinHostCallIdentity(session: session, runID: event.call.runID, step: event.call.step,
            providerCallID: event.call.providerCallID, invocationID: event.call.invocationID,
            logicalToolID: .init(providerInstanceID: try .init(validating: "other.provider"),
                localToolID: event.call.logicalToolID.localToolID))
        let forged = try changedSourceEvent(event, call: call)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: forged, session: session, binding: binding)) {
            XCTAssertEqual($0 as? HanlinHostError, .resultMismatch)
        }
    }

    func testSourceReceiptRejectsDifferentSessionOrSourceGeneration() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        let foreign = HanlinHostSession(conversationID: session.conversationID, context: session.context)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: event, session: foreign, binding: binding)) {
            XCTAssertEqual($0 as? HanlinHostError, .staleContext)
        }
        let context = HanlinHostContext(namespace: binding.context.namespace, sceneID: binding.context.sceneID,
            generation: UUID(), objectReference: binding.context.objectReference, sourceRevision: binding.context.sourceRevision)
        let changed = OtzariaHanlinBinding(context: context, executionContext: binding.executionContext,
            backend: binding.backend, catalogRevision: binding.catalogRevision,
            availableReadActions: binding.availableReadActions, readerExecutionContext: binding.readerExecutionContext)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: changed)) {
            XCTAssertEqual($0 as? HanlinHostError, .staleContext)
        }
    }

    func testSourceReceiptRejectsMismatchedCoreEnvelope() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        let changes: [(String, Any)] = [
            ("apiVersion", 2), ("requestId", UUID().uuidString), ("action", "reader.getTOC"),
            ("status", "ui_queued"), ("backend", "sefaria"), ("backendGeneration", 94),
            ("effects", ["unexpected-effect"]),
            ("error", ["code": "failure", "message": "Must not be a successful source", "retryable": false])
        ]
        for (key, value) in changes {
            let forged = try changedSourceJSON(event) { $0[key] = value }
            XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: forged, session: session, binding: binding), key)
        }
    }

    func testSourceReceiptRejectsWithdrawnReaderConsentAndSearchOnlyGrant() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        await fixture.replaceReaderContext(nil)
        let binding = await fixture.binding
        XCTAssertNotNil(binding.searchExecutionContext)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: event, session: session, binding: binding)) {
            XCTAssertEqual($0 as? HanlinHostError, .denied)
        }
    }

    func testSourceReceiptRejectsForeignWorkEvenInsideWellFormedReceipt() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        for replacement in ["book:2", "book:01", "arbitrary"] {
            let forged = try changedSourceJSON(event) {
                var data = try XCTUnwrap($0["data"] as? [String: Any])
                var locator = try XCTUnwrap(data["sectionLocator"] as? [String: Any])
                locator["workKey"] = replacement; data["sectionLocator"] = locator; $0["data"] = data
            }
            XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: forged, session: session, binding: binding))
        }
    }

    func testSourceReceiptFailureAndUncertainEffectsNeverCreateControls() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        for effect in [HanlinHostEffectState.notDispatched, .confirmedCommitted, .uncertain] {
            let changed = try changedSourceEvent(event, effect: effect)
            XCTAssertNil(try OtzariaHanlinSourceReceipt.locator(from: changed, session: session, binding: binding))
        }
        let failed = try changedSourceEvent(event, outcome: .failed(.init(code: .cancelled, userMessage: "Stopped")))
        XCTAssertNil(try OtzariaHanlinSourceReceipt.locator(from: failed, session: session, binding: binding))
    }

    func testSourceReceiptRejectsExtraContentMalformedOrOversizedJSON() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture()
        let binding = await fixture.binding
        let outcomes: [HanlinToolOutcome] = [
            .completed([]), .completed([.text("{}"), .text("extra")]), .completed([.structured(.object([:]))]),
            .completed([.text("not JSON")]), .completed([.text(String(repeating: " ", count: 32_769))])
        ]
        for outcome in outcomes {
            let changed = try changedSourceEvent(event, outcome: outcome)
            XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: changed, session: session, binding: binding))
        }
    }
}

extension OtzariaHanlinHostAdapterTests {
    /// Historical input fixture uses the original SDK's metadata projection
    /// after actual original Core/HostDispatcher execution. This does not run
    /// AgentSession or claim restored SDK admission or native UI acceptance.
    private func savedCatalogRecord(_ event: HanlinHostResultEvent,
                                    alias: String = "otzaria_catalog_resolve_reference") -> HanlinConversationRecord {
        let call = event.call
        return .init(namespace: call.session.context.namespace, conversationID: call.session.conversationID, revision: 0,
            entries: [
                .init(runID: call.runID, step: call.step, sequence: 0,
                    payload: .toolCall(providerCallID: call.providerCallID, alias: alias, arguments: .null)),
                .init(runID: call.runID, step: call.step, sequence: 1,
                    payload: .hostResultIdentity(resultID: event.resultID, call: call)),
                .init(runID: call.runID, step: call.step, sequence: 2,
                    payload: .toolResult(providerCallID: call.providerCallID, result: event.result.metadataReceipt())),
                .init(runID: call.runID, step: call.step, sequence: 3, payload: .finished(reason: "stop")),
            ])
    }

    private func savedSource(_ event: HanlinHostResultEvent, record: HanlinConversationRecord? = nil,
                             session: HanlinHostSession? = nil, alias: String = "otzaria_catalog_resolve_reference",
                             callID: String? = nil) throws -> OtzariaHanlinRestoredCatalogSource {
        guard case .completed(let contents) = event.result.result.outcome,
              case .text(let text) = try XCTUnwrap(contents.first) else { throw HanlinHostError.resultMismatch }
        return try OtzariaHanlinSourceReceipt.restoredCatalog(resultID: event.resultID,
            providerCallID: callID ?? event.call.providerCallID, alias: alias, resultJSON: text,
            record: record ?? savedCatalogRecord(event), session: session ?? event.call.session)
    }

    private func savedRecord(_ record: HanlinConversationRecord,
                             entries: [HanlinTranscriptEntry]) -> HanlinConversationRecord {
        .init(namespace: record.namespace, conversationID: record.conversationID,
              revision: record.revision, entries: entries)
    }

    func testSavedSourceCatalogUsesCurrentGenerationWithoutRestoringReadAuthority() async throws {
        let (fixture, original, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let old = await fixture.binding
        let context = HanlinHostContext(namespace: original.context.namespace, sceneID: original.context.sceneID,
            generation: UUID(), objectReference: original.context.objectReference, sourceRevision: "metadata-only-reopen")
        let current = HanlinHostSession(conversationID: original.conversationID, context: context)
        let binding = OtzariaHanlinBinding(context: context, executionContext: old.executionContext,
            backend: .init(backend: .otzaria, generation: old.backend.generation + 1),
            catalogRevision: .init(94), availableReadActions: OtzariaHanlinHostAdapter.metadataReadActions)
        let source = try savedSource(event, session: current)
        let locator = try OtzariaHanlinSourceReceipt.locator(from: source, session: current, binding: binding)
        XCTAssertEqual(locator, .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(0)))
        XCTAssertEqual(source.call, event.call)
        XCTAssertNotEqual(source.call.session, current)
        XCTAssertNotEqual(binding.backend.generation, old.backend.generation)
        XCTAssertNil(binding.readerExecutionContext)
        XCTAssertNil(binding.searchExecutionContext)
        XCTAssertTrue(binding.executionContext.contentRights.isEmpty)
        XCTAssertFalse(binding.executionContext.scopes.contains(.contentRead))
        let reads = await fixture.readerCalls
        XCTAssertTrue(reads.isEmpty)
    }

    func testSavedSourceReaderContentCannotBecomeCatalogMetadata() async throws {
        let (_, _, event) = try await sourceReceiptFixture()
        XCTAssertThrowsError(try savedSource(event, alias: "otzaria_reader_get_section"))
        XCTAssertThrowsError(try savedSource(event))
        let forged = try changedSourceJSON(event) { value in
            value["action"] = "catalog.resolveReference"
            var data = try XCTUnwrap(value["data"] as? [String: Any])
            data["locator"] = data["sectionLocator"]; value["data"] = data
        }
        // Even a relabelled Core payload cannot change the original SDK tool.
        XCTAssertThrowsError(try savedSource(forged))
    }

    func testSavedSourceRequiresUnambiguousOriginalCallIdentityAndMetadataResult() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let record = savedCatalogRecord(event)
        for index in 0...2 {
            var entries = record.entries; entries.remove(at: index)
            XCTAssertThrowsError(try savedSource(event, record: savedRecord(record, entries: entries)), "missing \(index)")
        }
        for index in 0...2 {
            var entries = record.entries
            entries.append(.init(runID: event.call.runID, step: event.call.step,
                sequence: 4, payload: entries[index].payload))
            XCTAssertThrowsError(try savedSource(event, record: savedRecord(record, entries: entries)), "duplicate \(index)")
        }
        XCTAssertThrowsError(try savedSource(event, alias: "catalog.resolveReference"))
        XCTAssertThrowsError(try savedSource(event, callID: "unrelated-provider-call"))
    }

    func testSavedSourceRejectsForeignRunStepInvocationProviderAndContext() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let record = savedCatalogRecord(event)
        let original = record.entries[2]
        for (run, step) in [(UUID(), original.step), (original.runID, original.step + 1)] {
            var entries = record.entries
            entries[2] = .init(runID: run, step: step, sequence: original.sequence, payload: original.payload)
            XCTAssertThrowsError(try savedSource(event, record: savedRecord(record, entries: entries)))
        }
        let foreignLogical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "unrelated.provider"),
            localToolID: event.call.logicalToolID.localToolID)
        let foreignContext = HanlinHostContext(namespace: record.namespace, sceneID: UUID(), generation: UUID(),
            objectReference: "other-owner", sourceRevision: "other-source")
        let metadata = event.result.metadataReceipt()
        for receipt in [
            HanlinHostExecutionResult(result: .init(invocationID: try .init(validating: "other-invocation"),
                logicalToolID: metadata.result.logicalToolID, outcome: .completed([]), completedAt: .now),
                effectState: .confirmedNoEffect, context: metadata.context),
            HanlinHostExecutionResult(result: .init(invocationID: metadata.result.invocationID, logicalToolID: foreignLogical,
                outcome: .completed([]), completedAt: .now), effectState: .confirmedNoEffect, context: metadata.context),
            HanlinHostExecutionResult(result: metadata.result, effectState: .confirmedNoEffect, context: foreignContext),
            event.result,
        ] {
            var entries = record.entries
            entries[2] = .init(runID: original.runID, step: original.step, sequence: original.sequence,
                payload: .toolResult(providerCallID: event.call.providerCallID, result: receipt))
            XCTAssertThrowsError(try savedSource(event, record: savedRecord(record, entries: entries)))
        }
        let foreignCall = HanlinHostCallIdentity(session: event.call.session, runID: event.call.runID,
            step: event.call.step, providerCallID: event.call.providerCallID,
            invocationID: event.call.invocationID, logicalToolID: foreignLogical)
        let foreignEvent = try changedSourceEvent(event, call: foreignCall)
        XCTAssertThrowsError(try savedSource(foreignEvent))
    }

    func testSavedSourceRejectsIncompleteCancelledFailedOrEffectfulOutput() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let record = savedCatalogRecord(event)
        XCTAssertThrowsError(try savedSource(event, record: savedRecord(record, entries: Array(record.entries.dropLast()))))
        for payload in [HanlinTranscriptPayload.cancelled, .failed(code: .cancelled)] {
            let entries = record.entries + [.init(runID: event.call.runID, step: event.call.step, sequence: 4, payload: payload)]
            XCTAssertThrowsError(try savedSource(event, record: savedRecord(record, entries: entries)))
        }
        for effect in [HanlinHostEffectState.notDispatched, .confirmedCommitted, .uncertain] {
            let changed = try changedSourceEvent(event, effect: effect)
            XCTAssertThrowsError(try savedSource(changed))
        }
    }

    func testSavedSourceRejectsMissingOrConflictingCoreProvenance() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let changes: [(String, Any)] = [
            ("apiVersion", 2), ("requestId", UUID().uuidString), ("action", "reader.getSection"),
            ("status", "ui_queued"), ("backend", "sefaria"), ("backendGeneration", NSNull()),
            ("effects", ["unexpected-effect"]),
            ("error", ["code": "failure", "message": "Not a successful source", "retryable": false]),
        ]
        for (key, value) in changes {
            let forged = try changedSourceJSON(event) { $0[key] = value }
            XCTAssertThrowsError(try savedSource(forged), key)
        }
        for text in ["{}", "not JSON", String(repeating: " ", count: 262_145)] {
            XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.restoredCatalog(resultID: event.resultID,
                providerCallID: event.call.providerCallID, alias: "otzaria_catalog_resolve_reference",
                resultJSON: text, record: savedCatalogRecord(event), session: event.call.session))
        }
    }

    func testSavedSourceRejectsForeignConversationAndStaleCurrentBinding() async throws {
        let (fixture, session, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let binding = await fixture.binding
        let foreignConversation = HanlinHostSession(conversationID: UUID(), context: session.context)
        XCTAssertThrowsError(try savedSource(event, session: foreignConversation))
        let foreignContext = HanlinHostContext(namespace: try .init(app: "otzaria", account: "other",
            workspace: "other", space: "other"), sceneID: UUID(), generation: UUID(), objectReference: "other")
        XCTAssertThrowsError(try savedSource(event, session: .init(conversationID: session.conversationID, context: foreignContext)))
        let source = try savedSource(event)
        let stale = OtzariaHanlinBinding(context: foreignContext, executionContext: binding.executionContext,
            backend: binding.backend, catalogRevision: binding.catalogRevision, availableReadActions: binding.availableReadActions)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: source, session: session, binding: stale))
        let foreignBackend = OtzariaHanlinBinding(context: session.context, executionContext: binding.executionContext,
            backend: .init(backend: .sefaria, generation: 94), catalogRevision: binding.catalogRevision,
            availableReadActions: binding.availableReadActions)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: source, session: session, binding: foreignBackend))
        let noNavigation = ActionExecutionContext(subjectID: "metadata-only", origin: .internalAI,
            allowedBackends: [.otzaria], scopes: [.discovery], foregroundSceneID: "same-scene")
        let denied = OtzariaHanlinBinding(context: session.context, executionContext: noNavigation,
            backend: binding.backend, catalogRevision: binding.catalogRevision, availableReadActions: binding.availableReadActions)
        XCTAssertThrowsError(try OtzariaHanlinSourceReceipt.locator(from: source, session: session, binding: denied))
    }
}
