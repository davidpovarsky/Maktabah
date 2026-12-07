#!/usr/bin/env python3
"""Original Reader legacy navigation task ownership and publication regression.

The actual complete navigation Tasks are retained through an exact reversible
handle-only seam, and await Task.value proves completion. The original Content
extension, coordinator, publisher, observed Reader properties and model/registry
sources compile unchanged. Synchronous DB queries and remaining UI/provider
fields are explicit ports; the gates force old-query/new-query completion order.
No SQL correctness, rendered iOS/App, corpus, SDK or release acceptance claim.
"""
from pathlib import Path
import argparse, datetime, hashlib, importlib.util, json, os, subprocess, time, uuid

OWNER = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
CONTENT = "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift"
UNIT = "Source/Otzaria/Reading/OtzariaReadingUnit.swift"
MAPPER = "Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift"
BOUNDARY = "Tests/HQ/reader/TOCNavigationContinuityBoundary.swift"
FIXTURE = "Tests/HQ/reader/ReaderLegacyJumpOwnershipTests.swift"
DRIVER = "Tests/HQ/reader/ReaderLegacyJumpOwnershipControls.py"
ORIGINAL_DRIVER = "Tests/HQ/reader/TOCErrorRecoveryControls.py"
TOC_DRIVER = "Tests/HQ/reader/TOCNavigationContinuityControls.py"
EXTRA = [
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift",
    "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
    "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift",
    "Source/Features/Reader/Models/BookContent.swift",
    "Source/Otzaria/Reading/OtzariaLineAnchor.swift", UNIT, CONTENT,
]
REFERENCES = [
    OWNER, MAPPER, BOUNDARY, FIXTURE, DRIVER, ORIGINAL_DRIVER, TOC_DRIVER,
    "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift",
    "Source/Core/ViewModels/Protocols/ViewModelProtocols.swift",
    "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift",
    "Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift",
]

def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(b): return hashlib.sha256(b).hexdigest()
def witness(b): return {"bytes": len(b), "sha256": sha(b)}
def gitblob(b): return hashlib.sha1(b"blob " + str(len(b)).encode() + b"\0" + b).hexdigest()
def require(v, m):
    if not v: raise RuntimeError(m)
def write(p, v):
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(v, indent=2, ensure_ascii=False, sort_keys=True) + "\n")
def member(s, marker):
    require(s.count(marker) == 1, "Nonunique original declaration: " + marker)
    start = s.index(marker); opening = s.index("{", start); depth = 0
    for i in range(opening, len(s)):
        if s[i] == "{": depth += 1
        elif s[i] == "}":
            depth -= 1
            if depth == 0: return s[start:i+1]
    raise RuntimeError("Unclosed declaration: " + marker)
def between(s, a, b):
    require(s.count(a) == s.count(b) == 1, "Nonunique source delimiters")
    require(s.index(a) < s.index(b), "Invalid source order")
    return s[s.index(a):s.index(b)]

def source(repo, path, rev=None):
    if rev:
        return subprocess.check_output(["git", "-C", str(repo), "show", rev + ":" + path])
    p = repo / path
    if p.is_file(): return p.read_bytes()
    return subprocess.check_output(["git", "-C", str(repo), "show", "HEAD:" + path])

