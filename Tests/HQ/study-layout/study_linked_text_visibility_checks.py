#!/usr/bin/env python3
"""Run the exact-source visibility-driven hydration delta on native Swift.

SwiftUI/UIKit rendering is not replaced or accepted by this harness. The View
value and its persistent State storage are explicit boundaries. Request,
fragments, hydrate and every displayed-state/annotation predicate are copied
verbatim from the actual product file. Reader publication and provider completion
are controlled boundaries; the real repository, text presentation, paragraph
ranges, source identity and annotation contexts are unchanged production files.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path

PRODUCT = "Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift"
CONTROLLER = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift"
FIXTURE = "Tests/HQ/study-layout/StudyLinkedTextVisibilityChecks.swift"
DRIVER = "Tests/HQ/study-layout/study_linked_text_visibility_checks.py"
BASELINE_SHA = "d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325"
BASELINE_COMMIT = "7e9909992589ce51a06dc3937a110fb9235f3a84"
UI_BOUNDARY = "docs/hq-integration/20261206-mac1-consumer-study272-e4c21e0a/study272/original-repaired01/UICompileBoundary.swift"
PRODUCTION = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift",
    "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift",
]
BOUNDARIES = {
    "scope": "native component: exact LinkedTexts visibility/publication methods and complete original repository",
    "verbatim": [
        "eight complete original production Foundation files",
        "original controller key, sourceFingerprint, isCurrent and retry",
        "Request, Snapshot, currentSnapshot/isCurrent, Fragment and fragments",
        "original baseline hydrate or candidate beginPublication/setVisibility/isVisible/hydrate/retire",
        "original body rendering predicates and captured annotation sourceIsCurrent",
    ],
    "explicitBoundaries": [
        "SwiftUI View value and nonmutating State setters use the prior shared-storage boundary",
        "native visibility and SwiftUI task creation/cancellation are injected events, not live UI observations",
        "candidate per-link tasks call the exact product hydrate method; baseline begins its unchanged whole-list TaskGroup",
        "provider completions use the complete original repository's supported injected callbacks",
        "test-only reflection waits for actual repository consumer counts; no source instrumentation",
        "the complete changed file is compiled and linked against the actual iOS27.2 SDK using retained UI dependency boundaries",
    ],
    "notAccepted": ["rendered native visibility", "app/SDK acceptance", "Study22", "live providers", "physical scroll/performance", "TestFlight"],
}

def now():
    return datetime.now(timezone.utc).isoformat()

def sha(data):
    return hashlib.sha256(data).hexdigest()

def witness(data):
    return {"bytes": len(data), "sha256": sha(data)}

def require(value, message):
    if not value:
        raise RuntimeError(message)

def new(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as output:
        output.write(data)

def write_json(path, value):
    new(path, (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())

def read(path, maximum=128*1024):
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= maximum,
            "Expected bounded ordinary input: " + str(path))
    return path.read_bytes()

def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def index_bindings(root, paths):
    data = subprocess.check_output(["git", "ls-files", "--stage", "-z", "--", *paths], cwd=root, timeout=10)
    result = {}
    for row in data.split(b"\0"):
        if not row:
            continue
        entry, name = row.split(b"\t", 1)
        mode, digest, stage = entry.decode().split()
        require(mode == "100644" and stage == "0", "Unexpected production index entry")
        result[name.decode()] = digest
    require(set(result) == set(paths), "Missing original production input")
    return result

def declaration(source, marker, manifests, filename):
    require(source.count(marker) == 1, "Ambiguous original declaration: " + marker)
    start = source.index(marker)
    brace = source.index("{", start)
    depth = 1
    end = brace + 1
    while depth:
        require(end < len(source), "Unclosed original source declaration")
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
        end += 1
    text = source[start:end]
    manifests.append({
        "originalFile": filename, "marker": marker,
        "startUTF8": len(source[:start].encode()), "endUTF8": len(source[:end].encode()),
        **witness(text.encode()),
    })
    return text

def exact_expression(source, pattern, label, manifests):
    matches = list(re.finditer(pattern, source))
    require(len(matches) == 1, "Ambiguous original body expression: " + label)
    match = matches[0]
    value = match.group(1)
    manifests.append({"originalFile": PRODUCT, "bodyExpression": label,
                      "startUTF8": len(source[:match.start(1)].encode()),
                      "endUTF8": len(source[:match.end(1)].encode()), **witness(value.encode())})
    return value

def export_controller(source, manifests):
    declarations = [
        declaration(source, "    static func key(for reader:", manifests, CONTROLLER),
        declaration(source, "    private static func sourceFingerprint(", manifests, CONTROLLER),
        declaration(source, "    func isCurrent(_ reader:", manifests, CONTROLLER),
        declaration(source, "    func retry()", manifests, CONTROLLER),
    ]
    # These are the unchanged synchronous publication assignments at load entry.
    publication = "        requestKey = key\n        sourceText = reader.contentText\n"
    require(source.count(publication) == 1 and "        repository.invalidate()\n" in source,
            "Original controller publication boundary changed")
    return """import Foundation
