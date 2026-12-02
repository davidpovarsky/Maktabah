// New typed-parent controls use the unchanged original Core preparation,
// continuation, directory, authority and orchestrator. This native driver is a
// synthetic view/publication model, not an application UI or device claim.
@MainActor private final class InvocationParentDriver: NativeParentSelectionSceneDriver {
    let sceneID: UIStableID
    let backend: NavigationTestBackend
    let kind: UIOriginalParentSelectionKind
    let state: UIStateSpec
    let targetTab: UIStableID
    let activation = UUID(), witness = UUID()
    var command: UISceneCommand?
    var phase = 0
    var parentCalls = 0, selectionCalls = 0, parentAttempts = 0, selectionAttempts = 0
    var parentValidations = 0
    var ended: [UUID] = []
    var afterParent: (@MainActor () throws -> Void)?
    var onParentValidation: (@MainActor (Int) throws -> Void)?
    init(sceneID: UIStableID, backend: NavigationTestBackend, workspace: Bool) {
        self.sceneID = sceneID; self.backend = backend
        let profile = UIStableID(rawValue: "22222222-2222-4222-8222-222222222222")!
        let group = UIStableID(rawValue: "11111111-1111-4111-8111-111111111111")!
        targetTab = UIStableID(rawValue: "33333333-3333-4333-8333-333333333333")!
        state = .init(workspaceID: group, profileID: profile)
        kind = workspace ? .workspaceSelection(profileID: profile, workspaceID: group, activeTabID: targetTab) : .readerTab
    }
    var destination: UIDestinationID {
        switch kind {
        case .readerTab: return UIDestinationID(rawValue: "native.reader.tab")!
        case .workspaceSelection: return UIDestinationID(rawValue: "native.workspace.selection")!
        }
    }
    var surface: NativeSurfaceState {
        let destination = phase == 2 ? self.destination : UIDestinationID(rawValue: phase == 0 ? "native.history" : "native.library")!
        return .init(destination: destination,
            presentation: .init(kind: .currentTab, tabID: phase == 2 ? targetTab : nil),
            content: nil, state: state, focus: nil)
    }
    var observation: NativeSceneDirectory.Observation {
        .init(isForeground: true, isMounted: true,
              visibleRoute: phase == 2 ? command.map { surface.observedRoute(for: $0, backend: backend.value) } : nil,
              surface: surface)
    }
    func validateSurface(_ command: UISceneCommand) throws {
        guard command.scene.sceneID == sceneID, command.route.route.destination == destination else { throw ActionPortError.staleState }
    }
    func beginObservation(_ command: UISceneCommand) throws { self.command = command }
    func apply(_ command: UISceneCommand) throws { throw ActionPortError.notSupported }
    func waitUntilVisible(_ command: UISceneCommand) async throws -> NativeSurfaceState {
        guard phase == 2 else { throw ActionPortError.unavailable }; return surface
    }
    func endObservation(requestID: UUID) { ended.append(requestID); command = nil }
    func originalParentSelectionKind(for command: UISceneCommand) throws -> UIOriginalParentSelectionKind? { kind }
    func applyOriginalParent(_ command: UISceneCommand) throws {
        parentAttempts += 1
        guard phase == 0 else { throw ActionPortError.staleState }
        parentCalls += 1; phase = 1; try afterParent?()
    }
    func waitUntilOriginalParentReady(_ command: UISceneCommand) async throws -> NativeOriginalParentObservation {
        await Task.yield()
        guard phase == 1 else { throw ActionPortError.staleState }
        return .init(requestID: command.invocation.requestId, sceneID: sceneID,
            activationID: activation, witnessID: witness, presentationRevision: 1)
    }
    func validateOriginalParent(_ observation: NativeOriginalParentObservation, for command: UISceneCommand) throws {
        parentValidations += 1; try onParentValidation?(parentValidations)
        guard phase == 1, self.command == command,
              observation.requestID == command.invocation.requestId, observation.sceneID == sceneID,
              observation.activationID == activation, observation.witnessID == witness else { throw ActionPortError.staleState }
    }
    func applyOriginalSelection(_ command: UISceneCommand) throws {
        selectionAttempts += 1
        guard phase == 1 else { throw ActionPortError.staleState }
        selectionCalls += 1; phase = 2
    }
}

