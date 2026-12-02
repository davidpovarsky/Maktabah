// Test-only identities and controlled native/backend ports around the verbatim
// production preparation methods. This does not instantiate UIKit, an SDK host,
// a grant, an app store, or the complete original Composition.
import Foundation
import Observation
import Synchronization

struct UIStableID: Hashable, Sendable { let rawValue: String }
struct UIUTF16Range: Equatable, Sendable { let location: UInt64; let length: UInt64 }
struct UIRouteError: Error { enum Code { case staleState }; init(_ code: Code, _ detail: String) {} }
enum HanlinHostError: Error { case staleContext }
struct HanlinHostSession: Equatable, Sendable { let id: UUID; var namespace: String = "original" }
struct ActionBackendSnapshot: Equatable { var backend = "original"; var generation: UInt64 = 1; var resource = UUID() }
struct StudyWorkspaceMappingEpoch: Equatable { var revision: UInt64 = 1 }
struct StudyWorkspaceMappingProjection: Equatable {
    struct Target: Equatable { var backend = "original" }
    var targets: [String: Target] = ["work": .init()]
    var revision = 1
}
struct ActionReaderDestination: Equatable {
    enum PresentationMode { case sameTab }
    let sectionLocator: String
    let focusLocator: String?
    let presentationMode: PresentationMode
}
enum ActionAppIdentityBridge { static func actionBackend(_ value: String) -> String { value } }
enum NativeNavigationAuthority { struct Lease: Equatable { let id = UUID() } }
enum MaktabahNativeSceneProjection {
    struct HanlinCurrentWorkReadSource: Equatable { let requestToken: UUID; let text: String }
}
final class MaktabahNativePublicInvocationDriver {}
@MainActor @Observable final class FixtureReaderState {
    var selectedRange: UIUTF16Range?
}
final class FixtureContentLoadCoordinator {
    // This intentionally is NOT Observation-published, matching the original
    // coordinator's distinction. The full projector supplies its identity.
    var token = UUID()
    func currentRequestToken() -> UUID { token }
}
@MainActor @Observable final class FixtureReader {
    var currentBook = "work"
    var currentLocator = "section"
    var currentDestination = "section"
    var backendSection = "section"
    var backendRenderModel = "render"
    var contentText = "original text"
    var state = "loaded"
    var selectedTextVersion = "default"
    var readerInspectorVisible = true
    let readerState = FixtureReaderState()
    let contentLoadCoordinator = FixtureContentLoadCoordinator()
}
@MainActor @Observable final class iOSNavigationManager {
    @ObservationIgnored let nativeModePresentationPublication = NativeComponentSourcePublication()
    var currentMode = "reader" {
        willSet { nativeModePresentationPublication.invalidateRetainedSources() }
    }
    var activeTabId = UUID()
    var openTabs = [UUID()]
    var selectedBook = "work"
    var activeReaderViewModel: FixtureReader? = FixtureReader()
}
@MainActor @Observable final class FixtureMapping {
    enum Phase { case available, unavailable }
    struct Event: Equatable { var epoch = StudyWorkspaceMappingEpoch(); var phase = Phase.available }
    var event = Event()
}
@MainActor final class FixtureWorkspace {
    enum Coverage { case liveNativeSetters, missing }
    struct Mapping {
        let source: FixtureMapping
        let epoch: StudyWorkspaceMappingEpoch
        let projection: StudyWorkspaceMappingProjection
        let owner: ObjectIdentifier
        let scene: String
        let coverage: Coverage
    }
    let source: FixtureMapping
    let owner: ObjectIdentifier
    let scene: String
    var projection = StudyWorkspaceMappingProjection()
    var coverage = Coverage.liveNativeSetters
    init(source: FixtureMapping, owner: ObjectIdentifier, scene: String) {
        self.source = source; self.owner = owner; self.scene = scene
    }
    func mappingOwnershipObservation() -> Mapping? {
        .init(source: source, epoch: source.event.epoch, projection: projection,
              owner: owner, scene: scene, coverage: coverage)
    }
}
@MainActor final class FixtureProjectionSource {
    var isAuthoritative = true
    var workspace: FixtureWorkspace
    var beforeRead: (() throws -> Void)?
    init(_ workspace: FixtureWorkspace) { self.workspace = workspace }
    func read() throws -> FixtureWorkspace? {
        let callback = beforeRead; beforeRead = nil
        try callback?()
        return workspace
    }
}
@MainActor final class MaktabahNativePublicBindingAdapter {
    let workspace: FixtureWorkspace
    var beforeOwns: (() -> Void)?
    init(_ workspace: FixtureWorkspace) { self.workspace = workspace }
    func ownsSource(_ workspace: FixtureWorkspace) -> Bool {
        let callback = beforeOwns; beforeOwns = nil; callback?()
        return self.workspace === workspace
    }
}
@MainActor final class FixtureBackend {
    var value = ActionBackendSnapshot()
    var beforeSnapshot: (() throws -> Void)?
    var readCount = 0
    func currentBackendSnapshot() throws -> ActionBackendSnapshot {
        readCount += 1
        let callback = beforeSnapshot; beforeSnapshot = nil
        try callback?()
        return value
    }
}
@MainActor @Observable final class MaktabahNativeSceneSession {
    enum SurfaceKind { case reader }
    struct Content { let sectionLocator: String; let focusLocator: String? }
    struct Surface { let content: Content? }
    var mounted = true
    var foreground = true
    var workspaceProjectionSource: FixtureProjectionSource?
    var studyChatPresentationID: UUID?
    var foreignPresentation = false
    var reader: FixtureReader
    init(_ reader: FixtureReader, _ source: FixtureProjectionSource) {
        self.reader = reader; self.workspaceProjectionSource = source
    }
    func isStudyChatContextReady(allowing id: UUID?) -> Bool {
        !foreignPresentation && (studyChatPresentationID == nil || studyChatPresentationID == id)
    }
    func surface(_ kind: SurfaceKind) -> Surface? {
        .init(content: .init(sectionLocator: reader.currentLocator, focusLocator: nil))
    }
    func hanlinCurrentWorkReadSource() throws -> MaktabahNativeSceneProjection.HanlinCurrentWorkReadSource? {
        .init(requestToken: reader.contentLoadCoordinator.currentRequestToken(), text: reader.contentText)
    }
    func hanlinSelectionRange() throws -> UIUTF16Range? { reader.readerState.selectedRange }
}

