// Downstream controls only. Core, public binder, native authority, directory and
// orchestrator come from their unchanged original local packages. The driver,
// publication counters and layout observations below are synthetic fixtures;
// these checks are not UIKit, App, provider, simulator or device acceptance.

@MainActor private final class InvocationProbeState {
    var sourceRevision = 1
    var ownerAlive = true
    var inFenceSnapshot = false
    var terminalReads = 0
    var terminalPublished = false
    var sawParentKind = false
    var events: [String] = []
}

@MainActor private final class InvocationProbeDriver: NativeParentSelectionSceneDriver {
    let original: NavigationTestDriver
    let state: InvocationProbeState
    var sceneID: UIStableID { original.sceneID }
    var afterBegin: (@MainActor () throws -> Void)?
    var afterKind: (@MainActor () throws -> Void)?
    var afterWait: (@MainActor () throws -> Void)?
    var parentKind: UIOriginalParentSelectionKind?
    var ended: [UUID] = []
    var parentApplications = 0
    var selectionApplications = 0
    let activation = UUID(), witness = UUID()
    init(_ original: NavigationTestDriver, state: InvocationProbeState) {
        self.original = original; self.state = state
    }
    func validateSurface(_ command: UISceneCommand) throws {
        state.events.append("validate"); try original.validateSurface(command)
    }
    func beginObservation(_ command: UISceneCommand) throws {
        state.events.append("begin"); try original.beginObservation(command); try afterBegin?()
    }
    func apply(_ command: UISceneCommand) throws {
        state.events.append("apply"); try original.apply(command)
    }
    func waitUntilVisible(_ command: UISceneCommand) async throws -> NativeSurfaceState {
        state.events.append("wait"); let value = try await original.waitUntilVisible(command)
        try afterWait?(); return value
    }
    func endObservation(requestID: UUID) {
        state.events.append("end"); ended.append(requestID); original.endObservation(requestID: requestID)
    }
    func originalParentSelectionKind(for command: UISceneCommand) throws -> UIOriginalParentSelectionKind? {
        state.events.append("kind"); state.sawParentKind = true; try afterKind?(); return parentKind
    }
    func applyOriginalParent(_ command: UISceneCommand) throws {
        state.events.append("parent"); parentApplications += 1
    }
    func waitUntilOriginalParentReady(_ command: UISceneCommand) async throws -> NativeOriginalParentObservation {
        state.events.append("parentWait")
        return .init(requestID: command.invocation.requestId, sceneID: sceneID,
            activationID: activation, witnessID: witness, presentationRevision: 1)
    }
    func validateOriginalParent(_ observation: NativeOriginalParentObservation, for command: UISceneCommand) throws {
        state.events.append("parentValidate")
        guard observation.requestID == command.invocation.requestId, observation.sceneID == sceneID,
              observation.activationID == activation, observation.witnessID == witness else {
            throw ActionPortError.staleState
        }
    }
    func applyOriginalSelection(_ command: UISceneCommand) throws {
        state.events.append("selection"); selectionApplications += 1
    }
}

@MainActor private struct InstalledInvocationProbe {
    let fixture: PublicConsumerFixture
    let state: InvocationProbeState
    let driver: InvocationProbeDriver
    let wrapper: MaktabahNativePublicInvocationDriver
    let source: MaktabahNativePublicInvocation
}

@MainActor final class PublicInvocationFenceTests: XCTestCase, @unchecked Sendable {
    private func source(_ fixture: PublicConsumerFixture, _ state: InvocationProbeState,
                        invocation: ActionPortInvocation? = nil,
                        predicate: (@MainActor () throws -> Void)? = nil) -> MaktabahNativePublicInvocation {
        let capturedRevision = state.sourceRevision
        return MaktabahNativePublicInvocation(invocation: invocation ?? fixture.invocation,
            sceneID: fixture.sceneID, snapshot: {
                state.inFenceSnapshot = true
                defer { state.inFenceSnapshot = false }
                return try fixture.backend.currentBackendSnapshot()
            }, identity: { admitted, _ in
                guard state.ownerAlive else { throw ActionPortError.staleState }
                if let admitted {
                    let actual = try fixture.authority.navigationState(sceneID: fixture.sceneID.rawValue)
                    guard actual.active, actual.context == admitted.context,
                          actual.sceneID == admitted.sceneID,
                          actual.lifetimeID == admitted.lifetimeID,
                          actual.authorityRevision == admitted.authorityRevision else {
                        throw ActionPortError.staleState
                    }
                }
            }, source: {
                guard state.sourceRevision == capturedRevision else { throw ActionPortError.staleState }
                try predicate?()
            })
    }

