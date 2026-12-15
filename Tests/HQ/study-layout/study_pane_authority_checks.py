#!/usr/bin/env python3
"""Exact original pane actions and pull-gesture ownership, component scope only."""
import argparse
import ast
import importlib.util
import json
from pathlib import Path
import subprocess

HOST_DRIVER = "Tests/HQ/study-layout/study_host_publication_checks.py"
spec = importlib.util.spec_from_file_location("host_component", Path(__file__).with_name("study_host_publication_checks.py"))
d = importlib.util.module_from_spec(spec); spec.loader.exec_module(d)
BASELINE = "20ad470a24e50d522dc579a2a0a6f518915cefe3"
SOURCE = "Source/LibraryBackend/StudyLayout/LibraryStudySourcePane.swift"
COMMENTARY = "Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift"
COLUMNS = "Source/LibraryBackend/StudyLayout/LibraryStudyColumns.swift"
PRODUCTS = [d.PRODUCT, SOURCE, COMMENTARY, COLUMNS]
FIXTURE = "Tests/HQ/study-layout/StudyPaneAuthorityChecks.swift"
DRIVER = "Tests/HQ/study-layout/study_pane_authority_checks.py"
OLD_FIXTURE = "Tests/HQ/study-layout/StudyHostPublicationChecks.swift"
PANE_EXPORTER = "Tests/HQ/study-layout/export_study_pane_binding_tests.py"
SCOPE = {
    "original": "Whole original controller/repository/models/preferences plus verbatim pane action, binding, follow and pull callbacks.",
    "boundary": "SwiftUI.View values and shared nonmutating state; controlled reader/provider delivery; source/scroll phase event delivery.",
    "hostAuthority": "Exact existing loadKey/isCurrent/reload and the one captured closure wired to both panes and forwarded to PullNavigation.",
    "gesture": "An original interaction retains its captured authority even when the current closure changes and State survives.",
    "notAccepted": ["rendered UI", "real providers", "native UIKit scrolling", "whole app", "Study22", "SDK", "TestFlight"],
}

def fragment(source, marker, label, records):
    start = d.once(source, marker)
    brace = source.index("{", start)
    return d.record(source, d.balanced(source, brace), label, records, brace)

def original(source, marker, records):
    return d.record(source, d.declaration(source, marker), marker, records)

def wrapper_headers():
    return """import Foundation
import SwiftUI
"""

def export_host(source, authority):
    records = []
    props = [original(source, "    private var preferences:", records),
             original(source, "    private var loadKey:", records)]
    methods = [original(source, "    private func isCurrent(sourceKey:", records),
               original(source, "    private func reload(", records)]
    header = wrapper_headers() + """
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
    func originalReload() { reload() }
    func sourceAuthority() -> () -> Bool { return """ + authority + """ }
"""
    return (header + "\n".join(props + methods) + "\n}\n").encode(), records

