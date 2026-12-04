import Foundation
import Darwin

private struct Check: Codable {
    let name: String
    let passed: Bool
    let detail: String
}

private struct Report: Codable {
    let cases: [Check]
    let passed: Int
    let failed: Int
    let setupErrors: [String]
    let suiteNames: [String]
    let boundary: String
}

private enum FixtureError: Error {
    case missingSuite, unexpectedInitialValue, wrongFixtureType, unexpectedCaseCount(Int)
}

@MainActor
private final class Harness {
    var checks: [Check] = []
    var setupErrors: [String] = []
    var suiteNames: [String] = []

    func expect(_ condition: Bool, _ name: String, _ detail: String = "") {
        checks.append(Check(name: name, passed: condition, detail: detail))
    }

    // Real Foundation property-list bytes distinguish a stored Data object
    // from a String/number/array/dictionary/date with the same visible text.
    func snapshot(_ defaults: UserDefaults) throws -> Data {
        let wrapper: [String: Any]
        if let value = defaults.object(forKey: AnnotationEditorPreferences.storageKey) {
            wrapper = ["present": true, "value": value]
        } else {
            wrapper = ["present": false]
        }
        return try PropertyListSerialization.data(fromPropertyList: wrapper, format: .xml, options: 0)
    }

    func withSuite(_ label: String, seed: Any? = nil,
                   _ body: (UserDefaults) throws -> Void) throws {
        let name = "org.otzaria.completion.preference-types." + UUID().uuidString.lowercased()
        guard let defaults = UserDefaults(suiteName: name) else { throw FixtureError.missingSuite }
        suiteNames.append(name)
        guard defaults.persistentDomain(forName: name)?.isEmpty != false,
              defaults.object(forKey: AnnotationEditorPreferences.storageKey) == nil else {
            throw FixtureError.unexpectedInitialValue
        }
        defer { defaults.removePersistentDomain(forName: name) }
        if let seed {
            defaults.set(seed, forKey: AnnotationEditorPreferences.storageKey)
        }
        try body(defaults)
    }
}

@MainActor
private enum Controls {
    static let profile = UUID(uuidString: "00000000-0000-0000-0000-000000000071")!
    static let otherProfile = UUID(uuidString: "00000000-0000-0000-0000-000000000072")!

    static func scope(_ profileID: UUID? = nil) throws -> AnnotationEditorPreferenceScope {
        try AnnotationEditorPreferenceScope(profileID: profileID ?? profile, documentID: "original-document-71")
    }

    static func validData(defaultEditor: String = "notebook",
                          typeEditor: String = "pinkha",
                          includeDocument: Bool = true) throws -> Data {
        let documents: [[String: Any]] = includeDocument ? [
            ["scope": ["profileID": profile.uuidString, "documentID": "original-document-71"],
             "editor": "local"]
        ] : []
        let record: [String: Any] = [
            "version": 1, "defaultEditor": defaultEditor,
            "documentTypes": ["text/plain": typeEditor], "documents": documents
        ]
        return try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
    }