import Observation
import Synchronization

/// Passive publication from an ORIGINAL MainActor setter. There is no value,
/// observer callback, authority, reset or rearm here. All retained records are
/// invalidated before that setter continues; the JS thread only sees the
/// existing thread-safe one-way latch and never calls back to this owner.
@MainActor
public final class NativeComponentSourcePublication {
    private struct Retained { weak var value: NativeComponentSourceObservation? }
    private var retained: [Retained] = []

    public init() {}

    fileprivate func register(_ observation: NativeComponentSourceObservation) {
        retained.removeAll { $0.value == nil }
        guard !retained.contains(where: { $0.value === observation }) else { return }
        retained.append(.init(value: observation))
    }

    public func invalidateRetainedSources() {
        let original = retained
        retained.removeAll(keepingCapacity: true)
        // invalidate() only takes its own Boolean lock. It cannot execute an
        // arbitrary observer or reenter the ORIGINAL setter/counter.
        for item in original { item.value?.invalidate() }
    }
}

/// A one-shot cancellation witness over ORIGINAL observable source reads.
/// Restoring the same values cannot restore a captured request. This is not a
/// source cache or an authority; the original identity/generation checks remain.
public final class NativeComponentSourceObservation: Sendable {
    private let invalidated = Mutex(false)

    @MainActor
    public init(publications: [NativeComponentSourcePublication] = [], read: @MainActor () -> Void) {
        // Registration precedes every original getter. A source publication
        // reentering a read therefore retires this exact observation too.
        for publication in publications { publication.register(self) }
        withObservationTracking {
            read()
        } onChange: { [weak self] in
            // Observation fires at willSet. Do not enqueue a Task: a complete
            // A -> B -> A edit can happen before a MainActor task resumes.
            self?.invalidate()
        }
    }