def export_source(source):
    records = []
    callbacks = {
        "collapse": fragment(source, "                Button {", "source-collapse", records),
        "tap": fragment(source, "onTap: { index in", "source-tap", records),
        "manual": fragment(source, ".onScrollPhaseChange {", "source-manual-scroll", records),
        "visible": fragment(source, ".onChange(of: visibleSourceID)", "source-visible-anchor", records),
        "selected": fragment(source, ".onChange(of: reader.selectedSegmentLocator)", "source-selection-focus", records),
        "active": fragment(source, ".onChange(of: preferences.activeSourceLocator)", "source-active-focus", records),
        "annotation": fragment(source, ".onChange(of: reader.targetAnnotation)", "source-annotation-focus", records),
        "appear": fragment(source, ".onAppear {", "source-appearance", records),
        "request": fragment(source, ".onChange(of: model.requestKey)", "source-request-change", records),
    }
    properties = original(source, "    private var preferences:", records)
    focus = original(source, "    private func focus(", records)
    header = wrapper_headers() + """
struct SourceBoundary: View {
    var body: some View { EmptyView() }
    let reader: ReaderViewModel
    let model: LibraryStudyLayoutController
    let sourceIsCurrent: () -> Bool
    @MainActor private final class StateStorage { var visibleSourceID: String? }
    private let storage = StateStorage()
    var visibleSourceID: String? {
        get { storage.visibleSourceID }
        nonmutating set { storage.visibleSourceID = newValue }
    }
"""
    methods = {
        "collapse": "func collapse(_ block: LibraryStudySourceBlock) -> () -> Void",
        "tap": "func tap(_ block: LibraryStudySourceBlock) -> (Int) -> Void",
        "manual": "func manual() -> (ScrollPhase, ScrollPhase) -> Void",
        "visible": "func visible() -> (String?, String?) -> Void",
        "selected": "func selected() -> (TextLocator?, TextLocator?) -> Void",
        "active": "func active() -> (TextLocator?, TextLocator?) -> Void",
        "annotation": "func annotation() -> (FixtureTargetAnnotation?, FixtureTargetAnnotation?) -> Void",
        "appear": "func appear() -> () -> Void",
        "request": "func request() -> (String, String) -> Void",
    }
    generated = header + properties + "\n" + focus + "\n"
    for key, signature in methods.items():
        generated += "    " + signature + " { return " + callbacks[key] + " }\n"
    return (generated + "}\n").encode(), records

def export_commentary(source):
    records = []
    declarations = [original(source, marker, records) for marker in [
        "    private var preferences:", "    private var rightGroup:", "    private var groupIDs:",
        "    private var selection:", "    private func follow("]]
    if "    private var leftGroup:" in source:
        declarations.append(original(source, "    private var leftGroup:", records))
    callbacks = {
        "resume": fragment(source, "                    Button {", "commentary-resume", records),
        "manual": fragment(source, ".onScrollPhaseChange {", "commentary-manual", records),
        "follow": fragment(source, ".onAppear {", "commentary-follow", records),
        "sync": fragment(source, ".onChange(of: preferences.syncEnabled)", "commentary-sync-toggle", records),
    }
    header = wrapper_headers() + """
struct CommentaryBoundary: View {
    var body: some View { EmptyView() }
    enum Side { case left, right, all }
    let reader: ReaderViewModel
    let model: LibraryStudyLayoutController
    let side: Side
    let selectedGroups: [String]
    let sourceIsCurrent: () -> Bool
    @MainActor private final class StateStorage {
        var visibleSourceID: String?
        var followsSource = true
    }
    private let storage = StateStorage()
    var visibleSourceID: String? {
        get { storage.visibleSourceID }
        nonmutating set { storage.visibleSourceID = newValue }
    }
    var followsSource: Bool {
        get { storage.followsSource }
        nonmutating set { storage.followsSource = newValue }
    }
    func currentSelection() -> Binding<String> { selection }
"""
    if "private var selection: Binding<Data>" in source:
        header = header.replace("{ selection }", """{
        let choice = selection
        return Binding(get: { String(decoding: choice.wrappedValue, as: UTF8.self) },
                       set: { choice.wrappedValue = Data($0.utf8) })
    }""")
    methods = {"resume": "func resume() -> () -> Void",
               "manual": "func manual() -> (ScrollPhase, ScrollPhase) -> Void",
               "follow": "func followAction() -> () -> Void",
               "sync": "func sync() -> (Bool, Bool) -> Void"}
    generated = header + "\n".join(declarations) + "\n"
    for key, signature in methods.items():
        generated += "    " + signature + " { return " + callbacks[key] + " }\n"
    return (generated + "}\n").encode(), records

