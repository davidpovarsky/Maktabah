// EXPLICIT TEST BOUNDARIES: Linux scene/window, projection lookup, existing
// coordinator publication, and native receiver. No UIKit or original receiver
// code executes here. Actual caller methods, UIRouting/Core value types,
// registry/receipt validator, and NativeLibraryQueryIntentService do execute.
import Foundation
import OtzariaActionCore
import OtzariaUIRouting

@MainActor func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    if !value() { throw ReadingControlError.assertion(message) }
}

@MainActor final class iOSNavigationManager {
    struct Alert { let title: String; let message: String }
    var alertMessage: Alert?
}
@MainActor final class UIWindow {}

@MainActor final class MaktabahSystemMenuSource {
    let backend: BackendID = .otzaria
    let originalManager: iOSNavigationManager
    let generation: UInt64
    var replacementManager: iOSNavigationManager?
    var isAttached = true
    var isFocused = true
    init(manager: iOSNavigationManager) {
        originalManager = manager; generation = CatalogProviderFixture.generation
    }
    func owner(requireFocus: Bool = false) -> iOSNavigationManager? {
        guard isAttached, (!requireFocus || isFocused),
              CatalogProviderFixture.generation == generation else { return nil }
        return replacementManager ?? originalManager
    }
}

@MainActor final class QualifiedLocatorStore {
    struct Entry { let locator: TextLocator }
    static let shared = QualifiedLocatorStore()
    var values: [Entry] = []
    var afterRead: (() -> Void)?
    func entries() async -> [Entry] { let result = values; afterRead?(); return result }
}

@MainActor struct CallerPublisher {
    func eraseToAnyPublisher() -> Self { self }
}
extension BackendCoordinator {
    var objectWillChange: CallerPublisher { CallerPublisher() }
    var isTransitioning: Bool { CallerFixture.transitioning }
    func catalog() async throws -> [LibraryCatalogNode] { try await catalog(for: activeBackendID) }
    func commitCheckedAsync(_ backend: BackendID, beforeCommit: @MainActor () throws -> Void) async throws {
        throw ReadingControlError.assertion("Backend switching is outside these caller controls")
    }
}
@MainActor enum SpotlightNativeObservationWaiter {
    static func wait(changes: CallerPublisher, _ predicate: @MainActor () throws -> Bool) async throws {
        try Task.checkCancellation()
        guard try predicate() else { throw ReadingControlError.assertion("Synthetic readiness boundary was not ready") }
    }
}
enum SpotlightLibraryStorage {
    static func databaseURL() -> URL { URL(fileURLWithPath: "/unused-synthetic-projection") }
}
@MainActor struct SpotlightProjectionStore {
    struct Item { let id: String }
    init(url: URL, readOnly: Bool) throws {
        precondition(readOnly && url.path == "/unused-synthetic-projection")
    }
    func item(identifier: String) async throws -> Item? {
        CallerFixture.projectionIdentifiers.contains(identifier) ? Item(id: identifier) : nil
    }
}

