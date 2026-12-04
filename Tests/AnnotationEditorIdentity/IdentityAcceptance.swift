import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(ucrt)
import ucrt
#endif

// This focused executable compiles the three original production files directly.
// Session/factory objects model only the external SDK boundary; the actual host
// identity, preference persistence and async switch implementation are exercised.
@MainActor
private final class Session: AnnotationEditorDraftSession {
    let editor: AnnotationEditorKind
    let key: AnnotationEditorSessionKey
    var canTransferDraft = true
    var enabled = true
    var retirementCount = 0
    var validationCount = 0
    var checkpointKey: AnnotationEditorSessionKey?

    init(editor: AnnotationEditorKind, key: AnnotationEditorSessionKey) {
        self.editor = editor
        self.key = key
    }
    func setEditingEnabled(_ enabled: Bool) { self.enabled = enabled }
    func checkpointDraft() async throws -> AnnotationEditorDraft {
        try .init(key: checkpointKey ?? key, sourceEditor: editor, checkpointID: UUID(),
                  format: "original-test-export", formatVersion: 1,
                  bytes: Data([0, 255, 65, 0, 66]))
    }
    func isCheckpointCurrent(_ draft: AnnotationEditorDraft) -> Bool { true }
    func validateRestoredDraft(_ draft: AnnotationEditorDraft) throws { validationCount += 1 }
    func retire() { retirementCount += 1; enabled = false }
}

@MainActor
private struct Factory: AnnotationEditorDraftFactory {
    let session: Session
    var editor: AnnotationEditorKind { session.editor }
    func open(restoring draft: AnnotationEditorDraft) async throws -> any AnnotationEditorDraftSession {
        session
    }
}