def export_pull(source):
    records = []
    # The first source declarations are the unchanged layout/divider. Only the
    # actual PullNavigation tail is exported; offsets remain whole-file offsets.
    start = d.once(source, "struct LibraryStudyPullNavigation:")
    tail = source[start:]
    geometry = fragment(tail, "            } action: {", "pull-geometry-action", records)
    phase = fragment(tail, ".onScrollPhaseChange {", "pull-phase-action", records)
    if ".onDisappear {" in tail:
        disappear = fragment(tail, ".onDisappear {", "pull-disappear", records)
        reset = original(tail, "    private func resetInteraction(", records)
    else:
        disappear = "{}"; reset = ""
    prefix_bytes = len(source[:start].encode())
    for record in records:
        record["byteOffset"] += prefix_bytes
    generated = wrapper_headers() + """
struct PullBoundary: View {
    var body: some View { EmptyView() }
    let reader: ReaderViewModel
    let sourceIsCurrent: () -> Bool
    @MainActor private final class StateStorage {
        var overscroll: CGFloat = 0
        var interacting = false
        var interactionIsCurrent: (() -> Bool)?
    }
    private let storage: StateStorage
    init(reader: ReaderViewModel, sourceIsCurrent: @escaping () -> Bool) {
        self.reader = reader; self.sourceIsCurrent = sourceIsCurrent
        storage = StateStorage()
    }
    private init(reader: ReaderViewModel, sourceIsCurrent: @escaping () -> Bool, storage: StateStorage) {
        self.reader = reader; self.sourceIsCurrent = sourceIsCurrent; self.storage = storage
    }
    private var overscroll: CGFloat {
        get { storage.overscroll }
        nonmutating set { storage.overscroll = newValue }
    }
    private var interacting: Bool {
        get { storage.interacting }
        nonmutating set { storage.interacting = newValue }
    }
    private var interactionIsCurrent: (() -> Bool)? {
        get { storage.interactionIsCurrent }
        nonmutating set { storage.interactionIsCurrent = newValue }
    }
    var currentOverscroll: CGFloat { overscroll }
    var isInteracting: Bool { interacting }
    var hasCapturedAuthority: Bool { interactionIsCurrent != nil }
    func replacingAuthority(_ authority: @escaping () -> Bool) -> Self {
        .init(reader: reader, sourceIsCurrent: authority, storage: storage)
    }
    func geometry() -> (CGFloat, CGFloat) -> Void { return """ + geometry + """ }
    func phase() -> (ScrollPhase, ScrollPhase) -> Void { return """ + phase + """ }
    func disappear() -> () -> Void { return """ + disappear + """ }
""" + reset + "\n}\n"
    return generated.encode(), records

