import Foundation
import Observation

// Only external SDK/account/SQLite boundaries are doubles. The production Share
// class is inserted byte-for-byte below, with its Observation behavior retained.
enum ProbeError: Error { case retired, preparation, invocation, unverified, persistence, close }
enum AnnotationOriginalEditorUIError: Error { case changed, closed }
enum AnnotationLocalEditorError: Error { case retired }
struct Annotation {}
struct StudyWorkspaceNavigationAdapter {}
struct AnnotationLocalEditorSnapshot: Equatable {
    let annotationUUID = UUID(uuidString: "28153AE9-9620-4427-8377-2A223B39A175")!
    let source = "saved-source"
    let revision = 9
    let version = "saved-rich-version"
    let databaseURL = URL(fileURLWithPath: "/original/captured.sqlite")
}
final class UIViewController {}

@MainActor final class ProbeGate {
    var open = true
    var failure: (any Error)?
    private var waiters: [CheckedContinuation<Void, Error>] = []
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private(set) var entries = 0
    func wait() async throws {
        entries += 1
        let pending = entryWaiters; entryWaiters.removeAll()
        for waiter in pending { waiter.resume() }
        if !open { try await withCheckedThrowingContinuation { waiters.append($0) } }
        if let failure { throw failure }
    }
    func waitForEntry() async {
        if entries > 0 { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }
    func release() {
        open = true
        let pending = waiters; waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}
@MainActor final class ProbeWorld {
    static var current = ProbeWorld()
    let read = ProbeGate(), stop = ProbeGate(), prepare = ProbeGate()
    let invoke = ProbeGate(), drain = ProbeGate(), persist = ProbeGate(), close = ProbeGate()
    var verified = true
    var closeCalls = 0, retryCloseCalls = 0, nativeCalls = 0
    var presentationCalls = 0, cancellationRequests = 0, readCalls = 0
    var ready: ((AnytypeOriginalEditorAccountSession) -> Void)?
    var failed: (((any Error)) -> Void)?
    var lastAttempt: AnnotationOriginalEditorImportAttempt?
    static func reset() -> ProbeWorld { let world = ProbeWorld(); current = world; return world }
}
@MainActor final class AnnotationLocalEditorLifetime {
    private(set) var isCurrent = true
    func retire() { isCurrent = false }
}
@MainActor final class AnnotationLocalEditorSession {
    private var retired = false
    private let world = ProbeWorld.current
    func retire() { retired = true }
    func read() async throws -> AnnotationLocalEditorSnapshot {
        world.readCalls += 1
        try await world.read.wait()
        guard !retired else { throw ProbeError.retired }
        return .init()
    }
}
@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    func makeLocalAnnotationEditor(annotation: Annotation, supportedFormats: Set<String>) throws -> AnnotationLocalEditorSession { .init() }
}
@MainActor final class AnnotationOriginalEditorSourceObservation {
    private let lifetime: AnnotationLocalEditorLifetime
    private var retired = false
    init(annotation: Annotation, store: AnnotationStore, workspace: StudyWorkspaceNavigationAdapter,
         presentationLifetime: AnnotationLocalEditorLifetime) throws { lifetime = presentationLifetime }
    func bindLocal(_ local: AnnotationLocalEditorSession) throws { try requireCurrent() }
    func requireCurrent() throws {
        guard !retired && lifetime.isCurrent else { throw ProbeError.retired }
    }
    func retire() { retired = true }
}
enum AnnotationOriginalEditorMount {
    static var supportedFormats: Set<String> { ["original-rich"] }
    static func nativeBody(in snapshot: AnnotationLocalEditorSnapshot) throws -> Bool? { true }
}
@MainActor final class AnnotationOriginalEditorReplayCoordinator {
    static let shared = AnnotationOriginalEditorReplayCoordinator()
    func prepareForOriginalEditor() async throws {}
}
enum ITorahSharedContainer { static let chavrusaTextAppGroupIdentifier = "group.original.test-boundary" }
@MainActor enum AnytypeOriginalEditorModule {
    static func suspendLocalAnnotationRuntime(appGroup: String) async throws { try await ProbeWorld.current.stop.wait() }
    static func retrySuspendLocalAnnotationRuntime(appGroup: String) async throws { try await ProbeWorld.current.stop.wait() }
}
@MainActor final class AnytypeOriginalEditorAccountSession {
    struct Identity { let spaceID = "original-selected-space" }
    let identity = Identity()
    func validateCurrent() throws {}
    @MainActor final class Presentation {
        let viewController = UIViewController()
        let world: ProbeWorld
        init(_ world: ProbeWorld) { self.world = world }
        func close() async throws { world.closeCalls += 1; try await world.close.wait() }
        func retryClose() async throws { world.retryCloseCalls += 1; try await world.close.wait() }
    }
    static func makePresentation(appGroup: String,
        onReady: @escaping (AnytypeOriginalEditorAccountSession) -> Void,
        onFailure: @escaping (any Error) -> Void) throws -> Presentation {
        let world = ProbeWorld.current
        world.presentationCalls += 1
        world.ready = onReady; world.failed = onFailure
        return .init(world)
    }
}
@MainActor final class ProbeImportHistory {
    let world: ProbeWorld
    init(_ world: ProbeWorld) { self.world = world }
    func durableNativeReceipt() async throws -> URL {
        try await world.drain.wait()
        guard world.verified else { throw ProbeError.unverified }
        try await world.persist.wait()
        return URL(fileURLWithPath: "/original/durable-native-receipt.json")
    }
    func drainedReceipt() async throws -> URL? {
        try await world.drain.wait()
        guard world.verified else { return nil }
        try await world.persist.wait()
        return URL(fileURLWithPath: "/original/durable-native-receipt.json")
    }
}
@MainActor final class AnnotationOriginalEditorImportAttempt {
    enum Preparation { case prepared(AnnotationOriginalEditorImportAttempt), recordedWithoutOwnership }
    enum Invocation { case recordedWithoutOwnership, nativeAwaitReturned }
    let history: ProbeImportHistory
    private let world: ProbeWorld
    private var invoked = false
    init(_ world: ProbeWorld) { self.world = world; history = .init(world) }
    static func prepare(local: AnnotationLocalEditorSession, snapshot: AnnotationLocalEditorSnapshot,
        observation: AnnotationOriginalEditorSourceObservation, account: AnytypeOriginalEditorAccountSession) async throws -> Preparation {
        let world = ProbeWorld.current
        try await world.prepare.wait()
        do { try observation.requireCurrent() } catch { return .recordedWithoutOwnership }
        let attempt = AnnotationOriginalEditorImportAttempt(world)
        world.lastAttempt = attempt
        return .prepared(attempt)
    }
    func invoke() async throws -> Invocation {
        invoked = true; world.nativeCalls += 1
        try await world.invoke.wait()
        return .nativeAwaitReturned
    }
    func requestCancellation() { world.cancellationRequests += 1 }
    func retire() {}
    func drainAdmittedOutcome(retrying: Bool = false) async throws -> URL? {
        guard invoked else { return nil }
        return try await history.drainedReceipt()
    }
}

// __PRODUCTION_SHARE_CLASS__

// Same-file extension observes actual admitted task handles; no production body
// or visibility is rewritten to make tests pass.
extension AnnotationOriginalEditorSharePresentation {
    func probeWaitForOperation() async { if let operation { await operation.value } }
    func probeWaitForClose() async { if let closeTask { await closeTask.value } }
}
struct ProbeCheck: Codable {
    let name: String
    let passed: Bool
    let stage: String
    let closeCalls: Int
    let nativeCalls: Int
}
@main struct ShareLifecycleChecks {
    @MainActor static func main() async {
        var checks: [ProbeCheck] = []
        func make() -> AnnotationOriginalEditorSharePresentation {
            .init(annotation: .init(), inspected: .init(), workspace: .init())
        }
        func record(_ name: String, _ passed: Bool,
                    _ model: AnnotationOriginalEditorSharePresentation, _ world: ProbeWorld) {
            checks.append(.init(name: name, passed: passed, stage: String(describing: model.stage),
                closeCalls: world.closeCalls, nativeCalls: world.nativeCalls))
        }
        func settle() async { for _ in 0..<16 { await Task.yield() } }
        func ready(_ model: AnnotationOriginalEditorSharePresentation, _ world: ProbeWorld) async {
            await model.begin()
            world.ready?(.init())
            precondition(model.stage == .confirmation)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.read.open = false
            let opening = Task { await model.begin() }
            await world.read.waitForEntry()
            model.removed()
            await settle()
            let waited = model.stage == .closing
            world.read.release()
            await opening.value; await model.probeWaitForClose()
            record("close-joins-admitted-read", waited && model.stage == .closed
                && world.presentationCalls == 0, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.stop.open = false
            let opening = Task { await model.begin() }
            await world.stop.waitForEntry()
            model.removed()
            await settle()
            let waited = model.stage == .closing
            world.stop.release()
            await opening.value; await model.probeWaitForClose()
            record("close-joins-original-local-stop", waited && model.stage == .closed
                && world.presentationCalls == 0, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.invoke.open = false; world.drain.open = false; world.persist.open = false
            await ready(model, world)
            model.sendSavedNote()
            await world.invoke.waitForEntry()
            model.removed()
            await settle()
            let joinedInvoke = world.closeCalls == 0 && model.stage == .closing
            world.invoke.release()
            await world.drain.waitForEntry()
            await settle()
            let joinedCallback = world.closeCalls == 0
            world.drain.release()
            await world.persist.waitForEntry()
            await settle()
            let joinedWrite = world.closeCalls == 0
            world.persist.release()
            await model.probeWaitForOperation(); await model.probeWaitForClose()
            record("close-joins-invoke-callback-and-durable-write",
                joinedInvoke && joinedCallback && joinedWrite && model.stage == .closed
                && world.closeCalls == 1 && world.nativeCalls == 1 && model.receiptURL != nil, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.invoke.open = false; world.invoke.failure = ProbeError.invocation
            world.drain.open = false; world.verified = false
            await ready(model, world)
            model.sendSavedNote()
            await world.invoke.waitForEntry()
            model.removed()
            world.invoke.release()
            await model.probeWaitForOperation()
            await settle()
            let waited = model.stage == .closing && world.closeCalls == 0
            world.drain.release()
            await model.probeWaitForClose()
            record("unknown-thrown-await-still-joins-real-drain", waited
                && model.stage == .closed && model.receiptURL == nil
                && world.closeCalls == 1 && world.nativeCalls == 1, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.prepare.open = false
            await ready(model, world)
            model.sendSavedNote()
            await world.prepare.waitForEntry()
            model.removed()
            await settle()
            let waited = model.stage == .closing && world.closeCalls == 0
            world.prepare.release()
            await model.probeWaitForOperation(); await model.probeWaitForClose()
            record("cancel-before-invoke-never-waits-for-missing-callback", waited
                && model.stage == .closed && world.nativeCalls == 0 && world.closeCalls == 1, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            await ready(model, world)
            model.sendSavedNote(); await model.probeWaitForOperation()
            let copied = model.stage == .copied && model.receiptURL != nil
            model.close(); await model.probeWaitForClose()
            record("verified-copy-keeps-original-receipt", copied && model.stage == .closed
                && world.closeCalls == 1 && world.nativeCalls == 1, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.prepare.failure = ProbeError.preparation
            await ready(model, world)
            model.sendSavedNote(); await model.probeWaitForOperation()
            let failed = model.stage == .failed
            model.close(); await model.probeWaitForClose()
            record("current-preparation-error-remains-visible", failed && model.stage == .closed
                && world.closeCalls == 1 && world.nativeCalls == 0, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            world.persist.failure = ProbeError.persistence
            await ready(model, world)
            model.sendSavedNote(); await model.probeWaitForOperation()
            let failed = model.stage == .failed
            model.close(); await model.probeWaitForClose()
            record("durable-write-failure-keeps-account-owner", failed && model.stage == .closeFailed
                && world.closeCalls == 0 && model.receiptURL == nil && world.nativeCalls == 1, model, world)
        }
        do {
            let world = ProbeWorld.reset(), model = make()
            await ready(model, world)
            world.close.failure = ProbeError.close
            model.close(); await model.probeWaitForClose()
            let failed = model.stage == .closeFailed
            world.close.failure = nil
            model.close(retrying: true); await model.probeWaitForClose()
            record("close-retry-reuses-original-presentation", failed && model.stage == .closed
                && world.closeCalls == 1 && world.retryCloseCalls == 1 && world.nativeCalls == 0, model, world)
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try! encoder.encode(checks), as: UTF8.self))
        exit(checks.allSatisfy(\.passed) ? 0 : 1)
    }
}
