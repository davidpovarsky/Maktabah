import Foundation
import SwiftUI

// Real SwiftUI.Binding and the exact production mode methods/actions are used.
// Reader publication and availability are explicit boundaries; no view is rendered.
@MainActor
final class StudyModeReaderBoundary {
    var studyLayoutWorkIdentity: TextLocator?
    var studyLayoutAvailable: Bool
    private var preferences: LibraryStudyLayoutPreferences
    private(set) var writes = 0
    var studyLayoutPreferences: LibraryStudyLayoutPreferences {
        get { preferences }
        set { preferences = newValue; writes += 1 }
    }

    init(work: TextLocator?, preferences: LibraryStudyLayoutPreferences) {
        studyLayoutWorkIdentity = work
        studyLayoutAvailable = work != nil
        self.preferences = preferences
    }

    func publish(work: TextLocator?, preferences: LibraryStudyLayoutPreferences, available: Bool? = nil) {
        studyLayoutWorkIdentity = work
        studyLayoutAvailable = available ?? (work != nil)
        self.preferences = preferences
        writes = 0
    }

/*__ORIGINAL_MODE_METHODS__*/
}

@MainActor
struct StudyModeProbe {
    let viewModel: StudyModeReaderBoundary

    func capturedMenuAction(_ mode: LibraryStudyLayoutMode) -> () -> Void {
/*__ORIGINAL_MENU_CAPTURE__*/
        return {
/*__ORIGINAL_MENU_ACTION__*/
        }
    }

    func capturedPickerBinding() -> Binding<LibraryStudyLayoutMode> {
/*__ORIGINAL_OPTIONS_CAPTURE__*/
        return /*__ORIGINAL_MODE_BINDING__*/
    }
}

@main
struct StudyModeOwnerControls {
    static let scenarios = ["current", "latest_preferences", "same_work_new_section", "work_changed",
        "backend_changed", "identity_removed", "identity_appeared", "no_work_unchanged",
        "fresh_after_work_change", "independent_reader", "unavailable_mode", "unavailable_book",
        "already_selected", "stale_book_mode"]

    @MainActor
    static func main() throws {
        let rows = ["menu", "picker"].flatMap { consumer in scenarios.map { exercise(consumer, scenario: $0) } }
        let failed = rows.filter { $0["status"] as? String != "PASS" }
        let result: [String: Any] = ["status": failed.isEmpty ? "PASS" : "FAIL", "total": rows.count,
            "passed": rows.count - failed.count, "failed": failed.count,
            "assertions": rows.reduce(0) { $0 + ($1["assertions"] as? Int ?? 0) }, "cases": rows,
            "native_framework": "SwiftUI.Binding", "boundary": "Reader publication and availability",
            "rendered_options": "NOT_RUN", "full_application_acceptance": false]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
        if !failed.isEmpty { exit(1) }
    }

    @MainActor
    static func exercise(_ consumer: String, scenario: String) -> [String: Any] {
        let work = TextLocator(backend: .otzaria, workKey: "book:11", position: .legacyLine(12))
        let otherWork = TextLocator(backend: .otzaria, workKey: "book:22", position: .legacyLine(44))
        let chosen: LibraryStudyLayoutMode = ["identity_removed", "identity_appeared", "no_work_unchanged",
            "unavailable_book", "stale_book_mode"].contains(scenario) ? .book : .integrated
        let initial = LibraryStudyLayoutPreferences(mode: scenario == "already_selected" ? chosen : .page,
            selectedGroupIDs: ["original/commentary"], commentaryFontSize: 20, columns: 1,
            sideFraction: 0.20, syncEnabled: false, activeSourceLocator: work, collapsedSourceIDs: ["source-A"])
        let fresh = LibraryStudyLayoutPreferences(mode: .parallel, selectedGroupIDs: ["latest/commentary"],
            commentaryFontSize: 27, columns: 2, sideFraction: 0.25, syncEnabled: true,
            activeSourceLocator: otherWork, collapsedSourceIDs: ["source-B"])
        let startsWithoutWork = ["identity_appeared", "no_work_unchanged"].contains(scenario)
        let reader = StudyModeReaderBoundary(work: startsWithoutWork ? nil : work, preferences: initial)
        let other = StudyModeReaderBoundary(work: work, preferences: fresh)
        let untouched = other.studyLayoutPreferences
        let view = StudyModeProbe(viewModel: reader)
        if scenario == "fresh_after_work_change" { reader.publish(work: otherWork, preferences: fresh) }
        let action = view.capturedMenuAction(chosen)
        let binding = view.capturedPickerBinding()
        let ownerAllows: Bool
        switch scenario {
        case "current", "independent_reader", "fresh_after_work_change", "no_work_unchanged", "already_selected":
            ownerAllows = true
        case "latest_preferences":
            reader.publish(work: work, preferences: fresh); ownerAllows = true
        case "same_work_new_section":
            reader.publish(work: TextLocator(backend: work.backend, workKey: work.workKey, position: .legacyLine(999)),
                preferences: fresh); ownerAllows = true
        case "work_changed", "identity_appeared", "stale_book_mode":
            reader.publish(work: otherWork, preferences: fresh); ownerAllows = false
        case "backend_changed":
            reader.publish(work: TextLocator(backend: .sefariaEmbedded, workKey: work.workKey,
                position: .canonicalRef("Genesis 1:1")), preferences: fresh); ownerAllows = false
        case "identity_removed":
            reader.publish(work: nil, preferences: fresh); ownerAllows = false
        case "unavailable_mode", "unavailable_book":
            reader.publish(work: work, preferences: fresh, available: false); ownerAllows = true
        default: preconditionFailure("Unknown named scenario")
        }
        let before = reader.studyLayoutPreferences
        let writes = ownerAllows && (chosen == .book || reader.studyLayoutAvailable) && before.mode != chosen
        var expected = before
        if writes { expected.mode = chosen }
        var failures: [String] = []
        var assertions = 0
        func check(_ condition: Bool, _ message: String) {
            assertions += 1
            if !condition { failures.append(message) }
        }
        check(binding.wrappedValue == before.mode, "Original getter observes current mode")
        if consumer == "menu" { action() } else { binding.wrappedValue = chosen }
        check(reader.studyLayoutPreferences == expected, "Complete preferences preserve ownership and original mode policy")
        check(reader.writes == (writes ? 1 : 0), "Stale, unavailable and redundant writes remain absent")
        check(binding.wrappedValue == expected.mode, "Getter observes accepted current mode")
        check(other.studyLayoutPreferences == untouched && other.writes == 0, "Independent Reader is unchanged")
        return ["case": consumer + "." + scenario, "status": failures.isEmpty ? "PASS" : "FAIL",
                "assertions": assertions, "failures": failures, "expected_writes": writes ? 1 : 0,
                "actual_writes": reader.writes]
    }
}

