import Foundation
import Observation
import SwiftUI
@preconcurrency import Combine
import NotebookKit

// Canonical SQLite/CloudKit transactions, native UIKit windows and Anytype
// runtime objects are explicit ports. No fixture writes real user data.
enum FixtureError: Error { case refused, notCurrent, unexpectedCanonicalWrite, failedRead, noPendingRead }
struct Annotation: Sendable, Equatable {
    enum Kind: Sendable, Equatable { case underline, highlight }
    var id: Int64? = 17
    var ckRecordId: String? = UUID().uuidString
    var note: String? = "מקור שמור"
    var colorHex = "#000000"
    var type: Kind = .underline
    var tags = ["מקור"]
    var bkId: Int64 = 107
    var contentId: Int64 = 2448
    var backendLocator: String? = "otzaria:107:2448"
    var context = "הקשר מקורי"
    var resolvedBookTitle = "הערה"
}
struct AnnotationExchangeSourceWitness: Sendable, Equatable {
    var exists = true
    var annotationUUID: UUID
    var metadata = Data("original-source-metadata".utf8)
    var digest = String(repeating: "a", count: 64)
    var canonicalBytes = Data([0xff, 0x00, 0x71, 0x8a])
}
struct AnnotationExchangeVersion: Sendable, Equatable {
    var mutationID = UUID()
    var sourceDigest = String(repeating: "a", count: 64)
    var payloadDigest = String(repeating: "b", count: 64)
    var destinationsJSON = "[]"
}
struct TorahAnnotationEnvelope: Sendable {
    enum DeletionState: Sendable { case active, deleted }
    struct RichBody: Sendable {
        let format: String
        let formatVersion: Int64
        let bytes: Data
    }
    var annotationUUID: UUID
    var deletionState = DeletionState.active
    var source = Data("original-source-metadata".utf8)
    var richBody: RichBody?
}
enum TorahAnnotationEnvelopeDocument: Sendable {
    case supported(TorahAnnotationEnvelope, Data)
    case unsupported(Data)
    var originalBytes: Data {
        switch self { case .supported(_, let bytes), .unsupported(let bytes): bytes }
    }
}
// Controlled component input budget only. Production still injects the
// unchanged TorahAnnotationPayloadLimits.maximumBodyBytes from the real SDK.
enum TorahAnnotationPayloadLimits { static let maximumBodyBytes = 65_536 }
struct AnnotationLocalEditorBodyFormat: Hashable, Sendable {
    let identifier: String
    let version: Int64
    init(identifier: String, version: Int64) throws {
        guard !identifier.isEmpty, version > 0 else { throw FixtureError.refused }
        self.identifier = identifier; self.version = version
    }
}
struct AnnotationExchangeCommit: Sendable {
    let namespace: String
    let annotationUUID: UUID
    let revision: Int64
    let mutationID: UUID
    let payloadDigest: String
}
enum AnnotationExchangeError: Error { case staleSource, staleRevision }
enum AnnotationLocalEditorError: Error { case wrongOwner, retired }
enum AnnotationExchangeValidation { static func digest(_ value: String) -> Bool { value.count == 64 } }
enum AnnotationLocalEditorPersistence { static let namespace = "fixture.no-canonical-transaction" }

final class AnnotationLocalEditorLifetime: @unchecked Sendable {
    private let mutex = NSLock()
    private var current = true
    private var count = 0
    var isCurrent: Bool { mutex.lock(); defer { mutex.unlock() }; return current }
    var retireCount: Int { mutex.lock(); defer { mutex.unlock() }; return count }
    func retire() { mutex.lock(); defer { mutex.unlock() }; if current { count += 1 }; current = false }
    func bindNativeImportRetirement(_ source: AnytypeOriginalAnnotationImportSourceLifetime) throws {
        guard isCurrent, source.isCurrent else { throw FixtureError.notCurrent }
    }
    func bindLocalAnnotationRetirement(_ source: AnytypeOriginalEditorLocalAnnotationSourceLifetime) throws {
        guard isCurrent, source.isCurrent else { throw FixtureError.notCurrent }
    }
}

