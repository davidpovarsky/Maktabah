import Foundation

struct Check: Codable { let name: String; let passed: Bool; let detail: String }
struct Report: Codable { let mode: String; let passed: Int; let failed: Int; let checks: [Check] }

@MainActor final class Recorder {
    let mode: String
    var rows: [Check] = []
    init(_ mode: String) { self.mode = mode }
    func check(_ label: String, _ condition: Bool, _ detail: String = "") {
        rows.append(.init(name: mode + "." + label, passed: condition, detail: detail))
    }
    func emit() -> Never {
        let report = Report(mode: mode, passed: rows.filter(\.passed).count,
                            failed: rows.filter { !$0.passed }.count, checks: rows)
        let data = try! JSONEncoder().encode(report)
        print("CASES_JSON:" + String(decoding: data, as: UTF8.self))
        exit(report.failed == 0 ? 0 : 1)
    }
}

@MainActor func drainMainQueue() async {
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
}

@main struct Controls {
    @MainActor static func main() async {
        guard CommandLine.arguments.count == 2 else { exit(64) }
        let mode = CommandLine.arguments[1]
        let r = Recorder(mode)
        AppConfig.useICloud = !mode.hasPrefix("enable_")
        let model = SettingsViewModel.shared // original private initialization and refreshPaths
        let destination = URL(fileURLWithPath: "/component/destination")
        let secondDestination = URL(fileURLWithPath: "/component/second-destination")
        let failure = StorageError.cannotAccessSecurityScope
        r.check("initial_metadata", model.annotationsPath == "/component/original")
        r.check("initial_cloud", model.useICloud == AppConfig.useICloud)
        r.check("initial_processing", !model.isProcessingICloud)
        r.check("initial_dialog", !model.showCollisionAlert)

        if mode.hasPrefix("enable_") {
            model.setICloud(true)
            r.check("no_folder_choice", SettingsActions.requests.isEmpty)
            r.check("one_cloud_request", AppConfig.cloudRequests.count == 1)
            r.check("cloud_enable_value", AppConfig.cloudRequests.first?.enabled == true)
            r.check("cloud_ask_resolution", AppConfig.cloudRequests.first?.resolution == .ask)
            r.check("processing_before_cloud_completion", model.isProcessingICloud)
            let fails = mode == "enable_failure"
            r.check("cloud_completion_delivered", AppConfig.finishCloud(0, error: fails ? failure : nil))
            await drainMainQueue()
            r.check("processing_retired", !model.isProcessingICloud)
            r.check("final_cloud", model.useICloud == !fails)
            r.check("cloud_metadata", AppConfig.useICloud == !fails)
            r.check("alert_count", ReusableFunc.alerts.count == (fails ? 1 : 0))
            r.check("alert_error", !fails || ReusableFunc.alerts.first?.message == failure.localizedDescription)
            r.emit()
        }

        if mode.hasPrefix("disable_") {
            let collision = mode != "disable_direct"
            let initialReads = AppConfig.folderReads
            model.setICloud(false)
            r.check("one_initial_choice", SettingsActions.requests.count == 1)
            r.check("initial_ask", SettingsActions.requests.first?.resolution == .ask)
            r.check("initial_without_retry", SettingsActions.requests.first?.retryURL == nil)
            r.check("no_premature_cloud_change", AppConfig.cloudRequests.isEmpty && AppConfig.useICloud)
            r.check("choice_result_delivered", SettingsActions.finish(0, collision ? .failure(StorageError.collision(destination)) : .success(destination)))
            await drainMainQueue()
            if collision {
                r.check("collision_alert_presented", model.showCollisionAlert)
                r.check("collision_retains_workflow", AppConfig.folderReads == initialReads)
                r.check("collision_no_cloud_request", AppConfig.cloudRequests.isEmpty)
                let cancel = mode == "disable_cancel"
                let resolution: AppConfig.MigrationResolution = cancel ? .ask :
                    (mode == "disable_overwrite" ? .overwriteDestination : .keepDestination)
                model.resolveCollision(resolution)
                r.check("resolver_request_count", SettingsActions.requests.count == (cancel ? 1 : 2))
                if !cancel {
                    r.check("retry_exact_url", SettingsActions.requests.dropFirst().first?.retryURL == destination)
                    r.check("retry_exact_resolution", SettingsActions.requests.dropFirst().first?.resolution == resolution)
                    r.check("still_no_cloud_before_retry", AppConfig.cloudRequests.isEmpty)
                    let retryFails = mode == "disable_retry_failure"
                    r.check("retry_result_delivered", SettingsActions.finish(1, retryFails ? .failure(failure) : .success(destination)))
                    await drainMainQueue()
                }
            }
            let expectsCloud = mode != "disable_cancel" && mode != "disable_retry_failure"
            r.check("cloud_request_count", AppConfig.cloudRequests.count == (expectsCloud ? 1 : 0))
            if expectsCloud {
                r.check("cloud_disable_value", AppConfig.cloudRequests.first?.enabled == false)
                r.check("cloud_ask_resolution", AppConfig.cloudRequests.first?.resolution == .ask)
                r.check("processing_until_cloud_callback", model.isProcessingICloud)
                let cloudFails = mode == "disable_cloud_failure"
                r.check("cloud_completion_delivered", AppConfig.finishCloud(0, error: cloudFails ? failure : nil))
                await drainMainQueue()
                r.check("final_cloud_value", model.useICloud == cloudFails)
                r.check("final_cloud_metadata", AppConfig.useICloud == cloudFails)
                r.check("final_annotation_path", model.annotationsPath == destination.path)
                r.check("alert_count", ReusableFunc.alerts.count == (cloudFails ? 1 : 0))
                r.check("alert_error", !cloudFails || ReusableFunc.alerts.first?.message == failure.localizedDescription)
            } else {
                r.check("cloud_kept_enabled", model.useICloud && AppConfig.useICloud)
                r.check("initial_path_retained", model.annotationsPath == "/component/original")
                r.check("alert_count", ReusableFunc.alerts.count == (mode == "disable_retry_failure" ? 1 : 0))
            }
            r.check("processing_finished", !model.isProcessingICloud)
            let requestCount = SettingsActions.requests.count
            model.resolveCollision(.keepDestination)
            model.resolveCollision(.ask)
            await drainMainQueue()
            r.check("consumed_resolution_no_retry", SettingsActions.requests.count == requestCount)
            r.check("no_second_cloud_request", AppConfig.cloudRequests.count == (expectsCloud ? 1 : 0))
            r.emit()
        }

        var callbacks: [Bool] = []
        var secondCallbacks: [Bool] = []
        var reentryArmed = false
        let noCompletion = mode.hasPrefix("no_completion_")
        let reentry = mode == "completion_reentry" || mode == "cancel_reentry"
        let callback: (Bool) -> Void = { value in
            callbacks.append(value)
            if reentry && reentryArmed {
                reentryArmed = false
                model.chooseAnnotationsFolder { secondCallbacks.append($0) }
            }
        }
        model.chooseAnnotationsFolder(onCompletion: noCompletion ? nil : callback)
        r.check("one_initial_choice", SettingsActions.requests.count == 1)
        r.check("initial_ask", SettingsActions.requests.first?.resolution == .ask)
        r.check("initial_without_retry", SettingsActions.requests.first?.retryURL == nil)
        r.check("no_completion_before_chooser", callbacks.isEmpty)
        if mode.hasPrefix("direct_") || mode == "nil_collision" {
            let result: Result<URL, Error>?
            if mode == "direct_success" { result = .success(destination) }
            else if mode == "direct_cancel" { result = nil }
            else if mode == "nil_collision" { result = .failure(StorageError.collision(nil)) }
            else { result = .failure(failure) }
            r.check("initial_result_delivered", SettingsActions.finish(0, result))
            await drainMainQueue()
            let success = mode == "direct_success"
            r.check("exact_callback", callbacks == [success])
            r.check("no_collision_alert", !model.showCollisionAlert)
            r.check("final_path", model.annotationsPath == (success ? destination.path : "/component/original"))
            let errorExpected = mode == "direct_failure" || mode == "nil_collision"
            r.check("alert_count", ReusableFunc.alerts.count == (errorExpected ? 1 : 0))
            r.check("error_message", !errorExpected ||
                    ReusableFunc.alerts.first?.message == (mode == "nil_collision" ? StorageError.collision(nil).localizedDescription : failure.localizedDescription))
            model.resolveCollision(.keepDestination)
            model.resolveCollision(.ask)
            await drainMainQueue()
            r.check("no_phantom_pending_action", SettingsActions.requests.count == 1)
            r.check("callback_not_repeated", callbacks == [success])
            r.check("no_cloud_side_effect", AppConfig.cloudRequests.isEmpty)
            r.emit()
        }

        r.check("collision_delivered", SettingsActions.finish(0, .failure(StorageError.collision(destination))))
        await drainMainQueue()
        r.check("collision_alert_presented", model.showCollisionAlert)
        r.check("collision_no_early_completion", callbacks.isEmpty)
        r.check("collision_no_error_alert", ReusableFunc.alerts.isEmpty)
        r.check("collision_original_path_kept", model.annotationsPath == "/component/original")
        let cancel = mode == "alert_cancel" || mode == "no_completion_cancel" || mode == "cancel_reentry"
        let resolution: AppConfig.MigrationResolution = cancel ? .ask :
            (mode.hasPrefix("overwrite_") ? .overwriteDestination : .keepDestination)
        reentryArmed = reentry
        model.resolveCollision(resolution)
        if cancel {
            r.check("cancel_callback", noCompletion ? callbacks.isEmpty : callbacks == [false])
            r.check("cancel_no_retry", SettingsActions.requests.count == (reentry ? 2 : 1))
        } else {
            r.check("one_retry_request", SettingsActions.requests.count == 2)
            r.check("retry_exact_url", SettingsActions.requests.dropFirst().first?.retryURL == destination)
            r.check("retry_exact_resolution", SettingsActions.requests.dropFirst().first?.resolution == resolution)
            r.check("retry_has_no_completion_yet", callbacks.isEmpty)
            if mode == "repeated_resolution_pending" {
                model.resolveCollision(.overwriteDestination)
                model.resolveCollision(.ask)
                r.check("pending_consumed_before_retry_callback", SettingsActions.requests.count == 2)
                r.check("repeated_resolver_no_early_callback", callbacks.isEmpty)
            }
            let fails = mode == "keep_failure" || mode == "overwrite_failure"
            let cancelledRetry = mode == "retry_cancel"
            let result: Result<URL, Error>? = cancelledRetry ? nil : (fails ? .failure(failure) : .success(destination))
            r.check("retry_result_delivered", SettingsActions.finish(1, result))
            await drainMainQueue()
            let succeeded = !fails && !cancelledRetry
            r.check("retry_exact_callback", noCompletion ? callbacks.isEmpty : callbacks == [succeeded])
            r.check("retry_final_path", model.annotationsPath == (succeeded ? destination.path : "/component/original"))
            r.check("retry_alert_count", ReusableFunc.alerts.count == (fails ? 1 : 0))
            r.check("retry_alert_error", !fails || ReusableFunc.alerts.first?.message == failure.localizedDescription)
        }

        if reentry {
            let secondIndex = cancel ? 1 : 2
            r.check("callback_reentered_original_chooser", SettingsActions.requests.count == secondIndex + 1)
            r.check("second_choice_is_fresh", SettingsActions.requests.indices.contains(secondIndex) &&
                    SettingsActions.requests[secondIndex].resolution == .ask &&
                    SettingsActions.requests[secondIndex].retryURL == nil)
            r.check("second_collision_delivered", SettingsActions.finish(secondIndex, .failure(StorageError.collision(secondDestination))))
            await drainMainQueue()
            r.check("second_collision_retains_callback", secondCallbacks.isEmpty)
            model.resolveCollision(.overwriteDestination)
            let retryIndex = secondIndex + 1
            r.check("new_pending_survives_prior_completion", SettingsActions.requests.count == retryIndex + 1)
            r.check("second_retry_identity", SettingsActions.requests.indices.contains(retryIndex) &&
                    SettingsActions.requests[retryIndex].retryURL == secondDestination &&
                    SettingsActions.requests[retryIndex].resolution == .overwriteDestination)
            r.check("second_retry_delivered", SettingsActions.finish(retryIndex, .success(secondDestination)))
            await drainMainQueue()
            r.check("second_callback_once", secondCallbacks == [true])
            r.check("second_path_refreshed", model.annotationsPath == secondDestination.path)
            r.check("first_callback_once", callbacks == [!cancel])
        }
        let finalRequests = SettingsActions.requests.count
        let finalCallbacks = callbacks
        let finalSecondCallbacks = secondCallbacks
        model.resolveCollision(.keepDestination)
        model.resolveCollision(.ask)
        await drainMainQueue()
        r.check("consumed_action_no_new_request", SettingsActions.requests.count == finalRequests)
        r.check("consumed_action_no_new_callback", callbacks == finalCallbacks && secondCallbacks == finalSecondCallbacks)
        r.check("no_cloud_side_effect", AppConfig.cloudRequests.isEmpty)
        r.emit()
    }
}
