// The existing consumer runner appends this file to the COMPLETE original
// AgentSessionTests.swift body, adapting only its test-fixture module import.
// Its genuine provider/host/store fixtures
// remain in the same file; no copied SDK implementation or test double engine.
import XCTest
@testable import OtzariaHanlinConsumerStore

final class OtzariaHanlinTurnStopTests: XCTestCase {
    @MainActor
    func testStopPreservesUUIDAndRejectsLateOldStream() async throws {
        let ns = try HanlinConversationNamespace(app: "fixture", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: ns, sceneID: UUID(), generation: UUID())
        let identity = HanlinHostSession(conversationID: UUID(), context: context)
        let first = ControlledTextSource(), next = ControlledTextSource()
        let configuration = HanlinChatModelConfiguration(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration,
            model: .v3(CancellationTwoTurnModel(first: first, second: next)))
        let store = HanlinInMemoryConversationStore()
        let session = HanlinAgentSession(identity: identity, host: SyntheticFixtureHost(context: context), engine: engine, store: store)
        let model = HanlinModelReference(provider: "fixture", modelID: "stop-resume")
        let delivered = CancellationTestLatch(), invalidated = CancellationTestLatch()
        var invalidations = 0
        session.onSessionInvalidated = { _ in
            invalidations += 1
            Task { await invalidated.open() }
        }
        let stream = try await session.stream(messages: [.init(role: .user, text: "first")], modelReference: model)
        let consumer = Task { @MainActor in
            do { for try await event in stream { if case .textDelta = event.event { await delivered.open() } } }
            catch { /* The original SDK ends the stopped producer. */ }
        }
        await first.waitUntilInstalled()
        await first.emitText("Retained original partial answer")
        await delivered.wait()
        if ProcessInfo.processInfo.environment["OTZARIA_HANLIN_LEGACY_STOP"] == "1" {
            // Exact active-run cancellation action of the immutable legacy
            // consumer stop() body, retained separately by the runner. The other
            // old statements affect optional navigation/assistant consent, not
            // this text-only original Session. This is not a whole-UI RED claim.
            consumer.cancel()
            await consumer.value
            await invalidated.wait()
            XCTAssertEqual(invalidations, 0, "Stop must not close the original conversation")
            XCTAssertFalse(session.isInvalidated, "The same Session must remain usable after Stop")
            try await session.invalidateAndDrain()
            return
        }
        let stop = OtzariaHanlinTurnStop()
        let stopped = try await stop.request(agent: session, consumer: consumer, drainNativeWorkers: {}).value
        XCTAssertTrue(stop.isRequested)
        XCTAssertNotNil(stopped)
        XCTAssertEqual(stopped?.session, identity)
        XCTAssertEqual(invalidations, 0)
        XCTAssertFalse(session.isInvalidated)
        XCTAssertFalse(session.isRunning)
        let saved = try await store.load(identity.conversationID, namespace: ns)
        XCTAssertTrue(saved?.entries.contains { if case .text("Retained original partial answer") = $0.payload { return true }; return false } == true)
        XCTAssertTrue(saved?.entries.contains { $0.payload == .cancelled } == true)
        let successor = try await session.stream(messages: [.init(role: .user, text: "continue")], modelReference: model)
        var successorRuns = Set<UUID>()
        let successorConsumer = Task { @MainActor in
            for try await event in successor {
                XCTAssertEqual(event.session, identity)
                successorRuns.insert(event.runID)
            }
        }
        await next.waitUntilInstalled()
        consumer.cancel()
        await first.emitText("Late old bytes must not enter the next run")
        await first.finish()
        XCTAssertEqual(invalidations, 0)
        await next.emitText("Continued original answer")
        await next.finish()
        try await successorConsumer.value
        XCTAssertEqual(successorRuns.count, 1)
        if let stopped { XCTAssertFalse(successorRuns.contains(stopped.runID)) }
        let final = try await store.load(identity.conversationID, namespace: ns)
        XCTAssertTrue(final?.entries.contains { if case .text("Continued original answer") = $0.payload { return true }; return false } == true)
        XCTAssertFalse(final?.entries.contains { if case .text("Late old bytes must not enter the next run") = $0.payload { return true }; return false } == true)
        try await session.invalidateAndDrain()
    }