    private func install(_ fixture: PublicConsumerFixture, baseline: Bool = false) throws -> InstalledInvocationProbe {
        let state = InvocationProbeState(), driver = InvocationProbeDriver(fixture.driver, state: state)
        let wrapper = MaktabahNativePublicInvocationDriver(original: driver)
        let retained = source(fixture, state)
        try retained.validate(); try retained.didActivate(sceneID: fixture.sceneID)
        try retained.bindAdmission(fixture.admitted)
        try wrapper.retain(retained)
        fixture.orchestrator.unregister(fixture.driver)
        if baseline { try fixture.orchestrator.register(driver) }
        else { try fixture.orchestrator.register(wrapper) }
        return .init(fixture: fixture, state: state, driver: driver, wrapper: wrapper, source: retained)
    }

    private func publishAtLastCoreRead(_ installed: InstalledInvocationProbe, backend: Bool) {
        let f = installed.fixture, state = installed.state
        // After the original parent's nil-kind check, PublicLocalBinding makes
        // 2 + 1 + 2 original synchronous reads, then the terminal Core guard
        // brackets authority with 2 reads. Publish AFTER its seventh capture.
        // The retained source/dependency manifest pins this exact original
        // call chain. The fixture does not patch Core or its authorization.
        f.backend.onSynchronousSnapshot = {
            guard state.sawParentKind, !state.inFenceSnapshot, !state.terminalPublished else { return }
            state.terminalReads += 1
            if state.terminalReads == 7 {
                f.backend.afterSynchronousSnapshot = {
                    state.terminalPublished = true
                    if backend {
                        f.backend.value = .init(backend: f.backend.value.backend, generation: 2,
                            rpcEpoch: f.backend.value.rpcEpoch)
                    } else { state.sourceRevision += 1 }
                }
            }
        }
    }

    func testSourceOrBackendPublishedInsideTerminalCoreReadCannotApply() async throws {
        let baseline = ProcessInfo.processInfo.environment["PUBLIC_INVOCATION_BASELINE"] == "1"
        for backendID in ActionBackendID.allCases {
            for backendChange in [false, true] {
                let f = try await PublicConsumerFixture(backendID), p = try install(f, baseline: baseline)
                defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
                let prepared = try await f.surfacePlan()
                publishAtLastCoreRead(p, backend: backendChange)
                let outcome = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
                XCTAssertTrue(p.state.terminalPublished, "Original terminal callback must execute")
                XCTAssertEqual(p.state.terminalReads, 7)
                XCTAssertEqual(f.driver.applied, 0, "PRE_MUTATION_FENCE: \(backendID), backend=\(backendChange)")
                if !baseline { if case .acknowledged = outcome { XCTFail("Stale source acknowledged") } }
                XCTAssertNil(f.driver.command); XCTAssertEqual(f.directory.pendingObservationCount, 0)
                XCTAssertEqual(p.driver.ended, [f.invocation.requestId])
                print("FENCE_TERMINAL backend=\(backendID) backendChange=\(backendChange) published=\(p.state.terminalPublished) delegatedApply=\(f.driver.applied) baseline=\(baseline) outcome=\(outcome)")
            }
        }
    }

    func testOriginalSurfaceCompletesAfterItsOwnPublicationAndCannotReplay() async throws {
        let f = try await PublicConsumerFixture(.otzaria), p = try install(f)
        defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
        let prepared = try await f.surfacePlan()
        f.driver.afterApply = { p.state.sourceRevision += 1 }
        let outcome = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
        guard case .acknowledged(let receipt) = outcome else { return XCTFail("Original positive failed: \(outcome)") }
        XCTAssertEqual(receipt.requestId, f.invocation.requestId)
        XCTAssertEqual(f.driver.applied, 1); XCTAssertEqual(p.state.sourceRevision, 2)
        XCTAssertNil(f.driver.command); XCTAssertEqual(f.directory.pendingObservationCount, 0)
        XCTAssertThrowsError(try p.wrapper.apply(prepared.command))
        let again = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
        if case .acknowledged = again { XCTFail("Original request replayed") }
        XCTAssertEqual(f.driver.applied, 1)
    }