struct FixtureNativeBinding: Sendable {
    var annotationUUID = UUID()
    var hostProfileID = ""
    var expectedRevision: Int64 = 0
    var sourceWitnessSHA256 = ""
    var accountID = ""
    var spaceID = ""
}
struct FixtureNativeSource: Sendable {
    var annotationUUID = UUID()
    var preparedSessionID = UUID()
    var hostProfileID = ""
    var savedRevision: Int64 = 0
    var sourceDigest = ""
    var accountID = ""
    var spaceID = ""
}
final class AnytypeOriginalEditorSourceLifetime: @unchecked Sendable {
    let binding = FixtureNativeBinding()
    private let life = AnnotationLocalEditorLifetime()
    var isCurrent: Bool { life.isCurrent }
    func retire() { life.retire() }
}
final class AnytypeOriginalAnnotationImportSourceLifetime: @unchecked Sendable {
    let source = FixtureNativeSource()
    private let life = AnnotationLocalEditorLifetime()
    var isCurrent: Bool { life.isCurrent }
    func retire() { life.retire() }
}
final class AnytypeOriginalEditorLocalAnnotationSourceLifetime: @unchecked Sendable {
    let source = FixtureNativeSource()
    private let life = AnnotationLocalEditorLifetime()
    var isCurrent: Bool { life.isCurrent }
    func retire() { life.retire() }
}
enum AnnotationEvent {
    case added(Annotation), updated(Annotation), deleted(Int64, Annotation?)
    case batchUpdated([Annotation]), treeInvalidated, localEditorCommitted(UUID)
}
struct AnnotationLocalEditorLinkedState {
    struct Delivery {
        enum State { case dispatchMayHaveOccurred, needsReview, pending, completed }
        var state = State.completed
        var notBefore: Int64 = 0
    }
    var links: [Int] = []
    var unresolvedReconciliationLinks: [Int] = []
    var deliveries: [Delivery] = []
}
@MainActor final class FixtureReadGate {
    private var pending: CheckedContinuation<Void, Error>?
    private(set) var waiting = false
    func wait() async throws {
        waiting = true
        try await withCheckedThrowingContinuation { pending = $0 }
        waiting = false
    }
    func release(_ error: Error? = nil) {
        let continuation = pending; pending = nil
        if let error { continuation?.resume(throwing: error) }
        else { continuation?.resume() }
    }
}
@MainActor final class FixtureReadPlan {
    var snapshot: AnnotationLocalEditorSnapshot
    var generation: UInt64 = 0
    var readCount = 0
    var saveCount = 0
    var prepareCount = 0
    var failNextRead = false
    var readHook: ((AnnotationLocalEditorSession) async throws -> Void)?
    init(snapshot: AnnotationLocalEditorSnapshot) { self.snapshot = snapshot }
}
@MainActor final class AnnotationLocalEditorSession {
    let id = UUID()
    let annotationUUID: UUID
    let databaseURL: URL
    private let plan: FixtureReadPlan
    private let generation: UInt64
    nonisolated let lifetime = AnnotationLocalEditorLifetime()
    var isCurrent: Bool { lifetime.isCurrent && generation == plan.generation }
    init(plan: FixtureReadPlan) {
        self.plan = plan; generation = plan.generation
        annotationUUID = plan.snapshot.annotationUUID
        databaseURL = plan.snapshot.databaseURL
    }
    func read() async throws -> AnnotationLocalEditorSnapshot {
        guard isCurrent else { throw AnnotationLocalEditorError.retired }
        plan.readCount += 1
        if plan.failNextRead { plan.failNextRead = false; throw FixtureError.failedRead }
        if let readHook = plan.readHook { try await readHook(self) }
        guard isCurrent else { throw AnnotationLocalEditorError.retired }
        return fixtureSnapshot(plan.snapshot, sessionID: id)
    }
    func linkedState(snapshot: AnnotationLocalEditorSnapshot) async throws -> AnnotationLocalEditorLinkedState {
        guard isCurrent else { throw AnnotationLocalEditorError.retired }
        return .init()
    }
    func prepareSave(snapshot: AnnotationLocalEditorSnapshot, mutationID: UUID,
                     body: TorahAnnotationEnvelope.RichBody, textPreview: String,
                     editorRevision: String?) throws -> AnnotationLocalEditorIntent {
        plan.prepareCount += 1
        throw FixtureError.unexpectedCanonicalWrite
    }
    func save(_ intent: AnnotationLocalEditorIntent) async throws -> AnnotationLocalEditorOutcome {
        plan.saveCount += 1
        throw FixtureError.unexpectedCanonicalWrite
    }
    func bindLocalAnnotationRetirement(_ source: AnytypeOriginalEditorLocalAnnotationSourceLifetime,
                                      snapshot: AnnotationLocalEditorSnapshot) throws {
        guard isCurrent, snapshot.sessionID == id else { throw FixtureError.notCurrent }
    }
    nonisolated func retire() { lifetime.retire() }
}
@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    let events = PassthroughSubject<AnnotationEvent, Never>()
    var plan: FixtureReadPlan?
    private(set) var sessions: [AnnotationLocalEditorSession] = []
    func reset(_ plan: FixtureReadPlan) {
        sessions.forEach { $0.retire() }
        self.plan = plan; sessions = []
    }
    func resolveAnnotationExchangeIdentity(annotation: Annotation) throws -> UUID? {
        annotation.ckRecordId.flatMap(UUID.init(uuidString:))
    }
    func makeLocalAnnotationEditor(annotation: Annotation,
                                   supportedFormats: Set<AnnotationLocalEditorBodyFormat>) throws -> AnnotationLocalEditorSession {
        guard let plan, annotation.id == plan.snapshot.annotation.id else { throw FixtureError.notCurrent }
        let session = AnnotationLocalEditorSession(plan: plan)
        sessions.append(session)
        return session
    }
}
@MainActor final class StudyWorkspaceNavigationAdapter {
    var source = StudyWorkspaceMappingSource(available: true)
    var scene = "reader-מקור"
    var projection: StudyWorkspaceMappingProjection
    init() {
        let profile = UUID(), group = UUID(), tab = UUID()
        projection = .init(profileID: profile, groupID: group, profileIDs: [profile], groupIDs: [group],
            activeTabID: tab, targets: [tab: .init(backend: .otzaria, bookID: 107,
                workKey: "otzaria:107", readerOwner: nil)])
    }
    func mappingOwnershipObservation() -> StudyWorkspaceMappingObservation? {
        guard source.event.phase == .available, let epoch = source.event.epoch else { return nil }
        return .init(source: source, owner: ObjectIdentifier(self), scene: scene, epoch: epoch,
                     coverage: .liveNativeSetters, projection: projection)
    }
    func invalidate(_ kind: String) {
        let prior = projection
        source.beginChange([.selection])
        if kind == "profile" || kind == "aba" {
            let profile = UUID()
            projection = .init(profileID: profile, groupID: prior.groupID, profileIDs: [profile],
                groupIDs: prior.groupIDs, activeTabID: prior.activeTabID, targets: prior.targets)
        }
        if kind == "scene" { scene += "-replacement" }
        source.finishChange(available: true)
        if kind == "aba" {
            source.beginChange([.selection]); projection = prior; source.finishChange(available: true)
        }
        if kind == "retire" { source.retire() }
    }
}
func fixtureSnapshot(_ value: AnnotationLocalEditorSnapshot, sessionID: UUID? = nil,
                     annotation: Annotation? = nil, revision: Int64? = nil,
                     document: TorahAnnotationEnvelopeDocument? = nil,
                     version: AnnotationExchangeVersion? = nil) -> AnnotationLocalEditorSnapshot {
    .init(annotation: annotation ?? value.annotation, annotationUUID: value.annotationUUID,
          databaseURL: value.databaseURL, revision: revision ?? value.revision,
          document: document ?? value.document, source: value.source,
          version: version ?? value.version, sessionID: sessionID ?? value.sessionID)
}

