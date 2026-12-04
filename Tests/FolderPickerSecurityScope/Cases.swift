import Foundation
import Darwin

@MainActor
struct Checks {
    var rows: [[String: Any]] = []
    mutating func check(_ name: String, _ condition: Bool, _ actual: Any = "") {
        rows.append(["name": name, "passed": condition, "actual": String(describing: actual)])
    }
}

func count(_ url: URL, _ key: String) -> Int {
    url.absoluteString.withCString { u in key.withCString { Int(FPCount(u, $0)) } }
}
func configure(_ url: URL, _ granted: Bool = true) {
    url.absoluteString.withCString { FPConfigure($0, granted ? 1 : 0) }
}
func mark(_ label: String, _ url: URL) {
    url.absoluteString.withCString { u in label.withCString { FPMark($0, u) } }
}
func snapshot() -> [String: Any] {
    let data = Data(String(cString: FPSnapshotJSON()).utf8)
    return (try! JSONSerialization.jsonObject(with: data)) as! [String: Any]
}
func validations(_ url: URL) -> [[String: Any]] {
    (snapshot()["events"] as! [[String: Any]]).filter {
        $0["kind"] as? String == "validate" && $0["url"] as? String == url.absoluteString
    }
}
func activeValues(_ url: URL) -> [Int] { validations(url).map { $0["active"] as! Int } }

@MainActor
final class Outcome {
    var calls = 0
    var kind = "unreturned"
    var url: URL?
    var callbackActive = -1
}

@MainActor
func invoke(_ url: URL, _ resolution: AppConfig.MigrationResolution = .ask) -> Outcome {
    let outcome = Outcome()
    SettingsActions.chooseAnnotationsAndResultsFolder(resolution: resolution, retryURL: url) { result in
        outcome.calls += 1
        outcome.callbackActive = count(url, "active")
        switch result {
        case .success(let picked):
            outcome.kind = "success"; outcome.url = picked
        case .failure(let error):
            if let storage = error as? StorageError {
                switch storage {
                case .invalidDirectory: outcome.kind = "invalidDirectory"
                case .cannotAccessSecurityScope: outcome.kind = "cannotAccessSecurityScope"
                case .collision(let retained): outcome.kind = "collision"; outcome.url = retained
                case .downloadTimeout: outcome.kind = "downloadTimeout"
                }
            } else if let fixture = error as? FixtureFailure {
                switch fixture {
                case .bootstrap: outcome.kind = "bootstrap"
                case .migration: outcome.kind = "migration"
                }
            } else { outcome.kind = "other:\(error)" }
        case nil: outcome.kind = "cancelled"
        }
        mark("completion-\(outcome.kind)", url)
    }
    return outcome
}