def prepare(args):
    root = args.root.resolve(strict=True); out = args.output.resolve()
    d.require(not out.exists(), "Keep prior preparation")
    files = d.PRODUCTION + [d.CONTROLLER, d.CONTROLS, d.PUBLICATION_WITNESS, OLD_FIXTURE,
                            HOST_DRIVER, FIXTURE, DRIVER, PANE_EXPORTER] + PRODUCTS
    bindings = {}
    for name in files:
        index = subprocess.check_output(["git", "ls-files", "--stage", "--", name], cwd=root, text=True).split()
        d.require(index, "Untracked source " + name); bindings[name] = index[1]
    inputs = out / "inputs"; bound = {}
    for name in files:
        choices = [root / name, args.previous_root / name, args.retained / name, args.original / name]
        found = next((p for p in choices if p.is_file()), None)
        d.require(found is not None, "Missing source " + name)
        raw = found.read_bytes()
        d.require(d.blob(raw) == bindings[name], "Not the exact indexed source " + str(found))
        d.write(inputs / name, raw)
        bound[name] = {**d.witness(raw), "gitBlob": bindings[name]}
    controller = (inputs / d.CONTROLLER).read_bytes()
    d.require(controller.startswith(b"#if os(iOS)\n") and controller.endswith(b"#endif\n"), "Controller changed")
    d.write(inputs / "OriginalController.swift", controller[len(b"#if os(iOS)\n"):-len(b"#endif\n")])
    old_fixture = (inputs / OLD_FIXTURE).read_text()
    d.require(d.sha(old_fixture.encode()) == "68bf3a12ef61f5b10520b508735ccd367254841464996f42ca99885c73e29022",
              "Accepted prior boundary changed")
    prefix = old_fixture[:d.once(old_fixture, "@main struct HostPublicationChecks")]
    controls = (inputs / d.CONTROLS).read_text()
    accessors = [d.declaration(controls, marker) for marker in [
        "    var studyLayoutAvailable:", "    var studyLayoutWorkIdentity:", "    func setStudyLayoutMode("]]
    prefix = prefix.replace("__ORIGINAL_READER_ACCESSORS__", "\n\n".join(accessors))
    addition = """
    var targetAnnotation: FixtureTargetAnnotation? = .init(contentId: 7, rangeDiacritics: .init(location: 0, length: 1))
    var annotationEvent: Int? = 17
    var clearCalls = 0
    var taps: [Int] = []
    var readerInspectorVisible = false
    var previousCalls = 0
    var nextCalls = 0
    func clearSearchHighlight() { clearCalls += 1 }
    func didTapReaderText(at index: Int) { taps.append(index) }
    func goToPrevPage() { previousCalls += 1 }
    func goToNextPage() { nextCalls += 1 }
"""
    marker = "    var preferenceWrites = 0\n"
    d.once(prefix, marker); prefix = prefix.replace(marker, marker + addition)
    d.write(inputs / "OriginalReaderBoundary.swift", prefix)
    baseline, candidate = {}, {}
    for name in PRODUCTS:
        raw = subprocess.check_output(["git", "show", BASELINE + ":" + name], cwd=root, timeout=20)
        baseline[name] = raw.decode(); candidate[name] = (inputs / name).read_text()
        d.write(inputs / "baseline" / name, raw)
        d.write(inputs / "candidate" / name, candidate[name])
    caller_records = []
    caller = candidate[d.PRODUCT]
    authority_marker = "sourceIsCurrent: { [sourceKey = loadKey] in isCurrent(sourceKey: sourceKey) }"
    d.require(caller.count(authority_marker) == 2, "Both original pane call sites must use the same authority")
    authority = authority_marker[len("sourceIsCurrent: "):]
    offset = 0
    for index in range(2):
        start = caller.index(authority_marker, offset) + len("sourceIsCurrent: ")
        d.record(caller, authority, "host-authority-" + str(index), caller_records, start)
        offset = start + len(authority)
    d.require(".modifier(LibraryStudyPullNavigation(reader: reader, sourceIsCurrent: sourceIsCurrent))"
              in candidate[SOURCE], "Pull modifier does not receive the same authority")
    exports = {}
    for variant, sources in [("baseline", baseline), ("candidate", candidate)]:
        exports[variant] = {}
        for name, path, function in [
            ("HostBoundary.swift", d.PRODUCT, lambda source: export_host(source, authority)),
            ("SourceBoundary.swift", SOURCE, export_source),
            ("CommentaryBoundary.swift", COMMENTARY, export_commentary),
            ("PullBoundary.swift", COLUMNS, export_pull)]:
            generated, ranges = function(sources[path])
            d.write(inputs / variant / name, generated)
            exports[variant][name] = {"sourcePath": path, "source": d.witness(sources[path].encode()),
                                      "generated": d.witness(generated), "verbatimRanges": ranges}
    unchanged = {}
    for name, markers in [
        (d.PRODUCT, ["    private var preferences:", "    private var loadKey:", "    private func isCurrent(sourceKey:",
                     "    private func reload(", "    private func effectiveMode(", "    private func layout("]),
        (SOURCE, ["    private var columns:", "    private var highlightTerms:"]),
        (COMMENTARY, ["    private var rightGroup:", "    private var groupIDs:", "    private var rows:"])]:
        for marker in markers:
            a, b = d.declaration(baseline[name], marker), d.declaration(candidate[name], marker)
            d.require(a == b, "Accepted geometry or host authority changed " + marker)
            unchanged[name + ":" + marker] = d.witness(a.encode())
    marker = "/// Native ScrollView geometry provides"
    a, b = baseline[COLUMNS].split(marker)[0], candidate[COLUMNS].split(marker)[0]
    d.require(a == b, "Original column Layout or divider changed")
    unchanged["complete-original-column-layout-and-divider"] = d.witness(a.encode())
    geometry_marker = ".onScrollGeometryChange(for: CGFloat.self)"
    a = fragment(baseline[COLUMNS], geometry_marker, "geometry", [])
    b = fragment(candidate[COLUMNS], geometry_marker, "geometry", [])
    d.require(a == b, "Original overscroll geometry math changed")
    unchanged["original-overscroll-transform"] = d.witness(a.encode())
    for line in ["if released < -110 { reader.goToPrevPage() }",
                 "else if released > 110 { reader.goToNextPage() }"]:
        d.once(baseline[COLUMNS], line); d.once(candidate[COLUMNS], line)
    old_exporter = subprocess.check_output(["git", "show", BASELINE + ":" + PANE_EXPORTER], cwd=root, timeout=20).decode()
    def epilogue(source):
        tree = ast.parse(source)
        return next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
                    and any(isinstance(t, ast.Name) and t.id == "EPILOGUE" for t in n.targets))
    a, b = epilogue(old_exporter), epilogue((inputs / PANE_EXPORTER).read_text())
    d.require(a == b, "Original thirteen pane assertions changed")
    unchanged["original13-pane-assertion-bodies-not-rerun"] = d.witness(a.encode())
    prep = {"preparedAt": d.now(), "sourceHead": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
            "baselineCommit": BASELINE, "boundInputs": bound, "exports": exports,
            "readerBoundary": d.witness(prefix.encode()), "portableController": d.witness((inputs / "OriginalController.swift").read_bytes()),
            "callerAuthority": caller_records, "authorityClosure": d.witness(authority.encode()),
            "unchangedAcceptedFragments": unchanged, "scope": SCOPE, "nativeExecuted": False}
    d.write_json(out / "PREPARATION.json", prep)
    print(json.dumps({"prepared": str(out), "sourceHead": prep["sourceHead"],
                      "preparationSHA256": d.sha((out / "PREPARATION.json").read_bytes()), "nativeExecuted": False}))

