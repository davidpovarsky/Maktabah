#!/usr/bin/env python3
"""Original TOC/navigation continuity: exact source, explicit provider/UI boundaries."""
from pathlib import Path
import argparse, datetime, hashlib, importlib.util, json, os, subprocess, tarfile, time, uuid

BASE = "52bc1cb3217b0bf8bc231be38c4237257cc6980f"
MODEL = "Source/Features/Reader/ViewModel/BookTOCViewModel.swift"
CONTENT = "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift"
OWNER = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
BOUNDARY = "Tests/HQ/reader/TOCNavigationContinuityBoundary.swift"
FIXTURE = "Tests/HQ/reader/TOCNavigationContinuityTests.swift"
DRIVER = "Tests/HQ/reader/TOCNavigationContinuityControls.py"
OLD_DRIVER = "Tests/HQ/reader/TOCErrorRecoveryControls.py"
LIFE_SUPPORT = "Tests/HQ/reader/TOCLoadLifecycleSupport.swift"
LIFE_TESTS = "Tests/HQ/reader/TOCLoadLifecycleTests.swift"
EXTRA = [
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift",
    "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
    "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift",
    "Source/Features/Reader/Models/BookContent.swift",
]
REFERENCES = [
    OWNER, CONTENT, "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift",
    "Source/Core/ViewModels/Protocols/ViewModelProtocols.swift",
]
SCOPE = ("Complete original BookTOCViewModel, Reader+Content, original request coordinator, "
         "SQLite identity registry, model/parser/string sources; exact original reader ownership/"
         "publication/lazy TOC/slider/page/TOC-selection declarations. Explicit provider, render, "
         "legacy-connection and remaining Reader carrier fields. No live provider, mounted UI, "
         "full application or release acceptance.")
def sha(b): return hashlib.sha256(b).hexdigest()
def witness(b): return {"bytes": len(b), "sha256": sha(b)}
def gitblob(b): return hashlib.sha1(b"blob " + str(len(b)).encode() + b"\0" + b).hexdigest()
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def require(value, message):
    if not value: raise RuntimeError(message)