def prepare(args):
    repo, out = args.repo.resolve(), args.output.resolve()
    require(not out.exists(), "Output must be new")
    original_path = repo / ORIGINAL_DRIVER
    spec = importlib.util.spec_from_file_location("original_legacy_jump_toc_support", original_path)
    old = importlib.util.module_from_spec(spec); spec.loader.exec_module(old)
    paths = list(dict.fromkeys(old.SOURCE_PATHS + EXTRA + REFERENCES))
    out.mkdir(parents=True); generated = out / "generated"; generated.mkdir()
    raw, bound, emitted, declarations = {}, {}, {}, {}
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    for path in paths:
        data = source(repo, path, args.revision if path.startswith("Source/") else None)
        raw[path] = data
        bound[path] = {**witness(data), "gitBlob": gitblob(data)}
        q = out / "inputs" / path; q.parent.mkdir(parents=True, exist_ok=True); q.write_bytes(data)
    def emit(name, s, paths, kind):
        data = s.encode(); (generated / name).write_bytes(data)
        emitted[name] = {**witness(data), "kind": kind, "sources": {p: bound[p] for p in paths}}
    def extract(path, marker):
        value = member(raw[path].decode(), marker)
        declarations[path + "::" + marker] = witness(value.encode())
        return value
    for i, path in enumerate(old.SOURCE_PATHS + EXTRA):
        text = raw[path].decode(); kind = "whole original source"
        if path.endswith("/LegacyIdentityRegistry.swift"):
            before = "static let shared = LegacyIdentityRegistry()"
            after = 'static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: RegressionStorage.suite)!)'
            require(text.count(before) == 1, "Original registry singleton")
            adapted = text.replace(before, after) + old.REGISTRY_INSPECTION
            require(adapted.removesuffix(old.REGISTRY_INSPECTION).replace(after, before) == text,
                    "Registry isolation must reverse to exact original")
            text = adapted; kind = "whole original with reversible disposable defaults/observational drain"
        elif path.endswith("/String+TextCleaning.swift"):
            text = "import Foundation\nextension String {\n" + extract(path, "    func removingHarakat()") + "\n}\n"
            kind = "exact original removingHarakat member"
        emit(f"{i:02d}-{Path(path).name}", text, [path], kind)
    owner = raw[OWNER].decode()
    fragments = {
        "__ORIGINAL_BOOK__": extract(OWNER, "    var currentBook:"),
        "__ORIGINAL_EDITION__": between(owner, "    // MARK: - Selected text edition", "    enum PendingReaderScrollTarget:"),
        "__ORIGINAL_LOCATOR__": extract(OWNER, "    var currentLocator:"),
        "__ORIGINAL_TOC__": between(owner, "    @ObservationIgnored\n    lazy var tocViewModel:", "    @ObservationIgnored\n    var bookConnection:"),
        "__ORIGINAL_SLIDER__": extract(OWNER, "    func navigateToNavigationItem(at index:"),
        "__ORIGINAL_PUBLISHER__": extract(OWNER, "    func updateContentState(with content:"),
    }
    # Reuse the accepted explicit TOC carrier, with only new fixture ports.
    boundary = raw[BOUNDARY].decode()
    original_connection = member(boundary, "final class BookConnection:")
    boundary = boundary.replace(original_connection, "// Legacy query port is declared in this fixture's controls.")
    boundary = boundary.replace("    var currentDestination: LibraryReaderDestination?", "    var originalNavigationTasks: [Task<Void, Never>] = []\n    var fixturePublications: [Int] = []\n    var totalParts = 0\n    var minPageInPart = 0\n    var maxPageInPart = 0\n    var currentDestination: LibraryReaderDestination?")
    for marker, value in fragments.items():
        require(boundary.count(marker) == 1, "Original carrier marker " + marker)
        boundary = boundary.replace(marker, value)
    selection = "    private(set) var selectedTOCStructure: ReaderTOCStructureSelection?"
    require(owner.count(selection) == 1, "Original selected TOC property")
    setter = extract(OWNER, "    private func setTOCStructureSelection(")
    boundary = boundary.replace("    var currentDestination: LibraryReaderDestination?", selection + "\n" + setter
                                + "\n    var currentDestination: LibraryReaderDestination?")
    emit("ReaderBoundary.swift", boundary, [OWNER, BOUNDARY],
         "existing explicit provider/UI/legacy carrier; exact original Reader declarations")
    nav = "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift"
    text = raw[nav].decode()
    task_seams = {}
    for marker in ["    func updateNavigationLimits()", "    func jumpToPart(_ part:", "    func jumpToPage(_ page:"]:
        original = member(text, marker)
        old = "        Task.detached { [weak self] in"
        new = "        let observedOriginalTask = Task.detached { [weak self] in"
        require(original.count(old) == 1, "Exactly one original task per method")
        adapted = original.replace(old, new)
        suffix = "\n        originalNavigationTasks.append(observedOriginalTask)\n    }"
        require(adapted.endswith("\n    }"), "Original method end")
        adapted = adapted[:-6] + suffix
        inverse = adapted.replace(suffix, "\n    }").replace(new, old)
        require(inverse == original, "Task handle seam must invert to entire original method")
        task_seams[marker] = {"original": witness(original.encode()), "adapted": witness(adapted.encode()), "inverseExact": True}
        text = text.replace(original, adapted)
    emit("OriginalNavigation.swift", text, [nav], "whole original navigation, reversible Task handle-only observation")
    state = "Source/Core/ViewModels/Protocols/ViewModelProtocols.swift"
    emit("OriginalViewModelState.swift", "import Foundation\n" + extract(state, "public enum ViewModelState:") + "\n",
         [state], "exact original state enum")
    selection_path = "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift"
    shared_models = "Source/LibraryBackend/LibraryBackendModels.swift"
    if "struct ReaderTOCStructureSelection:" not in raw[shared_models].decode():
        emit("OriginalTOCSelection.swift", "import Foundation\n" + extract(selection_path, "struct ReaderTOCStructureSelection:") + "\n",
             [selection_path], "exact original declaration, once; product relocation remains build owner's task")
    # When the build owner's unchanged shared-contract relocation is present,
    # the whole original LibraryBackendModels input already supplies this type.
    # Never add a second test or product declaration.
    emit("LegacyJumpControls.swift", raw[FIXTURE].decode(), [FIXTURE], "new finite controls and declared legacy query ports")
    manifest = {"preparedAt": now(), "head": head, "revision": args.revision,
                "scope": __doc__, "inputs": bound, "generated": emitted, "declarations": declarations,
                "carrierOriginalFragments": {k: witness(v.encode()) for k,v in fragments.items()},
                "taskHandleSeams": task_seams, "nativeExecuted": False}
    manifest["packetFiles"] = {str(q.relative_to(out)): witness(q.read_bytes()) for q in out.rglob("*") if q.is_file()}
    write(out / "PREPARATION.json", manifest)
    print(json.dumps({"prepared": str(out), "preparationSHA256": sha((out / "PREPARATION.json").read_bytes()),
                      "revision": args.revision, "inputs": len(bound)}))

