import Foundation
import Observation

final class ObservationSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() { lock.lock(); value += 1; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return value }
}
@MainActor
func observeUnavailableAction(_ f: Fixture, _ signal: ObservationSignal) -> (Bool, Bool) {
    withObservationTracking {
        (f.presentation.mayDiscardUnavailableDraft, f.presentation.hasUnconfirmedSave)
    } onChange: { signal.increment() }
}
@MainActor
func runObservation(_ name: String, _ c: Check) async throws {
    let kind = name.hasPrefix("pinkha") ? "pinkha" : name.contains("first") ? "notebook-first" : "notebook-saved"
    let f = try Fixture(kind)
    try f.admit()
    if let model = f.notebook, kind == "notebook-saved" {
        c.expect(await drain { model.fixtureOpeningFinished }, "original opening finished")
    }
    let signal = ObservationSignal()
    if kind == "pinkha" {
        let model = f.pinkha!
        model.save()
        c.expect(await drain { model.mount!.saveCount == 1 }, "original Pinkha task awaits its exact mount")
        f.invalidate()
        let event = f.workspace.source.event
        let before = observeUnavailableAction(f, signal)
        c.expect(!before.0 && before.1, "disabled original saving state and pending warning were observed")
        c.expect(signal.count == 0, "no unrelated observation event")
        if name == "pinkha-success" { model.mount!.completeSuccess() }
        else { model.mount!.completeFailure() }
        c.expect(await drain { model.operation == nil }, "original save-task defer completed")
        c.expect(signal.count > 0, "captured original stage invalidated the observed action")
        c.expect(f.presentation.mayDiscardUnavailableDraft, "action re-enables after original task drains")
        c.expect(f.presentation.hasUnconfirmedSave == (name == "pinkha-failure"),
                 "warning reads actual original outcome after stage notification")
        c.expect(f.workspace.source.event == event && !f.presentation.isOwnerCurrent,
                 "no new owner publication or unrelated render was needed")
        f.assertRetained(c)
    } else if name.hasSuffix("drain") {
        let model = f.notebook!
        model.save()
        c.expect(await drain { model.session.saveCount == 1 }, "original Notebook host task admitted")
        f.invalidate()
        let event = f.workspace.source.event
        let before = observeUnavailableAction(f, signal)
        c.expect(!before.0 && before.1, "busy pending original session state was observed")
        c.expect(signal.count == 0, "observation starts without a parent owner change")
        model.session.completeActualFixtureReceipt()
        c.expect(await drain { model.fixtureSaveFinished }, "original host operation and receipt delivered")
        c.expect(signal.count > 0, "original observable session/host fields invalidate action")
        c.expect(f.presentation.mayDiscardUnavailableDraft && !f.presentation.hasUnconfirmedSave,
                 "same action re-enables and clears warning after delivery")
        c.expect(f.workspace.source.event == event && !f.presentation.isOwnerCurrent,
                 "same unavailable owner retained throughout update")
        f.assertRetained(c)
    } else {
        let model = f.notebook!
        f.invalidate()
        if name == "notebook-save-ack" { model.session.hasUnacknowledgedSave = true }
        else { model.session.hasUnacknowledgedCreation = true }
        let event = f.workspace.source.event
        let before = observeUnavailableAction(f, signal)
        c.expect(!before.0 && before.1, "specific unresolved original flag was observed")
        c.expect(signal.count == 0, "no initial observer callback")
        if name == "notebook-save-ack" { model.session.hasUnacknowledgedSave = false }
        else { model.session.hasUnacknowledgedCreation = false }
        c.expect(signal.count > 0, "the exact source-declared observable flag invalidated the action")
        c.expect(f.presentation.mayDiscardUnavailableDraft && !f.presentation.hasUnconfirmedSave,
                 "captured action reflects resolution with no remount")
        c.expect(f.workspace.source.event == event && !f.presentation.isOwnerCurrent,
                 "mapping event and original invalidation latch remained unchanged")
        f.assertRetained(c)
    }
}
@main struct UnavailableActionObservationControls {
    @MainActor static func main() async {
        let name = CommandLine.arguments[1]
        let c = Check()
        do { try await runObservation(name, c) }
        catch { c.expect(false, "unexpected error: \(error)") }
        let data = try! JSONSerialization.data(withJSONObject:
            ["case":name,"status":c.failures.isEmpty ? "PASS" : "FAIL",
             "assertions":c.assertions,"failures":c.failures] as [String:Any], options:[.sortedKeys])
        print(String(decoding:data,as:UTF8.self))
        exit(c.failures.isEmpty ? 0 : 1)
    }
}