    func testOriginalReaderCoreCommandKeepsOuterBudgetAndCompletes() async throws {
        let f = try await PublicConsumerFixture(.otzaria, reader: true), p = try install(f)
        defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
        guard case .reader(let route) = try await f.bind() else { return XCTFail("No original reader plan") }
        var delivered: ActionPortInvocation?
        f.sink.onOpen = { reader in
            delivered = reader.invocation
            XCTAssertEqual(reader.invocation.requestId, f.invocation.requestId)
            XCTAssertEqual(reader.invocation.snapshot, f.invocation.snapshot)
            XCTAssertNotEqual(reader.invocation.deadlineUptimeNanoseconds, f.invocation.deadlineUptimeNanoseconds,
                "Original Core produces a bounded ms transport deadline")
            // Actual production receiveReader hook, when present, is extracted
            // into bindOriginalDeliveredReader by the retained control runner.
            try bindOriginalDeliveredReader(p.wrapper, reader)
            let scene = try await f.directory.currentScene(sceneID: f.sceneID, context: f.context, invocation: reader.invocation)
            let command = try UISceneCommand(route: route, invocation: reader.invocation, scene: scene)
            let result = await f.orchestrator.commit(command, readerCommand: reader, context: f.context)
            guard case .acknowledged(let receipt) = result, let coreReceipt = receipt.coreReceipt else {
                print("READER_NATIVE_RESULT \(result)")
                throw ActionPortError.unavailable
            }
            return .acknowledged(coreReceipt)
        }
        let result = try await f.orchestrator.executeReaderPlan(route, originalInvocation: f.invocation, admitted: f.admitted)
        XCTAssertNotNil(delivered); XCTAssertEqual(f.sink.calls, 1)
        XCTAssertEqual(result.status, .completed, "ORIGINAL_READER_POSITIVE")
        XCTAssertEqual(f.driver.applied, 1, "ORIGINAL_READER_DELEGATED_APPLY")
        XCTAssertEqual(p.source.invocation, f.invocation, "Caller authority must never be rewritten")
        XCTAssertNil(f.driver.command); XCTAssertEqual(f.directory.pendingObservationCount, 0)
        print("READER_CORE status=\(result.status) delegatedApply=\(f.driver.applied) outerDeadline=\(f.invocation.deadlineUptimeNanoseconds) deliveredDeadline=\(delivered?.deadlineUptimeNanoseconds ?? 0)")
    }

    func testStalePublicationBeforeActivationIsPermanentlyRetired() async throws {
        let f = try await PublicConsumerFixture(.otzaria), state = InvocationProbeState()
        defer { f.authority.release(f.admitted) }
        let retained = source(f, state)
        try retained.validate(); state.sourceRevision += 1
        XCTAssertThrowsError(try retained.didActivate(sceneID: f.sceneID))
        state.sourceRevision = 1
        XCTAssertThrowsError(try retained.validate(), "Later restored values cannot rearm a retired request")
        XCTAssertEqual(f.driver.applied, 0)
    }

    func testCommandRequestSnapshotDeadlineAndWindowCannotBeSubstituted() async throws {
        let f = try await PublicConsumerFixture(.otzaria), prepared = try await f.surfacePlan()
        defer { f.authority.release(f.admitted) }
        let wrong: [ActionPortInvocation] = [
            .init(requestId: UUID(), snapshot: f.invocation.snapshot, deadlineUptimeNanoseconds: UInt64.max),
            .init(requestId: f.invocation.requestId, snapshot: .init(backend: .otzaria, generation: 2), deadlineUptimeNanoseconds: UInt64.max),
            .init(requestId: f.invocation.requestId, snapshot: f.invocation.snapshot, deadlineUptimeNanoseconds: UInt64.max - 1)
        ]
        for invocation in wrong {
            let state = InvocationProbeState(), retained = source(f, state, invocation: invocation)
            XCTAssertThrowsError(try retained.validate(command: prepared.command))
        }
        let state = InvocationProbeState(), retained = source(f, state)
        XCTAssertThrowsError(try retained.didActivate(sceneID: UIStableID(rawValue: "another.scene")!))
        XCTAssertThrowsError(try retained.validate())
        XCTAssertEqual(f.driver.applied, 0)
    }

