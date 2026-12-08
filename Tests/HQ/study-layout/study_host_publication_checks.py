#!/usr/bin/env python3
"""Matched original Study host presentation/action component proof.

The whole controller, repository and data/preferences sources are compiled.
Original host conditions and action closures are exported verbatim. Projection
of View-builder branches, reader/provider delivery and navigation are explicit
boundaries. This is not rendered UI, real-provider, SDK or app acceptance.
"""
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import re
import subprocess

PRODUCT = "Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift"
CONTROLLER = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift"
CONTROLS = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift"
FIXTURE = "Tests/HQ/study-layout/StudyHostPublicationChecks.swift"
DRIVER = "Tests/HQ/study-layout/study_host_publication_checks.py"
PUBLICATION_WITNESS = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
EXPORTERS = ["Tests/HQ/study-layout/export_study_host_action_tests.py",
             "Tests/HQ/study-layout/export_study_host_selection_tests.py"]
BASELINE_COMMIT = "5526b2aa08a31c628f108bec62f61b40f0ada3ed"
BASELINE_SHA = "47b1a0d665b34363092c1f1c5bc6b73807462b77a70def45072ed6008674c500"
PRODUCTION = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift",
    "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
]
SCOPE = {
    "wholeProductionController": "Only its outer iOS conditional is removed; all declarations and bodies unchanged.",
    "hostExports": "Exact loadKey, preferences, selection, predicates, bindings, retry/move/open helpers and captured actions.",
    "viewBoundary": "Host View-builder branch conditions projected to scalar observations; this does not instantiate or inspect rendered UI.",
    "stateBoundary": "Real SwiftUI.View conformance; retry uses shared reference storage and nonmutating setters matching original State value semantics.",
    "providerBoundary": "Controlled section/relationship delivery enters the original controller and actual LibraryStudyRepository.",
    "readerBoundary": "Controlled reader publication fields; original availability/work-identity/set-mode accessors are copied verbatim.",
    "navigationBoundary": "Original open method calls a recording navigation owner, without presenting UI.",
    "notAccepted": ["native UI", "real providers", "SDK", "whole app", "Study22", "Release114", "TestFlight"],
}

def require(value, message):
    if not value:
        raise RuntimeError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def witness(data):
    return {"bytes": len(data), "sha256": sha(data)}

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def write(path, data):
    require(not path.exists(), "Retain prior artifacts: " + str(path))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data if isinstance(data, bytes) else data.encode())

def write_json(path, value):
    write(path, json.dumps(value, indent=2, sort_keys=True) + "\n")

def balanced(source, start):
    require(source[start] == "{", "Expected exact Swift brace")
    depth = 0
    for end in range(start, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1]
    raise RuntimeError("Unterminated Swift source")

def once(source, marker):
    require(source.count(marker) == 1, "Expected one original marker: " + marker)
    return source.index(marker)

def declaration(source, marker):
    start = once(source, marker)
    brace = source.index("{", start)
    return source[start:brace] + balanced(source, brace)

def button(source, label):
    start = once(source, 'Button(text("' + label + '",')
    brace = source.index(" {", start) + 1
    return balanced(source, brace), brace

def record(source, value, label, records, start=None):
    start = once(source, value) if start is None else start
    require(source[start:start + len(value)] == value, "Wrong original source range: " + label)
    raw = source.encode()
    offset = len(source[:start].encode())
    data = value.encode()
    require(raw[offset:offset + len(data)] == data, "Non-verbatim export")
    records.append({"label": label, "byteOffset": offset, **witness(data)})
    return value

