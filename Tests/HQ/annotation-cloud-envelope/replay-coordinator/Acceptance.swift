import Foundation

struct CheckFailure: Error, CustomStringConvertible { let description: String }
func check(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try value() else { throw CheckFailure(description: message) }
}

@MainActor
func eventually(_ message: String, seconds: Double = 5,
                _ condition: @MainActor () -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: .milliseconds(Int64(seconds * 1000)))
    while !condition() {
        guard ContinuousClock.now < deadline else { throw CheckFailure(description: message) }
        try await Task.sleep(for: .milliseconds(5))
    }
}

@main
struct ReplayAcceptance {
    struct Row: Codable { let name: String; let status: String; let error: String? }

    @MainActor static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var cases: [Row] = []
        func run(_ name: String, _ work: @MainActor () async throws -> Void) async {
            await NetworkMonitor.shared.setConnected(true)
            do {
                try await work()
                cases.append(.init(name: name, status: "PASS", error: nil))
            } catch {
                cases.append(.init(name: name, status: "FAIL", error: String(describing: error)))
            }
        }

        await run("fresh_process_without_onready_authority_does_not_read_or_dispatch") {
            let model = AnnotationOriginalEditorReplayPresentation()
            model.connection.replace([.init()])
            for _ in 0..<8 { model.resume() }
            try await Task.sleep(for: .milliseconds(20))
            try check(model.account == nil && model.operation == nil && model.connection.scans == 0
                && model.actualOperations.isEmpty, "saved queue reconstructed authority")
            try await model.closeAndWait()
        }

        await run("genuine_selected_session_survives_picker_disappearance") {
            let model = AnnotationOriginalEditorReplayPresentation()
            let session = AnytypeOriginalEditorAccountSession(), presentation = model.presentation!
            model.choose(session)
            try await eventually("selected owner did not idle") { model.stage == .waiting }
            model.pickerDisappeared()
            try await Task.sleep(for: .milliseconds(20))
            try check(model.account === session && model.presentation === presentation
                && presentation.closes == 0 && !model.closeRequested, "picker retired selected authority")
            try await model.closeAndWait()
        }

        await run("unfinished_authentication_closes_when_picker_disappears") {
            let model = AnnotationOriginalEditorReplayPresentation(), presentation = model.presentation!
            model.pickerDisappeared()
            try await eventually("unfinished authentication not closed") { model.stage == .closed }
            try check(model.account == nil && presentation.closes == 1, "unfinished auth survived dismissal")
        }

        await run("account_space_review_and_original_pending_eligibility_remain_required") {
            let model = AnnotationOriginalEditorReplayPresentation()
            let eligible = AnnotationExchangeReplayRow()
            let retained: [AnnotationExchangeReplayRow] = [
                .init(account: "different-account"), .init(space: "different-space"),
                .init(requiresReview: true), .init(hasPending: false),
                .init(notBefore: Int64(Date().timeIntervalSince1970) + 60),
            ]
            model.connection.replace(retained + [eligible])
            model.choose(.init())
            try await eventually("eligible row did not complete") { model.stage == .waiting }
            try check(model.actualOperations == [eligible.link.id] && model.reviewCount == 1,
                "unrelated, uncertain or backoff row reached the operation")
            try check(try model.connection.snapshot().count == retained.count, "retained queue was erased")
            try await model.closeAndWait()
        }

        await run("concurrent_triggers_coalesce_and_rescan_without_overlapping_operations") {
            let model = AnnotationOriginalEditorReplayPresentation(), gate = Latch()
            let first = AnnotationExchangeReplayRow(), later = AnnotationExchangeReplayRow()
            model.operationGate = gate; model.connection.replace([first]); model.choose(.init())
            defer { Task { await gate.open() } }
            try await eventually("operation not admitted") { model.operationEntered }
            model.connection.replace([first, later])
            for _ in 0..<30 { model.resume() }
            try check(model.concurrentOperations == 1, "duplicate operation started while busy")
            await gate.open()
            try await eventually("coalesced work did not settle") { model.stage == .waiting && model.actualOperations.count == 2 }
            try check(model.maximumConcurrentOperations == 1
                && Set(model.actualOperations) == Set([first.link.id, later.link.id]), "parallel or duplicate admission")
            try await model.closeAndWait()
        }

        await run("publication_during_final_scan_requests_another_fresh_scan") {
            let model = AnnotationOriginalEditorReplayPresentation(), gate = ScanGate()
            model.connection.hold(scan: 2, gate: gate); model.choose(.init())
            defer { gate.open() }
            try await eventually("final scan did not suspend") { gate.isEntered }
            let row = AnnotationExchangeReplayRow(); model.connection.replace([row]); model.resume()
            gate.open()
            try await eventually("final-scan trigger lost") { model.stage == .waiting && model.actualOperations.count == 1 }
            try check(model.actualOperations == [row.link.id] && model.connection.scans >= 4,
                "stale final inventory became the last observation")
            try await model.closeAndWait()
        }