    func testCaughtSynchronousReentryCannotRearmSource() async throws {
        let f = try await PublicConsumerFixture(.otzaria), state = InvocationProbeState()
        defer { f.authority.release(f.admitted) }
        var retained: MaktabahNativePublicInvocation!
        var recursiveErrorCaught = false
        retained = source(f, state, predicate: {
            do { try retained.validate() }
            catch { recursiveErrorCaught = true }
        })
        XCTAssertThrowsError(try retained.validate())
        XCTAssertTrue(recursiveErrorCaught)
        XCTAssertThrowsError(try retained.validate())
        retained = nil
        XCTAssertEqual(f.driver.applied, 0)
    }

    func testCancelledAndExpiredRequestsNeverCallSourceOrApply() async throws {
        let f = try await PublicConsumerFixture(.otzaria), state = InvocationProbeState()
        defer { f.authority.release(f.admitted) }
        var sourceCalls = 0
        let expired = source(f, state, invocation: .init(requestId: f.invocation.requestId,
            snapshot: f.invocation.snapshot, deadlineUptimeNanoseconds: 0), predicate: { sourceCalls += 1 })
        XCTAssertThrowsError(try expired.validate())
        let retained = source(f, state, predicate: { sourceCalls += 1 })
        let task = Task { @MainActor in
            do { try retained.validate(); return false } catch { return true }
        }
        task.cancel()
        let cancelled = await task.value
        XCTAssertTrue(cancelled); XCTAssertEqual(sourceCalls, 0); XCTAssertEqual(f.driver.applied, 0)
    }

    func testObservationBeginningThenRevocationCleansUpBeforeDispatch() async throws {
        let f = try await PublicConsumerFixture(.otzaria), p = try install(f)
        defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
        let prepared = try await f.surfacePlan()
        p.driver.afterBegin = { p.state.sourceRevision += 1 }
        let result = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
        if case .acknowledged = result { XCTFail("Revoked observation acknowledged") }
        XCTAssertEqual(f.driver.applied, 0); XCTAssertNil(f.driver.command)
        XCTAssertEqual(p.driver.ended, [f.invocation.requestId])
        XCTAssertEqual(f.directory.pendingObservationCount, 0)
    }

    func testCompletionStillRequiresExactOwnerAfterAwait() async throws {
        let f = try await PublicConsumerFixture(.otzaria), p = try install(f)
        defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
        let prepared = try await f.surfacePlan()
        p.driver.afterWait = { p.state.ownerAlive = false }
        let result = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
        if case .acknowledged = result { XCTFail("Changed owner acknowledged completion") }
        XCTAssertEqual(f.driver.applied, 1, "Failure after the native effect is not rollback")
        XCTAssertThrowsError(try p.wrapper.apply(prepared.command))
        XCTAssertEqual(f.driver.applied, 1); XCTAssertNil(f.driver.command)
    }

    func testThrowingOriginalApplyCannotBorrowTheSourceAgain() async throws {
        let f = try await PublicConsumerFixture(.otzaria), p = try install(f)
        defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
        let prepared = try await f.surfacePlan()
        f.driver.afterApply = { throw ActionPortError.unavailable }
        let result = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
        if case .acknowledged = result { XCTFail("Throwing native effect acknowledged") }
        XCTAssertEqual(f.driver.applied, 1)
        XCTAssertThrowsError(try p.wrapper.apply(prepared.command))
        XCTAssertEqual(f.driver.applied, 1); XCTAssertNil(f.driver.command)
    }