def write_json(p, v):
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(v, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
def member(s, marker):
    require(s.count(marker) == 1, "Original declaration not unique: " + marker)
    a = s.index(marker); opening = s.index("{", a); depth = 0
    for i in range(opening, len(s)):
        if s[i] == "{": depth += 1
        elif s[i] == "}":
            depth -= 1
            if depth == 0: return s[a:i + 1]
    raise RuntimeError("Unclosed declaration " + marker)
def between(s, a, b):
    require(s.count(a) == s.count(b) == 1, "Original boundaries not unique")
    start, end = s.index(a), s.index(b)
    require(end > start, "Original declaration order")
    return s[start:end]
def prepare(args):
    root, out = args.repo.resolve(), args.output.resolve()
    require(not out.exists(), "Preparation must be new")
    head = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    old_path = root / OLD_DRIVER
    fallback = Path("/Users/m1/builds/otz-integration-release-82e3b3e5/source")
    if not old_path.exists(): old_path = fallback / OLD_DRIVER
    spec = importlib.util.spec_from_file_location("original_toc_recovery", old_path)
    old = importlib.util.module_from_spec(spec); spec.loader.exec_module(old)
    paths = list(dict.fromkeys(old.SOURCE_PATHS + EXTRA + REFERENCES + [
        BOUNDARY, FIXTURE, DRIVER, OLD_DRIVER, LIFE_SUPPORT, LIFE_TESTS]))
    out.mkdir(parents=True); inputs = out / "inputs"; inputs.mkdir()
    bound = {}; raw = {}
    for path in paths:
        index = subprocess.check_output(["git", "-C", str(root), "ls-files", "-s", "--", path], text=True).split()
        require(len(index) >= 2, "Tracked input required " + path)
        p = root / path
        if not p.is_file(): p = fallback / path
        data = p.read_bytes()
        require(gitblob(data) == index[1], "Input does not match exact committed blob " + path)
        raw[path] = data
        target = inputs / "source" / path; target.parent.mkdir(parents=True, exist_ok=True); target.write_bytes(data)
        bound[path] = {**witness(data), "gitBlob": index[1]}
    generated_manifest = {}; declarations = {}
    for variant in ["baseline", "candidate"]:
        sources = dict(raw)
        if variant == "baseline":
            for path in [MODEL, CONTENT, OWNER]:
                sources[path] = subprocess.check_output(["git", "-C", str(root), "show", BASE + ":" + path])
        generated = inputs / variant; generated.mkdir()
        manifest = {}
        def emit(name, text, source_paths, kind):
            data = text.encode(); (generated / name).write_bytes(data)
            manifest[name] = {**witness(data), "scope": kind,
                "sources": {p: witness(sources[p]) for p in source_paths}}
        for i, path in enumerate(old.SOURCE_PATHS + EXTRA + [CONTENT]):
            source = sources[path].decode(); kind = "complete original source"
            if path.endswith("/LegacyIdentityRegistry.swift"):
                before = "static let shared = LegacyIdentityRegistry()"
                after = 'static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: RegressionStorage.suite)!)'
                require(source.count(before) == 1, "Original registry singleton")
                transformed = source.replace(before, after) + old.REGISTRY_INSPECTION
                require(transformed.removesuffix(old.REGISTRY_INSPECTION).replace(after, before) == source, "Reversible owned suite only")
                source = transformed; kind = "complete original; reversible owned UserDefaults suite and original observational drain"
            elif path.endswith("/String+TextCleaning.swift"):
                source = "import Foundation\nextension String {\n" + old.member(source, "    func removingHarakat()") + "\n}\n"
                kind = "verbatim original removingHarakat; unrelated UI utilities excluded"
            emit(f"{i:02d}-{Path(path).name}", source, [path], kind)
        owner = sources[OWNER].decode()
        fragments = {
            "__ORIGINAL_BOOK__": member(owner, "    var currentBook:"),
            "__ORIGINAL_EDITION__": between(owner, "    // MARK: - Selected text edition", "    enum PendingReaderScrollTarget:"),
            "__ORIGINAL_LOCATOR__": member(owner, "    var currentLocator:"),
            "__ORIGINAL_TOC__": between(owner, "    @ObservationIgnored\n    lazy var tocViewModel:",
                                                   "    @ObservationIgnored\n    var bookConnection:"),
            "__ORIGINAL_SLIDER__": member(owner, "    func navigateToNavigationItem(at index:"),
            "__ORIGINAL_PUBLISHER__": member(owner, "    func updateContentState(with content:"),
        }
        boundary = raw[BOUNDARY].decode()
        for marker, value in fragments.items():
            require(boundary.count(marker) == 1, "Boundary marker " + marker)
            boundary = boundary.replace(marker, value)
        emit("ReaderBoundary.swift", boundary, [OWNER, BOUNDARY], "verbatim original declarations in explicit @MainActor @Observable carrier")
        declarations[variant] = {k: witness(v.encode()) for k, v in fragments.items()}
        nav_path = "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift"
        nav = sources[nav_path].decode()
        emit("OriginalNavigation.swift", nav[:nav.index("    // MARK: - Navigation Limits")] + "}\n",
             [nav_path], "verbatim original paging/navigation prefix; unrelated legacy async limits excluded")
        ios_path = "Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift"
        emit("OriginalTOCSelection.swift", "import Foundation\nextension ReaderViewModel {\n"
             + member(sources[ios_path].decode(), "    func didSelectTOCNode(_ node:") + "\n}\n",
             [ios_path], "verbatim original TOC node action")
        state_path = "Source/Core/ViewModels/Protocols/ViewModelProtocols.swift"
        emit("OriginalViewModelState.swift", "import Foundation\n" + member(sources[state_path].decode(), "public enum ViewModelState:") + "\n",
             [state_path], "complete original ViewModelState enum")
        emit("Controls.swift", raw[FIXTURE].decode(), [FIXTURE], "identical assertions, preregistered expected baseline failures")
        generated_manifest[variant] = manifest
        for path in [MODEL, CONTENT, OWNER]:
            target = inputs / variant / "source" / path; target.parent.mkdir(parents=True, exist_ok=True); target.write_bytes(sources[path])
    # The original lifecycle assertions stay byte-for-byte unchanged.
    # Only their explicit non-production support learns the production class
    # identity and already-existing backend-generation fields.
    life = inputs / "lifecycle"; life.mkdir()
    support = raw[LIFE_SUPPORT].decode()
    old_book = "struct BooksData: Sendable {\n    let id: Int\n    let book: String\n    let backendLocator: TextLocator?\n}"
    new_book = ("final class BooksData: @unchecked Sendable {\n    let id: Int\n    let book: String\n"
                "    let backendLocator: TextLocator?\n    init(id: Int, book: String, backendLocator: TextLocator?) {\n"
                "        self.id = id; self.book = book; self.backendLocator = backendLocator\n    }\n}")
    require(support.count(old_book) == 1, "Original explicit book boundary")
    support = support.replace(old_book, new_book)
    before = "@MainActor final class BackendCoordinator {\n    static let shared = BackendCoordinator()"
    after = before + "\n    var activeBackendID: BackendID = .sefaria\n    var generation: UInt64 = 1"
    require(support.count(before) == 1, "Original coordinator boundary")
    support = support.replace(before, after) + "\ntypealias BackendID = TextLocator.Backend\n"
    require(support.count("func id(for locator: TextLocator) -> Int {") == 1, "Original identity boundary")
    support = support.replace("func id(for locator: TextLocator) -> Int {", "func id(for locator: TextLocator) throws -> Int {")
    (life / "Support.swift").write_text(support)
    (life / "Checks.swift").write_bytes(raw[LIFE_TESTS])
    for path in [MODEL, "Source/Features/Reader/Models/TOCNode.swift"]:
        (life / Path(path).name).write_bytes(raw[path])
    manifest = {"preparedAt": now(), "sourceHead": head, "baseline": BASE, "scope": SCOPE,
                "boundInputs": bound, "generated": generated_manifest, "declarations": declarations,
                "lifecycle": {p.name: witness(p.read_bytes()) for p in life.iterdir()},
                "nativeExecuted": False}
    manifest["packetFiles"] = {str(p.relative_to(out)): witness(p.read_bytes()) for p in out.rglob("*") if p.is_file()}
    write_json(out / "PREPARATION.json", manifest)
    print(json.dumps({"sourceHead": head, "preparation": str(out), "preparationSHA256": sha((out / "PREPARATION.json").read_bytes()), "nativeExecuted": False}))
def command(argv, folder, name, env, timeout):
    start = time.monotonic()
    try:
        p = subprocess.run(argv, env=env, capture_output=True, timeout=timeout)
        code, stdout, stderr = p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired as e:
        code, stdout, stderr = None, e.stdout or b"", (e.stderr or b"") + b"\nTIMEOUT\n"
    (folder / (name + ".stdout")).write_bytes(stdout)
    (folder / (name + ".stderr")).write_bytes(stderr)
    return {"argv": argv, "exitCode": code, "seconds": time.monotonic() - start,
            "stdout": witness(stdout), "stderr": witness(stderr)}

REUSE_RESULT_SHA = "f9117c208c4efb0f90df865fb4719be4eae7dc169cb429b4083f285844c49b1d"
REUSE_OBSERVATION_SHA = "411a3c05c4dd63f95820c781ad177f866b50e566fd3da270383f01e3a98459ae"
REUSE_PREPARATION_SHA = "d429a67655ad059fcd4eaa5fb52163a62a5d889103e2e42fa36d71b61ac4a32b"
def qualified_baseline_reuse(path, packet, prep, toolchain):
    path = path.resolve(strict=True)
    old_packet = path.parent / "packet"
    result_raw = (path / "RESULT.json").read_bytes()
    observation_raw = (path / "baseline/OBSERVATION.json").read_bytes()
    old_prep_raw = (old_packet / "PREPARATION.json").read_bytes()
    require(sha(result_raw) == REUSE_RESULT_SHA and sha(observation_raw) == REUSE_OBSERVATION_SHA
            and sha(old_prep_raw) == REUSE_PREPARATION_SHA, "Retained native02 identities changed")
    result, observation, old = json.loads(result_raw), json.loads(observation_raw), json.loads(old_prep_raw)
    require(result["status"] == "FAIL" and result["preparationSHA256"] == REUSE_PREPARATION_SHA
            and result["sourceHead"] == "46474e06f683ba1f99b77bf1d350d540ee29581c"
            and result["variants"]["baseline"]["compile"]["exitCode"] == 0
            and result["variants"]["baseline"]["run"]["exitCode"] == 1,
            "Original native02 outcome must remain failed")
    require(result["toolchain"] == toolchain, "Changed compiler/SDK cannot reuse native02")
    closed = json.loads((path.parent / "supervisor01/LEASE-CLOSED.json").read_text())
    require(closed["state"] == "finished" and closed["estimate_incremental_bytes"] == 0
            and closed["child_pid"] is None, "Retained native02 must be closed")
    for name, expected in old["packetFiles"].items():
        require(witness((old_packet / name).read_bytes()) == expected, "Retained input changed " + name)
    for variant in ["baseline", "candidate"]:
        for name, expected in old["generated"][variant].items():
            if name != "Controls.swift":
                require(prep["generated"][variant][name] == expected, "Non-control source changed " + name)
    old_fixture = (old_packet / "inputs/source" / FIXTURE).read_text()
    new_fixture = (packet / "inputs/source" / FIXTURE).read_text()
    require(old_fixture[:old_fixture.index("    static func ordinary(")] ==
            new_fixture[:new_fixture.index("    static func ordinary(")], "Shared control setup changed")
    retained_functions = ["ordinary", "empty", "inFlight", "lateDefault", "sourceChanges", "staleCompletion"]
    for name in retained_functions:
        require(member(old_fixture, "    static func " + name + "(") ==
                member(new_fixture, "    static func " + name + "("), "Retained assertion function changed " + name)
    old_retry = member(old_fixture, "    static func failedRetry(")
    new_retry = member(new_fixture, "    static func failedRetry(")
    assertion_start = '        check(g, "original failure state preserved"'
    require(old_retry[old_retry.index(assertion_start):] == new_retry[new_retry.index(assertion_start):],
            "Original retry predicates changed")
    old_health = between(old_fixture, "            registry = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()",
                         "        } catch { setupErrors.append")
    new_health = between(new_fixture, "            registry = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()",
                         "        } catch { setupErrors.append")
    require(old_health == new_health, "Original three fixture health predicates changed")
    checks = observation["checks"]
    key = lambda c: (c["group"], c["name"])
    changed = lambda c: c["group"].endswith((".failure-retry", ".cancel-retry"))
    health = lambda c: c["group"] in ("registry", "provider")
    retained = [c for c in checks if not changed(c) and not health(c)]
    refresh = [c for c in checks if changed(c) or health(c)]
    unexpected = {key(c) for c in checks if not c["passed"] and not c["expectedBaselineFailure"]}
    exact_setup_failures = {(backend + suffix, "original failure state preserved")
                            for backend in ["otzaria", "sefaria", "sefariaEmbedded"]
                            for suffix in [".failure-retry", ".cancel-retry"]}
    require(len(checks) == 219 and len(retained) == 198 and len(refresh) == 21
            and len({key(c) for c in checks}) == 219 and unexpected == exact_setup_failures,
            "Original assertion ID accounting differs")
    require(not observation["setupErrors"] and observation["pendingStructures"] == observation["pendingNavigation"] == 0,
            "Original provider/SQLite boundary was incomplete")
    require(all(c["passed"] != c["expectedBaselineFailure"] for c in retained)
            and sum(c["expectedBaselineFailure"] for c in retained) == 96,
            "Retained original assertions are not qualified")
    return {"checks": checks, "retained": retained, "refreshIDs": {key(c) for c in refresh},
            "receipt": {"originalResultSHA256": REUSE_RESULT_SHA, "originalObservationSHA256": REUSE_OBSERVATION_SHA,
                        "originalPreparationSHA256": REUSE_PREPARATION_SHA, "originalStatus": "FAIL",
                        "reusedAssertionIDs": [list(key(c)) for c in retained],
                        "rerunOriginalAssertionIDs": [list(key(c)) for c in refresh],
                        "counts": {"reused": 198, "changedSetup": 18, "sameHealthIDs": 3, "combined": 219},
                        "retainedFunctions": {n: witness(member(old_fixture, "    static func " + n + "(").encode())
                                              for n in retained_functions}}}

def execute(args):
    packet, out = args.packet.resolve(), args.output.resolve()
    require(not out.exists(), "Native evidence must be a new attempt")
    raw = (packet / "PREPARATION.json").read_bytes()
    require(sha(raw) == args.preparation_sha256, "Preparation binding changed")
    prep = json.loads(raw)
    def verify():
        for path, expected in prep["packetFiles"].items():
            require(witness((packet / path).read_bytes()) == expected, "Frozen source changed: " + path)
    verify(); out.mkdir(parents=True)
    (out / "PREPARATION.json").write_bytes(raw)
    env = os.environ.copy()
    env["SDKROOT"] = subprocess.check_output(["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-path"], env=env, text=True).strip()
    result = {"startedAt": now(), "status": "NOT_RUN", "sourceHead": prep["sourceHead"], "scope": SCOPE,
              "preparationSHA256": args.preparation_sha256, "variants": {}, "nativeUIExecuted": False,
              "toolchain": {"xcode": subprocess.check_output(["/usr/bin/xcodebuild", "-version"], text=True, env=env),
                            "swift": subprocess.check_output(["/usr/bin/xcrun", "swiftc", "--version"], text=True, env=env),
                            "SDKROOT": env["SDKROOT"], "DEVELOPER_DIR": env.get("DEVELOPER_DIR")}}
    try:
        names = flags = None
        reuse = qualified_baseline_reuse(args.reuse_baseline, packet, prep, result["toolchain"]) if args.reuse_baseline else None
        if reuse:
            result["baselineReuse"] = reuse["receipt"]
            write_json(out / "REUSED-BASELINE.json", reuse["receipt"])
        for variant in ["baseline", "candidate"]:
            folder = out / variant; folder.mkdir()
            executable = folder / "toc-navigation-controls"
            compiled = sorted((packet / "inputs" / variant).glob("*.swift"))
            argv = ["/usr/bin/xcrun", "swiftc", "-j", "1", "-swift-version", "6",
                    "-strict-concurrency=complete", "-warnings-as-errors", "-parse-as-library",
                    "-module-cache-path", str(out / "module-cache"), *map(str, compiled), "-o", str(executable)]
            item = {"compile": command(argv, folder, "compile", env, 150)}
            result["variants"][variant] = item
            require(item["compile"]["exitCode"] == 0, variant + " native compilation failed")
            item["binary"] = witness(executable.read_bytes())
            fixture = folder / "fixture"; fixture.mkdir()
            suite = "org.otzaria.component.toc.continuity." + uuid.uuid4().hex
            run_env = dict(env, OTZ_TOC_CONTINUITY_SUITE=suite)
            observation = folder / "OBSERVATION.json"
            runtime_argv = [str(executable), str(observation), str(fixture / "identity.sqlite")]
            if variant == "baseline" and reuse: runtime_argv.append("--retry-only")
            item["run"] = command(runtime_argv, folder, "runtime", run_env, 70)
            item["registrySuite"] = suite
            require(observation.is_file(), "Original controls did not retain observation")
            report_raw = observation.read_bytes(); report = json.loads(report_raw)
            checks = report["checks"]
            item["observation"] = witness(report_raw)
            executed_count = len(checks)
            item["executedChecks"] = {"total": len(checks), "passed": sum(c["passed"] for c in checks),
                                      "failed": sum(not c["passed"] for c in checks)}
            if variant == "baseline" and reuse:
                key = lambda c: (c["group"], c["name"])
                fresh = {key(c): c for c in checks}
                require(len(checks) == len(fresh) == 21 and set(fresh) == reuse["refreshIDs"]
                        and all(c["passed"] and not c["expectedBaselineFailure"] for c in checks)
                        and item["run"]["exitCode"] == 0, "Changed setup and original health controls failed")
                checks = [fresh.get(key(c), c) for c in reuse["checks"]]
                write_json(folder / "COMBINED-BASELINE.json", {"checks": checks, "executed": 21, "reused": 198,
                           "originalResultSHA256": REUSE_RESULT_SHA, "freshObservationSHA256": sha(report_raw)})
            item["checks"] = {"total": len(checks), "passed": sum(c["passed"] for c in checks),
                              "failed": sum(not c["passed"] for c in checks), "executed": executed_count,
                              "reused": len(checks) - executed_count}
            require(not report["setupErrors"] and report["pendingStructures"] == report["pendingNavigation"] == 0,
                    "Native setup or pending original request failure: " + repr(report["setupErrors"]))
            current_names = [(c["group"], c["name"]) for c in checks]
            current_flags = [c["expectedBaselineFailure"] for c in checks]
            require(len(current_names) == len(set(current_names)) and len(current_names) == 219, "Incomplete original controls")
            failed = {current_names[i] for i, c in enumerate(checks) if not c["passed"]}
            expected = {current_names[i] for i, c in enumerate(checks) if c["expectedBaselineFailure"]}
            if variant == "baseline":
                require(item["run"]["exitCode"] == (0 if reuse else 1) and expected and failed == expected,
                        "Original baseline differs from preregistered oracle: " + repr({"unexpected": sorted(failed - expected), "missing": sorted(expected - failed)}))
                names, flags = current_names, current_flags
                result["expectedBaselineFailures"] = sorted(expected)
            else:
                require(current_names == names and current_flags == flags, "Candidate assertions changed")
                require(item["run"]["exitCode"] == 0 and not failed, "Candidate original navigation controls failed: " + repr(sorted(failed)))
        # Only this changed original loader's existing lifecycle predicates run;
        # accepted TOC 69 UI/structure assertions and all Study suites are reused.
        folder = out / "lifecycle"; folder.mkdir()
        executable = folder / "original-lifecycle-controls"
        argv = ["/usr/bin/xcrun", "swiftc", "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
                "-warnings-as-errors", "-parse-as-library", "-module-cache-path", str(out / "module-cache"),
                *map(str, sorted((packet / "inputs/lifecycle").glob("*.swift"))), "-o", str(executable)]
        item = {"compile": command(argv, folder, "compile", env, 100)}
        result["lifecycle"] = item
        require(item["compile"]["exitCode"] == 0, "Original lifecycle compilation failed")
        item["binary"] = witness(executable.read_bytes())
        item["run"] = command([str(executable)], folder, "runtime", env, 40)
        require(item["run"]["exitCode"] == 0, "Original lifecycle controls failed")
        lines = (folder / "runtime.stdout").read_text().splitlines()
        reports = [json.loads(line) for line in lines if line.startswith("[")]
        require(len(reports) == 1 and reports[0] and all(c["passed"] for c in reports[0]), "Original lifecycle observations missing")
        item["checks"] = {"total": len(reports[0]), "passed": sum(c["passed"] for c in reports[0]), "failed": 0}
        verify()
        result["status"] = "PASS"
    except Exception as e:
        result["status"] = "FAIL"; result["error"] = str(e)
    result["finishedAt"] = now()
    write_json(out / "RESULT.json", result)
    print(json.dumps({"status": result["status"], "error": result.get("error"), "variants": {
        k: {"compile": v.get("compile", {}).get("exitCode"), "checks": v.get("checks")} for k,v in result["variants"].items()},
        "lifecycle": result.get("lifecycle", {}).get("checks")}))
    return 0 if result["status"] == "PASS" else 1
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    p = sub.add_parser("prepare"); p.add_argument("--repo", type=Path, required=True); p.add_argument("--output", type=Path, required=True)
    e = sub.add_parser("execute"); e.add_argument("--packet", type=Path, required=True); e.add_argument("--output", type=Path, required=True); e.add_argument("--preparation-sha256", required=True); e.add_argument("--reuse-baseline", type=Path)
    args = parser.parse_args()
    if args.action == "prepare": prepare(args); return 0
    return execute(args)
if __name__ == "__main__": raise SystemExit(main())