@MainActor final class CallerCategoryScope {
    let record: NativeLibraryQueryIntentService.ScopeRecord
    init(record: NativeLibraryQueryIntentService.ScopeRecord) { self.record = record }
    func validate() throws {
        try require(CallerFixture.publicationCurrent, "Synthetic original category publication retired")
    }
}
@MainActor final class CallerLibraryBinding {
    let record: NativeLibraryQueryIntentService.ScopeRecord
    var isAvailable: Bool { CallerFixture.publicationCurrent }
    init(record: NativeLibraryQueryIntentService.ScopeRecord) { self.record = record }
    func prepareCanonicalCategory(backend: BackendID, path: [String],
                                  validateRequest: @MainActor () throws -> Void) throws -> CallerCategoryScope {
        try validateRequest()
        try require(backend == .otzaria && path == ["fixture-category"], "Unexpected synthetic category")
        CallerFixture.categoryPreparations += 1
        let scope = CallerCategoryScope(record: record)
        try scope.validate()
        return scope
    }
}
@MainActor final class CallerSceneSession {
    enum Surface { case library }
    let sceneID = UIStableID(rawValue: "fixture-scene")!
    let manager: iOSNavigationManager
    var window = UIWindow()
    var mounted = true
    var foreground = true
    var originalWindowCurrent = true
    var revision: UInt64 = 4
    var libraryQueryBinding: CallerLibraryBinding?
    init(manager: iOSNavigationManager) throws {
        self.manager = manager
        let record = try NativeLibraryQueryIntentService.ScopeRecord(
            reference: .init(backend: .otzaria, token: UUID()), title: "Fixture category", sceneID: sceneID)
        libraryQueryBinding = CallerLibraryBinding(record: record)
    }
    func retainOriginalWindowObservation() throws -> MaktabahNativeWindowObservation {
        let original = window
        return MaktabahNativeWindowObservation(window: original) { [weak self] candidate in
            guard let self else { return false }
            return self.originalWindowCurrent && candidate === original && self.window === original
        }
    }
    func isPresentationReady(for destination: UIDestinationID) -> Bool { mounted && foreground }
    func surface(_ kind: Surface) throws -> Int? { mounted && foreground ? 1 : nil }
}

@MainActor enum CallerFixture {
    enum Fault: String { case none, request, missingCore, coreFocus, scene, queued }
    static var session: CallerSceneSession!
    static var catalogOverride: [LibraryCatalogNode]?
    static var projectionIdentifiers = Set<String>()
    static var transitioning = false
    static var publicationCurrent = true
    static var expectedInvocation: ActionPortInvocation?
    static var receivedInvocation: ActionPortInvocation?
    static var receivedManager: iOSNavigationManager?
    static var receivedOrigin: ActionOrigin?
    static var expectedRouterRequest: UUID?
    static var expectedRouterDeadline: UInt64?
    static var beforeCallback: (@MainActor () throws -> Void)?
    static var afterEffect: (@MainActor () throws -> Void)?
    static var afterGoodReceipt: (@MainActor () throws -> Void)?
    static var fault: Fault = .none
    static var callbackCalls = 0
    static var callbackSnapshotDeltas: [Int] = []
    static var callbackResourceDeltas: [Int] = []
    static var snapshotReads = 0
    static var resourceWitnessReads = 0
    static var nativeEffects = 0
    static var validatedReceipts = 0
    static var corruptedReceiptRejections = 0
    static var snapshotAtReceiverReturn = -1
    static var categoryPreparations = 0
    static var queryCalls = 0
    static var queryRequestID: UUID?
    static var queryCompletionCount = 0
    static var snapshotAtQueryCompletion = -1
    static var queryRetiresPublication = false
    static var lastGoodReceipt: UISceneReceipt?

    static func reset(databasePath: String) throws -> (iOSNavigationManager, MaktabahSystemMenuSource) {
        catalogOverride = nil; projectionIdentifiers = []; transitioning = false
        publicationCurrent = true; expectedInvocation = nil; receivedInvocation = nil
        receivedManager = nil; receivedOrigin = nil; expectedRouterRequest = nil; expectedRouterDeadline = nil
        beforeCallback = nil; afterEffect = nil; afterGoodReceipt = nil; fault = .none
        callbackCalls = 0; callbackSnapshotDeltas = []; callbackResourceDeltas = []
        snapshotReads = 0; resourceWitnessReads = 0; nativeEffects = 0; validatedReceipts = 0
        corruptedReceiptRejections = 0; snapshotAtReceiverReturn = -1
        categoryPreparations = 0; queryCalls = 0; queryRequestID = nil
        queryCompletionCount = 0; snapshotAtQueryCompletion = -1; queryRetiresPublication = false
        lastGoodReceipt = nil
        try ReadingSourceFixture.reset(databasePath: databasePath)
        QualifiedLocatorStore.shared.values = []; QualifiedLocatorStore.shared.afterRead = nil
        _ = try MaktabahNativeRoutingComposition.shared.systemNavigationSnapshot()
        let manager = iOSNavigationManager()
        session = try CallerSceneSession(manager: manager)
        return (manager, MaktabahSystemMenuSource(manager: manager))
    }