    func testDefaultAllProtocolOperationsDelegateUnchanged() async throws {
        let f = try await PublicConsumerFixture(.otzaria), prepared = try await f.surfacePlan()
        defer { f.authority.release(f.admitted) }
        let state = InvocationProbeState(), original = InvocationProbeDriver(f.driver, state: state)
        let wrapper = MaktabahNativePublicInvocationDriver(original: original)
        original.parentKind = .readerTab
        try wrapper.validateSurface(prepared.command); try wrapper.beginObservation(prepared.command)
        let kind = try wrapper.originalParentSelectionKind(for: prepared.command)
        guard case .some(.readerTab) = kind else { return XCTFail("Original optional capability was lost") }
        try wrapper.applyOriginalParent(prepared.command)
        let parent = try await wrapper.waitUntilOriginalParentReady(prepared.command)
        try wrapper.validateOriginalParent(parent, for: prepared.command)
        try wrapper.applyOriginalSelection(prepared.command)
        try wrapper.apply(prepared.command)
        let visible = try await wrapper.waitUntilVisible(prepared.command)
        XCTAssertEqual(visible, f.driver.surface)
        wrapper.endObservation(requestID: f.invocation.requestId)
        XCTAssertEqual(state.events, ["validate", "begin", "kind", "parent", "parentWait", "parentValidate", "selection", "apply", "wait", "end"])
        XCTAssertEqual(original.parentApplications, 1); XCTAssertEqual(original.selectionApplications, 1)
        XCTAssertEqual(f.driver.applied, 1); XCTAssertNil(f.driver.command)
    }

    func testWrapperDoesNotRetainOriginalOwnerOrAbandonedRequest() async throws {
        let f = try await PublicConsumerFixture(.otzaria), prepared = try await f.surfacePlan()
        defer { f.authority.release(f.admitted) }
        let state = InvocationProbeState()
        var original: InvocationProbeDriver? = InvocationProbeDriver(f.driver, state: state)
        weak var weakOriginal = original
        let wrapper = MaktabahNativePublicInvocationDriver(original: original!)
        original = nil
        XCTAssertNil(weakOriginal)
        XCTAssertThrowsError(try wrapper.validateSurface(prepared.command))
        let owned = InvocationProbeDriver(f.driver, state: state)
        let second = MaktabahNativePublicInvocationDriver(original: owned)
        var retained: MaktabahNativePublicInvocation? = source(f, state)
        weak var weakSource = retained
        try second.retain(retained!); retained = nil
        XCTAssertNil(weakSource)
        XCTAssertThrowsError(try second.apply(prepared.command), "A lost request must not become unguarded default dispatch")
        XCTAssertEqual(f.driver.applied, 0)
    }

    func testExactRegistrationRetirementAndLateCleanupPreserveReplacement() async throws {
        let f = try await PublicConsumerFixture(.otzaria), p = try install(f)
        defer { f.authority.release(f.admitted) }
        let prepared = try await f.surfacePlan()
        try p.wrapper.beginObservation(prepared.command)
        f.orchestrator.unregister(p.wrapper); p.wrapper.retire()
        p.wrapper.endObservation(requestID: f.invocation.requestId)
        XCTAssertNil(f.driver.command); XCTAssertEqual(p.driver.ended, [f.invocation.requestId])
        XCTAssertThrowsError(try p.wrapper.apply(prepared.command))
        let replacementDriver = InvocationProbeDriver(f.driver, state: InvocationProbeState())
        let replacement = MaktabahNativePublicInvocationDriver(original: replacementDriver)
        try f.orchestrator.register(replacement)
        f.orchestrator.unregister(p.wrapper) // exact old identity cannot remove its replacement
        let result = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
        guard case .acknowledged = result else { return XCTFail("Late old cleanup removed replacement: \(result)") }
        XCTAssertEqual(f.driver.applied, 1)
    }

    func testForeignReleaseCannotDropAnotherRetainedSource() async throws {
        let f = try await PublicConsumerFixture(.otzaria), p = try install(f)
        defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
        let prepared = try await f.surfacePlan()
        let unrelated = source(f, InvocationProbeState())
        p.wrapper.release(unrelated)
        XCTAssertThrowsError(try p.wrapper.retain(unrelated), "Exact live request must still own the slot")
        p.state.sourceRevision += 1
        XCTAssertThrowsError(try p.wrapper.apply(prepared.command))
        XCTAssertEqual(f.driver.applied, 0)
    }

