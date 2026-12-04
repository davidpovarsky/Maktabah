#!/usr/bin/env python3
"""Exercise the original modal callback's Swift ARC ownership and live effects.

The stored callback declaration and callback assignment are copied verbatim.
Controller, host, session and coordinator receivers are explicit in-memory
boundaries. This proves that callback's reference graph, not UIKit controller
lifecycle, SwiftUI integration or the production session/model implementations.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import time

SOURCE = pathlib.Path("Source/Features/Search/iOS/iOSSearchFilterViewController.swift")

HARNESS = r'''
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
__PROPERTY__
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
__ASSIGNMENT__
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
'''

def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def original_declarations(source):
    patterns = {
        "callbackProperty": r"(?m)^    var onSelectionChanged: \(\(Set<Int>\) -> Void\)\?$",
        "callbackAssignment": r"(?ms)^        filterVC\.onSelectionChanged = .*?^        \}",
    }
    result = {}
    for role, pattern in patterns.items():
        matches = list(re.finditer(pattern, source))
        if len(matches) != 1:
            raise ValueError("Expected one original declaration: " + role)
        match = matches[0]
        result[role] = {
            "line": source[:match.start()].count("\n") + 1,
            "sha256": hashlib.sha256(match.group().encode()).hexdigest(),
            "text": match.group(),
        }
    return result

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--module-cache", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    output = args.out.resolve()
    output.mkdir(parents=True, exist_ok=False)
    args.module_cache.mkdir(parents=True, exist_ok=True)
    started = time.time()
    rc = 2
    result = {
        "scope": "verbatim original modal callback ownership and live-effect ordering",
        "boundary": "explicit controller/host/session/coordinator receivers; Swift ARC only",
        "noExecution": ["UIKit", "SwiftUI lifecycle", "production session/model implementations", "engine", "storage"],
    }
    try:
        source_path = args.root.resolve() / SOURCE
        declarations = original_declarations(source_path.read_text(encoding="utf-8"))
        result["originalDeclarations"] = declarations
        generated = (HARNESS.replace("__PROPERTY__", declarations["callbackProperty"]["text"])
                            .replace("__ASSIGNMENT__", declarations["callbackAssignment"]["text"]))
        probe = output / "SearchFilterModalLifetimeProbe.swift"
        probe.write_text(generated, encoding="utf-8")
        inputs = [
            {"path": str(path), "sha256": sha256(path)}
            for path in [source_path, pathlib.Path(__file__).resolve(), probe]
        ]
        (output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
        version = subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, timeout=10)
        (output / "swift-version.txt").write_text(version.stdout + version.stderr)
        result["swiftVersionRC"] = version.returncode
        binary = output / "search-filter-modal-lifetime-checks"
        command = [
            "/usr/bin/nice", "-n", "10", str(args.swiftc), "-j1",
            "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-module-cache-path", str(args.module_cache.resolve()),
            str(probe), "-o", str(binary),
        ]
        (output / "COMMAND.json").write_text(json.dumps(command, indent=2) + "\n")
        compiled = subprocess.run(command, capture_output=True, text=True, timeout=90)
        (output / "compile.stdout").write_text(compiled.stdout)
        (output / "compile.stderr").write_text(compiled.stderr)
        result["compileRC"] = compiled.returncode
        if compiled.returncode == 0:
            ran = subprocess.run([str(binary)], capture_output=True, text=True, timeout=15)
            (output / "run.stdout").write_text(ran.stdout)
            (output / "run.stderr").write_text(ran.stderr)
            result["runRC"] = ran.returncode
            summaries = re.findall(r"^SUMMARY pass=(\d+) fail=(\d+)$", ran.stdout, re.M)
            if len(summaries) != 1:
                raise ValueError("Expected one actual runtime summary")
            result["passed"], result["failed"] = map(int, summaries[0])
            result["inputHashesUnchanged"] = all(sha256(pathlib.Path(row["path"])) == row["sha256"] for row in inputs)
            rc = ran.returncode if result["inputHashesUnchanged"] else 2
        else:
            rc = compiled.returncode
    except Exception as error:
        result["exception"] = str(error)
    finally:
        result["durationSeconds"] = round(time.time() - started, 6)
        result["harnessRC"] = rc
        (output / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps({k: v for k, v in result.items() if k != "originalDeclarations"}, ensure_ascii=False))
    return rc

if __name__ == "__main__":
    sys.exit(main())
