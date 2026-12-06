import Foundation

@MainActor final class CancellationChecks {
    var assertions = 0
    var failures: [String] = []
    func check(_ value: Bool, _ message: String) {
        assertions += 1
        if !value { failures.append(message) }
    }
}

@MainActor
private func eventually(_ label: String, _ condition: () -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(4)
    while !condition() {
        guard ContinuousClock.now < end else { throw CancellationFixtureError.timedOut(label) }
        try await Task.sleep(for: .milliseconds(1))
    }
}

@MainActor
private func flushProgress() async throws {
    // The original callers enqueue MainActor tasks. Keep the operation held
    // while those real callbacks drain; no performance assertion uses this wait.
    try await Task.sleep(for: .milliseconds(25))
}

@MainActor
private func settings(_ checks: CancellationChecks) async throws -> OtzariaLibraryUpdateController {
    let controller = OtzariaLibraryUpdateController.shared
    await controller.checkForUpdate()
    checks.check(controller.availableRelease == CancellationProbe.newRelease, "original release/installed-manifest check exposes update")
    checks.check(controller.status == .available, "original update state is available")
    guard controller.availableRelease != nil else { throw CancellationFixtureError.unexpected("original settings setup rejected fixture") }
    return controller
}

@MainActor
private func foreignInstall(mode: OtzariaCorpusInstallationMode = .databaseOnly) -> Task<Bool, Never> {
    Task {
        do {
            try await OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase(mode: mode) { _ in }
            CancellationProbe.shared.record("foreign.success")
            return true
        } catch {
            CancellationProbe.shared.record("foreign.error")
            return false
        }
    }
}

@MainActor
private func bootstrapTask(_ manager: iOSBootstrapManager) throws -> Task<Void, Never> {
    guard let task = manager.cancellationFixtureTask else { throw CancellationFixtureError.unexpected("missing bootstrap task") }
    return task
}
@MainActor
private func settingsTask(_ controller: OtzariaLibraryUpdateController) throws -> Task<Void, Never> {
    guard let task = controller.cancellationFixtureTask else { throw CancellationFixtureError.unexpected("missing Settings task") }
    return task
}

private struct BootstrapSnapshot: Equatable {
    let phase: CoreDownloadProgressState.Phase
    let progress: Double
    let detail: String
    let error: CoreDownloadErrorPresentation?
    let ready: Bool
    @MainActor init(_ manager: iOSBootstrapManager) {
        phase = manager.coreDownloadState.phase
        progress = manager.coreDownloadState.progress
        detail = manager.coreDownloadState.detail
        error = manager.coreDownloadState.errorPresentation
        ready = manager.isReady
    }
}

@main struct CancellationOwnerControls {
    @MainActor
    static func main() async {
        let args = CommandLine.arguments
        guard args.count == 3 else { fatalError("case and owned case directory are required") }
        let name = args[1]
        let root = URL(fileURLWithPath: args[2], isDirectory: true)
        let checks = CancellationChecks()
        do {
            try await run(name, root: root, checks: checks)
        } catch {
            checks.check(false, "fixture/control error: \(error)")
            CancellationProbe.shared.releaseAll()
        }
        let probe = CancellationProbe.shared
        checks.check(probe.events().filter { $0.hasPrefix("prepare.enter.") }.count ==
                     probe.events().filter { $0.hasPrefix("prepare.exit.") }.count,
                     "all admitted preparation calls drained")
        checks.check(probe.count("index.enter") == probe.count("index.exit"), "all admitted index preparations drained")
        let result: [String: Any] = [
            "case": name, "status": checks.failures.isEmpty ? "PASS" : "FAIL",
            "assertions": checks.assertions, "failures": checks.failures,
            "events": probe.events(), "scopedTasksDrained": checks.failures.allSatisfy { !$0.contains("drained") },
            "scope": "Whole original Bootstrap/Settings owners and original adapter; real Swift tasks, SwiftUI/Observation types and original manifest/update policy. Explicit storage/network/engine/coordinator-host boundaries."
        ]
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(checks.failures.isEmpty ? 0 : 1)
    }