def run(args):
    packet, out = args.packet.resolve(), args.output.resolve()
    require(not out.exists(), "Execution output must be new")
    preparation = (packet / "PREPARATION.json").read_bytes()
    require(sha(preparation) == args.preparation_sha256, "Preparation binding")
    p = json.loads(preparation)
    for path, info in p["packetFiles"].items():
        require(witness((packet / path).read_bytes()) == info, "Input changed: " + path)
    out.mkdir(parents=True)
    env = os.environ.copy(); env["DEVELOPER_DIR"] = "/Applications/Xcode_27.2.app/Contents/Developer"
    env["OTZ_TOC_CONTINUITY_SUITE"] = "org.otzaria.reader-legacy-jump." + uuid.uuid4().hex
    env["CLANG_MODULE_CACHE_PATH"] = str(out / "module-cache")
    env["SWIFT_MODULECACHE_PATH"] = str(out / "module-cache")
    commands = []
    def command(name, argv, timeout):
        start = time.monotonic()
        try:
            r = subprocess.run(argv, env=env, capture_output=True, timeout=timeout)
            code, stdout, stderr = r.returncode, r.stdout, r.stderr
        except subprocess.TimeoutExpired as e:
            code, stdout, stderr = 124, e.stdout or b"", (e.stderr or b"") + b"\nTIMEOUT\n"
        (out / (name + ".stdout")).write_bytes(stdout); (out / (name + ".stderr")).write_bytes(stderr)
        entry = {"name": name, "argv": argv, "exitCode": code, "seconds": time.monotonic()-start,
                 "stdout": witness(stdout), "stderr": witness(stderr)}
        commands.append(entry)
        return code, stdout.decode(errors="replace"), stderr.decode(errors="replace")
    result = {"startedAt": now(), "preparationSHA256": args.preparation_sha256, "scope": __doc__,
              "suite": env["OTZ_TOC_CONTINUITY_SUITE"], "compileExit": None, "runtimeExit": None,
              "status": "INCOMPLETE", "nativeUIExecuted": False, "realProviderExecuted": False}
    try:
        version = command("swift-version", ["/usr/bin/xcrun", "swiftc", "--version"], 15)
        sdk = command("sdk", ["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-path"], 15)
        require(version[0] == sdk[0] == 0, "Original Apple toolchain unavailable")
        result["toolchain"] = {"version": version[1], "sdk": sdk[1].strip(), "developerDir": env["DEVELOPER_DIR"]}
        env["SDKROOT"] = sdk[1].strip()
        binary = out / "reader-legacy-jump-controls"
        compile_argv = ["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete",
                        "-parse-as-library", "-sdk", sdk[1].strip(), "-module-cache-path", str(out / "module-cache"),
                        *[str(packet / "generated" / name) for name in p["generated"]], "-o", str(binary)]
        c = command("compile", compile_argv, 150); result["compileExit"] = c[0]
        if c[0] == 0:
            rr = command("runtime", [str(binary), str(out / "OBSERVATION.json")], 45)
            result["runtimeExit"] = rr[0]
            observation = json.loads((out / "OBSERVATION.json").read_text())
            checks = observation["checks"]
            expected = json.loads((packet / "inputs" / FIXTURE).read_text().split("/* FIXED_INVENTORY\n")[1].split("\nEND_FIXED_INVENTORY */")[0])
            require([c["group"]+"/"+c["name"] for c in checks] == expected, "Fixed ordered check inventory")
            require(len(set(expected)) == len(expected), "Duplicate assertions")
            require(all(c["passed"] == (c["actual"] == c["expected"]) for c in checks), "Verdict mismatch")
            result["checks"] = {"total": len(checks), "passed": sum(c["passed"] for c in checks),
                                "failed": sum(not c["passed"] for c in checks)}
            result["setupErrors"] = observation["setupErrors"]
            result["outstandingLegacyReads"] = observation["outstandingLegacyReads"]
            result["originalTasksCreated"] = observation["originalTasksCreated"]
            result["originalTasksJoined"] = observation["originalTasksJoined"]
            result["registryQuiescent"] = observation["registryQuiescent"]
            result["defaultsEmptyAfterCleanup"] = observation["defaultsEmptyAfterCleanup"]
            result["observation"] = witness((out / "OBSERVATION.json").read_bytes())
            result["status"] = "PASS_COMPONENT" if rr[0] == 0 and result["checks"]["failed"] == 0 and not result["setupErrors"] and result["outstandingLegacyReads"] == 0 and result["originalTasksCreated"] == result["originalTasksJoined"] else "FAIL_COMPONENT"
        else: result["status"] = "COMPILE_FAILED"
    except Exception as e:
        result["status"] = "HARNESS_FAILED"; result["error"] = repr(e)
    result["inputsUnchangedAfter"] = all(witness((packet / path).read_bytes()) == info for path,info in p["packetFiles"].items())
    result["finishedAt"] = now(); result["commands"] = commands
    write(out / "RESULT.json", result)
    print(json.dumps({k:v for k,v in result.items() if k not in ["commands","scope"]}))
    return 0 if result["status"] == "PASS_COMPONENT" and result["inputsUnchangedAfter"] else 1

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__); sub = parser.add_subparsers(dest="action", required=True)
    pp = sub.add_parser("prepare"); pp.add_argument("--repo", type=Path, required=True); pp.add_argument("--output", type=Path, required=True); pp.add_argument("--revision")
    rp = sub.add_parser("run"); rp.add_argument("--packet", type=Path, required=True); rp.add_argument("--output", type=Path, required=True); rp.add_argument("--preparation-sha256", required=True)
    args = parser.parse_args()
    if args.action == "prepare": prepare(args)
    else: raise SystemExit(run(args))