@MainActor private final class InvocationParentFixture {
    let sceneID = UIStableID(rawValue: "original.parent.fixture")!
    let backend = NavigationTestBackend(.otzaria)
    let authority: NativeNavigationAuthority
    let lease: NativeNavigationAuthority.Lease
    let context: ActionExecutionContext
    let admitted: ActionNavigationState
    let directory: NativeSceneDirectory
    let directoryLease: NativeSceneDirectory.Lease
    let driver: InvocationParentDriver
    let wrapper: MaktabahNativePublicInvocationDriver
    let source: MaktabahNativePublicInvocation
    let core: ActionExecutor
    let orchestrator: NativeSceneNavigationOrchestrator
    let invocation: ActionPortInvocation
    let command: UISceneCommand
    let state = InvocationProbeState()
    var sourceChecks = 0

    init(workspace: Bool) async throws {
        authority = try NativeNavigationAuthority()
        lease = try authority.mount(sceneID: sceneID, foreground: true)
        context = .init(subjectID: "original.private.selection.fixture", origin: .inApp,
            allowedBackends: [.otzaria], scopes: [.navigation, .discovery], foregroundSceneID: sceneID.rawValue)
        admitted = try authority.admit(context: context, sceneID: sceneID)
        directory = try NativeSceneDirectory(authority: backend)
        driver = InvocationParentDriver(sceneID: sceneID, backend: backend, workspace: workspace)
        let driver = driver, authority = authority
        directoryLease = try directory.mount(sceneID: sceneID, observe: { driver.observation }, validateLifetime: { context in
            guard try authority.navigationState(sceneID: driver.sceneID.rawValue).context == context else { throw ActionPortError.staleState }
        })
        let ports = NavigationTestPorts()
        core = try ActionExecutor(state: backend, resolver: ports, search: ports, navigationAuthority: authority)
        orchestrator = try NativeSceneNavigationOrchestrator(core: core, backend: backend, authority: authority, directory: directory)
        invocation = .init(requestId: UUID(), snapshot: backend.value, deadlineUptimeNanoseconds: UInt64.max)
        let scene = try await directory.currentScene(sceneID: sceneID, context: context, invocation: invocation)
        let descriptor = UIDestinationDescriptor(id: driver.destination, title: "Original private selection fixture",
            implementation: .implemented, supportedBackends: [.otzaria], presentations: [.currentTab], requiredCoreActions: [])
        let registry = try UIDestinationRegistry(descriptors: [descriptor])
        let route = RouteSpec(requestId: invocation.requestId, destination: driver.destination, backend: .otzaria,
            presentation: .init(kind: .currentTab, tabID: driver.targetTab), state: driver.state,
            scene: .init(kind: .specific, sceneID: sceneID, expectedRevision: scene.revision))
        command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let backend = backend, state = state, expected = admitted
        source = MaktabahNativePublicInvocation(invocation: invocation, sceneID: sceneID,
            snapshot: { try backend.currentBackendSnapshot() }, identity: { observed, _ in
                guard state.ownerAlive else { throw ActionPortError.staleState }
                if let observed {
                    let actual = try authority.navigationState(sceneID: driver.sceneID.rawValue)
                    guard actual.active, actual.context == expected.context,
                          actual.lifetimeID == observed.lifetimeID, actual.authorityRevision == observed.authorityRevision else { throw ActionPortError.staleState }
                }
            }, source: {
                guard state.sourceRevision == 1 else { throw ActionPortError.staleState }
                state.events.append("source")
            })
        try source.validate(); try source.didActivate(sceneID: sceneID); try source.bindAdmission(admitted)
        wrapper = MaktabahNativePublicInvocationDriver(original: driver)
        try wrapper.retain(source); try orchestrator.register(wrapper)
    }
    func finish() {
        wrapper.release(source); authority.release(admitted)
    }
    func execute() async throws -> UISceneAcknowledgement {
        let prepared = try await command.prepareNavigation(using: core, context: context)
        return await orchestrator.commitPrepared(prepared, admitted: admitted)
    }
}

