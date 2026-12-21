import Foundation

@main struct MiniAppsLifetimeChecks {
    @MainActor static func main() throws {
        let center = NotificationCenter.default
        let probe = OtzariaMiniAppsCoordinator.shared
        var candidateResults: [[String: Any]] = []
        var baselineResults: [[String: Any]] = []

        func record(_ name: String, _ passed: Bool) {
            candidateResults.append(["name": name, "passed": passed])
        }
        func fixture() -> (UIScene, UIWindow, UITextView) {
            let scene = UIScene()
            let window = UIWindow(scene: scene)
            return (scene, window, UITextView(window: window))
        }
        func action(_ h: any MiniAppsMenuHarness, _ view: UITextView) -> UIAction {
            h.action(textView: view, sourceText: "אבגדהוזחט", sourceRange: view.selectedRange)
        }
        let events: [(String, Notification.Name, Bool)] = [
            ("scene_deactivated", UIScene.willDeactivateNotification, true),
            ("scene_disconnected", UIScene.didDisconnectNotification, true),
            ("window_resigned_key", UIWindow.didResignKeyNotification, false),
            ("window_hidden", UIWindow.didBecomeHiddenNotification, false),
        ]

        // The unmodified PR138 source must demonstrate the four concrete gaps.
        for (label, name, isScene) in events {
            let h = Baseline.Coordinator()
            let (scene, window, view) = fixture()
            let oldAction = action(h, view)
            probe.dispatched.removeAll()
            center.post(name: name, object: isScene ? scene as AnyObject : window as AnyObject)
            oldAction.invoke()
            baselineResults.append(["name": label, "stale_dispatch_reproduced":
                h.current && probe.dispatched.count == 1])
            h.retire()
        }

        for (label, name, isScene) in events {
            let h = Candidate.Coordinator()
            let (scene, window, view) = fixture()
            let oldAction = action(h, view)
            probe.dispatched.removeAll()
            center.post(name: name, object: isScene ? scene as AnyObject : window as AnyObject)
            // Identity and source bytes are unchanged, as after a scene/window
            // leaves and returns. Repeated invocation must not revive this menu.
            oldAction.invoke(); oldAction.invoke()
            record(label + "_old_action_stays_retired", !h.current && probe.dispatched.isEmpty)
            let fresh = action(h, view)
            fresh.invoke()
            let freshSucceeded = h.current && probe.dispatched.count == 1
            oldAction.invoke()
            record(label + "_fresh_menu_only", freshSucceeded && probe.dispatched.count == 1)
            h.retire()
        }

        for (label, name, isScene) in events {
            let h = Candidate.Coordinator()
            let (_, _, view) = fixture()
            let (otherScene, otherWindow, _) = fixture()
            let original = action(h, view)
            probe.dispatched.removeAll()
            center.post(name: name, object: isScene ? otherScene as AnyObject : otherWindow as AnyObject)
            original.invoke()
            record(label + "_other_owner_isolated", h.current && probe.dispatched.count == 1)
            h.retire()
        }

        do {
            let h = Candidate.Coordinator()
            let (_, _, view) = fixture()
            probe.dispatched.removeAll()
            action(h, view).invoke()
            let dispatched = probe.dispatched.first
            record("present_without_annotation_source", h.current && probe.dispatched.count == 1
                && dispatched?.sourceText == "אבגדהוזחט" && dispatched?.range == view.selectedRange
                && dispatched?.reader === h.originalReader && dispatched?.textView === view)
            h.retire()
        }
        do {
            let h = Candidate.Coordinator()
            let (_, _, view) = fixture()
            let first = action(h, view)
            let second = action(h, view)
            probe.dispatched.removeAll()
            first.invoke(); second.invoke()
            record("replacement_menu_rejects_old_action", h.current && probe.dispatched.count == 1)
            h.retire()
            second.invoke()
            record("explicit_retirement_cancels_subscriptions", !h.current && h.observerCount == 0
                && probe.dispatched.count == 1)
        }
        do {
            let h = Candidate.Coordinator()
            let (oldScene, oldWindow, oldView) = fixture()
            _ = action(h, oldView)
            let (_, _, newView) = fixture()
            let newAction = action(h, newView)
            for (_, name, isScene) in events {
                center.post(name: name, object: isScene ? oldScene as AnyObject : oldWindow as AnyObject)
            }
            probe.dispatched.removeAll()
            newAction.invoke()
            record("prior_owner_events_do_not_retire_replacement", h.current
                && h.observerCount == 4 && probe.dispatched.count == 1)
            h.retire()
        }
        for (name, window) in [("missing_window", nil as UIWindow?),
                                ("missing_scene", UIWindow(scene: nil))] {
            let h = Candidate.Coordinator()
            let view = UITextView(window: window)
            probe.dispatched.removeAll()
            action(h, view).invoke()
            record(name + "_capture_retired", !h.current && h.observerCount == 0
                && probe.dispatched.isEmpty)
        }

        let failures = candidateResults.filter { ($0["passed"] as? Bool) != true }
        let reproduced = baselineResults.allSatisfy { ($0["stale_dispatch_reproduced"] as? Bool) == true }
        let result: [String: Any] = [
            "scope": "Exact source MiniApps capture/action/lifetime component; UIKit dispatch ports",
            "notification_center": "Apple Foundation", "publisher": "Apple Combine",
            "baseline_defects_reproduced": baselineResults, "baseline_reproduction_passed": reproduced,
            "candidate_checks": candidateResults, "candidate_passed": candidateResults.count - failures.count,
            "candidate_failed": failures.count, "app_ui_acceptance": "NOT_RUN",
            "miniapps44": "NOT_RUN", "share55": "NOT_RUN", "sdk_pin_changed": false,
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        guard reproduced && failures.isEmpty else { exit(1) }
    }
}
