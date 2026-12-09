import Foundation
import SwiftUI

// The exact production generic Binding method is inserted by the runner.
// SwiftUI.Binding, the complete preferences type, and the original canonical
// locator declarations are real. Reader publication is an explicit boundary;
// this fixture does not render the options view or invoke persistence.
@MainActor
final class StudyOptionsReaderBoundary {
    var studyLayoutWorkIdentity: TextLocator?
    private var preferences: LibraryStudyLayoutPreferences
    private(set) var writes = 0

    var studyLayoutPreferences: LibraryStudyLayoutPreferences {
        get { preferences }
        set { preferences = newValue; writes += 1 }
    }

    init(work: TextLocator?, preferences: LibraryStudyLayoutPreferences) {
        studyLayoutWorkIdentity = work
        self.preferences = preferences
    }

    func publish(work: TextLocator?, preferences: LibraryStudyLayoutPreferences) {
        studyLayoutWorkIdentity = work
        self.preferences = preferences
        writes = 0
    }
}

@MainActor
struct StudyOptionsProbe {
    let viewModel: StudyOptionsReaderBoundary

/*__ORIGINAL_BINDING_METHOD__*/

    func capturedBinding<Value>(_ path: WritableKeyPath<LibraryStudyLayoutPreferences, Value>) -> Binding<Value> {
        binding(path)
    }
}

@main
struct StudyOptionsOwnerControls {
    static let scenarios = [
        "current", "latest_preferences", "same_work_new_section", "work_changed",
        "backend_changed", "identity_removed", "identity_appeared", "no_work_unchanged",
        "fresh_after_work_change", "independent_reader"
    ]

    @MainActor
    static func main() throws {
        var rows: [[String: Any]] = []
        for scenario in scenarios {
            rows.append(exercise("columns", scenario: scenario, path: \.columns, chosen: 3))
            rows.append(exercise("font", scenario: scenario, path: \.commentaryFontSize, chosen: 35.0))
            rows.append(exercise("sync", scenario: scenario, path: \.syncEnabled, chosen: false))
            rows.append(exercise("width", scenario: scenario, path: \.sideFraction, chosen: 0.31))
        }
        let failed = rows.filter { $0["status"] as? String != "PASS" }
        let result: [String: Any] = [
            "status": failed.isEmpty ? "PASS" : "FAIL", "total": rows.count,
            "passed": rows.count - failed.count, "failed": failed.count,
            "assertions": rows.reduce(0) { $0 + ($1["assertions"] as? Int ?? 0) },
            "cases": rows, "native_framework": "SwiftUI.Binding",
            "boundary": "Explicit Reader publication receiver; original preferences and locator declarations",
            "rendered_options": "NOT_RUN", "full_application_acceptance": false
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        if !failed.isEmpty { exit(1) }
    }

    @MainActor
    static func exercise<Value: Equatable>(_ control: String, scenario: String,
        path: WritableKeyPath<LibraryStudyLayoutPreferences, Value>, chosen: Value) -> [String: Any] {
        let work = TextLocator(backend: .otzaria, workKey: "book:11", position: .legacyLine(12))
        let otherWork = TextLocator(backend: .otzaria, workKey: "book:22", position: .legacyLine(44))
        let initial = LibraryStudyLayoutPreferences(mode: .page, selectedGroupIDs: ["book11/rashi"],
            commentaryFontSize: 20, columns: 1, sideFraction: 0.20, syncEnabled: true,
            activeSourceLocator: work, collapsedSourceIDs: ["source-A"])
        let fresh = LibraryStudyLayoutPreferences(mode: .parallel, selectedGroupIDs: ["latest/commentary"],
            commentaryFontSize: 27, columns: 2, sideFraction: 0.25, syncEnabled: true,
            activeSourceLocator: otherWork, collapsedSourceIDs: ["source-B"])
        let startsWithoutWork = ["identity_appeared", "no_work_unchanged"].contains(scenario)
        let reader = StudyOptionsReaderBoundary(work: startsWithoutWork ? nil : work, preferences: initial)
        let otherReader = StudyOptionsReaderBoundary(work: work, preferences: fresh)
        let untouchedReader = otherReader.studyLayoutPreferences
        let options = StudyOptionsProbe(viewModel: reader)
        if scenario == "fresh_after_work_change" {
            reader.publish(work: otherWork, preferences: fresh)
        }
        let binding = options.capturedBinding(path)
        let allowed: Bool
        switch scenario {
        case "current", "independent_reader", "fresh_after_work_change", "no_work_unchanged":
            allowed = true
        case "latest_preferences":
            reader.publish(work: work, preferences: fresh)
            allowed = true
        case "same_work_new_section":
            reader.publish(work: TextLocator(backend: work.backend, workKey: work.workKey,
                position: .legacyLine(999)), preferences: fresh)
            allowed = true
        case "work_changed":
            reader.publish(work: otherWork, preferences: fresh)
            allowed = false
        case "backend_changed":
            reader.publish(work: TextLocator(backend: .sefariaEmbedded, workKey: work.workKey,
                position: .canonicalRef("Genesis 1:1")), preferences: fresh)
            allowed = false
        case "identity_removed":
            reader.publish(work: nil, preferences: fresh)
            allowed = false
        case "identity_appeared":
            reader.publish(work: otherWork, preferences: fresh)
            allowed = false
        default:
            preconditionFailure("Unknown named scenario")
        }
        let before = reader.studyLayoutPreferences
        var expected = before
        if allowed { expected[keyPath: path] = chosen }
        var failures: [String] = []
        var assertions = 0
        func check(_ condition: Bool, _ message: String) {
            assertions += 1
            if !condition { failures.append(message) }
        }
        check(binding.wrappedValue == before[keyPath: path], "Original getter reads current preferences")
        binding.wrappedValue = chosen
        check(reader.studyLayoutPreferences == expected,
            allowed ? "Valid write changes only the selected field of latest preferences"
                    : "Retained control preserves the different source's complete preferences")
        check(reader.writes == (allowed ? 1 : 0), "Only a valid same-owner setter reaches the Reader boundary")
        check(binding.wrappedValue == expected[keyPath: path], "Getter observes the accepted current value")
        check(otherReader.studyLayoutPreferences == untouchedReader && otherReader.writes == 0,
            "A separate Reader remains unchanged even for the same work")
        return ["case": control + "." + scenario, "status": failures.isEmpty ? "PASS" : "FAIL",
                "allowed": allowed, "assertions": assertions, "failures": failures,
                "reader_writes": reader.writes]
    }
}