    static func persistedRecord(_ defaults: UserDefaults) throws -> [String: Any] {
        guard let data = defaults.data(forKey: AnnotationEditorPreferences.storageKey),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw FixtureError.unexpectedInitialValue
        }
        return object
    }

    static func unsupported(_ h: Harness, label: String, seed: Any,
                            expectedData: Bool) throws {
        try h.withSuite(label, seed: seed) { defaults in
            guard defaults.object(forKey: AnnotationEditorPreferences.storageKey) != nil,
                  (defaults.data(forKey: AnnotationEditorPreferences.storageKey) != nil) == expectedData else {
                throw FixtureError.wrongFixtureType
            }
            let before = try h.snapshot(defaults)
            // Establish that the independent Foundation snapshot itself is stable.
            guard try h.snapshot(defaults) == before else { throw FixtureError.unexpectedInitialValue }
            let preferences = AnnotationEditorPreferences(defaults: defaults)
            h.expect(!preferences.storageIsSupported, label + ": unsupported storage state")
            h.expect(try h.snapshot(defaults) == before, label + ": opening preserves stored value")
            h.expect(preferences.defaultEditor == .local &&
                     preferences.editor(for: "text/plain") == .local,
                     label + ": existing read fallback remains local")

            let documentScope = try scope()
            let actions: [(String, () throws -> Void)] = [
                ("default", { try preferences.setDefault(.notebook) }),
                ("type", { try preferences.setEditor(.pinkha, for: "text/plain") }),
                ("document", { try preferences.setEditor(.local, for: documentScope) })
            ]
            for (name, action) in actions {
                var thrown: Error?
                do { try action() } catch { thrown = error }
                h.expect((thrown as? AnnotationEditorPreferenceError) == .unsupportedPreferences,
                         label + ": " + name + " setter reports original refusal",
                         thrown.map { String(describing: $0) } ?? "no error")
                h.expect(try h.snapshot(defaults) == before,
                         label + ": " + name + " setter preserves original type and value")
            }
        }
    }

    static func absent(_ h: Harness) throws {
        try h.withSuite("absent") { defaults in
            let preferences = AnnotationEditorPreferences(defaults: defaults)
            let note = try scope()
            h.expect(preferences.storageIsSupported, "absent: new storage is supported")
            h.expect(defaults.object(forKey: AnnotationEditorPreferences.storageKey) == nil,
                     "absent: opening does not create a record")
            h.expect(preferences.defaultEditor == .local, "absent: original default")
            h.expect(preferences.typeOverride(for: "text/plain") == nil, "absent: no type override")
            h.expect(preferences.documentOverride(for: note) == nil, "absent: no note override")
            try preferences.setDefault(.notebook)
            h.expect(preferences.defaultEditor == .notebook, "absent: default setter updates model")
            h.expect(defaults.data(forKey: AnnotationEditorPreferences.storageKey) != nil,
                     "absent: default setter creates Data")
            let record = try persistedRecord(defaults)
            h.expect((record["version"] as? Int) == 1 &&
                     (record["defaultEditor"] as? String) == "notebook",
                     "absent: original version-one encoding")
            h.expect(AnnotationEditorPreferences(defaults: defaults).defaultEditor == .notebook,
                     "absent: default survives real defaults reopen")
            try preferences.setEditor(.pinkha, for: "text/plain")
            h.expect(preferences.editor(for: "text/plain") == .pinkha, "absent: type precedence")
            try preferences.setEditor(.local, for: note)
            h.expect(preferences.editor(for: "text/plain", scope: note) == .local,
                     "absent: note precedence")
            h.expect(preferences.editor(for: "text/plain", scope: try scope(otherProfile)) == .pinkha,
                     "absent: other profile retains type preference")
            try preferences.setEditor(nil, for: note)
            h.expect(preferences.editor(for: "text/plain", scope: note) == .pinkha,
                     "absent: removing note override retains type")
            try preferences.setEditor(nil, for: "text/plain")
            h.expect(preferences.editor(for: "text/plain", scope: note) == .notebook,
                     "absent: removing type override restores default")
            let reopened = AnnotationEditorPreferences(defaults: defaults)
            h.expect(reopened.defaultEditor == .notebook &&
                     reopened.typeOverride(for: "text/plain") == nil &&
                     reopened.documentOverride(for: note) == nil,
                     "absent: final original preferences reopen")
        }
    }

    static func valid(_ h: Harness) throws {
        try h.withSuite("valid Data", seed: validData()) { defaults in
            let before = try h.snapshot(defaults)
            let preferences = AnnotationEditorPreferences(defaults: defaults)
            let note = try scope()
            h.expect(preferences.storageIsSupported, "valid Data: supported")
            h.expect(try h.snapshot(defaults) == before, "valid Data: opening preserves exact bytes")
            h.expect(preferences.defaultEditor == .notebook, "valid Data: global preference")
            h.expect(preferences.typeOverride(for: "text/plain") == .pinkha, "valid Data: type preference")
            h.expect(preferences.documentOverride(for: note) == .local, "valid Data: note preference")
            try preferences.setDefault(.local)
            h.expect(preferences.typeOverride(for: "text/plain") == .pinkha &&
                     preferences.documentOverride(for: note) == .local,
                     "valid Data: default change retains overrides")
            try preferences.setEditor(.notebook, for: "text/markdown")
            h.expect(preferences.typeOverride(for: "text/markdown") == .notebook &&
                     preferences.editor(for: "text/plain", scope: note) == .local,
                     "valid Data: other type update retains note")
            let other = try scope(otherProfile)
            try preferences.setEditor(.pinkha, for: other)
            h.expect(preferences.documentOverride(for: other) == .pinkha &&
                     preferences.documentOverride(for: note) == .local,
                     "valid Data: scoped change retains other profile")
            let reopened = AnnotationEditorPreferences(defaults: defaults)
            h.expect(reopened.defaultEditor == .local &&
                     reopened.typeOverride(for: "text/plain") == .pinkha &&
                     reopened.typeOverride(for: "text/markdown") == .notebook &&
                     reopened.documentOverride(for: note) == .local &&
                     reopened.documentOverride(for: other) == .pinkha,
                     "valid Data: all updates persist through reopen")
        }
    }

    static func bridgedData(_ h: Harness) throws {
        let seed = try validData()
        try h.withSuite("NSData bridge", seed: NSData(data: seed)) { defaults in
            let before = try h.snapshot(defaults)
            let preferences = AnnotationEditorPreferences(defaults: defaults)
            h.expect(preferences.storageIsSupported, "NSData bridge: supported")
            h.expect(try h.snapshot(defaults) == before, "NSData bridge: no opening rewrite")
            h.expect(preferences.editor(for: "text/plain", scope: try scope()) == .local &&
                     preferences.defaultEditor == .notebook,
                     "NSData bridge: original values decoded")
            try preferences.setDefault(.pinkha)
            h.expect(AnnotationEditorPreferences(defaults: defaults).defaultEditor == .pinkha,
                     "NSData bridge: existing setter persists")
        }
    }

    static func unknownEditor(_ h: Harness) throws {
        try h.withSuite("unknown editor", seed: validData(defaultEditor: "future-editor",
                                                        typeEditor: "future-type", includeDocument: false)) { defaults in
            let preferences = AnnotationEditorPreferences(defaults: defaults)
            h.expect(preferences.storageIsSupported, "version-one unknown editor: record remains supported")
            h.expect(preferences.defaultEditor == .local, "version-one unknown editor: original global fallback")
            h.expect(preferences.typeOverride(for: "text/plain") == nil &&
                     preferences.editor(for: "text/plain") == .local,
                     "version-one unknown editor: original type fallback")
            try preferences.setDefault(.notebook)
            let record = try persistedRecord(defaults)
            h.expect((record["documentTypes"] as? [String: String])?["text/plain"] == "future-type",
                     "version-one unknown editor: explicit default edit preserves unknown type")
        }
    }

    static func run(_ h: Harness) throws {
        let nonData: [(String, Any)] = [
            ("stored String", "legacy preferences — שלום e\u{301}"),
            ("stored Bool", true),
            ("stored Int", 71),
            ("stored Double", 2.75),
            ("stored Array", ["local", "future"]),
            ("stored Dictionary", ["version": 2, "editor": "future",
                                   "payload": Data([0, 255, 65])] as [String: Any]),
            ("stored Date", Date(timeIntervalSince1970: 1_700_000_000))
        ]
        for (label, seed) in nonData {
            try unsupported(h, label: label, seed: seed, expectedData: false)
        }
        let invalidData: [(String, Data)] = [
            ("malformed Data", Data([0xff, 0, 0xfe])),
            ("incomplete version-one Data", Data(#"{"version":1}"#.utf8)),
            ("future-version Data", Data(#"{"version":99,"defaultEditor":"future","documentTypes":{},"documents":[]}"#.utf8))
        ]
        for (label, seed) in invalidData {
            try unsupported(h, label: label, seed: seed, expectedData: true)
        }
        try absent(h)
        try valid(h)
        try bridgedData(h)
        try unknownEditor(h)
        guard h.checks.count == 122 else { throw FixtureError.unexpectedCaseCount(h.checks.count) }
    }
}

@main
private enum PreferenceTypesMain {
    @MainActor
    static func main() {
        let h = Harness()
        do { try Controls.run(h) } catch { h.setupErrors.append(String(describing: error)) }
        let passed = h.checks.filter(\.passed).count
        let failed = h.checks.count - passed
        let report = Report(cases: h.checks, passed: passed, failed: failed,
                            setupErrors: h.setupErrors, suiteNames: h.suiteNames,
                            boundary: "Complete original AnnotationEditorPreferences.swift; actual Foundation UserDefaults in unique disposable suites. No source extraction, storage double, standard-domain write, UI, database, SDK or cross-process durability claim.")
        do {
            guard CommandLine.arguments.count == 2 else { throw FixtureError.unexpectedInitialValue }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
            print("\(passed) PASS / \(failed) FAIL; setup errors \(h.setupErrors.count)")
        } catch {
            FileHandle.standardError.write(Data("Report failure: \(error)\n".utf8))
            exit(2)
        }
        exit(h.setupErrors.isEmpty ? (failed == 0 ? 0 : 1) : 2)
    }
}
