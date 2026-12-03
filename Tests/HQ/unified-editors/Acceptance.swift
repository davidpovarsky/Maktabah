import Foundation

private struct AcceptanceFailure: Error {
    let message: String
}

@MainActor
private final class Harness {
    var checks = 0
    var scenarios: [String] = []
    func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        checks += 1
        guard condition() else { throw AcceptanceFailure(message: message) }
    }
    func passed(_ name: String) { scenarios.append(name) }
}

@MainActor
private final class Gate {
    var entered = false
    private var continuation: CheckedContinuation<Void, Never>?
    private var enteredWaiters: [CheckedContinuation<Void, Never>] = []

    func pause() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            entered = true
            let waiters = enteredWaiters
            enteredWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
    }
    func waitForEntry() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiters.append($0) }
    }
    func resume() {
        let current = continuation
        continuation = nil
        current?.resume()
    }
}

@MainActor
private final class Session: AnnotationEditorDraftSession {
    let editor: AnnotationEditorKind
    let key: AnnotationEditorSessionKey
    var canTransferDraft = true
    var enabled = true
    var retired = false
    var currentCheckpoint = true
    var captures = 0
    var gate: Gate?
    var draft: AnnotationEditorDraft
    var importedDraft: AnnotationEditorDraft?

    init(editor: AnnotationEditorKind, key: AnnotationEditorSessionKey, payload: Data = Data("שלום • opaque:\u{0000}table".utf8)) throws {
        self.editor = editor
        self.key = key
        draft = try .init(key: key, sourceEditor: editor, checkpointID: UUID(),
                          format: "fixture.original-document", formatVersion: 3, bytes: payload)
    }
    func setEditingEnabled(_ enabled: Bool) { self.enabled = enabled }
    func checkpointDraft() async throws -> AnnotationEditorDraft {
        captures += 1
        let captured = draft
        if let gate { await gate.pause() }
        return captured
    }
    func isCheckpointCurrent(_ draft: AnnotationEditorDraft) -> Bool {
        currentCheckpoint && !retired && draft.checkpointID == self.draft.checkpointID
    }
    func validateRestoredDraft(_ draft: AnnotationEditorDraft) throws {
        guard importedDraft == draft else { throw AnnotationEditorSwitchError.invalidCheckpoint }
    }
    func retire() { retired = true; enabled = false }
}

@MainActor
private final class Factory: AnnotationEditorDraftFactory {
    let editor: AnnotationEditorKind
    let result: Session
    var gate: Gate?
    var shouldFail = false
    var received: AnnotationEditorDraft?
    var opens = 0
    var dropsImportedDraft = false
    init(editor: AnnotationEditorKind, result: Session) {
        self.editor = editor
        self.result = result
    }
    func open(restoring draft: AnnotationEditorDraft) async throws -> any AnnotationEditorDraftSession {
        opens += 1
        received = draft
        if let gate { await gate.pause() }
        if shouldFail { throw AnnotationEditorSwitchError.unavailable }
        if !dropsImportedDraft { result.importedDraft = draft }
        return result
    }
}

@main
private struct Acceptance {
    @MainActor
    static func main() async throws {
        let h = Harness()
        try preferences(h)
        try await successfulSwitch(h)
        try await failedSwitch(h)
        try await refusedLossyRestore(h)
        try await lateCancelledFactory(h)
        try await staleAndForeignTarget(h)
        try await unavailableDraft(h)
        try await cancelledCapture(h)
        let output: [String: Any] = ["status": "PASS", "checks": h.checks, "scenarios": h.scenarios]
        let data = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }

    @MainActor
    static func key(profile: UUID = UUID(), document: String = UUID().uuidString) throws -> AnnotationEditorSessionKey {
        try .init(profileID: profile, documentID: document, accountID: "synthetic-account", spaceID: "synthetic-space")
    }