    /// Original non-Observation publishers may revoke this same latch. There is
    /// deliberately no reset, rearm or setter that can make a request live again.
    public func invalidate() {
        invalidated.withLock { $0 = true }
    }

    public func validate() throws {
        guard !invalidated.withLock({ $0 }) else {
            throw UIRouteError(.staleState, "native_component_source_changed")
        }
    }

    /// A source-locked final Boolean claim for the private RN handoff. The only
    /// application caller nests fixed one-way source latches and consumes its
    /// fixed ticket; it does not run UIKit, JS, actor work or a user callback.
    /// There is deliberately no reset or observation refresh in this operation.
    public func claimIfCurrent(_ claim: () -> Bool) -> Bool {
        invalidated.withLock { retired in
            guard !retired else { return false }
            return claim()
        }
    }
}


@MainActor final class MaktabahNativeRoutingComposition {
    private let backend: FixtureBackend
    private var scenes: [UIStableID: Registration] = [:]
    private struct HanlinRegistration { let session: HanlinHostSession }
    final class HanlinReadConsent {}
        private struct Registration {
        let managerID: ObjectIdentifier
        weak var manager: iOSNavigationManager?
        let session: MaktabahNativeSceneSession
        let driver: MaktabahNativePublicInvocationDriver
        let lease: NativeNavigationAuthority.Lease
        let windowNumber: Int
        var publicBinding: MaktabahNativePublicBindingAdapter? = nil
        let hanlinSceneID = UUID()
        var hanlin: HanlinRegistration?
        // Remains source-owned while the old chat is dismissed but its one-use
        // read consent has not yet been consumed. Foreground/source transitions
        // must revoke it even when the live SDK registration is already gone.
        var pendingHanlinReadConsent: HanlinReadConsent?
    }

        fileprivate struct HanlinSourceObservation: Equatable {
        let backend: ActionBackendSnapshot
        let source: ObjectIdentifier
        let epoch: StudyWorkspaceMappingEpoch
        let projection: StudyWorkspaceMappingProjection
        let readerContent: ActionReaderDestination?
        let currentWorkReadSource: MaktabahNativeSceneProjection.HanlinCurrentWorkReadSource?
        let selectedRange: UIUTF16Range?
        let locale: String
    }

        /// An immutable comparison key from the SAME private native projector.
    /// This is neither an SDK Session nor a permission/navigation witness.
    fileprivate struct HanlinSourcePreparationIdentity: Equatable {
        let composition: ObjectIdentifier
        let sceneID: UIStableID
        let manager: ObjectIdentifier
        let nativeSession: ObjectIdentifier
        let lease: NativeNavigationAuthority.Lease
        let hanlinSceneID: UUID
        let publicBinding: ObjectIdentifier
        let source: HanlinSourceObservation
    }

    /// A one-way, source-only preparation across an ORIGINAL owner handoff.
    /// The caller must still join dismissal/native workers and use the existing
    /// issuer. Nothing here creates, closes, revives or authorizes a Session.
    @MainActor final class HanlinSourcePreparation {
        fileprivate let identity: HanlinSourcePreparationIdentity
        nonisolated private let observations: [NativeComponentSourceObservation]
        private let readCurrent: @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation

        fileprivate init(identity: HanlinSourcePreparationIdentity,
                         observations: [NativeComponentSourceObservation],
                         readCurrent: @escaping @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation) {
            self.identity = identity; self.observations = observations
            self.readCurrent = readCurrent
        }

        func validate(allowing session: HanlinHostSession? = nil) throws {
            do {
                try Task.checkCancellation()
                for observation in observations { try observation.validate() }
                let current = try readCurrent(session)
                for observation in observations { try observation.validate() }
                guard current == identity.source else { throw HanlinHostError.staleContext }
                try Task.checkCancellation()
            } catch {
                retire()
                throw error
            }
        }

        /// Deliberately compares initial identity only. A retired anchor can
        /// identify a NEW preparation after foreground recovery, but this method
        /// cannot validate either operand or make an old latch current again.
        func hasSameOriginalSource(as other: HanlinSourcePreparation) -> Bool {
            identity == other.identity
        }

        nonisolated func retire() {
            for observation in observations { observation.invalidate() }
        }

        deinit { retire() }
    }

