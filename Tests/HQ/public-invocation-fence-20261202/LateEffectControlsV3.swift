// The native view/publication fixture is synthetic. Core, its real prepared
// command and original NativeComponentRevealOwner execute unchanged here.
// This reproduces a callback INSIDE the real component's render validation.
@MainActor private final class LateEffectDriver: NativeParentSelectionSceneDriver {
    let original: NavigationTestDriver
    let state: InvocationProbeState
    let deferred: Bool
    let owner: NativeComponentRevealOwner
    let anchor = UIDestinationID(rawValue: "fixture.original.settings.control")!
    let viewID = UUID()
    var sceneID: UIStableID { original.sceneID }
    var command: UISceneCommand?
    var rendering = false, published = false
    var effects = 0
    var beforeEffect: (@MainActor () throws -> Void)?
    var effectRequestID: UUID?
    init(_ original: NavigationTestDriver, state: InvocationProbeState, deferred: Bool) {
        self.original = original; self.state = state; self.deferred = deferred
        let capturedObservation = NativeComponentSourceObservation(read: {})
        owner = NativeComponentRevealOwner(destination: UIDestinationID(rawValue: "native.settings")!,
            presentation: .sheet,
            descriptors: [.init(anchor: UIDestinationID(rawValue: "fixture.original.settings.control")!, title: "Fixture original control")],
            available: { _ in true },
            captureSourceWithObservations: { _ in
                (validate: { try capturedObservation.validate() }, observations: [capturedObservation])
            })
        owner.attach(viewID: viewID, blocked: { false })
    }
    func validateSurface(_ command: UISceneCommand) throws { try original.validateSurface(command) }
    func beginObservation(_ command: UISceneCommand) throws {
        self.command = command; try original.beginObservation(command)
        try owner.retainSource(requestID: command.invocation.requestId, anchor: anchor)
        let validate: @MainActor () throws -> Void = { [weak self] in
            guard let self else { throw ActionPortError.staleState }
            if rendering && !published { published = true; state.sourceRevision += 1 }
        }
        try owner.begin(requestID: command.invocation.requestId, anchor: anchor, validate: validate)
        #if ORIGINAL_PUBLIC_EFFECT_BOUNDARY
        if let beforeEffect {
            try owner.bindOriginalEffect(requestID: command.invocation.requestId, beforeEffect: beforeEffect)
        }
        #endif
    }
    private func render() {
        rendering = true
        defer { rendering = false }
        owner.render(viewID: viewID, layoutRevision: 1) { [self] _, _ in
            effects += 1
            if let command { try? original.apply(command) }
            return .rendered
        }
    }
    func apply(_ command: UISceneCommand) throws {
        try owner.apply(requestID: command.invocation.requestId)
        if !deferred { render() }
    }
    func waitUntilVisible(_ command: UISceneCommand) async throws -> NativeSurfaceState {
        if deferred { await Task.yield(); render() }
        return try await original.waitUntilVisible(command)
    }
    func endObservation(requestID: UUID) {
        owner.retirePresentation(); owner.releaseSource(requestID: requestID)
        original.endObservation(requestID: requestID); command = nil
    }
    func originalParentSelectionKind(for command: UISceneCommand) throws -> UIOriginalParentSelectionKind? { nil }
    func applyOriginalParent(_ command: UISceneCommand) throws { throw ActionPortError.notSupported }
    func waitUntilOriginalParentReady(_ command: UISceneCommand) async throws -> NativeOriginalParentObservation { throw ActionPortError.notSupported }
    func validateOriginalParent(_ observation: NativeOriginalParentObservation, for command: UISceneCommand) throws { throw ActionPortError.notSupported }
    func applyOriginalSelection(_ command: UISceneCommand) throws { throw ActionPortError.notSupported }
}

#if ORIGINAL_PUBLIC_EFFECT_BOUNDARY
extension LateEffectDriver: MaktabahNativeOriginalEffectSceneDriver {
    func retainOriginalPublicEffect(_ command: UISceneCommand,
        validateBeforeEffect: @escaping @MainActor () throws -> Void,
        beforeEffect: @escaping @MainActor () throws -> Void) throws {
        guard self.beforeEffect == nil, effectRequestID == nil,
              command.scene.sceneID == sceneID else { throw ActionPortError.staleState }
        effectRequestID = command.invocation.requestId
        self.beforeEffect = beforeEffect
    }
    func releaseOriginalPublicEffect(requestID: UUID) {
        guard effectRequestID == requestID else { return }
        beforeEffect = nil; effectRequestID = nil
    }
}
#endif

@MainActor final class OriginalLateEffectTests: XCTestCase, @unchecked Sendable {
    func testOriginalRenderCallbackCannotBorrowEarlierOuterFence() async throws {
        for deferred in [false, true] {
            let f = try await PublicConsumerFixture(.otzaria)
            let state = InvocationProbeState()
            let driver = LateEffectDriver(f.driver, state: state, deferred: deferred)
            let wrapper = MaktabahNativePublicInvocationDriver(original: driver)
            let source = MaktabahNativePublicInvocation(invocation: f.invocation, sceneID: f.sceneID,
                snapshot: { try f.backend.currentBackendSnapshot() }, identity: { admitted, _ in
                    guard state.ownerAlive else { throw ActionPortError.staleState }
                    if let admitted {
                        let current = try f.authority.navigationState(sceneID: f.sceneID.rawValue)
                        guard current.active, current.context == admitted.context,
                              current.lifetimeID == admitted.lifetimeID,
                              current.authorityRevision == admitted.authorityRevision else { throw ActionPortError.staleState }
                    }
                }, source: { guard state.sourceRevision == 1 else { throw ActionPortError.staleState } })
            try source.didActivate(sceneID: f.sceneID); try source.bindAdmission(f.admitted)
            try wrapper.retain(source)
            f.orchestrator.unregister(f.driver); try f.orchestrator.register(wrapper)
            defer { wrapper.release(source); f.authority.release(f.admitted) }
            let prepared = try await f.surfacePlan()
            XCTAssertEqual(driver.owner.destination, prepared.command.route.route.destination)
            XCTAssertEqual(driver.owner.presentation, prepared.command.route.route.presentation.kind)
            let outcome = await f.orchestrator.commitPrepared(prepared, admitted: f.admitted)
            if case .acknowledged = outcome { XCTFail("Changed original source acknowledged") }
            XCTAssertTrue(driver.published)
            XCTAssertEqual(driver.effects, 0, "INNER_ORIGINAL_RENDER_FENCE deferred=\(deferred)")
            XCTAssertEqual(f.driver.applied, 0)
            XCTAssertNil(driver.command); XCTAssertEqual(f.directory.pendingObservationCount, 0)
            print("INNER_RENDER deferred=\(deferred) publication=\(driver.published) originalReveal=\(driver.effects) outcome=\(outcome)")
        }
    }
}
