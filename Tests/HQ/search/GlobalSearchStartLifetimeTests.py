#!/usr/bin/env python3
"""Native original search lifetime boundary regression; no engine, database, app or UI acceptance."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import time

CONTROLLER = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
PRESENTATION = "Source/ChavrusaText/Search/UI/GlobalSearchSessionPresentation.swift"
EXECUTION = "Source/Features/Search/ViewModel/Extensions/Search+Execution.swift"
VIEWMODEL = "Source/Features/Search/ViewModel/SearchViewModel.swift"
OBSERVER = "Source/Features/Search/ViewModel/Extensions/Search+Observers.swift"
COORDINATOR = "Source/LibraryBackend/BackendCoordinator.swift"
NAVIGATION = "Source/UI/iOS/Managers/iOSNavigationManager.swift"
ADAPTER = "Source/LibraryBackend/MaktabahBackendAdapter.swift"
FIXTURE = "Tests/HQ/search/GlobalSearchStartLifetimeFixtures.swift"
CONTROLS = "Tests/HQ/search/GlobalSearchStartLifetimeControls.swift"
SOURCES = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/ZayitSearch/UnifiedSearchScope.swift",
    "Source/Otzaria/Search/OtzariaSearchMode.swift",
    "Source/Otzaria/Search/OtzariaSearchModels.swift",
    "Source/ChavrusaText/SearchContinuation/OriginalSearchPageLedger.swift",
]
BASELINE = "6be5c87f502a281db208c244492b1310fe5772a4"

def sha(value):
    return hashlib.sha256(value).hexdigest()

def main(args):
    repo = args.repo.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    stage = out / "sources"; stage.mkdir()
    original = out / "original-inputs"; original.mkdir()
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    manifest = {"head": head, "baseline": BASELINE, "inputs": [], "excerpts": [],
                "scope": __doc__, "engineDatabaseAppOrUIAcceptance": False,
                "suspensionBoundary": "Only currentlyPaused/isRunning/resume/pause actor prechecks",
                "callerBoundary": "Original committed backend publication statements, original navigation call, original controller reset, original observer Task; no transition transaction or UIKit runtime"}
    cache = {}
    def source(path):
        if path in cache: return cache[path]
        before = subprocess.check_output(["git", "-C", str(repo), "show", BASELINE + ":" + path])
        data = (repo / path).read_bytes() if (repo / path).exists() else subprocess.check_output(
            ["git", "-C", str(repo), "show", head + ":" + path])
        if path not in (CONTROLLER, EXECUTION) and data != before:
            raise RuntimeError("Unreviewed original dependency change: " + path)
        (original / Path(path).name).write_bytes(data)
        manifest["inputs"].append({"path": path, "bytes": len(data), "sha256": sha(data),
                                   "baselineSHA256": sha(before), "identicalToBaseline": data == before,
                                   "readFromWorkingTree": (repo / path).exists()})
        cache[path] = data
        return data
    def excerpt(path, text, label):
        whole = source(path).decode()
        if whole.count(text) != 1:
            raise RuntimeError("Ambiguous original excerpt: " + path + " " + label)
        manifest["excerpts"].append({"path": path, "label": label,
            "line": whole[:whole.index(text)].count("\n") + 1,
            "bytes": len(text.encode()), "sha256": sha(text.encode()), "verbatim": True})
        return text
    def decl(path, signature):
        text = source(path).decode()
        starts = list(re.finditer(r"(?m)^    " + re.escape(signature), text))
        if len(starts) != 1:
            raise RuntimeError("Expected unique original declaration: " + signature)
        begin = starts[0].start()
        end = text.index("\n    }", begin) + len("\n    }")
        return excerpt(path, text[begin:end], signature)
    def declarations(path, signatures):
        return "\n\n".join(decl(path, signature) for signature in signatures)
    if sha(source(CONTROLLER)) != args.expected_controller_sha:
        raise RuntimeError("Controller source mismatch")
    if sha(source(EXECUTION)) != args.expected_execution_sha:
        raise RuntimeError("Execution source mismatch")
    replacements = {}
    replacements["__ORIGINAL_CONTROLLER_METHODS__"] = declarations(CONTROLLER, [
        "var isSefaria: Bool", "var availableScopes: [UnifiedSearchScope]",
        "func runSearch()", "private func runSefariaSearch(query: String)",
        "func cancelSearch()", "func clearResults()", "func clearFilter()",
        "func handleBackendChanged()", "private func stopEngineWork()",
        "private var originalBackendIsBusy: Bool", "private func nativeContinuationInputChanged()",
        "private func observeSefariaState(generation: Int)",
    ]) + "\n\n" + declarations(PRESENTATION, [
        "var supportsSefariaOptions: Bool", "var requestConfiguration: [String]",
        "var resultsAreDirty: Bool", "var optionsValidationMessage: String?",
    ])
    replacements["__ORIGINAL_VIEWMODEL_METHODS__"] = declarations(EXECUTION, [
        "func effectiveBackendSearchOptions()", "private func recordOriginalBackendPage(",
        "func setSelectedBooks(_ bookIds: Set<Int>)", "func startSearch() async",
        "func stopSearch()", "func clearResults()", "func resolveTablesToScan()",
    ]) + "\n\n" + declarations(VIEWMODEL, [
        "nonisolated func cancelCompletionDismiss()", "nonisolated func clearSearchWork()",
    ])
    replacements["__ORIGINAL_COORDINATOR_METHODS__"] = declarations(COORDINATOR, [
        "func search(_ request: LibrarySearchRequest)",
        "private func validate(_ requestGeneration: UInt64)",
        "private func perform<T: Sendable>(",
    ])
    replacements["__ORIGINAL_GENERIC_MODEL_PREDICATE__"] = decl(
        ADAPTER, "nonisolated static var usesGenericModels: Bool")
    observer = source(OBSERVER).decode()
    needle = "forName: .activeLibraryBackendDidChange, object: nil, queue: .current"
    if observer.count(needle) != 1: raise RuntimeError("Original notification source changed")
    start = observer.index("            Task {", observer.index(needle))
    end = observer.index("\n            }", start) + len("\n            }")
    replacements["__ORIGINAL_BACKEND_OBSERVER_TASK__"] = excerpt(
        OBSERVER, observer[start:end], "original active backend notification Task expression")
    coordinator = source(COORDINATOR).decode()
    publication = (
        "        inFlightCancellations.values.forEach { $0() }\n"
        "        inFlightCancellations.removeAll()\n"
        "        generation &+= 1\n"
        "        activeBackendID = targetBackend"
    )
    if coordinator.count(publication) != 2:
        raise RuntimeError("Original successful sync/async publication witnesses changed")
    manifest["excerpts"].append({"path": COORDINATOR,
        "label": "same exact committed selection statements in sync and async original paths",
        "occurrences": 2, "bytes": len(publication.encode()), "sha256": sha(publication.encode()),
        "verbatim": True})
    replacements["__ORIGINAL_COORDINATOR_PUBLICATION__"] = publication
    navigation = source(NAVIGATION).decode()
    call = "            unifiedSearchSession.handleBackendChanged()"
    if navigation.count(call) != 2:
        raise RuntimeError("Original navigation publication call sites changed")
    manifest["excerpts"].append({"path": NAVIGATION,
        "label": "same original search retirement call in both publication branches",
        "occurrences": 2, "bytes": len(call.encode()), "sha256": sha(call.encode()), "verbatim": True})
    replacements["__ORIGINAL_NAVIGATION_SEARCH_CALL__"] = call
    for path in SOURCES:
        (stage / Path(path).name).write_bytes(source(path))
    # Engine actors are witnessed, never compiled or reimplemented as production.
    for path in ["Source/Core/SearchEngine/SearchEngine.swift", "Source/Core/SearchEngine/PauseController.swift"]:
        source(path)
    fixture = (repo / FIXTURE).read_bytes()
    controls = (repo / CONTROLS).read_bytes()
    manifest["tests"] = [{"path": path, "bytes": len(data), "sha256": sha(data)}
                         for path, data in [(FIXTURE, fixture), (CONTROLS, controls)]]
    harness = fixture.decode()
    for marker, value in replacements.items():
        if harness.count(marker) != 1: raise RuntimeError("Fixture insertion mismatch: " + marker)
        harness = harness.replace(marker, value)
    if "__ORIGINAL_" in harness: raise RuntimeError("Unexpanded original insertion")
    (stage / "OriginalStartLifetime.swift").write_text(harness)
    (stage / Path(CONTROLS).name).write_bytes(controls)
    manifest["compiledFixtureSHA256"] = sha(harness.encode())
    manifest["driverSHA256"] = sha(Path(__file__).read_bytes())
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    swiftc = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
    version = subprocess.run([swiftc, "--version"], capture_output=True, timeout=15)
    (out / "swift-version.txt").write_bytes(version.stdout + version.stderr)
    if version.returncode: raise RuntimeError("Original compiler query failed")
    module_cache = out.parent / "module-cache"; module_cache.mkdir(exist_ok=True)
    argv = [swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
            "-parse-as-library", "-module-cache-path", str(module_cache)]
    argv += [str(p) for p in sorted(stage.glob("*.swift"))] + ["-o", str(out / "controls")]
    (out / "COMMAND.json").write_text(json.dumps(argv, indent=2) + "\n")
    started = time.monotonic()
    compiled = subprocess.run(argv, capture_output=True, timeout=180)
    (out / "compile.stdout").write_bytes(compiled.stdout)
    (out / "compile.stderr").write_bytes(compiled.stderr)
    result = {"scope": __doc__, "sourceHEAD": head, "baseline": BASELINE,
              "compileExit": compiled.returncode,
              "controllerSHA256": sha(source(CONTROLLER)), "executionSHA256": sha(source(EXECUTION)),
              "toolchain": version.stdout.decode().strip(),
              "PASS": 0, "FAIL": 0, "SKIP": 0, "NOT_RUN": 14}
    rc = compiled.returncode
    if rc == 0:
        executed = subprocess.run([str(out / "controls")], capture_output=True, timeout=35)
        (out / "run.stdout").write_bytes(executed.stdout)
        (out / "run.stderr").write_bytes(executed.stderr)
        result["runExit"] = executed.returncode
        result["binarySHA256"] = sha((out / "controls").read_bytes())
        if executed.returncode == 0:
            runtime = json.loads(executed.stdout)
            result.update({k: runtime[k] for k in ("PASS", "FAIL", "SKIP", "NOT_RUN")})
            result["runtime"] = runtime
            rc = 1 if runtime["FAIL"] else 0
        else: rc = executed.returncode
    result["elapsedSeconds"] = time.monotonic() - started
    result["exitCode"] = rc
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: result[k] for k in ("compileExit", "PASS", "FAIL", "NOT_RUN", "elapsedSeconds", "exitCode")}))
    return rc

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--expected-controller-sha", required=True)
    parser.add_argument("--expected-execution-sha", required=True)
    sys.exit(main(parser.parse_args()))