def export_host(source):
    records = []
    def original(marker):
        return record(source, declaration(source, marker), marker, records)
    props = [original("    private var preferences:"),
             original("    private var selected:"),
             original("    private var loadKey:")]
    methods = [original("    private func reload("),
               original("    private func moveGroup("),
               original("    private func open(")]
    if "    private func isCurrent(sourceKey:" in source:
        methods.append(original("    private func isCurrent(sourceKey:"))
    divider = original("    private var sideFraction:")
    callbacks = {}
    for key, label in [("retryError", "Retry"), ("returnBook", "Return to Book"),
                       ("earlier", "Move Earlier"), ("later", "Move Later"),
                       ("defaults", "Default Commentaries"), ("clear", "Clear Selection")]:
        callback, offset = button(source, label)
        callbacks[key] = record(source, callback, "action:" + key, records, offset)
    start = once(source, "            if model.linksError != nil {")
    brace = source.index("Button {", start) + len("Button ")
    callbacks["retryLinks"] = record(source, balanced(source, brace), "action:retryLinks", records, brace)
    start = once(source, "                    Toggle(isOn: Binding(get:")
    brace = source.index("set: {", start) + len("set: ")
    callbacks["toggle"] = record(source, balanced(source, brace), "action:toggle", records, brace)
    for key, marker in [("sourceOpen", "    private func sourcePane("),
                        ("commentaryOpen", "    private func commentaryPane(")]:
        part = declaration(source, marker)
        offset = part.index("onOpen: ") + len("onOpen: ")
        if part[offset] == "{":
            callback = balanced(part, offset)
            callbacks[key] = record(source, callback, "action:" + key, records, once(source, marker) + offset)
        else:
            require(part[offset:].startswith("open)"), "Unknown original open callback")
            callbacks[key] = "open"
            record(source, part, "action-reference:" + key, records)
    outer = re.findall(r"^\s+if (preferences\.mode == \.book \|\| !viewModel\.studyLayoutAvailable) \{$",
                       source, re.M)
    require(len(outer) == 1, "Original Book/availability precedence changed")
    loading = re.findall(r"^\s+if (.+) \{\n\s+ProgressView\(text\(\"Loading text", source, re.M)
    require(len(loading) == 1, "Original loading branch is ambiguous")
    require(source.count("} else if let error = model.error {") == 1, "Original error branch changed")
    has_source_gate = "                    let sourceIsCurrent = model.isCurrent(viewModel)" in source
    if has_source_gate:
        identity = record(source, "                    let sourceIsCurrent = model.isCurrent(viewModel)",
                          "presentation:identity", records).strip()
        require("                        if sourceIsCurrent {\n                            contextBar(effective: effective)" in source,
                "Source gate does not protect the original context bar")
        bar = "sourceIsCurrent"
    else:
        identity = ""
        require("                        contextBar(effective: effective)\n                        Divider()" in source,
                "Unexpected original context bar")
        bar = "true"
    for label, value in [("presentation:outer", "if " + outer[0] + " {"),
                         ("presentation:loading", "if " + loading[0] + " {"),
                         ("presentation:error", "} else if let error = model.error {")]:
        record(source, value, label, records)
    generated = """import Foundation
import SwiftUI
struct HostBoundary: View {
    var body: some View { EmptyView() }
    let viewModel: ReaderViewModel
    let model: LibraryStudyLayoutController
    let navigation: NavigationBoundary
    @MainActor private final class StateStorage { var retry = 0 }
    private let storage = StateStorage()
    private var retry: Int {
        get { storage.retry }
        nonmutating set { storage.retry = newValue }
    }
    var retryCount: Int { retry }
    var taskIdentity: String { loadKey }
    func originalReload() { reload() }
""" + "\n\n".join(props + [divider] + methods) + """
    func project() -> HostProjection {
        if """ + outer[0] + """ {
            return .init(kind: "original", contextBar: false, sourceIDs: [], error: nil)
        }
        """ + identity + """
        let contextBar = """ + bar + """
        if """ + loading[0] + """ {
            return .init(kind: "loading", contextBar: contextBar, sourceIDs: [], error: nil)
        } else if let error = model.error {
            return .init(kind: "error", contextBar: contextBar, sourceIDs: [], error: error)
        } else {
            return .init(kind: "layout", contextBar: contextBar, sourceIDs: model.blocks.map(\\.id), error: nil)
        }
    }
    func capture(_ action: HostAction) -> () -> Void {
        switch action {
        case .sourceOpen:
            let action: (TextLocator) -> Void = """ + callbacks["sourceOpen"] + """
            let target = ReaderViewModel.locator(viewModel.currentLocator!.backend, work: "original-source-target", unit: 4)
            return { action(target) }
        case .commentaryOpen:
            let action: (TextLocator) -> Void = """ + callbacks["commentaryOpen"] + """
            let target = ReaderViewModel.locator(viewModel.currentLocator!.backend, work: "original-commentary-target", unit: 9)
            return { action(target) }
        case .retryError: return """ + callbacks["retryError"] + """
        case .retryLinks: return """ + callbacks["retryLinks"] + """
        case .returnBook: return """ + callbacks["returnBook"] + """
        case .divider:
            let binding = sideFraction
            return { binding.wrappedValue = 0.31 }
        case .toggle:
            let group = model.groups[0]
            let callback: (Bool) -> Void = """ + callbacks["toggle"] + """
            return { callback(false) }
        case .earlier:
            let id = selected[1]
            return """ + callbacks["earlier"] + """
        case .later:
            let id = selected[1]
            return """ + callbacks["later"] + """
        case .defaults: return """ + callbacks["defaults"] + """
        case .clear: return """ + callbacks["clear"] + """
        }
    }
}
"""
    return generated.encode(), records