    @MainActor
    static func preferences(_ h: Harness) throws {
        let suite = "otzaria-pro03-preferences-" + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { throw AcceptanceFailure(message: "isolated defaults unavailable") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = AnnotationEditorPreferences(defaults: defaults)
        let profile = UUID()
        let note = try AnnotationEditorPreferenceScope(profileID: profile, documentID: "saved-document-17")
        let other = try AnnotationEditorPreferenceScope(profileID: UUID(), documentID: "saved-document-17")
        try first.setDefault(.notebook)
        try first.setEditor(.pinkha, for: "text/markdown")
        try first.setEditor(.local, for: note)
        let reopened = AnnotationEditorPreferences(defaults: defaults)
        try h.expect(reopened.defaultEditor == .notebook, "default survives reopen")
        try h.expect(reopened.editor(for: "text/markdown") == .pinkha, "type overrides global")
        try h.expect(reopened.editor(for: "text/markdown", scope: note) == .local, "note overrides type")
        try h.expect(reopened.editor(for: "text/markdown", scope: other) == .pinkha, "same identifier in other profile is isolated")
        try reopened.setEditor(nil, for: note)
        try h.expect(reopened.editor(for: "text/markdown", scope: note) == .pinkha, "removing note override restores type")
        try reopened.setEditor(nil, for: "text/markdown")
        try h.expect(reopened.editor(for: "text/markdown", scope: note) == .notebook, "removing type restores default")
        let future = Data(#"{"version":99,"defaultEditor":"future","documentTypes":{},"documents":[]}"#.utf8)
        defaults.set(future, forKey: AnnotationEditorPreferences.storageKey)
        let newer = AnnotationEditorPreferences(defaults: defaults)
        do {
            try newer.setDefault(.local)
            throw AcceptanceFailure(message: "unknown preference schema overwritten")
        } catch AnnotationEditorPreferenceError.unsupportedPreferences {}
        try h.expect(defaults.data(forKey: AnnotationEditorPreferences.storageKey) == future, "future bytes preserved")
        try h.expect(!newer.storageIsSupported, "future schema is explicit")
        h.passed("durable preference precedence and profile isolation")
    }

    @MainActor
    static func successfulSwitch(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .local, key: identity)
        let target = try Session(editor: .notebook, key: identity)
        let factory = Factory(editor: .notebook, result: target)
        let switcher = AnnotationEditorDraftSwitch(current: source)
        try await switcher.switchEditor(using: factory)
        try h.expect(switcher.current === target, "target published")
        try h.expect(factory.received == source.draft, "unknown original bytes transferred unchanged")
        try h.expect(switcher.retainedDraft == source.draft, "outgoing draft retained")
        try h.expect(source.retired && target.enabled, "source retired only after target accepted")
        try h.expect(!switcher.isSwitching, "successful switch settles")
        h.passed("successful byte-exact handoff")
    }

    @MainActor
    static func failedSwitch(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .pinkha, key: identity)
        let target = try Session(editor: .notebook, key: identity)
        let factory = Factory(editor: .notebook, result: target)
        factory.shouldFail = true
        let switcher = AnnotationEditorDraftSwitch(current: source)
        do {
            try await switcher.switchEditor(using: factory)
            throw AcceptanceFailure(message: "failed target accepted")
        } catch AnnotationEditorSwitchError.unavailable {}
        try h.expect(switcher.current === source && !source.retired && source.enabled, "failure keeps original live")
        try h.expect(switcher.retainedDraft == source.draft, "failure keeps complete draft")
        h.passed("target failure retains outgoing edit")
    }

