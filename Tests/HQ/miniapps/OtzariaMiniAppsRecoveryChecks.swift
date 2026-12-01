import Foundation

@main
enum OtzariaMiniAppsRecoveryChecks {
    static func main() throws {
        var passed = 0
        func check(_ value: @autoclosure () -> Bool, _ name: String) throws {
            guard value() else { throw NSError(domain: name, code: 1) }
            passed += 1
            print("PASS " + name)
        }
        let request = UUID(), other = UUID()
        let original = "/original/Annotations.sqlite"
        let foreign = "/other/Annotations.sqlite"
        var failures = OtzariaMiniAppsRecoveryFailures()

        try check(!failures.suppresses(request, currentLibrary: nil)
            && !failures.suppresses(request, currentLibrary: foreign),
            "unreported_result_reaches_existing_persistence_authority")

        failures.insert(request, retryWhenLibrary: original)
        try check(failures.suppresses(request, currentLibrary: nil)
            && (0..<10).allSatisfy { _ in failures.suppresses(request, currentLibrary: foreign) },
            "wrong_or_unavailable_library_suppresses_repeated_failure")

        try check(!failures.suppresses(request, currentLibrary: original),
            "reopening_original_library_admits_pending_result_without_new_callback")

        try check(failures.suppresses(request, currentLibrary: original + ".backup")
            && failures.suppresses(request, currentLibrary: "/original/other/Annotations.sqlite"),
            "similarly_named_libraries_never_authorize_automatic_retry")

        failures.insert(other, retryWhenLibrary: foreign)
        try check(failures.suppresses(other, currentLibrary: original)
            && !failures.suppresses(request, currentLibrary: original)
            && !failures.suppresses(other, currentLibrary: foreign)
            && failures.suppresses(request, currentLibrary: foreign),
            "pending_requests_recover_only_in_their_own_library")

        failures.insert(request)
        try check(failures.suppresses(request, currentLibrary: nil)
            && failures.suppresses(request, currentLibrary: original)
            && failures.suppresses(request, currentLibrary: foreign),
            "conflict_after_recovery_remains_suppressed_across_library_changes")

        failures.remove(request)
        try check(!failures.suppresses(request, currentLibrary: original)
            && !failures.suppresses(request, currentLibrary: foreign)
            && failures.suppresses(other, currentLibrary: original),
            "explicit_callback_retries_only_its_request_through_existing_authority")

        failures.insert(request, retryWhenLibrary: nil)
        try check(failures.suppresses(request, currentLibrary: original)
            && failures.suppresses(request, currentLibrary: nil),
            "missing_original_identity_cannot_create_an_automatic_retry")

        failures.insert(request, retryWhenLibrary: original)
        failures.insert(request, retryWhenLibrary: foreign)
        try check(failures.suppresses(request, currentLibrary: original)
            && !failures.suppresses(request, currentLibrary: foreign),
            "later_failure_replaces_previous_recovery_condition")

        let restarted = OtzariaMiniAppsRecoveryFailures()
        try check(!restarted.suppresses(request, currentLibrary: original),
            "process_restart_leaves_durable_replay_decision_to_existing_receipt")

        print("RESULT \(passed) PASS / 0 FAIL")
    }
}