def prepare(args):
    root = args.root.resolve(strict=True)
    output = args.output.resolve()
    require(not output.exists(), "Use a new source preparation directory")
    paths = PRODUCTION + [CONTROLLER, CONTROLS, PRODUCT, FIXTURE, DRIVER, PUBLICATION_WITNESS] + EXPORTERS
    bindings = {}
    for relative in paths:
        row = subprocess.check_output(["git", "ls-files", "--stage", "--", relative],
                                      cwd=root, text=True, timeout=10).strip()
        require(row, "Untracked source input " + relative)
        bindings[relative] = row.split()[1]
    inputs = output / "inputs"
    bound = {}
    for relative in PRODUCTION + [CONTROLLER, CONTROLS, FIXTURE, DRIVER, PUBLICATION_WITNESS] + EXPORTERS:
        choices = [root / relative, args.fallback / relative, args.original / relative]
        available = next((p for p in choices if p.is_file()), None)
        require(available is not None, "Missing retained source " + relative)
        data = available.read_bytes()
        require(blob(data) == bindings[relative], "Input is not the original indexed source: " + str(available))
        write(inputs / relative, data)
        bound[relative] = {**witness(data), "gitBlob": bindings[relative]}
    baseline = args.baseline.read_bytes()
    require(sha(baseline) == BASELINE_SHA, "Wrong original host baseline")
    baseline_blob = subprocess.check_output(["git", "ls-tree", BASELINE_COMMIT, "--", PRODUCT],
                                            cwd=root, text=True, timeout=10).split()[2]
    require(blob(baseline) == baseline_blob, "Baseline does not belong to published source")
    candidate = (root / PRODUCT).read_bytes()
    require(blob(candidate) == bindings[PRODUCT] and candidate != baseline, "Candidate must be committed and changed")
    controller = (inputs / CONTROLLER).read_bytes()
    require(controller.startswith(b"#if os(iOS)\n") and controller.endswith(b"#endif\n"),
            "Original controller conditional changed")
    portable = controller[len(b"#if os(iOS)\n"):-len(b"#endif\n")]
    require(b"#if os(iOS)\n" + portable + b"#endif\n" == controller, "Controller transformation is not invertible")
    write(inputs / "OriginalController.swift", portable)
    controls = (inputs / CONTROLS).read_text()
    reader_records = []
    readers = []
    for marker in ["    var studyLayoutAvailable:", "    var studyLayoutWorkIdentity:", "    func setStudyLayoutMode("]:
        readers.append(record(controls, declaration(controls, marker), marker, reader_records))
    fixture = (inputs / FIXTURE).read_text()
    require(fixture.count("__ORIGINAL_READER_ACCESSORS__") == 1, "Reader fixture insertion boundary changed")
    generated_fixture = fixture.replace("__ORIGINAL_READER_ACCESSORS__", "\n\n".join(readers)).encode()
    write(inputs / "OriginalHostChecks.swift", generated_fixture)
    exports = {}
    for name, raw in [("baseline", baseline), ("candidate", candidate)]:
        write(inputs / name / PRODUCT, raw)
        generated, ranges = export_host(raw.decode())
        write(inputs / name / "OriginalHostBoundary.swift", generated)
        exports[name] = {"source": witness(raw), "generated": witness(generated), "verbatimRanges": ranges}
    # Keep the original 24 menu assertion bodies and update only their explicit
    # key/state boundary. The current changed callbacks need these original controls.
    original_controls = {}
    for exporter, name in zip(EXPORTERS, ["actions", "selection"]):
        generated = inputs / "original-menu" / (name + ".swift")
        argv = ["/usr/bin/python3", "-B", str(inputs / exporter),
                "--source", str(inputs / "candidate" / PRODUCT),
                "--controller", str(inputs / CONTROLLER), "--output", str(generated)]
        completed = subprocess.run(argv, capture_output=True, timeout=10)
        require(completed.returncode == 0, "Original menu exporter failed: " + completed.stderr.decode())
        receipt = json.loads(generated.with_suffix(".json").read_text())
        original_controls[name] = {"exporter": bound[exporter], "generated": witness(generated.read_bytes()),
                                   "receipt": receipt}
    # These unchanged production fragments are retained without repeating their prior tests.
    unchanged = {}
    for marker in ["    private func effectiveMode(", "    private func layout("]:
        a, b = declaration(baseline.decode(), marker), declaration(candidate.decode(), marker)
        require(a == b, "Original layout implementation changed: " + marker)
        unchanged[marker] = witness(a.encode())
    for marker in [".task(id: loadKey) {", ".onChange(of: preferences.mode) {",
                   ".onReceive(NotificationCenter.default.publisher(for: .libraryBackendDataDidReload)) {",
                   ".onReceive(NotificationCenter.default.publisher(for: .activeLibraryBackendDidChange)) {"]:
        a, b = declaration(baseline.decode(), marker), declaration(candidate.decode(), marker)
        require(a == b, "Original task/notification scheduling changed: " + marker)
        unchanged[marker] = witness(a.encode())
    preparation = {
        "schemaVersion": 1, "preparedAt": now(),
        "sourceHead": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
        "baselineCommit": BASELINE_COMMIT, "baseline": witness(baseline), "candidate": witness(candidate),
        "productionInputs": bound, "fixture": witness(fixture.encode()),
        "portableController": witness(portable), "generatedFixture": witness(generated_fixture),
        "readerExports": reader_records, "hostExports": exports, "unchangedLayoutAndScheduling": unchanged,
        "originalMenuControls": original_controls, "scope": SCOPE, "nativeExecuted": False,
    }
    write_json(output / "PREPARATION.json", preparation)
    print(json.dumps({"prepared": str(output), "preparationSHA256": sha((output / "PREPARATION.json").read_bytes()),
                      "sourceHead": preparation["sourceHead"], "nativeExecuted": False}))