def execute(args):
    packet = args.packet.resolve(strict=True); out = args.output.resolve()
    d.require(not out.exists(), "Keep every native attempt")
    raw = (packet / "PREPARATION.json").read_bytes()
    d.require(d.sha(raw) == args.preparation_sha256, "Preparation changed")
    prep = json.loads(raw); inputs = packet / "inputs"
    before = {str(p.relative_to(inputs)): d.witness(p.read_bytes()) for p in inputs.rglob("*") if p.is_file()}
    for name, expected in prep["boundInputs"].items():
        data = (inputs / name).read_bytes()
        d.require(d.witness(data) == {k: expected[k] for k in ["bytes", "sha256"]} and d.blob(data) == expected["gitBlob"],
                  "Source no longer matches committed input " + name)
    for name, expected in [("OriginalController.swift", prep["portableController"]), ("OriginalReaderBoundary.swift", prep["readerBoundary"])]:
        d.require(d.witness((inputs / name).read_bytes()) == expected, "Original export changed")
    for variant, exports in prep["exports"].items():
        for name, expected in exports.items():
            d.require(d.witness((inputs / variant / name).read_bytes()) == expected["generated"], "Action export changed")
            d.require(d.witness((inputs / variant / expected["sourcePath"]).read_bytes()) == expected["source"], "Whole original source changed")
    out.mkdir(parents=True); d.write(out / "PREPARATION.json", raw)
    result = {"status": "NOT_RUN", "startedAt": d.now(), "scope": SCOPE, "sourceHead": prep["sourceHead"],
              "preparationSHA256": args.preparation_sha256, "variants": {},
              "nativeUIExecuted": False, "originalProviderExecuted": False,
              "environment": {"xcode": subprocess.check_output(["/usr/bin/xcodebuild", "-version"], text=True),
                              "swift": subprocess.check_output(["/usr/bin/xcrun", "swiftc", "--version"], text=True)}}
    try:
        original_names = original_flags = None
        for variant in ["baseline", "candidate"]:
            folder = out / variant; folder.mkdir()
            binary = folder / "pane-authority-checks"
            argv = ["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete",
                    "-warnings-as-errors", "-parse-as-library", *[str(inputs / name) for name in d.PRODUCTION],
                    str(inputs / "OriginalController.swift"), str(inputs / "OriginalReaderBoundary.swift"),
                    str(inputs / FIXTURE),
                    *[str(inputs / variant / name) for name in ["HostBoundary.swift", "SourceBoundary.swift",
                                                              "CommentaryBoundary.swift", "PullBoundary.swift"]],
                    "-o", str(binary)]
            item = {"compile": d.command(argv, folder, "compile", 120)}
            result["variants"][variant] = item
            d.require(item["compile"]["exitCode"] == 0, variant + " original source compilation failed")
            item["binary"] = d.witness(binary.read_bytes())
            observation = folder / "OBSERVATION.json"
            item["run"] = d.command([str(binary), str(observation)], folder, "run", 60)
            d.require(item["run"]["exitCode"] == 0, variant + " original action runtime failed")
            data = observation.read_bytes(); report = json.loads(data); checks = report["checks"]
            item["observation"] = d.witness(data)
            item["checks"] = {k: report[k] for k in ["total", "passed", "failed", "pendingProviderCallbacks"]}
            d.require(report["pendingProviderCallbacks"] == 0, "Provider boundary callback leaked")
            names = [x["name"] for x in checks]; flags = [x["expectedBaselineFailure"] for x in checks]
            d.require(len(names) == len(set(names)) and len(names) >= 400, "Missing focused assertion controls")
            failed = {x["name"] for x in checks if not x["passed"]}
            expected = {x["name"] for x in checks if x["expectedBaselineFailure"]}
            if variant == "baseline":
                d.require(expected and failed == expected,
                          "Baseline differs from fixed oracle: " + repr({"unexpected": sorted(failed - expected),
                                                                      "missing": sorted(expected - failed)}))
                original_names, original_flags = names, flags
                result["expectedBaselineFailures"] = sorted(expected)
            else:
                d.require(names == original_names and flags == original_flags, "Candidate assertions differ")
                d.require(not failed, "Candidate original controls failed: " + repr(sorted(failed)))
        after = {str(p.relative_to(inputs)): d.witness(p.read_bytes()) for p in inputs.rglob("*") if p.is_file()}
        d.require(before == after, "Immutable inputs changed")
        result["inputsUnchangedAfter"] = True
        result["status"] = "PASS_EXACT_ORIGINAL_PANE_ACTIONS_AND_GESTURE_OWNERSHIP_COMPONENT"
    except Exception as error:
        result["status"] = "FAIL"; result["error"] = repr(error)
    finally:
        result["finishedAt"] = d.now(); d.write_json(out / "RESULT.json", result)
        print(json.dumps({"status": result["status"], "error": result.get("error"),
                          "variants": {k: v.get("checks", v.get("compile")) for k, v in result["variants"].items()},
                          "result": str(out / "RESULT.json")}))
    return 0 if result["status"].startswith("PASS_") else 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    prep = commands.add_parser("prepare")
    for name in ["root", "previous-root", "retained", "original", "output"]:
        prep.add_argument("--" + name, type=Path, required=True)
    run = commands.add_parser("run")
    run.add_argument("--packet", type=Path, required=True)
    run.add_argument("--output", type=Path, required=True)
    run.add_argument("--preparation-sha256", required=True)
    args = parser.parse_args()
    return prepare(args) if args.command == "prepare" else execute(args)

if __name__ == "__main__":
    raise SystemExit(main())