    func testDeliveredReaderRejectsChangedSourceOwnerRequestReplayAndTerminalPublication() async throws {
        for mode in ["source", "owner", "request", "replay", "retire", "terminalSource", "terminalBackend"] {
            let f = try await PublicConsumerFixture(.otzaria, reader: true), p = try install(f)
            defer { p.wrapper.release(p.source); f.authority.release(f.admitted) }
            guard case .reader(let route) = try await f.bind() else { return XCTFail("No original reader plan") }
            var foreign: MaktabahNativePublicInvocation?
            if mode == "request" {
                p.wrapper.release(p.source)
                let invocation = ActionPortInvocation(requestId: UUID(), snapshot: f.invocation.snapshot,
                    deadlineUptimeNanoseconds: f.invocation.deadlineUptimeNanoseconds)
                foreign = source(f, p.state, invocation: invocation)
                try foreign!.didActivate(sceneID: f.sceneID); try foreign!.bindAdmission(f.admitted)
                try p.wrapper.retain(foreign!)
            }
            defer { if let foreign { p.wrapper.release(foreign) } }
            var delivered = false
            f.sink.onOpen = { reader in
                delivered = true
                if mode == "source" { p.state.sourceRevision += 1 }
                if mode == "owner" { p.state.ownerAlive = false }
                try bindOriginalDeliveredReader(p.wrapper, reader)
                if mode == "replay" {
                    XCTAssertThrowsError(try bindOriginalDeliveredReader(p.wrapper, reader), "Even exact Core delivery cannot rearm a consumed binding")
                }
                if mode == "retire" { p.wrapper.retire() }
                if mode == "terminalSource" || mode == "terminalBackend" {
                    self.publishAtLastCoreRead(p, backend: mode == "terminalBackend")
                }
                let scene = try await f.directory.currentScene(sceneID: f.sceneID, context: f.context, invocation: reader.invocation)
                let command = try UISceneCommand(route: route, invocation: reader.invocation, scene: scene)
                let result = await f.orchestrator.commit(command, readerCommand: reader, context: f.context)
                guard case .acknowledged(let receipt) = result, let coreReceipt = receipt.coreReceipt else {
                    throw ActionPortError.unavailable
                }
                return .acknowledged(coreReceipt)
            }
            do {
                let result = try await f.orchestrator.executeReaderPlan(route, originalInvocation: f.invocation, admitted: f.admitted)
                XCTAssertNotEqual(result.status, .completed, "Refusal mode \(mode)")
            } catch { /* Exact original outer failure remains a refusal, never rollback. */ }
            XCTAssertTrue(delivered, "A real Core reader command must reach the exact sink in \(mode)")
            XCTAssertEqual(f.sink.calls, 1); XCTAssertEqual(f.driver.applied, 0, "Reader guard \(mode)")
            XCTAssertNil(f.driver.command); XCTAssertEqual(f.directory.pendingObservationCount, 0)
            if mode == "terminalSource" || mode == "terminalBackend" {
                XCTAssertTrue(p.state.terminalPublished); XCTAssertEqual(p.state.terminalReads, 7)
            }
            print("READER_BOUNDARY mode=\(mode) delivered=\(delivered) delegatedApply=\(f.driver.applied)")
        }
    }

    func testDeliveredReaderDefaultWithoutRetainedRequestRemainsOriginal() async throws {
        let f = try await PublicConsumerFixture(.otzaria, reader: true), p = try install(f)
        defer { f.authority.release(f.admitted) }
        p.wrapper.release(p.source)
        guard case .reader(let route) = try await f.bind() else { return XCTFail("No original reader plan") }
        f.sink.onOpen = { reader in
            try bindOriginalDeliveredReader(p.wrapper, reader)
            let scene = try await f.directory.currentScene(sceneID: f.sceneID, context: f.context, invocation: reader.invocation)
            let command = try UISceneCommand(route: route, invocation: reader.invocation, scene: scene)
            let result = await f.orchestrator.commit(command, readerCommand: reader, context: f.context)
            guard case .acknowledged(let receipt) = result, let coreReceipt = receipt.coreReceipt else {
                throw ActionPortError.unavailable
            }
            return .acknowledged(coreReceipt)
        }
        let result = try await f.orchestrator.executeReaderPlan(route, originalInvocation: f.invocation, admitted: f.admitted)
        XCTAssertEqual(result.status, .completed); XCTAssertEqual(f.sink.calls, 1)
        XCTAssertEqual(f.driver.applied, 1); XCTAssertNil(f.driver.command)
        XCTAssertEqual(f.directory.pendingObservationCount, 0)
    }
}