def command(argv, folder, stem, timeout):
    started = datetime.datetime.now(datetime.timezone.utc)
    process = subprocess.run(argv, cwd=folder, capture_output=True, timeout=timeout)
    write(folder / (stem + ".stdout"), process.stdout)
    write(folder / (stem + ".stderr"), process.stderr)
    return {"argv": argv, "cwd": str(folder), "exitCode": process.returncode,
            "seconds": (datetime.datetime.now(datetime.timezone.utc) - started).total_seconds(),
            "stdout": witness(process.stdout), "stderr": witness(process.stderr)}

def execute_original_selection(inputs, menu, prep, result):
    selection_source = inputs / "original-menu/selection.swift"
    require(witness(selection_source.read_bytes()) == prep["originalMenuControls"]["selection"]["generated"],
            "Original selection assertions or source exports changed")
    package = menu / "selection-package"; package.mkdir()
    write(package / "Package.swift", '// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: "OriginalStudySelection", platforms: [.macOS(.v15)], targets: [.testTarget(name: "OriginalStudySelectionTests", path: "Tests")])\n')
    write(package / "Tests/OriginalStudySelectionTests.swift", selection_source.read_bytes())
    ran = command(["/usr/bin/xcrun", "swift", "test", "--package-path", str(package),
                   "--scratch-path", str(menu / "selection-build"),
                   "-Xswiftc", "-strict-concurrency=complete", "-Xswiftc", "-warnings-as-errors",
                   "--filter", "StudyHostSelectionBindingTests"], menu, "selection-tests", 120)
    result["originalMenuControls"]["selection"] = {"run": ran}
    require(ran["exitCode"] == 0, "Original selection controls failed")
    stdout = (menu / "selection-tests.stdout").read_text()
    stderr = (menu / "selection-tests.stderr").read_text()
    require("Executed 12 tests, with 0 failures" in stdout + stderr,
            "Original twelve selection controls did not execute")