@MainActor enum AnnotationOriginalEditorMount {
    static var supportedFormats: Set<AnnotationLocalEditorBodyFormat> {
        get throws { [try .init(identifier: "anytype", version: 1)] }
    }
    static func nativeBody(in snapshot: AnnotationLocalEditorSnapshot) throws -> Data? {
        switch snapshot.document {
        case .none: nil
        case .some(.supported(let body, _)): body.richBody?.bytes
        case .some(.unsupported(_)): throw FixtureError.refused
        }
    }
}
@MainActor struct NotebookAnnotationEditorView: View {
    let model: NotebookAnnotationEditorPresentation
    var retainsModelWhenHidden: Bool
    var body: some View { EmptyView() }
}
#if os(macOS)
@MainActor final class UIWindow {
    var endEditingCount = 0
    var onEndEditing: (() -> Void)?
    @discardableResult func endEditing(_ force: Bool) -> Bool {
        endEditingCount += 1; onEndEditing?(); return true
    }
}
@MainActor final class UITextView {
    var text: String?
    var selectedRange = NSRange(location: 0, length: 0)
    var isEditable = true
    var isUserInteractionEnabled = true
    weak var window: UIWindow?
    init(text: String) { self.text = text }
}
struct UIColor {
    static let label = UIColor()
    func hexString() -> String { "#000000" }
}
#endif

// Reference-backed nonmutating state preserves the original View's value-self
// capture semantics in this component context; it is not SwiftUI lifecycle proof.
@propertyWrapper struct FixtureState<Value> {
    private final class Box {
        var value: Value
        init(_ value: Value) { self.value = value }
    }
    private let box: Box
    init(wrappedValue: Value) { box = Box(wrappedValue) }
    var wrappedValue: Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }
}