    /// Capture BEFORE any drain/OAuth/foreground await. Only exact actual native
    /// associations and the existing private projector participate. The allowed
    /// Session, when present, must be the entire currently issued original value.
    func prepareHanlinSource(manager: iOSNavigationManager,
                             allowing allowed: HanlinHostSession? = nil) throws -> HanlinSourcePreparation {
        try Task.checkCancellation()
        let matches = scenes.filter { $0.value.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let (sceneID, entry) = matches.first,
              entry.manager === manager, let publicBinding = entry.publicBinding,
              entry.hanlin?.session == allowed else { throw HanlinHostError.staleContext }
        let nativeSession = entry.session
        let managerID = entry.managerID, lease = entry.lease, hanlinSceneID = entry.hanlinSceneID
        let reader = manager.activeReaderViewModel

        // Reuse the ORIGINAL thread-safe one-shot latch. Register before every
        // callback below. These are passive original source reads, not a second
        // source projection: only hanlinSource() supplies the comparison value.
        // Do not observe studyChatPresentationID, readerInspectorVisible or the
        // replaceable project closure: their intentional owner dismissal is the
        // transition this preparation spans, and remains checked by readiness.
        let nativeSource = NativeComponentSourceObservation(
            publications: [manager.nativeModePresentationPublication]
        ) {
            _ = nativeSession.mounted; _ = nativeSession.foreground
            _ = manager.currentMode; _ = manager.activeTabId
            _ = manager.openTabs; _ = manager.selectedBook
            _ = reader?.currentBook; _ = reader?.currentLocator
            _ = reader?.currentDestination; _ = reader?.backendSection
            _ = reader?.backendRenderModel; _ = reader?.contentText
            _ = reader?.state; _ = reader?.selectedTextVersion
            _ = reader?.readerState.selectedRange
            _ = reader?.contentLoadCoordinator.currentRequestToken()
        }
        var observations = [nativeSource]
        var transferred = false
        defer {
            if !transferred { for observation in observations { observation.invalidate() } }
        }
        try nativeSource.validate()
        // The backend port is a callback. Arm native lifetime/source first, so
        // reentrant foreground or reader ABA inside that callback is terminal.
        // The original backend uses Combine, so Observation alone is not a
        // backend subscription. Keep its original generation/resource snapshot
        // comparison authoritative; do not advertise a nonexistent publisher.
        let initialBackend = try backend.currentBackendSnapshot()
        try nativeSource.validate()

        // Retain identities weakly; a preparation cannot keep a native owner,
        // manager or binding alive after its original scene has been replaced.
        let readCurrent: @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation = {
            [weak self, weak manager, weak nativeSession, weak publicBinding] allowed in
            guard let self, let manager, let nativeSession, let publicBinding else {
                throw HanlinHostError.staleContext
            }
            @MainActor func originalRegistration() throws -> Registration {
                let matches = self.scenes.filter { $0.value.managerID == managerID }
                guard matches.count == 1, let current = self.scenes[sceneID],
                      current.managerID == managerID, current.manager === manager,
                      current.session === nativeSession, current.lease == lease,
                      current.hanlinSceneID == hanlinSceneID,
                      current.publicBinding === publicBinding,
                      current.hanlin?.session == allowed else { throw HanlinHostError.staleContext }
                return current
            }
            try Task.checkCancellation()
            let current = try originalRegistration()
            let result = try self.hanlinSource(sceneID: sceneID, entry: current,
                                              allowingHanlinSession: allowed?.id)
            _ = try originalRegistration()
            try Task.checkCancellation()
            return result
        }

        // The original workspace getter can reenter. The native latch is
        // already armed; recheck identities and latches after it returns.
        let initialObserved = try readCurrent(allowed)
        for observation in observations { try observation.validate() }
        guard let originalProjection = nativeSession.workspaceProjectionSource,
              originalProjection.isAuthoritative,
              let workspace = try originalProjection.read(), publicBinding.ownsSource(workspace),
              let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.owner == managerID,
              mapping.scene == sceneID.rawValue else { throw HanlinHostError.staleContext }
        for observation in observations { try observation.validate() }
        let originalMapping = mapping.source
        let mappingLatch = NativeComponentSourceObservation { _ = originalMapping.event }
        observations.append(mappingLatch)
        for observation in observations { try observation.validate() }

        // Capture the FULL original observation only after both one-way latches
        // are armed. Re-read once through validate() to fence all native getters.
        let observed = try readCurrent(allowed)
        for observation in observations { try observation.validate() }
        guard observed == initialObserved, observed.backend == initialBackend,
              observed.source == ObjectIdentifier(originalMapping),
              observed.epoch == mapping.epoch,
              originalMapping.event.phase == .available,
              originalMapping.event.epoch == observed.epoch else { throw HanlinHostError.staleContext }
        let prepared = HanlinSourcePreparation(
            identity: .init(composition: ObjectIdentifier(self), sceneID: sceneID,
                manager: managerID, nativeSession: ObjectIdentifier(nativeSession), lease: lease,
                hanlinSceneID: hanlinSceneID, publicBinding: ObjectIdentifier(publicBinding), source: observed),
            observations: observations, readCurrent: readCurrent)
        try prepared.validate(allowing: allowed)
        transferred = true
        return prepared
    }


        private func hanlinSource(sceneID: UIStableID, entry: Registration, allowingHanlinSession: UUID? = nil) throws -> HanlinSourceObservation {
        guard entry.session.mounted, entry.session.foreground,
              entry.session.isStudyChatContextReady(allowing: allowingHanlinSession), let publicBinding = entry.publicBinding,
              let source = entry.session.workspaceProjectionSource, source.isAuthoritative,
              let workspace = try source.read(), publicBinding.ownsSource(workspace),
              let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.scene == sceneID.rawValue,
              mapping.owner == entry.managerID, mapping.source.event.phase == .available,
              mapping.source.event.epoch == mapping.epoch else { throw HanlinHostError.staleContext }
        let snapshot = try backend.currentBackendSnapshot()
        guard mapping.projection.targets.values.allSatisfy({
            ActionAppIdentityBridge.actionBackend($0.backend) == snapshot.backend
        }) else { throw HanlinHostError.staleContext }
        let content = try entry.session.surface(.reader)?.content.map {
            ActionReaderDestination(sectionLocator: $0.sectionLocator, focusLocator: $0.focusLocator,
                presentationMode: .sameTab)
        }
        return .init(backend: snapshot, source: ObjectIdentifier(mapping.source),
            epoch: mapping.epoch, projection: mapping.projection, readerContent: content,
            currentWorkReadSource: try entry.session.hanlinCurrentWorkReadSource(),
            selectedRange: try entry.session.hanlinSelectionRange(), locale: Locale.current.identifier)
    }


    init(backend: FixtureBackend) { self.backend = backend }
    func fixtureRegister(manager: iOSNavigationManager, native: MaktabahNativeSceneSession,
                         binding: MaktabahNativePublicBindingAdapter, scene: UIStableID) {
        scenes[scene] = Registration(managerID: ObjectIdentifier(manager), manager: manager,
            session: native, driver: MaktabahNativePublicInvocationDriver(), lease: .init(),
            windowNumber: 1, publicBinding: binding)
    }
    func fixtureChat(_ value: HanlinHostSession?, scene: UIStableID) {
        scenes[scene]?.hanlin = value.map { HanlinRegistration(session: $0) }
    }
    func fixtureHasChat(_ scene: UIStableID) -> Bool { scenes[scene]?.hanlin != nil }
    func fixtureReplaceBinding(_ binding: MaktabahNativePublicBindingAdapter, scene: UIStableID) {
        scenes[scene]?.publicBinding = binding
    }
}
@MainActor final class Fixture {
    let scene = UIStableID(rawValue: "fixture.scene")
    let manager = iOSNavigationManager()
    let mapping = FixtureMapping()
    let backend = FixtureBackend()
    let workspace: FixtureWorkspace
    let projection: FixtureProjectionSource
    let binding: MaktabahNativePublicBindingAdapter
    let native: MaktabahNativeSceneSession
    let composition: MaktabahNativeRoutingComposition
    var reader: FixtureReader { manager.activeReaderViewModel! }
    init() {
        workspace = FixtureWorkspace(source: mapping, owner: ObjectIdentifier(manager), scene: scene.rawValue)
        projection = FixtureProjectionSource(workspace)
        binding = MaktabahNativePublicBindingAdapter(workspace)
        native = MaktabahNativeSceneSession(manager.activeReaderViewModel!, projection)
        composition = MaktabahNativeRoutingComposition(backend: backend)
        composition.fixtureRegister(manager: manager, native: native, binding: binding, scene: scene)
    }
    func prepare(_ allowing: HanlinHostSession? = nil) throws -> MaktabahNativeRoutingComposition.HanlinSourcePreparation {
        try composition.prepareHanlinSource(manager: manager, allowing: allowing)
    }
    func registerChat(_ value: HanlinHostSession?) {
        composition.fixtureChat(value, scene: scene)
        native.studyChatPresentationID = value?.id
    }
}

struct ControlFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
@MainActor func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    guard value() else { throw ControlFailure(message) }
}
@MainActor func rejects(_ message: String, _ body: () throws -> Void) throws {
    do { try body() } catch { return }
    throw ControlFailure("unexpected acceptance: " + message)
}
@MainActor func check(_ name: String, failures: inout [String], _ body: () throws -> Void) {
    do { try body(); print("PASS " + name) }
    catch { failures.append(name); print("FAIL " + name + " " + String(describing: error)) }
}
@main struct PreparationControls {
    @MainActor static func main() async {
        var failures: [String] = []
        check("source_only_positive_and_whole_observation", failures: &failures) {
            let f = Fixture(); let p = try f.prepare(); try p.validate()
            try require(!f.composition.fixtureHasChat(f.scene), "preparation issued a Session")
            try require(f.backend.readCount >= 4, "original projector not re-read")
        }
        check("whole_original_session_and_default_nil", failures: &failures) {
            let f = Fixture(); let s = HanlinHostSession(id: UUID())
            f.registerChat(s)
            try rejects("nil when a Session is registered") { _ = try f.prepare() }
            var foreign = s; foreign.namespace = "foreign"
            try rejects("same ID with foreign whole value") { _ = try f.prepare(foreign) }
            let p = try f.prepare(s); try p.validate(allowing: s)
            try rejects("wrong allowed Session") { try p.validate(allowing: foreign) }
            try rejects("failed validation cannot recover") { try p.validate(allowing: s) }
        }
        check("legitimate_original_issue_then_own_dismissal", failures: &failures) {
            let f = Fixture(); let p = try f.prepare(); let s = HanlinHostSession(id: UUID())
            f.registerChat(s); try p.validate(allowing: s)
            f.reader.readerInspectorVisible = false
            f.registerChat(nil)
            try p.validate()
            f.reader.readerInspectorVisible = true
            try p.validate()
        }
        check("foreground_aba_is_terminal", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            f.native.foreground = false; f.native.foreground = true
            try rejects("foreground ABA") { try p.validate() }
        }
        check("same_mode_publication_retires", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            let same = f.manager.currentMode; f.manager.currentMode = same
            try rejects("same-value original publication") { try p.validate() }
        }
        check("reader_selection_aba_is_terminal", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            f.reader.readerState.selectedRange = .init(location: 1, length: 2)
            f.reader.readerState.selectedRange = nil
            try rejects("selection ABA") { try p.validate() }
        }
        check("reader_version_and_content_aba_are_terminal", failures: &failures) {
            for version in [true, false] {
                let f = Fixture(); let p = try f.prepare()
                if version {
                    f.reader.selectedTextVersion = "other"; f.reader.selectedTextVersion = "default"
                } else {
                    f.reader.contentText = "other"; f.reader.contentText = "original text"
                }
                try rejects("reader source ABA") { try p.validate() }
            }
        }
        check("unpublished_request_token_uses_full_original_projection", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            f.reader.contentLoadCoordinator.token = UUID()
            try rejects("new original request token") { try p.validate() }
        }
        check("mapping_aba_is_terminal", failures: &failures) {
            let f = Fixture(); let p = try f.prepare(); let original = f.mapping.event
            f.mapping.event = .init(epoch: .init(revision: 2), phase: .unavailable)
            f.mapping.event = original
            try rejects("mapping ABA") { try p.validate() }
        }
        check("backend_generation_and_resource_change_reject", failures: &failures) {
            for generation in [true, false] {
                let f = Fixture(); let p = try f.prepare()
                if generation { f.backend.value.generation += 1 } else { f.backend.value.resource = UUID() }
                try rejects("backend original snapshot changed") { try p.validate() }
            }
        }
        check("initial_backend_callback_cannot_hide_native_aba", failures: &failures) {
            let f = Fixture()
            f.backend.beforeSnapshot = { f.native.foreground = false; f.native.foreground = true }
            try rejects("callback ABA before projector") { _ = try f.prepare() }
        }
        check("workspace_callback_registration_replacement_rejects", failures: &failures) {
            let f = Fixture()
            f.projection.beforeRead = {
                f.composition.fixtureRegister(manager: f.manager, native: f.native, binding: f.binding, scene: f.scene)
            }
            try rejects("same scene/manager with new lease and registration") { _ = try f.prepare() }
        }
        check("projector_callback_retirement_rejects", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            f.binding.beforeOwns = { p.retire() }
            try rejects("explicit retirement during original projector") { try p.validate() }
        }
        check("validation_callback_reader_aba_rejects", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            f.projection.beforeRead = {
                f.reader.contentText = "changed"; f.reader.contentText = "original text"
            }
            try rejects("reader ABA during validation") { try p.validate() }
        }
        check("exact_native_and_public_binding_replacement_reject", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            let other = MaktabahNativePublicBindingAdapter(f.workspace)
            f.composition.fixtureReplaceBinding(other, scene: f.scene)
            try rejects("same workspace but different original binding") { try p.validate() }
            let g = Fixture(); let q = try g.prepare()
            let replacement = MaktabahNativeSceneSession(g.reader, g.projection)
            g.composition.fixtureRegister(manager: g.manager, native: replacement, binding: g.binding, scene: g.scene)
            try rejects("same scene with different native owner") { try q.validate() }
        }
        check("retired_anchor_comparison_never_revives_authority", failures: &failures) {
            let f = Fixture(); let old = try f.prepare(); old.retire()
            let fresh = try f.prepare()
            try require(old.hasSameOriginalSource(as: fresh), "same original immutable anchor not equal")
            try fresh.validate()
            try rejects("retired anchor") { try old.validate() }
            let other = Fixture(); let different = try other.prepare()
            try require(!old.hasSameOriginalSource(as: different), "different Composition/source compared equal")
        }
        check("weak_owner_lifetime_not_extended", failures: &failures) {
            var f: Fixture? = Fixture()
            weak var manager = f?.manager
            weak var native = f?.native
            weak var composition = f?.composition
            let p = try f!.prepare()
            f = nil
            try require(manager == nil && native == nil && composition == nil, "preparation retained original owner")
            try rejects("released native owners") { try p.validate() }
        }
        check("foreign_presentation_stays_unavailable", failures: &failures) {
            let f = Fixture(); let p = try f.prepare()
            f.native.foreignPresentation = true
            try rejects("foreign readiness") { try p.validate() }
            f.native.foreignPresentation = false
            try rejects("readiness failure is terminal") { try p.validate() }
        }
        do {
            let f = Fixture(); let p = try f.prepare()
            await Task.detached { p.retire() }.value
            try rejects("non-MainActor synchronous retirement") { try p.validate() }
            print("PASS nonisolated_retire_from_detached_task")
        } catch { failures.append("nonisolated_retire_from_detached_task"); print("FAIL detached " + String(describing: error)) }
        do {
            let f = Fixture(); let p = try f.prepare()
            let rejected = await Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                do { try p.validate(); return false } catch { return true }
            }.value
            try require(rejected, "cancelled validation accepted")
            try rejects("cancelled validation permanently retired") { try p.validate() }
            print("PASS cancellation_is_terminal")
        } catch { failures.append("cancellation_is_terminal"); print("FAIL cancellation " + String(describing: error)) }
        print("RESULT controls=20 passed=\(20-failures.count) failed=\(failures.count)")
        if !failures.isEmpty { exit(1) }
    }
}