@MainActor final class LibraryStudyLayoutController {
    private(set) var requestKey = ""
    private(set) var sourceText = ""
    let repository: LibraryStudyRepository
    init(repository: LibraryStudyRepository) { self.repository = repository }
    // Explicit graph-load boundary. Only the actual original synchronous
    // publication assignments and original repository invalidation occur here.
    func publishBoundary(_ reader: ReaderViewModel) {
        let key = Self.key(for: reader)
""" + publication + """        repository.invalidate()
    }
""" + "\n\n".join(declarations) + "\n}\n"

def export_view(source, manifests):
    candidate = "    private func setVisibility(" in source
    exact_link_identity = "    private struct LinkIdentity:" in source
    markers = ["    private struct Request:", "    private struct Snapshot {",
               "    private struct Fragment:", "    private var request:",
               "    private var currentSnapshot:", "    private func isCurrent(_ snapshot:",
               "    private func fragments("]
    if exact_link_identity:
        markers.insert(0, "    private struct LinkIdentity:")
    if candidate:
        markers += ["    private func isVisible(", "    @MainActor\n    private func setVisibility(",
                    "    @MainActor\n    private func beginPublication(",
                    "    @MainActor\n    private func retire(",
                    "    @MainActor\n    private func hydrate("]
        for exact in [
            ".onScrollVisibilityChange(threshold: 0.01) { visible in\n                    setVisibility(visible, for: link, publication: publication)",
            ".task(id: isVisible(link, publication: publication)) {\n                    await hydrate(link, publication: publication)",
            ".task(id: expected) { beginPublication(expected) }",
            ".onDisappear { if let accepted { retire(accepted) } }",
            ".id(PlaceholderIdentity(publication: publication.id, link: "
                + ("LinkIdentity(link)" if exact_link_identity else "link.id") + "))",
        ]:
            require(source.count(exact) == 1, "Candidate native visibility/lifecycle wiring changed")
            manifests.append({"originalFile": PRODUCT, "nativeWiring": exact, **witness(exact.encode())})
        begin = "beginPublication(request)"
        capture = """VisibilityPublication(id: publication.id,
            setVisible: { link, visible in setVisibility(visible, for: link, publication: publication) },
            load: { link in await hydrate(link, publication: publication) },
            retire: { retire(publication) }, isCurrent: { isCurrent(publication) })"""
    else:
        markers += ["    private enum Hydration:", "    @MainActor\n    private func hydrate()"]
        require(source.count(".task(id: request) { await hydrate() }") == 1,
                "Authentic baseline parent-task wiring changed")
        begin = "await hydrate()"
        # The original baseline has no visibility callback or per-link task.
        # Its unchanged whole-list hydrate has already run at surface begin.
        capture = """VisibilityPublication(id: publication.id,
            setVisible: { _, _ in }, load: { _ in },
            retire: {}, isCurrent: { isCurrent(publication) })"""
    declarations = [declaration(source, marker, manifests, PRODUCT) for marker in markers]
    accepted = exact_expression(source, r"(?m)^        (let accepted = currentSnapshot)$",
                                "accepted snapshot", manifests)
    failure = exact_expression(source, r"if let failure = ([^\n]+) \{", "failure", manifests)
    loading = exact_expression(source, r"\} else if ([^\n]+) \{", "loading", manifests)
    fragments = exact_expression(source, r"ForEach\((fragments\([^\n]+)\) \{ fragment in",
                                 "fragments", manifests)
    authorize = exact_expression(source, r"sourceIsCurrent: (\{ [^\n]+ \}), onTap: nil",
                                 "annotation authorization", manifests)
    retry = exact_expression(source, r"\)\) \{ (retry \+= 1) \}", "retry action", manifests)
    generated = """import Foundation
import SwiftUI
struct LinkedTextsBoundary: View {
    var body: some View { EmptyView() }
    let links: [LibraryStudyLink]
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    private final class Storage {
        var snapshot: Snapshot?
        var retry = 0
        var visiblePublications: [String: UUID] = [:]
    }
    private let storage: Storage
    private var snapshot: Snapshot? {
        get { storage.snapshot }
        nonmutating set { storage.snapshot = newValue }
    }
    private var retry: Int {
        get { storage.retry }
        nonmutating set { storage.retry = newValue }
    }
    private var visiblePublications: [String: UUID] {
        get { storage.visiblePublications }
        nonmutating set { storage.visiblePublications = newValue }
    }
    init(links: [LibraryStudyLink], model: LibraryStudyLayoutController, reader: ReaderViewModel) {
        self.links = links; self.model = model; self.reader = reader; self.storage = Storage()
    }
    private init(links: [LibraryStudyLink], model: LibraryStudyLayoutController,
                 reader: ReaderViewModel, storage: Storage) {
        self.links = links; self.model = model; self.reader = reader; self.storage = storage
    }
    func replacing(links: [LibraryStudyLink]? = nil,
                   model: LibraryStudyLayoutController? = nil) -> Self {
        Self(links: links ?? self.links, model: model ?? self.model, reader: reader, storage: storage)
    }
    func begin() async { """ + begin + """ }
    func retryRequest() { """ + retry + """ }
    var loadedIDs: [String] { currentSnapshot.map { Array($0.loaded.keys) } ?? [] }
    var failedIDs: [String] { currentSnapshot.map { Array($0.failures.keys) } ?? [] }
    func capture() -> VisibilityPublication? {
        guard let publication = currentSnapshot else { return nil }
        return """ + capture + """
    }
    func render(_ link: LibraryStudyLink) -> RenderedBoundary {
        """ + accepted + """
        if let failure = """ + failure + """ {
            return RenderedBoundary(kind: "error", failure: failure, contexts: [], sourceIsCurrent: { false })
        } else if """ + loading + """ {
            return RenderedBoundary(kind: "loading", failure: nil, contexts: [], sourceIsCurrent: { false })
        } else {
            return RenderedBoundary(kind: "text", failure: nil,
                contexts: """ + fragments + """.map(\\.context), sourceIsCurrent: """ + authorize + """)
        }
    }

""" + "\n\n".join(declarations) + "\n}\n"
    if exact_link_identity:
        generated = generated.replace("[String: UUID]", "[LinkIdentity: UUID]")
        for kind in ("loaded", "failed"):
            field = "failures" if kind == "failed" else kind
            original = f"currentSnapshot.map {{ Array($0.{field}.keys) }} ?? []"
            keyed = f"links.filter {{ currentSnapshot?.{field}[LinkIdentity($0)] != nil }}.map(\\.id)"
            generated = generated.replace(original, keyed)
        generated = generated.replace("func render(_ link: LibraryStudyLink) -> RenderedBoundary {",
            "func render(_ link: LibraryStudyLink) -> RenderedBoundary {\n        let identity = LinkIdentity(link)")
    return generated

def prepare(args):
    root = args.root.resolve(strict=True)
    full = args.fallback.resolve(strict=True)
    out = args.output.resolve()
    require(not out.exists(), "Retain every source preparation and native attempt")
    paths = PRODUCTION + [CONTROLLER, UI_BOUNDARY]
    bindings = index_bindings(root, paths + [PRODUCT])
    inputs = out / "inputs"
    inputs.mkdir(parents=True)
    bound = {}
    for relative in paths:
        data = subprocess.check_output(["git", "show", "HEAD:" + relative], cwd=root, timeout=30)
        require(blob(data) == bindings[relative], "Foreign/current source is not the original indexed input: " + relative)
        new(inputs / relative, data)
        bound[relative] = {**witness(data), "gitBlob": bindings[relative]}
    baseline = read(args.baseline)
    require(sha(baseline) == BASELINE_SHA, "The authentic prior product baseline is required")
    base_binding = subprocess.check_output(["git", "ls-tree", BASELINE_COMMIT, "--", PRODUCT], cwd=root, text=True, timeout=10).split()[2]
    require(blob(baseline) == base_binding, "Baseline bytes do not belong to retained published source")
    candidate = read(root / PRODUCT)
    require(candidate != baseline, "No product delta exists")
    new(inputs / "baseline" / PRODUCT, baseline)
    new(inputs / "candidate" / PRODUCT, candidate)
    for relative in [FIXTURE, DRIVER]:
        new(inputs / relative, read(root / relative))
    controller = (inputs / CONTROLLER).read_text()
    exports = {}
    for variant, data in [("baseline", baseline), ("candidate", candidate)]:
        destination = inputs / variant
        source = data.decode()
        manifests = []
        generated_controller = export_controller(controller, manifests).encode()
        generated_view = export_view(source, manifests).encode()
        new(destination / "OriginalControllerIdentity.swift", generated_controller)
        new(destination / "OriginalLinkedTextsBoundary.swift", generated_view)
        exports[variant] = {
            "controllerExport": witness(generated_controller), "viewExport": witness(generated_view),
            "verbatimRanges": manifests,
        }
    preparation = {
        "schemaVersion": 1, "preparedAt": now(),
        "sourceHead": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True, timeout=10).strip(),
        "sourceBranch": subprocess.check_output(["git", "branch", "--show-current"], cwd=root, text=True, timeout=10).strip(),
        "baselineCommit": BASELINE_COMMIT, "baseline": witness(baseline), "candidate": witness(candidate),
        "productionInputs": bound, "fixture": witness(read(root / FIXTURE)),
        "driver": witness(read(root / DRIVER)), "exports": exports, "boundaries": BOUNDARIES,
        "nativeExecuted": False,
    }
    write_json(out / "PREPARATION.json", preparation)
    print(json.dumps({"prepared": str(out), "preparationSHA256": sha(read(out / "PREPARATION.json")),
                      "baseline": preparation["baseline"], "candidate": preparation["candidate"],
                      "nativeExecuted": False}))

def command_run(argv, cwd, log_base, timeout, env=None):
    start = time.perf_counter()
    process = subprocess.run(argv, cwd=cwd, capture_output=True, timeout=timeout, env=env)
    new(log_base.with_suffix(".stdout"), process.stdout)
    new(log_base.with_suffix(".stderr"), process.stderr)
    return {"argv": argv, "cwd": str(cwd), "exitCode": process.returncode,
            "seconds": time.perf_counter() - start,
            "stdout": witness(process.stdout), "stderr": witness(process.stderr)}

def execute(args):
    packet = args.packet.resolve(strict=True)
    out = args.output.resolve()
    require(not out.exists(), "Use a new native attempt directory")
    out.mkdir()
    preparation_bytes = read(packet / "PREPARATION.json")
    require(sha(preparation_bytes) == args.preparation_sha256, "Preparation identity changed")
    prep = json.loads(preparation_bytes)
    inputs = packet / "inputs"
    inputs_before = {str(path.relative_to(inputs)): witness(read(path))
                     for path in inputs.rglob("*") if path.is_file()}
    for relative, expected in prep["productionInputs"].items():
        value = read(inputs / relative)
        require(witness(value) == {k: expected[k] for k in ["bytes", "sha256"]} and blob(value) == expected["gitBlob"],
                "An unchanged original production input differs")
    for variant in ["baseline", "candidate"]:
        require(witness(read(inputs / variant / PRODUCT)) == prep[variant], "Product source binding changed")
        require(witness(read(inputs / variant / "OriginalControllerIdentity.swift")) == prep["exports"][variant]["controllerExport"],
                "Controller identity extraction changed")
        require(witness(read(inputs / variant / "OriginalLinkedTextsBoundary.swift")) == prep["exports"][variant]["viewExport"],
                "View component extraction changed")
    require(witness(read(inputs / FIXTURE)) == prep["fixture"], "Matched fixture changed")
    require(witness(read(inputs / DRIVER)) == prep["driver"], "Prepared driver changed")
    new(out / "PREPARATION.json", preparation_bytes)
    environment = {
        "at": now(), "hostname": subprocess.check_output(["hostname"], text=True).strip(),
        "developerDir": os.environ.get("DEVELOPER_DIR"),
        "swiftVersion": subprocess.check_output(["/usr/bin/xcrun", "swiftc", "--version"], text=True),
        "uname": subprocess.check_output(["uname", "-a"], text=True).strip(),
        "scope": BOUNDARIES,
    }
    write_json(out / "ENVIRONMENT.json", environment)
    result = {"startedAt": now(), "status": "NOT_RUN", "preparationSHA256": sha(preparation_bytes),
              "environment": environment, "productionInputs": prep["productionInputs"],
              "baseline": prep["baseline"], "candidate": prep["candidate"], "fixture": prep["fixture"],
              "nativeUIExecuted": False, "originalProviderExecuted": False, "variants": {}}
    try:
        require("Apple Swift version 6.4.2" in environment["swiftVersion"],
                "The exact admitted Xcode27.2 Swift compiler is required")
        ios = out / "ios-candidate"
        ios.mkdir()
        ios_env = dict(os.environ)
        ios_env.pop("SDKROOT", None)
        ios_sdk = subprocess.check_output(["/usr/bin/xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"],
                                          env=ios_env, text=True, timeout=15).strip()
        ios_env["SDKROOT"] = ios_sdk
        ios_command = ["/usr/bin/xcrun", "--sdk", "iphonesimulator", "swiftc",
            "-swift-version", "6", "-parse-as-library", "-emit-library",
            "-target", "arm64-apple-ios27.0-simulator", "-sdk", ios_sdk,
            *[str(inputs / relative) for relative in PRODUCTION],
            str(inputs / "candidate" / "OriginalControllerIdentity.swift"),
            str(inputs / UI_BOUNDARY), str(inputs / "candidate" / PRODUCT),
            "-o", str(ios / "libOriginalStudyView.dylib")]
        result["wholeFileIOS27_2"] = command_run(ios_command, ios, ios / "compile", 120, env=ios_env)
        require(result["wholeFileIOS27_2"]["exitCode"] == 0, "Changed complete original view failed iOS27.2 compilation")
        vtool = subprocess.run(["/usr/bin/xcrun", "vtool", "-show-build", str(ios / "libOriginalStudyView.dylib")],
                               env=ios_env, capture_output=True, text=True, timeout=15)
        new(ios / "macho-build.txt", (vtool.stdout + vtool.stderr).encode())
        require(vtool.returncode == 0 and re.search(r"platform\s+IOSSIMULATOR", vtool.stdout)
                and re.search(r"^\s*sdk\s+27\.2\s*$", vtool.stdout, re.M),
                "Actual linked iOS simulator SDK27.2 identity failed")
        result["wholeFileIOS27_2"]["binary"] = witness(read(ios / "libOriginalStudyView.dylib", 16*1024*1024))
        result["wholeFileIOS27_2"]["machoBuild"] = vtool.stdout
        result["wholeFileIOS27_2"]["SDKROOT"] = ios_sdk
        for variant in ["baseline", "candidate"]:
            folder = out / variant
            folder.mkdir()
            executable = folder / "study-linked-text-visibility"
            command = ["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
                       "-target", "arm64-apple-macosx15.0", "-sdk", os.environ["SDKROOT"],
                       "-Xfrontend", "-strict-concurrency=complete",
                       *[str(inputs / relative) for relative in PRODUCTION],
                       str(inputs / variant / "OriginalControllerIdentity.swift"),
                       str(inputs / variant / "OriginalLinkedTextsBoundary.swift"),
                       str(inputs / FIXTURE), "-o", str(executable)]
            compiled = command_run(command, folder, folder / "compile", 120)
            item = {"compile": compiled}
            result["variants"][variant] = item
            require(compiled["exitCode"] == 0, variant + " actual Swift compilation failed")
            item["binary"] = witness(read(executable, 16*1024*1024))
            observation_path = folder / "OBSERVATION.json"
            ran = command_run([str(executable), str(observation_path), variant], folder, folder / "run", 90)
            item["run"] = ran
            require(ran["exitCode"] == 0, variant + " native regression process failed")
            observation_bytes = read(observation_path, 2*1024*1024)
            observation = json.loads(observation_bytes)
            item["observation"] = witness(observation_bytes)
            item["checks"] = {"total": observation["total"], "passed": observation["passed"], "failed": observation["failed"],
                              "loaderCalls": observation["loaderCalls"], "pending": observation["pendingProviderCallbacks"], "completedCases": observation["completedCases"]}
            checks = observation["checks"]
            require(len(checks) == len({x["name"] for x in checks}), "Check identity is not unique")
            require(observation["pendingProviderCallbacks"] == 0, "A controlled original-provider callback leaked")
            expected = {x["name"] for x in checks if x["expectedBaselineFailure"]}
            actual = {x["name"] for x in checks if not x["passed"]}
            paired = [x for x in checks if x["name"].startswith(("paired/", "shared/"))]
            case_names = observation["completedCases"]
            common_cases = {"paired/" + backend + "/" + name for backend in observation["providers"]
                            for name in ["no-visible", "visible-subset"]}
            added = ["loaded-error-retention", "hidden-cancellation", "shared-target",
                     "cancelled-slot-budget", "equal-request-replacement", "whole-row-retirement"]
            added += ["stale-visibility-" + t for t in ["provider", "unit", "edition", "mode", "exact-source-bytes", "generation"]]
            candidate_cases = {"candidate/" + backend + "/" + name
                               for backend in observation["providers"] for name in added}
            require(len(case_names) == len(set(case_names)), "A scenario was replayed")
            require(set(case_names) == common_cases | (candidate_cases if variant == "candidate" else set()),
                    "The declared focused scenario set did not fully execute")
            if variant == "baseline":
                require(expected and actual == expected,
                        "Authentic baseline does not match preregistered regressions: " + repr({"unexpected": sorted(actual-expected), "missing": sorted(expected-actual)}))
                baseline_names = [x["name"] for x in paired]
                baseline_expectations = [x["expectedBaselineFailure"] for x in paired]
                result["expectedBaselineFailures"] = sorted(expected)
            else:
                require([x["name"] for x in paired] == baseline_names
                        and [x["expectedBaselineFailure"] for x in paired] == baseline_expectations,
                        "The candidate used a different oracle")
                require(not actual, "Candidate regressions failed: " + repr(sorted(actual)))
        inputs_after = {str(path.relative_to(inputs)): witness(read(path))
                        for path in inputs.rglob("*") if path.is_file()}
        require(inputs_after == inputs_before, "Immutable source packet changed during the pair")
        result["productionInputsUnchangedAfter"] = True
        result["status"] = "PASS_PORTABLE_EXACT_SOURCE_VISIBLE_HYDRATION"
    except Exception as error:
        result["status"] = "FAIL"
        result["error"] = repr(error)
    finally:
        result["finishedAt"] = now()
        write_json(out / "RESULT.json", result)
        print(json.dumps({"status": result["status"], "result": str(out / "RESULT.json"),
                          "variants": {key: value.get("checks", value.get("compile")) for key, value in result["variants"].items()},
                          "error": result.get("error")}))
    return 0 if result["status"].startswith("PASS_") else 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="operation", required=True)
    prep = sub.add_parser("prepare")
    prep.add_argument("--root", type=Path, required=True)
    prep.add_argument("--fallback", type=Path, required=True)
    prep.add_argument("--baseline", type=Path, required=True)
    prep.add_argument("--output", type=Path, required=True)
    run = sub.add_parser("run")
    run.add_argument("--packet", type=Path, required=True)
    run.add_argument("--output", type=Path, required=True)
    run.add_argument("--preparation-sha256", required=True)
    args = parser.parse_args()
    return prepare(args) if args.operation == "prepare" else execute(args)

if __name__ == "__main__":
    raise SystemExit(main())