    @MainActor
    static func refusedLossyRestore(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .pinkha, key: identity)
        let target = try Session(editor: .notebook, key: identity)
        let factory = Factory(editor: .notebook, result: target)
        factory.dropsImportedDraft = true
        let switcher = AnnotationEditorDraftSwitch(current: source)
        do {
            try await switcher.switchEditor(using: factory)
            throw AcceptanceFailure(message: "lossy restored draft accepted")
        } catch AnnotationEditorSwitchError.invalidCheckpoint {}
        try h.expect(target.retired && !source.retired && source.enabled, "lossy target refused before original retirement")
        try h.expect(switcher.retainedDraft?.bytes == source.draft.bytes, "unknown data remains retained")
        h.passed("lossy restoration refusal")
    }

    @MainActor
    static func lateCancelledFactory(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .local, key: identity)
        let late = try Session(editor: .notebook, key: identity)
        let accepted = try Session(editor: .pinkha, key: identity)
        let gate = Gate()
        let lateFactory = Factory(editor: .notebook, result: late)
        lateFactory.gate = gate
        let switcher = AnnotationEditorDraftSwitch(current: source)
        let first = Task { try await switcher.switchEditor(using: lateFactory) }
        await gate.waitForEntry()
        switcher.cancelSwitch()
        try await switcher.switchEditor(using: Factory(editor: .pinkha, result: accepted))
        gate.resume()
        do {
            try await first.value
            throw AcceptanceFailure(message: "late cancelled target accepted")
        } catch AnnotationEditorSwitchError.cancelled {}
        try h.expect(switcher.current === accepted, "late result cannot replace newer selection")
        try h.expect(late.retired && accepted.enabled, "only stale candidate retired")
        try h.expect(!switcher.isSwitching, "late completion cannot relock editor")
        h.passed("cancelled late target and replacement switch")
    }

    @MainActor
    static func staleAndForeignTarget(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .local, key: identity)
        let foreign = try Session(editor: .notebook, key: key(document: identity.documentID))
        let switcher = AnnotationEditorDraftSwitch(current: source)
        do {
            try await switcher.switchEditor(using: Factory(editor: .notebook, result: foreign))
            throw AcceptanceFailure(message: "other-profile editor accepted")
        } catch AnnotationEditorSwitchError.wrongIdentity {}
        try h.expect(foreign.retired && switcher.current === source, "foreign target refused and retired")
        let target = try Session(editor: .pinkha, key: identity)
        let factory = Factory(editor: .pinkha, result: target)
        let gate = Gate()
        factory.gate = gate
        let task = Task { try await switcher.switchEditor(using: factory) }
        await gate.waitForEntry()
        source.currentCheckpoint = false
        gate.resume()
        do {
            try await task.value
            throw AcceptanceFailure(message: "changed draft checkpoint accepted")
        } catch AnnotationEditorSwitchError.staleCheckpoint {}
        try h.expect(target.retired && source.enabled && !source.retired, "changed source survives refused handoff")
        h.passed("identity isolation and changed-source refusal")
    }

    @MainActor
    static func unavailableDraft(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .pinkha, key: identity)
        source.canTransferDraft = false
        let factory = Factory(editor: .notebook, result: try Session(editor: .notebook, key: identity))
        let switcher = AnnotationEditorDraftSwitch(current: source)
        do {
            try await switcher.switchEditor(using: factory)
            throw AcceptanceFailure(message: "terminal-only provider admitted")
        } catch AnnotationEditorSwitchError.unavailable {}
        try h.expect(source.captures == 0 && factory.opens == 0 && !source.retired, "no destructive export fallback")
        h.passed("terminal-only provider refusal")
    }

    @MainActor
    static func cancelledCapture(_ h: Harness) async throws {
        let identity = try key()
        let source = try Session(editor: .local, key: identity)
        let target = try Session(editor: .notebook, key: identity)
        let gate = Gate()
        source.gate = gate
        let switcher = AnnotationEditorDraftSwitch(current: source)
        let task = Task { try await switcher.switchEditor(using: Factory(editor: .notebook, result: target)) }
        await gate.waitForEntry()
        task.cancel()
        gate.resume()
        do {
            try await task.value
            throw AcceptanceFailure(message: "cancelled capture published")
        } catch is CancellationError {}
        try h.expect(switcher.retainedDraft == source.draft, "capture bytes survive task cancellation")
        try h.expect(switcher.current === source && source.enabled && !source.retired, "cancelled source remains live")
        h.passed("task cancellation during checkpoint")
    }
}