@main
struct FolderPickerScopeControls {
    @MainActor
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4 else { exit(2) }
        let mode = args[1], output = URL(fileURLWithPath: args[2])
        let root = URL(fileURLWithPath: args[3], isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let aPath = root.appendingPathComponent("selected-a").path
        let bPath = root.appendingPathComponent("independent-b").path
        try fm.createDirectory(atPath: aPath, withIntermediateDirectories: true)
        try fm.createDirectory(atPath: bPath, withIntermediateDirectories: true)
        let a = URL(fileURLWithPath: aPath)
        let b = URL(fileURLWithPath: bPath)
        let missing = URL(fileURLWithPath: root.appendingPathComponent("missing").path)
        let file = root.appendingPathComponent("ordinary-file")
        try Data("fixture ordinary text".utf8).write(to: file)
        var checks = Checks()
        guard root.path.withCString({ FPInstall($0) }) == 1 else {
            try Data("{\"setup_error\":\"recorder install failed\"}\n".utf8).write(to: output)
            exit(2)
        }
        for url in [a, b, missing, file] { configure(url) }
        let picker = UIDocumentPickerViewController()

        if mode == "qualify" {
            checks.check("Foundation start reports controlled success", a.startAccessingSecurityScopedResource())
            checks.check("Swift URL start reaches recorder once", count(a, "starts") == 1, count(a, "starts"))
            checks.check("per-URL active grant recorded", count(a, "active") == 1, count(a, "active"))
            var directory: ObjCBool = false
            checks.check("original FileManager sees actual directory", fm.fileExists(atPath: a.path, isDirectory: &directory) && directory.boolValue)
            checks.check("Swift FileManager query reaches recorder", activeValues(a) == [1], activeValues(a))
            checks.check("another URL receives no implicit grant", count(b, "active") == 0)
            a.stopAccessingSecurityScopedResource()
            checks.check("Swift URL stop reaches recorder", count(a, "stops") == 1 && count(a, "active") == 0)
            configure(b, false)
            checks.check("Foundation start exposes controlled denial", !b.startAccessingSecurityScopedResource())
            checks.check("denied start never increments ownership", count(b, "attempts") == 1 && count(b, "starts") == 0 && count(b, "active") == 0)
            directory = true
            checks.check("original FileManager still reports missing path", !fm.fileExists(atPath: missing.path, isDirectory: &directory))
            directory = true
            checks.check("original FileManager distinguishes a regular file", fm.fileExists(atPath: file.path, isDirectory: &directory) && !directory.boolValue)
            checks.check("invalid destinations are observed separately", validations(missing).count == 1 && validations(file).count == 1)
        } else if mode == "delegate-success" || mode == "delegate-multiple" || mode == "delegate-repeated" {
            var picked: [URL] = [], inside: [Int] = [], cancels = 0
            let coordinator = DocumentPickerCoordinator(onPick: {
                picked.append($0); inside.append(count($0, "active")); mark("pick", $0)
            }, onCancel: { cancels += 1 })
            if mode == "delegate-repeated" {
                for url in [a, b, a] { coordinator.documentPicker(picker, didPickDocumentsAt: [url]) }
            } else {
                coordinator.documentPicker(picker, didPickDocumentsAt: mode == "delegate-multiple" ? [a, b] : [a])
            }
            let expected = mode == "delegate-repeated" ? [a, b, a] : [a]
            checks.check("original onPick receives selected URL order", picked == expected, picked)
            checks.check("each callback has exactly its own active picker grant", inside == Array(repeating: 1, count: expected.count), inside)
            checks.check("successful selection never cancels", cancels == 0 && ReusableFunc.alerts.isEmpty)
            checks.check("all picker acquisitions are released on return", count(a, "active") == 0 && count(b, "active") == 0)
            checks.check("a has one stop per successful selection", count(a, "stops") == expected.filter { $0 == a }.count, count(a, "stops"))
            checks.check("b has one stop per successful selection", count(b, "stops") == expected.filter { $0 == b }.count, count(b, "stops"))
            checks.check("unselected second URL is not acquired", mode != "delegate-multiple" || count(b, "attempts") == 0)
        } else if ["delegate-denied", "delegate-empty", "delegate-cancel"].contains(mode) {
            var picks = 0, cancels = 0
            configure(a, false)
            let coordinator = DocumentPickerCoordinator(onPick: { _ in picks += 1 }, onCancel: { cancels += 1 })
            if mode == "delegate-cancel" { coordinator.documentPickerWasCancelled(picker) }
            else { coordinator.documentPicker(picker, didPickDocumentsAt: mode == "delegate-empty" ? [] : [a]) }
            checks.check("failed or cancelled pick never dispatches onPick", picks == 0)
            checks.check("original cancellation occurs once", cancels == 1, cancels)
            checks.check("no unowned stop", count(a, "stops") == 0 && count(a, "underflow") == 0)
            checks.check("no retained access", count(a, "active") == 0)
            checks.check("only denial attempts acquisition", count(a, "attempts") == (mode == "delegate-denied" ? 1 : 0))
            checks.check("denial preserves original alert", mode == "delegate-denied" ?
                (ReusableFunc.alerts.count == 1 && ReusableFunc.alerts[0].0 == "Access Denied" && ReusableFunc.alerts[0].1 == "Cannot access the selected folder.") :
                ReusableFunc.alerts.isEmpty)
        } else if mode == "reentrant-same" || mode == "reentrant-distinct" {
            let second = mode == "reentrant-same" ? a : b
            var innerDepth = -1, outerAfterInner = -1, innerAfter = -1
            let inner = DocumentPickerCoordinator(onPick: {
                innerDepth = count($0, "active")
                mark("inner-pick", $0)
            })
            let outer = DocumentPickerCoordinator(onPick: { url in
                mark("outer-pick", url)
                inner.documentPicker(picker, didPickDocumentsAt: [second])
                outerAfterInner = count(a, "active")
                innerAfter = count(second, "active")
            })
            outer.documentPicker(picker, didPickDocumentsAt: [a])
            checks.check("nested callback has independent acquisition", innerDepth == (second == a ? 2 : 1), innerDepth)
            checks.check("nested release preserves outer grant", outerAfterInner == 1, outerAfterInner)
            checks.check("nested destination does not leak", innerAfter == (second == a ? 1 : 0), innerAfter)
            checks.check("outer return releases its own grant", count(a, "active") == 0 && count(b, "active") == 0)
            checks.check("each nested acquisition is matched", count(a, "starts") == count(a, "stops") && count(b, "starts") == count(b, "stops"))
        } else if mode == "independent-owner" {
            checks.check("independent owner obtains grant", a.startAccessingSecurityScopedResource())
            var inside = -1
            let coordinator = DocumentPickerCoordinator(onPick: { inside = count($0, "active") })
            coordinator.documentPicker(picker, didPickDocumentsAt: [a])
            checks.check("picker callback is nested in independent ownership", inside == 2, inside)
            checks.check("picker release leaves independent owner alive", count(a, "active") == 1, count(a, "active"))
            mark("independent-owner-stop", a)
            a.stopAccessingSecurityScopedResource()
            checks.check("final independent release reaches zero", count(a, "active") == 0, count(a, "active"))
            checks.check("independent and picker stops match", count(a, "starts") == 2 && count(a, "stops") == 2)
        } else if mode == "callback-helper-success" {
            var outcome: Outcome?
            var afterHelper = -1
            let coordinator = DocumentPickerCoordinator(onPick: { url in
                outcome = invoke(url)
                afterHelper = count(url, "active")
            })
            coordinator.documentPicker(picker, didPickDocumentsAt: [a])
            checks.check("original chooser completes success once", outcome?.calls == 1 && outcome?.kind == "success" && outcome?.url == a)
            checks.check("helper validates while holding its own nested grant", activeValues(a) == [2], activeValues(a))
            checks.check("memory bootstrap and bookmark see nested helper grant", Ports.observed.count == 2 && Ports.observed.allSatisfy { $0.2 == 2 }, Ports.observed)
            checks.check("helper release retains picker through synchronous completion", outcome?.callbackActive == 1 && afterHelper == 1)
            checks.check("callback return balances both acquisitions", count(a, "starts") == 2 && count(a, "stops") == 2 && count(a, "active") == 0)
            checks.check("original successful tree refresh occurs once", Ports.treeCalls == 1 && Ports.bookmarkCalls == 1)
        } else if mode == "retained-keep" || mode == "retained-overwrite" {
            Ports.collision = true
            var retained: URL?
            var first: Outcome?
            let coordinator = DocumentPickerCoordinator(onPick: { url in
                first = invoke(url); retained = first?.url
            })
            coordinator.documentPicker(picker, didPickDocumentsAt: [a])
            checks.check("original collision outcome retains exact selected URL", first?.calls == 1 && first?.kind == "collision" && retained == a)
            checks.check("collision returns without leaked picker grant", count(a, "active") == 0, count(a, "active"))
            checks.check("collision never bookmarks or rebuilds tree", Ports.bookmarkCalls == 0 && Ports.treeCalls == 0)
            // Keep the same retained value but explicitly remove any BASELINE leaked
            // recorder grant. This is fixture cleanup AFTER the failed balance check,
            // never a product fix. Retry must not be accidentally rescued by that leak.
            mark("fixture-drain-before-retry", a)
            while count(a, "active") > 0 { a.stopAccessingSecurityScopedResource() }
            checks.check("retry begins with zero external destination grants", count(a, "active") == 0)
            checks.check("another URL's grant cannot count for selected destination", b.startAccessingSecurityScopedResource() && count(a, "active") == 0 && count(b, "active") == 1)
            let validationCount = validations(a).count
            mark("retry-zero-boundary", a)
            Ports.collision = false
            let second = invoke(retained!, mode == "retained-keep" ? .keepDestination : .overwriteDestination)
            checks.check("original retained-URL retry completes once", second.calls == 1 && second.kind == "success" && second.url == retained)
            checks.check("retry validation is inside its own acquired scope", Array(activeValues(a).dropFirst(validationCount)) == [1], activeValues(a))
            checks.check("retry completion occurs after helper release", second.callbackActive == 0 && count(a, "active") == 0)
            checks.check("retry cannot release the unrelated owner's grant", count(b, "active") == 1 && count(b, "stops") == 0)
            checks.check("retry publishes bookmark and tree once", Ports.bookmarkCalls == 1 && Ports.treeCalls == 1)
            b.stopAccessingSecurityScopedResource()
        } else if mode == "chooser-cancel" {
            var calls = 0, nilResult = false
            SettingsActions.chooseAnnotationsAndResultsFolder { result in calls += 1; nilResult = result == nil }
            checks.check("original chooser cancellation returns nil once", calls == 1 && nilResult)
            checks.check("only unmounted panel port is invoked", Ports.panelCalls == 1)
            checks.check("cancel has no access or storage callback", count(a, "attempts") == 0 && Ports.bootstrapCalls == 0 && Ports.treeCalls == 0)
        } else {
            let target = mode == "helper-invalid" || mode == "helper-denied-invalid" ? missing :
                         mode == "helper-file" ? file : a
            if mode == "helper-denied" || mode == "helper-denied-invalid" { configure(target, false) }
            if mode == "helper-same-folder" { Ports.oldURL = target }
            if mode == "helper-migration" || mode == "helper-migration-failure" { Ports.oldURL = b }
            if mode == "helper-bootstrap-failure" { Ports.bootstrapFailure = true }
            if mode == "helper-migration-failure" { Ports.migrationFailure = true }
            checks.check("direct helper starts with zero destination grants", count(target, "active") == 0)
            let outcome = invoke(target)
            let expected: String
            switch mode {
            case "helper-denied", "helper-denied-invalid": expected = "cannotAccessSecurityScope"
            case "helper-invalid", "helper-file": expected = "invalidDirectory"
            case "helper-bootstrap-failure": expected = "bootstrap"
            case "helper-migration-failure": expected = "migration"
            case "helper-success", "helper-same-folder", "helper-migration": expected = "success"
            default:
                try Data("{\"setup_error\":\"unknown test mode\"}\n".utf8).write(to: output); _ = FPUninstall(); exit(2)
            }
            let denied = expected == "cannotAccessSecurityScope"
            let invalid = expected == "invalidDirectory"
            checks.check("original completion returns once", outcome.calls == 1, outcome.calls)
            checks.check("expected result and deliberate denied-invalid precedence", outcome.kind == expected, outcome.kind)
            checks.check("helper owns its validation or denies before validation",
                         activeValues(target) == (denied ? [] : [1]), activeValues(target))
            checks.check("one acquisition attempt reaches actual Foundation call", count(target, "attempts") == 1, count(target, "attempts"))
            checks.check("each successful helper acquisition is released", count(target, "starts") == (denied ? 0 : 1) && count(target, "stops") == (denied ? 0 : 1))
            checks.check("completion returns with no retained helper grant", outcome.callbackActive == 0 && count(target, "active") == 0)
            checks.check("refusal cannot reach bootstrap", (!denied && !invalid) || Ports.bootstrapCalls == 0)
            checks.check("only successful original result refreshes tree", Ports.treeCalls == (expected == "success" ? 1 : 0), Ports.treeCalls)
            if mode == "helper-same-folder" {
                checks.check("same folder retains original early return", Ports.bootstrapCalls == 0 && Ports.migrationCalls == 0 && Ports.bookmarkCalls == 0)
            } else if expected == "success" {
                checks.check("original callback chain bookmarks once", Ports.bootstrapCalls == 1 && Ports.bookmarkCalls == 1)
            } else {
                checks.check("failure never saves a bookmark", Ports.bookmarkCalls == 0)
            }
            if mode == "helper-migration" || mode == "helper-migration-failure" {
                checks.check("original mutation closure dispatches the declared migration port once", Ports.migrationCalls == 1 && Ports.migrations.count == 1)
                checks.check("migration port preserves source and destination", Ports.migrations.first?.0 == b && Ports.migrations.first?.1 == target)
                checks.check("migration port executes under helper ownership", Ports.observed.filter { $0.0 == "migration-port" }.map { $0.2 } == [1])
            }
        }

        // Snapshot product observations first; the following drain is test cleanup only.
        let productTrace = snapshot()
        for url in [a, b, missing, file] {
            mark("fixture-terminal-drain", url)
            while count(url, "active") > 0 { url.stopAccessingSecurityScopedResource() }
            checks.check("no underflow for \(url.lastPathComponent)", count(url, "underflow") == 0, count(url, "underflow"))
        }
        let terminalTrace = snapshot()
        checks.check("public-method recorder restores original implementations", FPUninstall() == 1)
        let failures = checks.rows.filter { !($0["passed"] as! Bool) }.count
        let result: [String: Any] = ["mode":mode, "checks":checks.rows,
            "passed":checks.rows.count - failures, "failed":failures,
            "product_trace":productTrace, "terminal_trace":terminalTrace,
            "ports":["bootstrap":Ports.bootstrapCalls,"migration":Ports.migrationCalls,
                     "bookmark":Ports.bookmarkCalls,"tree":Ports.treeCalls,"panel":Ports.panelCalls],
            "boundary":"API recorder Boolean grants only; no kernel grant, migration, database, provider, UIKit presentation or App execution"]
        try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]).write(to: output)
        print("\(mode): \(checks.rows.count-failures) PASS / \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
