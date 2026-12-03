import Foundation
#if os(Linux)
extension String {
    init(localized value: String, table: String) { self = value }
}
#endif

// These explicit test doubles replace SQLite/SDK/SwiftUI only at the boundary.
// The production inspection method and disappearance closure are copied exactly
// by the driver, apart from changing the method's private visibility.
enum ProbeError: Error { case retired, read }
enum AnnotationOriginalEditorUIError: Error { case changed, unavailable }
enum AnnotationOriginalEditorAvailability: String, Sendable {
    case checking, plain, rich, unavailable
}
enum ProbeScenePhase { case active, inactive }
enum ProbeAnnotationType: Sendable { case note, underline }
struct Annotation: Sendable {
    var id: Int? = 42
    var ckRecordId: String? = "28153AE9-9620-4427-8377-2A223B39A175"
    var bkId = 10
    var contentId = 20
    var backendLocator: String? = "otzaria:10:20"
    var context = "מקור"
    var note: String? = "הערה"
    var colorHex = "#FEBC12"
    var type: ProbeAnnotationType = .note
    var tags = ["מקור"]
}
struct AnnotationLocalEditorBodyFormat: Hashable, Sendable {}
struct ProbeVersion: Sendable { let mutationID: UUID }
struct AnnotationLocalEditorSnapshot: Sendable {
    let annotation: Annotation
    let annotationUUID: UUID
    let version: ProbeVersion?
    let rich: Bool
    let marker: String
}
struct ProbeDelivery: Sendable {
    enum State: Sendable { case dispatchMayHaveOccurred, needsReview, pending, acknowledged }
    let state: State
    let notBefore: Int64
}
struct AnnotationLocalEditorLinkedState: Sendable {
    var links: [String] = []
    var unresolvedReconciliationLinks: [String] = []
    var deliveries: [ProbeDelivery] = []
}
@MainActor final class ProbeGate<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Error>?
    private var entered = false
    private var entryWaiter: CheckedContinuation<Void, Never>?
    func wait() async throws -> Value {
        entered = true
        entryWaiter?.resume()
        entryWaiter = nil
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func waitForEntry() async {
        if entered { return }
        await withCheckedContinuation { entryWaiter = $0 }
    }
    func succeed(_ value: Value) {
        precondition(continuation != nil)
        continuation?.resume(returning: value)
        continuation = nil
    }
    func fail() {
        precondition(continuation != nil)
        continuation?.resume(throwing: ProbeError.read)
        continuation = nil
    }
}
@MainActor final class AnnotationLocalEditorSession {
    let readGate = ProbeGate<AnnotationLocalEditorSnapshot>()
    let linkGate = ProbeGate<AnnotationLocalEditorLinkedState>()
    var retired = false
    func retire() { retired = true }
    func read() async throws -> AnnotationLocalEditorSnapshot {
        let value = try await readGate.wait()
        guard !retired else { throw ProbeError.retired }
        return value
    }
    func linkedState(snapshot: AnnotationLocalEditorSnapshot) async throws -> AnnotationLocalEditorLinkedState {
        let value = try await linkGate.wait()
        guard !retired else { throw ProbeError.retired }
        return value
    }
}
@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    var sessions: [AnnotationLocalEditorSession] = []
    func resolveAnnotationExchangeIdentity(annotation: Annotation) throws -> UUID? {
        annotation.ckRecordId.flatMap(UUID.init(uuidString:))
    }
    func makeLocalAnnotationEditor(annotation: Annotation,
        supportedFormats: Set<AnnotationLocalEditorBodyFormat>) throws -> AnnotationLocalEditorSession {
        precondition(!sessions.isEmpty)
        return sessions.removeFirst()
    }
}
enum AnnotationOriginalEditorMount {
    static var supportedFormats: Set<AnnotationLocalEditorBodyFormat> {
        get throws { [] }
    }
    static func nativeBody(in snapshot: AnnotationLocalEditorSnapshot) throws -> Bool? {
        snapshot.rich ? true : nil
    }
}
@MainActor final class InspectionUnderTest {
    let annotation = Annotation()
    var inspected: AnnotationLocalEditorSnapshot?
    var inspection: AnnotationLocalEditorSession?
    var inspectionGeneration: UInt64 = 0
    var entryMessage: String?
    var linkedState: AnnotationLocalEditorLinkedState?
    var availability: AnnotationOriginalEditorAvailability = .plain
    var scenePhase: ProbeScenePhase = .active
    var childPresented = false
    var automaticAttempt: UUID?
    var syncOpenCount = 0
    func openLinkedSync() {
        syncOpenCount += 1
        automaticAttempt = inspected?.version?.mutationID
        childPresented = true
    }
    // __PRODUCTION_METHOD__
    func disappear() {
        // __PRODUCTION_DISAPPEAR__
    }
}
struct ProbeCheck: Codable {
    let name: String
    let passed: Bool
    let availability: String
    let messagePresent: Bool
}
@main struct InspectionRaceChecks {
    @MainActor static func main() async {
        var checks: [ProbeCheck] = []
        func record(_ name: String, _ passed: Bool, _ entry: InspectionUnderTest) {
            checks.append(.init(name: name, passed: passed,
                availability: entry.availability.rawValue,
                messagePresent: entry.entryMessage != nil))
        }
        func snapshot(_ entry: InspectionUnderTest, _ marker: String) -> AnnotationLocalEditorSnapshot {
            .init(annotation: entry.annotation,
                  annotationUUID: UUID(uuidString: entry.annotation.ckRecordId!)!,
                  version: .init(mutationID: UUID()), rich: true, marker: marker)
        }
        func finish(_ session: AnnotationLocalEditorSession,
                    _ value: AnnotationLocalEditorSnapshot,
                    links: [String] = []) async {
            session.readGate.succeed(value)
            await session.linkGate.waitForEntry()
            session.linkGate.succeed(.init(links: links))
        }
        do {
            let entry = InspectionUnderTest()
            let old = AnnotationLocalEditorSession(), current = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [old, current]
            let first = Task { await entry.inspectSavedNote() }
            await old.readGate.waitForEntry()
            let second = Task { await entry.inspectSavedNote() }
            await current.readGate.waitForEntry()
            await finish(current, snapshot(entry, "successor"))
            await second.value
            old.readGate.succeed(snapshot(entry, "old"))
            await first.value
            record("late-retired-read-preserves-successor", entry.availability == .rich
                && entry.entryMessage == nil && entry.inspected?.marker == "successor", entry)
        }
        do {
            let entry = InspectionUnderTest()
            let old = AnnotationLocalEditorSession(), current = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [old, current]
            let first = Task { await entry.inspectSavedNote() }
            await old.readGate.waitForEntry()
            old.readGate.succeed(snapshot(entry, "old"))
            await old.linkGate.waitForEntry()
            let second = Task { await entry.inspectSavedNote() }
            await current.readGate.waitForEntry()
            await finish(current, snapshot(entry, "successor"))
            await second.value
            old.linkGate.succeed(.init())
            await first.value
            record("late-retired-link-read-preserves-successor", entry.availability == .rich
                && entry.entryMessage == nil && entry.inspected?.marker == "successor", entry)
        }
        do {
            let entry = InspectionUnderTest(), pending = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [pending]
            let task = Task { await entry.inspectSavedNote() }
            await pending.readGate.waitForEntry()
            entry.disappear()
            pending.readGate.succeed(snapshot(entry, "hidden"))
            await task.value
            record("hidden-inspection-does-not-publish-error", entry.availability == .checking
                && entry.entryMessage == nil && entry.inspected == nil, entry)
        }
        do {
            let entry = InspectionUnderTest(), pending = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [pending]
            let task = Task { await entry.inspectSavedNote() }
            await pending.readGate.waitForEntry()
            pending.readGate.fail()
            await task.value
            record("current-read-failure-remains-visible", entry.availability == .unavailable
                && entry.entryMessage != nil, entry)
        }
        do {
            let entry = InspectionUnderTest(), pending = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [pending]
            let task = Task { await entry.inspectSavedNote(automaticallyResume: true) }
            await pending.readGate.waitForEntry()
            await finish(pending, snapshot(entry, "linked"), links: ["original-owned-link"])
            await task.value
            record("current-linked-inspection-resumes-once", entry.availability == .rich
                && entry.entryMessage == nil && entry.inspected?.marker == "linked"
                && entry.syncOpenCount == 1, entry)
        }
        do {
            let entry = InspectionUnderTest()
            let old = AnnotationLocalEditorSession(), current = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [old, current]
            let first = Task { await entry.inspectSavedNote() }
            await old.readGate.waitForEntry()
            let second = Task { await entry.inspectSavedNote() }
            await current.readGate.waitForEntry()
            old.readGate.fail()
            await first.value
            let preserved = entry.availability == .checking && entry.entryMessage == nil
            await finish(current, snapshot(entry, "successor"))
            await second.value
            record("late-error-keeps-successor-loading", preserved
                && entry.availability == .rich && entry.entryMessage == nil, entry)
        }
        do {
            let entry = InspectionUnderTest(), pending = AnnotationLocalEditorSession()
            AnnotationStore.shared.sessions = [pending]
            let task = Task { await entry.inspectSavedNote() }
            await pending.readGate.waitForEntry()
            task.cancel()
            pending.readGate.succeed(snapshot(entry, "cancelled"))
            await task.value
            record("cancelled-current-read-remains-silent", entry.availability == .checking
                && entry.entryMessage == nil && entry.inspected == nil, entry)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try! encoder.encode(checks), as: UTF8.self))
        exit(checks.allSatisfy(\.passed) ? 0 : 1)
    }
}