    static func readerIntent() throws -> PublicNavigationSpecV2 {
        let ref = try ActionAppIdentityBridge.actionRef(
            TextLocator(backend: .otzaria, workKey: "book:31", position: .legacyLine(7)))
        return PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.reader")!, backend: .otzaria,
            content: ActionReaderDestination(sectionLocator: ref, focusLocator: ref, presentationMode: .newTab),
            presentation: .newTab)
    }

    // The native ports below issue synthetic observations. Actual registry,
    // command constructor, Core receipt type, and full receipt validator run.
    static func makeReceipt(intent: PublicNavigationSpecV2, invocation: ActionPortInvocation)
        throws -> (UISceneReceipt, UISceneCommand, UISceneSnapshot) {
        let session = session!
        let kind = PresentationSpec.Kind(rawValue: intent.presentation.rawValue)!
        let descriptor = UIDestinationDescriptor(id: intent.destination, title: "Synthetic native boundary",
            implementation: .implemented, supportedBackends: [.otzaria], presentations: [kind],
            requiredCoreActions: intent.content == nil ? [] : ["reader.open"], requiresContent: intent.content != nil)
        let registry = try UIDestinationRegistry(descriptors: [descriptor])
        let route = RouteSpec(requestId: invocation.requestId, destination: intent.destination,
            backend: invocation.snapshot.backend, content: intent.content,
            presentation: .init(kind: kind, tabID: intent.content == nil ? nil : UIStableID(rawValue: "fixture-tab")!),
            scene: .init(kind: .specific, sceneID: session.sceneID, expectedRevision: session.revision),
            expectedBackendSnapshot: invocation.snapshot)
        let before = UISceneSnapshot(sceneID: session.sceneID, revision: session.revision, backendSnapshot: invocation.snapshot)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: before)
        session.revision += 1
        let core = intent.content.map { ActionUIReceipt(requestId: invocation.requestId, snapshot: invocation.snapshot,
            sceneID: session.sceneID.rawValue, destination: $0) }
        let receipt = UISceneReceipt(requestId: invocation.requestId, route: route, backendSnapshot: invocation.snapshot,
            sceneID: session.sceneID, basedOnSceneRevision: before.revision, appliedSceneRevision: session.revision,
            coreReceipt: core)
        let observed = UISceneSnapshot(sceneID: session.sceneID, revision: session.revision,
            backendSnapshot: invocation.snapshot, visibleRoute: route)
        try receipt.validate(for: command, observed: observed)
        validatedReceipts += 1; lastGoodReceipt = receipt
        return (receipt, command, observed)
    }

    static func faulted(_ good: UISceneReceipt) throws -> UISceneReceipt {
        var core = good.coreReceipt
        if fault == .missingCore { core = nil }
        if fault == .coreFocus, let actual = core {
            let wrong = try ActionAppIdentityBridge.actionRef(
                TextLocator(backend: .otzaria, workKey: "book:31", position: .legacyLine(11)))
            core = ActionUIReceipt(requestId: actual.requestId, snapshot: actual.snapshot, sceneID: actual.sceneID,
                destination: .init(sectionLocator: actual.destination.sectionLocator, focusLocator: wrong, presentationMode: .newTab))
        }
        return UISceneReceipt(requestId: fault == .request ? UUID() : good.requestId, route: good.route,
            backendSnapshot: good.backendSnapshot,
            sceneID: fault == .scene ? UIStableID(rawValue: "foreign-scene")! : good.sceneID,
            basedOnSceneRevision: good.basedOnSceneRevision, appliedSceneRevision: good.appliedSceneRevision,
            coreReceipt: core)
    }
}