def execute(args):
    packet, output = args.packet.resolve(strict=True), args.output.resolve()
    require(not output.exists(), "Use a new native attempt directory")
    preparation_bytes = (packet / "PREPARATION.json").read_bytes()
    require(sha(preparation_bytes) == args.preparation_sha256, "Preparation bytes changed")
    prep = json.loads(preparation_bytes)
    inputs = packet / "inputs"
    before = {str(p.relative_to(inputs)): witness(p.read_bytes()) for p in inputs.rglob("*") if p.is_file()}
    for relative, expected in prep["productionInputs"].items():
        data = (inputs / relative).read_bytes()
        require(blob(data) == expected["gitBlob"] and witness(data) == {k: expected[k] for k in ["bytes", "sha256"]},
                "Bound production input changed " + relative)
    for name in ["baseline", "candidate"]:
        require(witness((inputs / name / PRODUCT).read_bytes()) == prep[name], "Host source changed")
        require(witness((inputs / name / "OriginalHostBoundary.swift").read_bytes()) ==
                prep["hostExports"][name]["generated"], "Host export changed")
    require(witness((inputs / "OriginalController.swift").read_bytes()) == prep["portableController"],
            "Whole controller export changed")
    require(witness((inputs / "OriginalHostChecks.swift").read_bytes()) == prep["generatedFixture"],
            "Original reader accessor / fixed assertion source changed")
    output.mkdir(parents=True)
    write(output / "PREPARATION.json", preparation_bytes)
    environment = {"at": now(), "host": subprocess.check_output(["hostname"], text=True).strip(),
        "swift": subprocess.check_output(["/usr/bin/xcrun", "swiftc", "--version"], text=True),
        "xcode": subprocess.check_output(["/usr/bin/xcodebuild", "-version"], text=True),
        "scope": SCOPE}
    write_json(output / "ENVIRONMENT.json", environment)
    result = {"startedAt": now(), "status": "NOT_RUN", "preparationSHA256": args.preparation_sha256,
              "scope": SCOPE, "environment": environment, "baseline": prep["baseline"],
              "candidate": prep["candidate"], "fixture": prep["fixture"],
              "productionInputs": prep["productionInputs"], "variants": {},
              "nativeUIExecuted": False, "originalProviderExecuted": False}
    try:
        baseline_names = None
        baseline_flags = None
        for name in ["baseline", "candidate"]:
            folder = output / name; folder.mkdir()
            binary = folder / "host-publication-checks"
            argv = ["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete",
                    "-warnings-as-errors", "-parse-as-library",
                    *[str(inputs / p) for p in PRODUCTION],
                    str(inputs / "OriginalController.swift"), str(inputs / "OriginalHostChecks.swift"),
                    str(inputs / name / "OriginalHostBoundary.swift"), "-o", str(binary)]
            compiled = command(argv, folder, "compile", 120)
            item = {"compile": compiled}; result["variants"][name] = item
            require(compiled["exitCode"] == 0, name + " Swift compilation failed")
            item["binary"] = witness(binary.read_bytes())
            observation_path = folder / "OBSERVATION.json"
            ran = command([str(binary), str(observation_path)], folder, "run", 60)
            item["run"] = ran
            require(ran["exitCode"] == 0, name + " runtime failed")
            raw = observation_path.read_bytes()
            observation = json.loads(raw); checks = observation["checks"]
            item["observation"] = witness(raw)
            item["checks"] = {k: observation[k] for k in ["total", "passed", "failed", "pendingProviderCallbacks"]}
            require(observation["pendingProviderCallbacks"] == 0, "Controlled provider delivery leaked")
            names = [c["name"] for c in checks]; flags = [c["expectedBaselineFailure"] for c in checks]
            require(len(names) == len(set(names)) and len(names) >= 600, "Missing or duplicated original checks")
            expected = {c["name"] for c in checks if c["expectedBaselineFailure"]}
            failed = {c["name"] for c in checks if not c["passed"]}
            if name == "baseline":
                require(expected and expected == failed,
                        "Baseline differs from preregistered oracle: " +
                        repr({"unexpected": sorted(failed - expected), "missing": sorted(expected - failed)}))
                baseline_names, baseline_flags = names, flags
                result["expectedBaselineFailures"] = sorted(expected)
            else:
                require(names == baseline_names and flags == baseline_flags, "Candidate used a different oracle")
                require(not failed, "Candidate failed original source controls: " + repr(sorted(failed)))
        # The modified callbacks still satisfy the exact prior menu assertions.
        menu = output / "original-menu"; menu.mkdir()
        actions_binary = menu / "actions"
        actions_source = inputs / "original-menu/actions.swift"
        require(witness(actions_source.read_bytes()) == prep["originalMenuControls"]["actions"]["generated"],
                "Original action assertions or source exports changed")
        compiled = command(["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete",
                            "-warnings-as-errors", "-parse-as-library", str(actions_source),
                            "-o", str(actions_binary)], menu, "actions-compile", 120)
        result["originalMenuControls"] = {"actions": {"compile": compiled}}
        require(compiled["exitCode"] == 0, "Original action controls compilation failed")
        action_result = menu / "actions-result.json"
        ran = command([str(actions_binary), str(action_result)], menu, "actions-run", 30)
        result["originalMenuControls"]["actions"]["run"] = ran
        require(ran["exitCode"] == 0, "Original action controls failed")
        action_report = json.loads((menu / "actions-run.stdout").read_text())
        require(action_report["passed"] == 12 and action_report["failed"] == 0 and action_report["assertions"] == 48,
                "Original twelve action controls did not execute")
        result["originalMenuControls"]["actions"]["report"] = action_report
        execute_original_selection(inputs, menu, prep, result)
        after = {str(p.relative_to(inputs)): witness(p.read_bytes()) for p in inputs.rglob("*") if p.is_file()}
        require(after == before, "Immutable source inputs changed during native pair")
        result["productionInputsUnchangedAfter"] = True
        result["status"] = "PASS_WHOLE_CONTROLLER_AND_EXACT_HOST_COMPONENT"
    except Exception as error:
        result["status"] = "FAIL"; result["error"] = repr(error)
    finally:
        result["finishedAt"] = now()
        write_json(output / "RESULT.json", result)
        print(json.dumps({"status": result["status"], "result": str(output / "RESULT.json"),
            "variants": {k: v.get("checks", v.get("compile")) for k, v in result["variants"].items()},
            "error": result.get("error")}))
    return 0 if result["status"].startswith("PASS_") else 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("prepare")
    for name in ["root", "fallback", "original", "baseline", "output"]:
        p.add_argument("--" + name, type=Path, required=True)
    p = sub.add_parser("run")
    p.add_argument("--packet", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--preparation-sha256", required=True)
    args = parser.parse_args()
    return prepare(args) if args.command == "prepare" else execute(args)

if __name__ == "__main__":
    raise SystemExit(main())
