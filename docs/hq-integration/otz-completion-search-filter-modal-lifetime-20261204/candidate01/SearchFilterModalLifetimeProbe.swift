
import Foundation

@MainActor private final class Events {
    var names: [String] = []
    var toolbarReceivers: [ObjectIdentifier] = []
}
@MainActor private final class SessionBoundary {
    let events: Events
    var selectedBookIds: Set<Int> {
        didSet { events.names.append("session") }
    }
    init(events: Events) { self.events = events; selectedBookIds = [99] }
}
@MainActor private final class ModelBoundary {
    let events: Events
    var selectedBookIds: Set<Int> = [99]
    init(events: Events) { self.events = events }
    func setSelectedBooks(_ ids: Set<Int>) {
        selectedBookIds = ids
        events.names.append("model")
    }
}
@MainActor private final class ControllerBoundary {
    var onSelectionChanged: ((Set<Int>) -> Void)?
}
@MainActor private final class CoordinatorBoundary {
    // Preserve the original coordinator's non-owning reverse links.
    weak var filterVC: ControllerBoundary?
    weak var host: HostBoundary?
    let events: Events
    init(events: Events) { self.events = events }
    func updateToolbar(in controller: ControllerBoundary) {
        events.names.append("toolbar")
        events.toolbarReceivers.append(ObjectIdentifier(controller))
    }
}
@MainActor private struct ContextBoundary {
    let coordinator: CoordinatorBoundary
}
@MainActor private final class HostBoundary {
    let controller: ControllerBoundary
    let coordinator: CoordinatorBoundary
    init(controller: ControllerBoundary, coordinator: CoordinatorBoundary) {
        self.controller = controller
        self.coordinator = coordinator
    }
}
@MainActor private final class WeakController {
    weak var value: ControllerBoundary?
    init(_ value: ControllerBoundary) { self.value = value }
}

@MainActor private func makeHost(
    session: SessionBoundary, viewModel: ModelBoundary, events: Events
) -> HostBoundary {
    let filterVC = ControllerBoundary()
    let coordinator = CoordinatorBoundary(events: events)
    let context = ContextBoundary(coordinator: coordinator)
        filterVC.onSelectionChanged = { [weak filterVC] ids in
            guard let filterVC else { return }
            session.selectedBookIds = ids
            viewModel.setSelectedBooks(ids)
            context.coordinator.updateToolbar(in: filterVC)
        }
    let host = HostBoundary(controller: filterVC, coordinator: coordinator)
    coordinator.filterVC = filterVC
    coordinator.host = host
    return host
}

// Only used after observing a failing baseline fixture. It releases the
// disposable fixture cycle; it is not part of the production fix or an oracle.
@MainActor private func releaseBaselineFixture(_ observed: WeakController) {
    observed.value?.onSelectionChanged = nil
}

@main private enum ModalLifetimeChecks {
    @MainActor static func main() {
        var passed = 0
        var failed = 0
        func check(_ condition: Bool, _ name: String) {
            if condition { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        }
        let selections: [Set<Int>] = [[], [7], [7, 9], [11, 22, 33]]
        for (index, ids) in selections.enumerated() {
            let events = Events()
            let session = SessionBoundary(events: events)
            let model = ModelBoundary(events: events)
            var host: HostBoundary? = makeHost(session: session, viewModel: model, events: events)
            let observed = WeakController(host!.controller)
            let receiver = ObjectIdentifier(host!.controller)
            host!.controller.onSelectionChanged?(ids)
            check(session.selectedBookIds == ids, "live-\(index).session-values")
            check(model.selectedBookIds == ids, "live-\(index).model-values")
            check(events.names == ["session", "model", "toolbar"], "live-\(index).original-effect-order")
            check(events.toolbarReceivers == [receiver], "live-\(index).same-toolbar-controller")
            withExtendedLifetime(host) {
                check(observed.value != nil, "live-\(index).legitimate-host-retains-controller")
            }
            host = nil
            check(observed.value == nil, "live-\(index).last-host-owner-releases-controller")
            releaseBaselineFixture(observed)
        }
        do {
            let events = Events()
            let session = SessionBoundary(events: events)
            let model = ModelBoundary(events: events)
            var host: HostBoundary? = makeHost(session: session, viewModel: model, events: events)
            let observed = WeakController(host!.controller)
            var additionalOwner: ControllerBoundary? = host!.controller
            host = nil
            withExtendedLifetime(additionalOwner) {
                check(observed.value != nil, "additional-owner.retains-controller")
            }
            additionalOwner!.onSelectionChanged?([7, 9])
            check(session.selectedBookIds == [7, 9] && model.selectedBookIds == [7, 9]
                  && events.names == ["session", "model", "toolbar"],
                  "additional-owner.live-callback-preserved")
            additionalOwner = nil
            check(observed.value == nil, "additional-owner.last-owner-releases-controller")
            releaseBaselineFixture(observed)
        }
        for (index, ids) in selections.enumerated() {
            let events = Events()
            let session = SessionBoundary(events: events)
            let model = ModelBoundary(events: events)
            var host: HostBoundary? = makeHost(session: session, viewModel: model, events: events)
            let observed = WeakController(host!.controller)
            var detached = host!.controller.onSelectionChanged
            host = nil
            check(observed.value == nil, "detached-\(index).callback-does-not-own-controller")
            detached?(ids)
            check(session.selectedBookIds == [99], "detached-\(index).session-unchanged")
            check(model.selectedBookIds == [99], "detached-\(index).model-unchanged")
            check(events.names.isEmpty, "detached-\(index).no-stale-toolbar-or-model-effects")
            detached = nil
            releaseBaselineFixture(observed)
        }
        print("SUMMARY pass=\(passed) fail=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