    @MainActor
    func testStopJoinsOneOriginalWorkerAndRejectsEarlyNextTurn() async throws {
        let ns = try HanlinConversationNamespace(app: "fixture", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: ns, sceneID: UUID(), generation: UUID())
        let identity = HanlinHostSession(conversationID: UUID(), context: context)
        let host = CancellationDrainHost(context: context)
        let configuration = HanlinChatModelConfiguration(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(ToolScriptModel()))
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: HanlinInMemoryConversationStore())
        let model = HanlinModelReference(provider: "fixture", modelID: "scripted")
        var lateResults = 0, nativeJoins = 0
        session.onHostResult = { _ in lateResults += 1 }
        let stream = try await session.stream(messages: [.init(role: .user, text: "write")], modelReference: model)
        let consumer = Task { @MainActor in do { for try await _ in stream {} } catch {} }
        await host.entered.wait()
        let stop = OtzariaHanlinTurnStop()
        let first = stop.request(agent: session, consumer: consumer) { nativeJoins += 1 }
        XCTAssertTrue(stop.isRequested)
        await host.draining.wait()
        XCTAssertTrue(session.isRunning)
        XCTAssertEqual(nativeJoins, 0)
        do {
            _ = try await session.stream(messages: [.init(role: .user, text: "too early")], modelReference: model)
            XCTFail("A successor started before the original worker drained")
        } catch { XCTAssertEqual(error as? HanlinHostError, .duplicateInvocation) }
        let joined = stop.request(agent: session, consumer: consumer) { XCTFail("A second Stop created a second drain") }
        await host.released.open()
        let firstResult = try await first.value
        let joinedResult = try await joined.value
        XCTAssertEqual(firstResult?.runID, joinedResult?.runID)
        XCTAssertEqual(nativeJoins, 1)
        XCTAssertEqual(lateResults, 0)
        let executions = await host.executions, completions = await host.nativeCompletions, cancellations = await host.cancellationRequests
        XCTAssertEqual(executions, 1)
        XCTAssertEqual(completions, 1)
        XCTAssertEqual(cancellations, 1)
        XCTAssertFalse(session.isInvalidated)
        try await session.invalidateAndDrain()
    }

    @MainActor
    func testStopRetainsAdmissionUntilTheOriginalHostJoinFinishes() async throws {
        let ns = try HanlinConversationNamespace(app: "fixture", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: ns, sceneID: UUID(), generation: UUID())
        let identity = HanlinHostSession(conversationID: UUID(), context: context)
        let source = ControlledTextSource()
        let configuration = HanlinChatModelConfiguration(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(ControlledTextModel(source: source)))
        let session = HanlinAgentSession(identity: identity, host: SyntheticFixtureHost(context: context), engine: engine, store: HanlinInMemoryConversationStore())
        let stream = try await session.stream(messages: [.init(role: .user, text: "first")], modelReference: .init(provider: "fixture", modelID: "controlled"))
        let consumer = Task { @MainActor in do { for try await _ in stream {} } catch {} }
        await source.waitUntilInstalled()
        let entered = CancellationTestLatch(), released = CancellationTestLatch()
        let stop = OtzariaHanlinTurnStop()
        var returned = false
        let drain = stop.request(agent: session, consumer: consumer) {
            await entered.open()
            await released.wait()
        }
        let observer = Task { @MainActor in _ = try await drain.value; returned = true }
        await entered.wait()
        XCTAssertTrue(stop.isRequested)
        XCTAssertFalse(returned)
        XCTAssertFalse(session.isRunning)
        await released.open()
        try await observer.value
        XCTAssertTrue(returned)
        XCTAssertFalse(session.isInvalidated)
        try await session.invalidateAndDrain()
    }

    @MainActor
    func testExplicitCloseDuringStopStillInvalidatesTheOriginalSession() async throws {
        let ns = try HanlinConversationNamespace(app: "fixture", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: ns, sceneID: UUID(), generation: UUID())
        let identity = HanlinHostSession(conversationID: UUID(), context: context)
        let host = CancellationDrainHost(context: context)
        let configuration = HanlinChatModelConfiguration(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(ToolScriptModel()))
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: HanlinInMemoryConversationStore())
        let model = HanlinModelReference(provider: "fixture", modelID: "scripted")
        let invalidated = CancellationTestLatch()
        var invalidations = 0
        session.onSessionInvalidated = { _ in invalidations += 1; Task { await invalidated.open() } }
        let stream = try await session.stream(messages: [.init(role: .user, text: "write")], modelReference: model)
        let consumer = Task { @MainActor in do { for try await _ in stream {} } catch {} }
        await host.entered.wait()
        let drain = OtzariaHanlinTurnStop().request(agent: session, consumer: consumer, drainNativeWorkers: {})
        await host.draining.wait()
        let close = Task { @MainActor in try await session.invalidateAndDrain() }
        await invalidated.wait()
        await host.released.open()
        do { _ = try await drain.value; XCTFail("An explicitly closed owner was reopened by Stop") }
        catch { XCTAssertEqual(error as? HanlinHostError, .staleContext) }
        try await close.value
        XCTAssertEqual(invalidations, 1)
        XCTAssertTrue(session.isInvalidated)
        do {
            _ = try await session.stream(messages: [.init(role: .user, text: "after close")], modelReference: model)
            XCTFail("A closed Session admitted another run")
        } catch { XCTAssertEqual(error as? HanlinHostError, .staleContext) }
    }

    @MainActor
    func testUncertainOriginalReceiptRetainsTheFailedStop() async throws {
        let ns = try HanlinConversationNamespace(app: "fixture", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: ns, sceneID: UUID(), generation: UUID())
        let identity = HanlinHostSession(conversationID: UUID(), context: context)
        let host = CancellationDrainHost(context: context, resolvesEffect: false)
        let configuration = HanlinChatModelConfiguration(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(ToolScriptModel()))
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: HanlinInMemoryConversationStore())
        let stream = try await session.stream(messages: [.init(role: .user, text: "write")], modelReference: .init(provider: "fixture", modelID: "scripted"))
        let consumer = Task { @MainActor in do { for try await _ in stream {} } catch {} }
        await host.entered.wait()
        let stop = OtzariaHanlinTurnStop()
        var joins = 0
        let drain = stop.request(agent: session, consumer: consumer) { joins += 1 }
        await host.draining.wait()
        await host.released.open()
        do { _ = try await drain.value; XCTFail("An uncertain receipt enabled a new turn") }
        catch { XCTAssertEqual(error as? HanlinHostError, .unresolvedWrite) }
        do {
            _ = try await stop.request(agent: session, consumer: consumer) { XCTFail("Failed Stop was replaced") }.value
            XCTFail("The retained uncertainty became a successful Stop")
        } catch { XCTAssertEqual(error as? HanlinHostError, .unresolvedWrite) }
        XCTAssertTrue(stop.isRequested)
        XCTAssertEqual(joins, 1)
        let executions = await host.executions
        XCTAssertEqual(executions, 1)
        do { try await session.invalidateAndDrain(); XCTFail("An uncertain original effect was silently accepted") }
        catch { XCTAssertEqual(error as? HanlinHostError, .unresolvedWrite) }
    }
}