        await run("foreground_transition_resumes_the_same_retained_authority") {
            let model = AnnotationOriginalEditorReplayPresentation(), session = AnytypeOriginalEditorAccountSession()
            let coordinator = AnnotationOriginalEditorReplayCoordinator.makeForTest(); coordinator.owner = model
            defer { coordinator.stopTestObservation() }
            model.connection.replace([.init()]); model.setForeground(false); model.choose(session)
            try await Task.sleep(for: .milliseconds(20))
            try check(model.operation == nil && model.connection.scans == 0, "background started new work")
            coordinator.refresh(foreground: true)
            try await eventually("foreground failed to drain") { model.stage == .waiting && model.actualOperations.count == 1 }
            try check(model.account === session, "foreground replaced authentic authority")
            try await coordinator.prepareForOriginalEditor()
        }

        await run("original_network_notification_resumes_offline_pending_work") {
            await NetworkMonitor.shared.setConnected(false)
            let model = AnnotationOriginalEditorReplayPresentation(), session = AnytypeOriginalEditorAccountSession()
            let coordinator = AnnotationOriginalEditorReplayCoordinator.makeForTest(); coordinator.owner = model
            defer { coordinator.stopTestObservation() }
            model.connection.replace([.init()]); model.choose(session)
            try await eventually("offline owner did not wait") { model.stage == .waiting }
            try check(model.actualOperations.isEmpty, "offline operation dispatched")
            try await Task.sleep(for: .milliseconds(20))
            await NetworkMonitor.shared.setConnected(true)
            NotificationCenter.default.post(name: .otzariaAnnotationNetworkRestored, object: nil)
            try await eventually("network recovery did not resume") { model.stage == .waiting && model.actualOperations.count == 1 }
            try check(model.account === session, "network recovery fabricated a replacement session")
            try await coordinator.prepareForOriginalEditor()
        }

        await run("original_notbefore_reschedules_without_early_dispatch") {
            let model = AnnotationOriginalEditorReplayPresentation()
            let deadline = Int64(Date().timeIntervalSince1970) + 2
            model.connection.replace([.init(notBefore: deadline)]); model.choose(.init())
            try await eventually("future pending row not scheduled") { model.stage == .waiting && model.wakeTask != nil }
            try check(model.actualOperations.isEmpty, "future row dispatched immediately")
            while Int64(Date().timeIntervalSince1970) < deadline {
                try check(model.actualOperations.isEmpty, "row dispatched before original deadline")
                try await Task.sleep(for: .milliseconds(10))
            }
            try await eventually("eligible backoff did not wake") { model.stage == .waiting && model.actualOperations.count == 1 }
            try await model.closeAndWait()
        }

        await run("closing_cancels_scheduled_wake_and_late_resume") {
            let model = AnnotationOriginalEditorReplayPresentation()
            model.connection.replace([.init(notBefore: Int64(Date().timeIntervalSince1970) + 2)])
            model.choose(.init())
            try await eventually("wake not prepared") { model.wakeTask != nil }
            try await model.closeAndWait()
            model.resume()
            try await Task.sleep(for: .milliseconds(2200))
            try check(model.actualOperations.isEmpty && model.wakeTask == nil && model.stage == .closed,
                "retired owner dispatched after timer or late trigger")
        }

        await run("incompatible_editor_joins_startup_operation_and_durable_drain_before_sdk_stop") {
            let model = AnnotationOriginalEditorReplayPresentation(), presentation = model.presentation!
            let coordinator = AnnotationOriginalEditorReplayCoordinator.makeForTest(); coordinator.owner = model
            defer { coordinator.stopTestObservation() }
            let startup = Latch(), operation = Latch(), attempt = Attempt()
            attempt.nativeInvocationStarted = true; model.installAttempt = attempt
            model.startup = Task { await startup.wait() }
            model.operationGate = operation; model.connection.replace([.init()]); model.choose(.init())
            defer { Task { await startup.open(); await operation.open(); await attempt.history.writeGate.open() } }
            try await eventually("native operation not admitted") { model.operationEntered }
            let closing = Task { try await coordinator.prepareForOriginalEditor() }
            try await eventually("owner not closing") { model.stage == .closing }
            try check(coordinator.owner === model && presentation.closes == 0, "exclusive owner released before join")
            await startup.open()
            try await Task.sleep(for: .milliseconds(20))
            try check(presentation.closes == 0 && !model.operationReturned, "SDK Stop preceded original operation")
            await operation.open()
            try await eventually("operation did not return") { model.operationReturned }
            try check(presentation.closes == 0, "SDK Stop preceded admitted callback")
            attempt.history.publishNative()
            try await eventually("durable write not entered") { attempt.history.writeStarted }
            try check(presentation.closes == 0, "SDK Stop preceded durable outcome")
            await attempt.history.writeGate.open()
            try await closing.value
            try check(attempt.history.writeFinished && presentation.closes == 1
                && model.stage == .closed && coordinator.owner == nil, "joined close did not release exact owner")
        }