@MainActor final class PublicInvocationParentTests: XCTestCase, @unchecked Sendable {
    func testOriginalParentThenSelectionUsesSamePreparationAfterOwnPublication() async throws {
        for workspace in [false, true] {
            let f = try await InvocationParentFixture(workspace: workspace)
            defer { f.finish() }
            var checksAtParent = 0
            f.driver.afterParent = {
                checksAtParent = f.state.events.filter { $0 == "source" }.count
                f.state.sourceRevision += 1
            }
            let outcome = try await f.execute()
            guard case .acknowledged(let receipt) = outcome else {
                print("PARENT_RED workspace=\(workspace) parent=\(f.driver.parentCalls) selection=\(f.driver.selectionCalls) outcome=\(outcome)")
                XCTFail("ORIGINAL_PARENT_SELECTION_POSITIVE: \(outcome)"); continue
            }
            XCTAssertEqual(receipt.requestId, f.invocation.requestId)
            XCTAssertEqual(f.driver.parentCalls, 1); XCTAssertEqual(f.driver.selectionCalls, 1)
            XCTAssertEqual(f.state.events.filter { $0 == "source" }.count, checksAtParent,
                "The legitimate parent publication cannot rerun the consumed caller predicate")
            XCTAssertNil(f.driver.command); XCTAssertEqual(f.directory.pendingObservationCount, 0)
            XCTAssertThrowsError(try f.wrapper.applyOriginalSelection(f.command))
            XCTAssertThrowsError(try f.wrapper.applyOriginalParent(f.command))
            XCTAssertEqual(f.driver.parentCalls, 1); XCTAssertEqual(f.driver.selectionCalls, 1)
            print("PARENT_COMPLETE workspace=\(workspace) parent=\(f.driver.parentCalls) selection=\(f.driver.selectionCalls)")
        }
    }

    func testTerminalSelectionCannotPrecedeOriginalParent() async throws {
        let f = try await InvocationParentFixture(workspace: false)
        defer { f.finish() }
        XCTAssertThrowsError(try f.wrapper.applyOriginalSelection(f.command))
        XCTAssertEqual(f.driver.selectionAttempts, 0)
        let result = try await f.execute()
        if case .acknowledged = result { XCTFail("Out-of-order source rearmed") }
        XCTAssertEqual(f.driver.parentCalls, 0); XCTAssertEqual(f.driver.selectionCalls, 0)
    }

    func testParentReentryCannotDispatchAnotherEffect() async throws {
        let f = try await InvocationParentFixture(workspace: true)
        defer { f.finish() }
        f.driver.afterParent = {
            XCTAssertThrowsError(try f.wrapper.applyOriginalParent(f.command))
        }
        let result = try await f.execute()
        if case .acknowledged = result { XCTFail("Caught parent reentry rearmed source") }
        XCTAssertEqual(f.driver.parentAttempts, 1); XCTAssertEqual(f.driver.parentCalls, 1)
        XCTAssertEqual(f.driver.selectionCalls, 0); XCTAssertNil(f.driver.command)
    }

    func testOriginalTerminalAuthorityCallbackCannotMutateAfterBackendChange() async throws {
        let f = try await InvocationParentFixture(workspace: false)
        defer { f.finish() }
        var published = false
        f.driver.afterParent = { f.state.sourceRevision += 1 }
        f.driver.onParentValidation = { count in
            // The unchanged original orchestrator calls this third time after
            // authorizeSelection and before its exact terminal driver call.
            if count == 3 {
                published = true; f.backend.value = .init(backend: .otzaria, generation: 2)
            }
        }
        let result = try await f.execute()
        XCTAssertTrue(published)
        if case .acknowledged = result { XCTFail("Changed terminal authority acknowledged") }
        XCTAssertEqual(f.driver.parentCalls, 1); XCTAssertEqual(f.driver.selectionAttempts, 0)
        XCTAssertEqual(f.driver.selectionCalls, 0); XCTAssertNil(f.driver.command)
    }
}
