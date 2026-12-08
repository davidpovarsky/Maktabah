#!/usr/bin/env python3
"""Run the exact-source LinkedTexts display-state/context delta on native Swift.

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
FIXTURE = "Tests/HQ/study-layout/StudyLinkedTextSnapshotChecks.swift"
DRIVER = "Tests/HQ/study-layout/study_linked_text_snapshot_checks.py"
BASELINE_SHA = "59d43b9076f764793f52b31223bc116a9e455bfb1f887cf9b9975a8f60549938"
BASELINE_COMMIT = "8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6"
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
    "scope": "portable native exact-source Study LinkedTexts display-state/context regression",
    "verbatim": [
        "whole production Foundation files listed in productionInputs",
        "LinkedTexts Request, Hydration, Fragment, request, fragments and hydrate",
        "candidate Snapshot, currentSnapshot and isCurrent",
        "original body failure/loading/fragment expressions and sourceIsCurrent closure",
        "controller key, exact-byte sourceFingerprint, isCurrent and retry",
    ],
    "explicitBoundaries": [
        "SwiftUI View value copied as a MainActor struct; State wrappers represented by one shared reference storage per view identity",
        "actual SwiftUI.View protocol supplies the original preconcurrency MainActor isolation context; its EmptyView body is unused",
        "SwiftUI layout and AnnotatedText rendering omitted; original body state predicates and annotation authorization closure are executed",
        "reader properties and controller publication scheduling are boundary objects; original controller identity predicates execute unchanged",
        "provider completions are controlled callbacks injected through the original LibraryStudyRepository; no real-provider acceptance",
    ],
    "notAccepted": ["SwiftUI/UIKit rendering", "native iOS application", "SDK route", "Study22", "device", "TestFlight"],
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
    candidate = "    private struct Snapshot {" in source
    markers = ["    private struct Request:", "    private enum Hydration:", "    private struct Fragment:",
               "    private var request:"]
    if candidate:
        markers += ["    private struct Snapshot {", "    private var currentSnapshot:", "    private func isCurrent(_ snapshot:"]
    markers += ["    private func fragments(", "    @MainActor\n    private func hydrate()"]
    declarations = [declaration(source, marker, manifests, PRODUCT) for marker in markers]
    if candidate:
        storage_fields = "        var snapshot: Snapshot?\n"
        properties = """    private var snapshot: Snapshot? {
        get { storage.snapshot }
        nonmutating set { storage.snapshot = newValue }
    }
"""
    else:
        storage_fields = """        var loaded: [String: [LibraryTextSegment]] = [:]
        var failures: [String: String] = [:]
"""
        properties = """    private var loaded: [String: [LibraryTextSegment]] {
        get { storage.loaded }
        nonmutating set { storage.loaded = newValue }
    }
    private var failures: [String: String] {
        get { storage.failures }
        nonmutating set { storage.failures = newValue }
    }
"""
    accepted = exact_expression(source, r"(?m)^        (let accepted = currentSnapshot)$",
                                "accepted snapshot", manifests) if candidate else ""
    failure = exact_expression(source, r"if let failure = ([^\n]+) \{", "failure", manifests)
    loading = exact_expression(source, r"\} else if ([^\n]+) \{", "loading", manifests)
    fragments = exact_expression(source, r"ForEach\((fragments\([^\n]+)\) \{ fragment in",
                                 "fragments", manifests)
    authorize = exact_expression(source, r"sourceIsCurrent: (\{ [^\n]+ \}), onTap: nil",
                                 "annotation authorization", manifests)
    retry = exact_expression(source, r"\)\) \{ (retry \+= 1) \}", "retry action", manifests)
    return """import Foundation
import SwiftUI
struct LinkedTextsBoundary: View {
    var body: some View { EmptyView() }
    let links: [LibraryStudyLink]
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    // The only State substitution: shared reference storage across View copies.
    private final class Storage {
""" + storage_fields + """        var retry = 0
    }
    private let storage: Storage
""" + properties + """    private var retry: Int {
        get { storage.retry }
        nonmutating set { storage.retry = newValue }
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
    func run() async { await hydrate() }
    func retryRequest() { """ + retry + """ }
    func sameRequest(as other: Self) -> Bool { request == other.request }
    // UI containers are omitted. The product's exact branch predicates,
    // fragments call and captured sourceIsCurrent closure are executed.
    func render() -> RenderedBoundary {
        """ + accepted + """
        let link = links[0]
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

def prepare(args):
    root = args.root.resolve(strict=True)
    full = args.fallback.resolve(strict=True)
    out = args.output.resolve()
    require(not out.exists(), "Retain every source preparation and native attempt")
    paths = PRODUCTION + [CONTROLLER]
    bindings = index_bindings(root, paths + [PRODUCT])
    inputs = out / "inputs"
    inputs.mkdir(parents=True)
    bound = {}
    for relative in paths:
        path = root / relative
        if not path.is_file():
            path = full / relative
        data = read(path)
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

def command_run(argv, cwd, log_base, timeout):
    start = time.perf_counter()
    process = subprocess.run(argv, cwd=cwd, capture_output=True, timeout=timeout)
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
        for variant in ["baseline", "candidate"]:
            folder = out / variant
            folder.mkdir()
            executable = folder / "study-linked-text-snapshot"
            command = ["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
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
            ran = command_run([str(executable), str(observation_path)], folder, folder / "run", 45)
            item["run"] = ran
            require(ran["exitCode"] == 0, variant + " native regression process failed")
            observation_bytes = read(observation_path, 2*1024*1024)
            observation = json.loads(observation_bytes)
            item["observation"] = witness(observation_bytes)
            item["checks"] = {"total": observation["total"], "passed": observation["passed"], "failed": observation["failed"],
                              "loaderCalls": observation["loaderCalls"], "pending": observation["pendingProviderCallbacks"]}
            checks = observation["checks"]
            require(len(checks) == len({x["name"] for x in checks}), "Check identity is not unique")
            require(observation["pendingProviderCallbacks"] == 0, "A controlled original-provider callback leaked")
            expected = {x["name"] for x in checks if x["expectedBaselineFailure"]}
            actual = {x["name"] for x in checks if not x["passed"]}
            if variant == "baseline":
                require(expected and actual == expected,
                        "Authentic baseline does not match preregistered regressions: " + repr({"unexpected": sorted(actual-expected), "missing": sorted(expected-actual)}))
                baseline_names = [x["name"] for x in checks]
                baseline_expectations = [x["expectedBaselineFailure"] for x in checks]
                result["expectedBaselineFailures"] = sorted(expected)
            else:
                require([x["name"] for x in checks] == baseline_names
                        and [x["expectedBaselineFailure"] for x in checks] == baseline_expectations,
                        "The candidate used a different oracle")
                require(not actual, "Candidate regressions failed: " + repr(sorted(actual)))
        inputs_after = {str(path.relative_to(inputs)): witness(read(path))
                        for path in inputs.rglob("*") if path.is_file()}
        require(inputs_after == inputs_before, "Immutable source packet changed during the pair")
        result["productionInputsUnchangedAfter"] = True
        result["status"] = "PASS_PORTABLE_EXACT_SOURCE_STUDY_DISPLAY_SNAPSHOT"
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