        await run("failed_original_stop_retains_authority_until_explicit_retry") {
            let model = AnnotationOriginalEditorReplayPresentation(), presentation = model.presentation!
            let coordinator = AnnotationOriginalEditorReplayCoordinator.makeForTest(); coordinator.owner = model
            defer { coordinator.stopTestObservation() }
            let session = AnytypeOriginalEditorAccountSession(); model.choose(session)
            try await eventually("owner not waiting") { model.stage == .waiting }
            presentation.failFirst = true
            do { try await coordinator.prepareForOriginalEditor(); throw CheckFailure(description: "failed Stop admitted another owner") }
            catch is CheckFailure { throw CheckFailure(description: "failed Stop admitted another owner") }
            catch { }
            try check(model.stage == .closeFailed && model.account === session && model.presentation === presentation
                && coordinator.owner === model && presentation.closes == 1, "failed Stop dropped original authority")
            do { try await coordinator.prepareForOriginalEditor(); throw CheckFailure(description: "implicit retry admitted") }
            catch is CheckFailure { throw CheckFailure(description: "implicit retry admitted") }
            catch { }
            try check(presentation.closes == 1 && presentation.retries == 0, "close retry happened automatically")
            model.close(retrying: true)
            try await eventually("explicit retry did not close") { model.stage == .closed }
            try await coordinator.prepareForOriginalEditor()
            try check(presentation.retries == 1 && coordinator.owner == nil && model.account == nil,
                "explicit retry did not release original ownership")
        }

        await run("cancelled_editor_waiter_does_not_cancel_owned_close_drain") {
            let model = AnnotationOriginalEditorReplayPresentation(), gate = Latch(), presentation = model.presentation!
            let coordinator = AnnotationOriginalEditorReplayCoordinator.makeForTest(); coordinator.owner = model
            defer { coordinator.stopTestObservation(); Task { await gate.open() } }
            model.operationGate = gate; model.connection.replace([.init()]); model.choose(.init())
            try await eventually("operation not entered") { model.operationEntered }
            let waiting = Task { try await coordinator.prepareForOriginalEditor() }
            try await eventually("close not requested") { model.stage == .closing }
            waiting.cancel()
            try check(presentation.closes == 0 && coordinator.owner === model, "cancelled UI detached retained close")
            await gate.open()
            try await waiting.value
            try check(model.operationReturned && presentation.closes == 1 && coordinator.owner == nil,
                "owned close was cancelled with the waiter")
        }

        await run("invalidated_real_session_is_closed_without_reconstructing_authority") {
            let model = AnnotationOriginalEditorReplayPresentation(), gate = ScanGate(), session = AnytypeOriginalEditorAccountSession()
            let presentation = model.presentation!
            model.connection.hold(scan: 2, gate: gate); model.choose(session)
            defer { gate.open() }
            try await eventually("final scan not held") { gate.isEntered }
            session.current = false; model.connection.replace([.init()]); model.resume(); gate.open()
            try await eventually("invalid account not closed") { model.stage == .closed }
            try check(model.actualOperations.isEmpty && presentation.closes == 1 && model.account == nil,
                "invalid authority reached a new dispatch")
            try check(try model.connection.snapshot().count == 1, "invalid account erased durable work")
        }

        await run("unadmitted_attempt_does_not_wait_for_a_callback_that_will_never_exist") {
            let model = AnnotationOriginalEditorReplayPresentation(), attempt = Attempt()
            model.installAttempt = attempt; model.connection.replace([.init()]); model.choose(.init())
            try await eventually("unadmitted preparation hung on native callback") { model.stage == .waiting }
            try check(!attempt.nativeInvocationStarted && attempt.history.native == nil
                && model.attempt == nil && model.actualOperations.count == 1, "unadmitted boundary became a native receipt")
            try await model.closeAndWait()
        }

        await run("failed_admitted_durable_write_retains_account_and_blocks_automatic_redispatch") {
            let model = AnnotationOriginalEditorReplayPresentation(), attempt = Attempt(), presentation = model.presentation!
            let session = AnytypeOriginalEditorAccountSession()
            attempt.nativeInvocationStarted = true; attempt.history.failWrite = true
            model.installAttempt = attempt; model.connection.replace([.init()]); model.choose(session)
            defer { Task { await attempt.history.writeGate.open() } }
            try await eventually("operation not entered") { model.operationReturned }
            attempt.history.publishNative(); await attempt.history.writeGate.open()
            try await eventually("durable failure did not retain a failed close") { model.stage == .closeFailed }
            for _ in 0..<5 { model.resume() }
            try await Task.sleep(for: .milliseconds(20))
            try check(model.account === session && model.presentation === presentation && presentation.closes == 0
                && model.actualOperations.count == 1 && model.attempt === attempt,
                "failed durable outcome was dropped or retried automatically")
        }

        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cases).write(to: directory.appendingPathComponent("CASES.json"))
        print(String(decoding: try encoder.encode(cases), as: UTF8.self))
        guard cases.count == 16, cases.allSatisfy({ $0.status == "PASS" }) else {
            throw CheckFailure(description: "Exact replay method controls failed; individual results retained")
        }
    }
}