    @MainActor
    private static func run(_ name: String, root: URL, checks c: CancellationChecks) async throws {
        let p = CancellationProbe.shared
        switch name {
        case "bootstrap_idle_cancel_preserves_foreign_database",
             "bootstrap_pre_admission_cancel_preserves_foreign_database":
            try p.configure(root: root, plans: [.held])
            let foreign = foreignInstall()
            try await eventually("foreign preparation") { p.preparationCount == 1 }
            let manager = iOSBootstrapManager()
            var own: Task<Void, Never>?
            if name.contains("pre_admission") {
                manager.startDownload()
                own = try bootstrapTask(manager)
            }
            manager.cancelManagedDownload()
            await own?.value
            try await flushProgress()
            c.check(p.count("prepare.cancel.0") == 0, "foreign database child was not cancelled")
            c.check(p.count("otzaria.globalCancel") == 0, "unowned Otzaria search cancellation was not called")
            c.check(p.count("zayit.globalCancel") == 0, "unowned Zayit cancellation was not called")
            p.releasePreparation(0)
            let completed = await foreign.value
            c.check(completed, "foreign original adapter completes normally")
            c.check(p.count("service.finish") == 1, "foreign database is finalized once")
            c.check(manager.coreDownloadState.phase == .confirmation, "cancelled scene remains in confirmation")

        case "bootstrap_pre_admission_cancel_does_not_enter_adapter":
            try p.configure(root: root, plans: [.held])
            let manager = iOSBootstrapManager()
            manager.startDownload()
            let own = try bootstrapTask(manager)
            manager.cancelManagedDownload()
            await own.value
            c.check(p.count("corpus.recover") == 0, "cancelled-before-start task never enters original adapter recovery")
            c.check(p.preparationCount == 0, "cancelled-before-start task never enters download preparation")
            c.check(p.count("promote.enter") == 0, "no promotion after pre-admission cancellation")
            c.check(manager.cancellationFixtureTask == nil, "retired scene releases its task")
            c.check(manager.coreDownloadState.phase == .confirmation, "confirmation survives delayed cancelled task")

        case "bootstrap_owned_database_cancel_preserves_optional_search_owners":
            try p.configure(root: root, plans: [.held])
            let manager = iOSBootstrapManager()
            manager.startDownload()
            let own = try bootstrapTask(manager)
            try await eventually("own preparation") { p.preparationCount == 1 }
            manager.cancelManagedDownload()
            try await eventually("captured child cancelled") { p.count("prepare.cancel.0") == 1 }
            p.releasePreparation(0)
            await own.value
            try await flushProgress()
            c.check(p.count("prepare.cancel.0") == 1, "only original captured child observes cancellation once")
            c.check(p.count("otzaria.globalCancel") == 0, "independent Otzaria artifact owner is untouched")
            c.check(p.count("zayit.globalCancel") == 0, "independent Zayit artifact owner is untouched")
            c.check(p.count("promote.enter") == 0, "cancelled preparation cannot promote")
            c.check(manager.coreDownloadState.phase == .confirmation, "owned cancellation returns confirmation")

        case "bootstrap_idle_cancel_preserves_foreign_corpus",
             "settings_pre_admission_cancel_preserves_foreign_corpus":
            try p.configure(root: root, plans: [.success], holdIndex: true)
            let controller = name.hasPrefix("settings") ? try await settings(c) : nil
            let foreign = foreignInstall(mode: .databaseAndZayit)
            try await eventually("foreign index preparation") { p.count("index.enter") == 1 }
            if let controller {
                controller.startUpdate()
                let own = try settingsTask(controller)
                controller.cancel()
                await own.value
            } else {
                iOSBootstrapManager().cancelManagedDownload()
            }
            try await flushProgress()
            c.check(p.count("index.cancel") == 0, "foreign captured corpus child was not cancelled")
            p.indexGate.open()
            let completed = await foreign.value
            c.check(completed, "foreign original paired adapter completes normally")
            c.check(p.count("corpus.publish.exit") == 1, "foreign paired publication completes once")
            c.check(p.count("service.discard") == 0, "foreign prepared DB is not discarded")

        case "bootstrap_terminal_failure_retires_progress",
             "bootstrap_terminal_success_retires_progress":
            let succeeds = name.contains("success")
            try p.configure(root: root, plans: [succeeds ? .success : .failure])
            let manager = iOSBootstrapManager()
            manager.startDownload()
            let own = try bootstrapTask(manager)
            await own.value
            try await flushProgress()
            c.check(manager.cancellationFixtureTask == nil, "terminal owner releases its task")
            if succeeds {
                c.check(manager.isReady, "successful original install finishes setup")
                c.check(p.count("service.finish") == 1, "original adapter finalized the DB")
            } else {
                if case .error = manager.coreDownloadState.phase { c.check(true, "error visible") }
                else { c.check(false, "original failure remains visible") }
            }
            let snapshot = BootstrapSnapshot(manager)
            try p.emit(0, fraction: 0.97, detail: "late-terminal-progress")
            try await flushProgress()
            c.check(BootstrapSnapshot(manager) == snapshot, "terminal owner's queued progress cannot rewrite UI state")

        case "bootstrap_cancel_retires_progress":
            try p.configure(root: root, plans: [.held])
            let manager = iOSBootstrapManager()
            manager.startDownload()
            let own = try bootstrapTask(manager)
            try await eventually("preparation") { p.preparationCount == 1 }
            manager.cancelManagedDownload()
            let snapshot = BootstrapSnapshot(manager)
            try p.emit(0, fraction: 0.91, detail: "late-cancelled-progress")
            try await flushProgress()
            c.check(BootstrapSnapshot(manager) == snapshot, "cancelled owner's queued progress is ignored")
            p.releasePreparation(0)
            await own.value
            c.check(manager.coreDownloadState.phase == .confirmation, "cancelled completion does not overwrite confirmation")

        case "bootstrap_retry_accepts_only_current_progress":
            try p.configure(root: root, plans: [.failure, .held])
            let manager = iOSBootstrapManager()
            manager.startDownload()
            await (try bootstrapTask(manager)).value
            manager.startDownload()
            let retry = try bootstrapTask(manager)
            try await eventually("retry preparation") { p.preparationCount == 2 }
            try p.emit(1, fraction: 0.32, detail: "current-retry")
            try await eventually("current progress") { manager.coreDownloadState.detail == "current-retry" }
            let snapshot = BootstrapSnapshot(manager)
            try p.emit(0, fraction: 0.99, detail: "retired-failure")
            try await flushProgress()
            c.check(BootstrapSnapshot(manager) == snapshot, "old generation cannot overwrite retry")
            c.check(manager.cancellationFixtureTask != nil, "retired completion cannot clear retry owner")
            manager.cancelManagedDownload()
            p.releasePreparation(1)
            await retry.value
            c.check(p.count("promote.enter") == 0, "retry cancellation still stops before publication")

        case "bootstrap_promotion_finishes_after_cancel":
            try p.configure(root: root, plans: [.success], holdPromotion: true)
            let manager = iOSBootstrapManager()
            manager.startDownload()
            let own = try bootstrapTask(manager)
            try await eventually("original promotion") { p.count("promote.enter") == 1 }
            manager.cancelManagedDownload()
            c.check(own.isCancelled, "scene cancels only its own parent task")
            p.promotionGate.open()
            await own.value
            c.check(p.count("promote.exit") == 1, "in-flight original publication completes")
            c.check(p.count("bridge.activate") == 1, "committed DB is activated")
            c.check(p.count("service.finish") == 1, "original commit finalization completes")
            c.check(p.count("service.rollback") == 0, "UI cancellation does not invent a rollback")
            c.check(!manager.isReady, "retired scene does not finish its UI setup")
            c.check(manager.coreDownloadState.phase == .confirmation, "retired scene remains at confirmation")

        case "settings_idle_cancel_preserves_foreign_database",
             "settings_pre_admission_cancel_preserves_foreign_database":
            try p.configure(root: root, plans: [.held])
            let controller = try await settings(c)
            let foreign = foreignInstall()
            try await eventually("foreign preparation") { p.preparationCount == 1 }
            var own: Task<Void, Never>?
            if name.contains("pre_admission") {
                controller.startUpdate()
                own = try settingsTask(controller)
            }
            controller.cancel()
            await own?.value
            try await flushProgress()
            c.check(p.count("prepare.cancel.0") == 0, "foreign original preparation is not cancelled by Settings")
            p.releasePreparation(0)
            let completed = await foreign.value
            c.check(completed, "foreign database owner finishes normally")
            c.check(BackendCoordinator.shared.generation == 0, "unadmitted or idle Settings does not take resource ownership")

        case "settings_pre_admission_cancel_does_not_acquire_resources":
            try p.configure(root: root, plans: [.held])
            let controller = try await settings(c)
            controller.startUpdate()
            let own = try settingsTask(controller)
            controller.cancel()
            await own.value
            c.check(BackendCoordinator.shared.generation == 0, "pre-admission cancellation does not invalidate readers")
            c.check(p.count("corpus.recover") == 0, "pre-admission cancellation does not enter adapter recovery")
            c.check(p.count("library.reset") == 0, "unacquired resource owner does not notify/reset readers")
            c.check(controller.status == .cancelled, "original cancellation is visible")
            c.check(!controller.isInstalling && !controller.canCancel, "cancelled task drains and releases UI owner")

        case "settings_owned_database_cancel_drains_original_child",
             "settings_cancel_retires_progress_before_drain":
            try p.configure(root: root, plans: [.held])
            let controller = try await settings(c)
            let previous = try Data(contentsOf: root.appendingPathComponent("seforim.db"))
            controller.startUpdate()
            let own = try settingsTask(controller)
            try await eventually("Settings preparation") { p.preparationCount == 1 }
            try p.emit(0, fraction: 0.27, detail: "owned-progress")
            try await eventually("owned progress") { controller.progress?.detail == "owned-progress" }
            let snapshot = controller.progress
            controller.cancel()
            try await eventually("owned child cancellation") { p.count("prepare.cancel.0") == 1 }
            if name.contains("progress") {
                c.check(controller.isInstalling, "resource owner remains until cancelled child drains")
                try p.emit(0, fraction: 0.92, detail: "cancelled-but-not-drained")
                try await flushProgress()
                c.check(controller.progress == snapshot, "cancelled progress cannot rewrite draining owner UI")
            }
            p.releasePreparation(0)
            await own.value
            c.check(p.count("prepare.cancel.0") == 1, "exact adapter child receives cancellation once")
            c.check(p.count("promote.enter") == 0, "cancelled child never promotes")
            c.check(controller.status == .cancelled, "controller reports cancellation after drain")
            c.check(!controller.isInstalling && !controller.canCancel, "completed cancellation releases controls")
            c.check(p.count("library.reset") == 1, "original resource lifecycle notifies readers exactly once")
            c.check(try Data(contentsOf: root.appendingPathComponent("seforim.db")) == previous, "previous fixture snapshot remains byte-exact")

        case "settings_retry_after_failure_rejects_old_progress",
             "settings_retry_after_cancel_rejects_old_progress":
            let cancelled = name.contains("after_cancel")
            try p.configure(root: root, plans: [cancelled ? .held : .failure, .held])
            let controller = try await settings(c)
            controller.startUpdate()
            let first = try settingsTask(controller)
            if cancelled {
                try await eventually("first preparation") { p.preparationCount == 1 }
                controller.cancel()
                p.releasePreparation(0)
            }
            await first.value
            c.check(!controller.isInstalling, "first owner fully drained before retry")
            controller.startUpdate()
            let retry = try settingsTask(controller)
            try await eventually("retry preparation") { p.preparationCount == 2 }
            try p.emit(1, fraction: 0.25, detail: "current-Settings-retry")
            try await eventually("retry progress") { controller.progress?.detail == "current-Settings-retry" }
            let snapshot = controller.progress
            try p.emit(0, fraction: 0.99, detail: "retired-Settings-progress")
            try await flushProgress()
            c.check(controller.progress == snapshot, "retired callback cannot target a new install using isInstalling alone")
            c.check(controller.isInstalling && controller.canCancel, "new original owner remains active")
            controller.cancel()
            p.releasePreparation(1)
            await retry.value
            c.check(controller.status == .cancelled, "retry still retains its own cancellation authority")

        case "settings_live_progress_is_published":
            try p.configure(root: root, plans: [.held])
            let controller = try await settings(c)
            controller.startUpdate()
            let own = try settingsTask(controller)
            try await eventually("preparation") { p.preparationCount == 1 }
            try p.emit(0, fraction: 0.62, detail: "עדכון הספרייה")
            try await eventually("live progress") { controller.progress?.detail == "עדכון הספרייה" }
            c.check(controller.progress?.fraction == 0.62, "live owner fraction is retained exactly")
            c.check(controller.isInstalling && controller.canCancel, "live cancellable stage remains interactive")
            controller.cancel()
            p.releasePreparation(0)
            await own.value

        case "settings_changed_selection_rejects_before_admission":
            try p.configure(root: root, plans: [.success])
            let controller = try await settings(c)
            p.selectDifferentURL()
            controller.startUpdate()
            await (try settingsTask(controller)).value
            c.check(controller.errorMessage != nil, "changed selection remains an observable error")
            c.check(p.preparationCount == 0, "changed source never reaches download")
            c.check(p.count("corpus.recover") == 0, "changed source never enters adapter")
            c.check(BackendCoordinator.shared.generation == 0, "rejected source never owns reader transition")
            c.check(controller.status != .installed, "source mismatch is not reported installed")

        case "settings_changed_selection_before_promotion_preserves_previous_snapshot":
            try p.configure(root: root, plans: [.held])
            let controller = try await settings(c)
            let database = try Data(contentsOf: root.appendingPathComponent("seforim.db"))
            let manifest = try Data(contentsOf: root.appendingPathComponent("seforim-installation.json"))
            controller.startUpdate()
            let own = try settingsTask(controller)
            try await eventually("prepared input") { p.preparationCount == 1 }
            p.selectDifferentURL()
            p.releasePreparation(0)
            await own.value
            c.check(controller.errorMessage != nil, "promotion revalidates the captured original source")
            c.check(p.count("service.discard") == 1, "only own prepared candidate is discarded")
            c.check(p.count("promote.enter") == 0, "source mismatch cannot enter original promotion")
            c.check(p.count("bridge.reset") == 0, "source mismatch leaves current connection unchanged")
            c.check(try Data(contentsOf: root.appendingPathComponent("seforim.db")) == database, "old DB bytes remain exact")
            c.check(try Data(contentsOf: root.appendingPathComponent("seforim-installation.json")) == manifest, "old manifest bytes remain exact")

        case "settings_database_promotion_ignores_late_cancel",
             "settings_corpus_promotion_ignores_late_cancel":
            let paired = name.contains("corpus")
            try p.configure(root: root, plans: [.success], holdPromotion: !paired, holdGroup: paired)
            let controller = try await settings(c)
            controller.startUpdate(mode: paired ? .databaseAndZayit : .databaseOnly)
            let own = try settingsTask(controller)
            try await eventually("original commit entered") {
                p.count(paired ? "corpus.publish.enter" : "promote.enter") == 1
            }
            c.check(!controller.canCancel, "beforePromotion closes the cancellation window")
            controller.cancel()
            c.check(!own.isCancelled, "late UI cancel cannot cancel the committing owner")
            c.check(controller.isInstalling, "commit retains the resource owner")
            if paired { p.groupGate.signal() } else { p.promotionGate.open() }
            await own.value
            c.check(controller.status == .installed, "original committed manifest is verified and shown installed")
            c.check(controller.installedTag == CancellationProbe.newRelease.tag, "installed version comes from committed original manifest")
            c.check(p.count(paired ? "corpus.publish.exit" : "promote.exit") == 1, "original publication completes exactly once")
            c.check(p.count(paired ? "service.finish-corpus" : "service.finish") == 1, "original finalization completes once")
            c.check(p.count("service.rollback") == 0, "late UI cancellation does not cause rollback")
            c.check(p.count("service.discard") == 0, "committed candidate is not discarded")

        case "settings_corpus_cancel_drains_original_child":
            try p.configure(root: root, plans: [.success], holdIndex: true)
            let controller = try await settings(c)
            let previous = try Data(contentsOf: root.appendingPathComponent("seforim.db"))
            controller.startUpdate(mode: .databaseAndZayit)
            let own = try settingsTask(controller)
            try await eventually("own corpus child") { p.count("index.enter") == 1 }
            controller.cancel()
            try await eventually("captured corpus cancellation") { p.count("index.cancel") == 1 }
            c.check(controller.isInstalling, "original resource owner waits for corpus child drain")
            p.indexGate.open()
            await own.value
            c.check(controller.status == .cancelled, "paired cancellation remains visible")
            c.check(p.count("index.cancel") == 1, "only captured corpus child is cancelled once")
            c.check(p.count("service.discard") == 1, "original adapter discards only its prepared DB")
            c.check(p.count("corpus.publish.enter") == 0, "cancelled corpus never promotes")
            c.check(p.count("zayit.globalCancel") == 0, "unowned global search cancellation is not invoked")
            c.check(try Data(contentsOf: root.appendingPathComponent("seforim.db")) == previous, "paired cancellation preserves previous DB bytes")

        case "settings_terminal_completion_retires_progress":
            try p.configure(root: root, plans: [.success])
            let controller = try await settings(c)
            controller.startUpdate()
            await (try settingsTask(controller)).value
            try await flushProgress()
            let progress = controller.progress
            c.check(controller.status == .installed, "successful original owner reports installed")
            try p.emit(0, fraction: 0.73, detail: "late-completed-Settings")
            try await flushProgress()
            c.check(controller.progress == progress, "completed owner cannot accept queued progress")
            c.check(controller.status == .installed && !controller.isInstalling, "late callback does not reopen completed install")

        default:
            throw CancellationFixtureError.unexpected("unknown case \(name)")
        }
    }
}