@MainActor final class MaktabahNativeRoutingComposition {
    static let shared = MaktabahNativeRoutingComposition()
    func systemNavigationSnapshot() throws -> ActionBackendSnapshot {
        CallerFixture.snapshotReads += 1
        return try ActionLiveBackendBridge.shared.currentBackendSnapshot()
    }
    func sessionForSystemNavigation(manager: iOSNavigationManager, until end: UInt64) async throws -> CallerSceneSession {
        try require(CallerFixture.session.manager === manager, "Synthetic receiver refuses foreign manager")
        return CallerFixture.session
    }
    // EXACT RESERVED SIGNATURE; body is deliberately synthetic and is not an
    // assertion about original candidate05, semantic aliases, or UIKit commits.
    func open(public intent: PublicNavigationSpecV2, manager: iOSNavigationManager,
              invocation: ActionPortInvocation, origin: ActionOrigin = .deepLink,
              validateSource: @escaping @MainActor () throws -> Void) async throws -> UISceneAcknowledgement {
        CallerFixture.receivedInvocation = invocation
        CallerFixture.receivedManager = manager; CallerFixture.receivedOrigin = origin
        try require(manager === CallerFixture.session.manager, "Wrong synthetic target manager")
        try ActionBackendInvocationGuard.check(invocation, current: systemNavigationSnapshot(), target: .otzaria)
        await Task.yield()
        try CallerFixture.beforeCallback?()
        let reads = CallerFixture.snapshotReads, resources = CallerFixture.resourceWitnessReads
        CallerFixture.callbackCalls += 1
        do { try validateSource() }
        catch {
            CallerFixture.callbackSnapshotDeltas.append(CallerFixture.snapshotReads - reads)
            CallerFixture.callbackResourceDeltas.append(CallerFixture.resourceWitnessReads - resources)
            throw error
        }
        CallerFixture.callbackSnapshotDeltas.append(CallerFixture.snapshotReads - reads)
        CallerFixture.callbackResourceDeltas.append(CallerFixture.resourceWitnessReads - resources)
        CallerFixture.nativeEffects += 1
        try CallerFixture.afterEffect?()
        let (good, command, observed) = try CallerFixture.makeReceipt(intent: intent, invocation: invocation)
        try CallerFixture.afterGoodReceipt?()
        CallerFixture.snapshotAtReceiverReturn = CallerFixture.snapshotReads
        if CallerFixture.fault == .queued { return .queued(handle: "synthetic-queued") }
        if CallerFixture.fault == .none { return .acknowledged(good) }
        let corrupt = try CallerFixture.faulted(good)
        do {
            try corrupt.validate(for: command, observed: observed)
            throw ReadingControlError.assertion("Injected corrupt receipt was not rejected by actual validator")
        } catch is UIRouteError { CallerFixture.corruptedReceiptRejections += 1 }
        return .acknowledged(corrupt)
    }

    func originalLibraryQueryService(sceneID: UIStableID) -> NativeLibraryQueryIntentService {
        NativeLibraryQueryIntentService(snapshot: { try self.systemNavigationSnapshot() }, scopes: { _ in
            try require(sceneID == CallerFixture.session.sceneID, "Wrong query source scene")
            return .init(snapshot: try self.systemNavigationSnapshot(), records: [CallerFixture.session.libraryQueryBinding!.record])
        }, windows: {
            [NativeIntentService.Destination(backend: .otzaria, destination: UIDestinationID(rawValue: "native.library")!,
                title: "Synthetic original window", sceneID: CallerFixture.session.sceneID)]
        }, navigate: { request in
            CallerFixture.queryCalls += 1; CallerFixture.queryRequestID = request.requestID
            let end = SystemActionClock().now() + 5_000_000_000
            let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                                   deadlineUptimeNanoseconds: end)
            let intent = PublicNavigationSpecV2(destination: NativeLibraryQueryIntentService.destination,
                                                 backend: request.expectedSnapshot.backend)
            let (receipt, _, _) = try CallerFixture.makeReceipt(intent: intent, invocation: invocation)
            return NativeLibraryQueryIntentService.Execution(request: request, acknowledgement: .acknowledged(receipt)) {
                CallerFixture.queryCompletionCount += 1
                CallerFixture.snapshotAtQueryCompletion = CallerFixture.snapshotReads
                if CallerFixture.queryRetiresPublication { CallerFixture.publicationCurrent = false }
            }
        })
    }
}