@main
private enum IdentityAcceptance {
    @MainActor
    static func main() async throws {
        var passed = 0
        var failed = 0
        func check(_ name: String, _ condition: Bool) {
            if condition { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        }

        let composed = "opaque-\u{00E9}"
        let decomposed = "opaque-e\u{0301}"
        let profile = UUID()
        func key(document: String = "document", account: String = "account", space: String = "space",
                 profileID: UUID? = nil) throws -> AnnotationEditorSessionKey {
            try .init(profileID: profileID ?? profile, documentID: document,
                      accountID: account, spaceID: space)
        }

        check("fixture has distinct UTF8 with Swift Unicode equivalence",
              composed == decomposed && !composed.utf8.elementsEqual(decomposed.utf8))

        let baseline = try key(document: composed, account: composed, space: composed)
        let same = try key(document: String(decoding: Array(composed.utf8), as: UTF8.self),
                           account: composed, space: composed)
        check("same exact identity preserves equality and hash lookup",
              baseline == same && Set([baseline, same]).count == 1
              && [baseline: "kept"][same] == "kept")

        let otherDocument = try key(document: decomposed, account: composed, space: composed)
        let otherAccount = try key(document: composed, account: decomposed, space: composed)
        let otherSpace = try key(document: composed, account: composed, space: decomposed)
        check("document account and space remain independent opaque identities",
              baseline != otherDocument && baseline != otherAccount && baseline != otherSpace
              && Set([baseline, otherDocument, otherAccount, otherSpace]).count == 4)
        let otherProfile = try key(document: composed, account: composed, space: composed, profileID: UUID())
        check("profile remains part of identity", baseline != otherProfile)

        let scopeA = try AnnotationEditorPreferenceScope(profileID: profile, documentID: composed)
        let scopeB = try AnnotationEditorPreferenceScope(profileID: profile, documentID: decomposed)
        let decoded = try JSONDecoder().decode(AnnotationEditorPreferenceScope.self,
                                               from: JSONEncoder().encode(scopeB))
        check("preference Codable retains raw IDs and byte-exact hash semantics",
              scopeA != scopeB && decoded == scopeB
              && decoded.documentID.utf8.elementsEqual(decomposed.utf8)
              && Set([scopeA, scopeB, decoded]).count == 2
              && [scopeB: "retained"][decoded] == "retained")
        let otherProfileScope = try AnnotationEditorPreferenceScope(profileID: UUID(), documentID: composed)
        check("preference scope retains independent profile identity", scopeA != otherProfileScope)

        let suite = "otzaria.annotation-identity-test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AnnotationEditorPreferences(defaults: defaults)
        try preferences.setDefault(.local)
        try preferences.setEditor(.notebook, for: scopeA)
        check("profile isolation applies through preference lookup",
              preferences.documentOverride(for: otherProfileScope) == nil)
        check("a distinct opaque note does not inherit an override",
              preferences.documentOverride(for: scopeA) == .notebook
              && preferences.documentOverride(for: scopeB) == nil)
        try preferences.setEditor(.pinkha, for: scopeB)
        check("setting a second opaque note preserves first note",
              preferences.documentOverride(for: scopeA) == .notebook
              && preferences.documentOverride(for: scopeB) == .pinkha)
        let reopened = AnnotationEditorPreferences(defaults: defaults)
        check("stored overrides preserve both raw IDs after reload",
              reopened.documentOverride(for: scopeA) == .notebook
              && reopened.documentOverride(for: scopeB) == .pinkha)
        try reopened.setEditor(nil, for: scopeB)
        check("removing one override does not remove Unicode-equivalent peer",
              reopened.documentOverride(for: scopeA) == .notebook
              && reopened.documentOverride(for: scopeB) == nil)
        try reopened.setEditor(.pinkha, for: "text/markdown")
        check("nil and present preference scopes keep existing fallback behavior",
              reopened.editor(for: "text/markdown", scope: nil) == .pinkha
              && reopened.editor(for: "text/markdown", scope: scopeA) == .notebook
              && reopened.editor(for: "text/plain", scope: nil) == .local)
        try reopened.setEditor(nil, for: "text/markdown")
        check("clearing a type override leaves the document and default preferences intact",
              reopened.editor(for: "text/markdown", scope: nil) == .local
              && reopened.editor(for: "text/markdown", scope: scopeA) == .notebook)

        for (name, foreign) in [("document", otherDocument), ("account", otherAccount), ("space", otherSpace), ("profile", otherProfile)] {
            let source = Session(editor: .local, key: baseline)
            let candidate = Session(editor: .notebook, key: foreign)
            let host = AnnotationEditorDraftSwitch(current: source)
            var rejected = false
            do { try await host.switchEditor(using: Factory(session: candidate)) }
            catch AnnotationEditorSwitchError.wrongIdentity { rejected = true }
            catch { print("UNEXPECTED \(name): \(error)") }
            check("draft transfer rejects byte-distinct " + name + " and preserves source",
                  rejected && host.current === source && source.retirementCount == 0
                  && source.enabled && candidate.retirementCount == 1
                  && candidate.validationCount == 0
                  && host.retainedDraft?.bytes == Data([0, 255, 65, 0, 66]))
        }

        for (name, foreign) in [("document", otherDocument), ("account", otherAccount), ("space", otherSpace)] {
            let source = Session(editor: .local, key: baseline)
            source.checkpointKey = foreign
            let candidate = Session(editor: .notebook, key: foreign)
            let host = AnnotationEditorDraftSwitch(current: source)
            var rejected = false
            do { try await host.switchEditor(using: Factory(session: candidate)) }
            catch AnnotationEditorSwitchError.wrongIdentity { rejected = true }
            catch { print("UNEXPECTED checkpoint \(name): \(error)") }
            check("source checkpoint rejects byte-distinct " + name + " before importing",
                  rejected && host.current === source && source.retirementCount == 0
                  && source.enabled && candidate.retirementCount == 0
                  && candidate.validationCount == 0 && host.retainedDraft == nil)
        }

        let source = Session(editor: .local, key: baseline)
        let target = Session(editor: .notebook, key: same)
        let host = AnnotationEditorDraftSwitch(current: source)
        try await host.switchEditor(using: Factory(session: target))
        check("same exact draft identity completes original handoff",
              host.current === target && target.enabled && target.validationCount == 1
              && source.retirementCount == 1 && host.retainedDraft?.bytes == Data([0, 255, 65, 0, 66]))
        defaults.removePersistentDomain(forName: suite)
        print("RESULT passed=\(passed) failed=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
