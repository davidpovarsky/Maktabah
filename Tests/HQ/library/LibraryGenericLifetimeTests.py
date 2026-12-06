#!/usr/bin/env python3
"""Original LibraryDataManager generic return-hop regression with public Swift TaskExecutor scheduling; no SQL/provider/app acceptance."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import time

PRODUCT = "Source/Features/Library/Database/LibraryDataManager.swift"
COORDINATOR = "Source/LibraryBackend/BackendCoordinator.swift"
VIEWMODEL = "Source/Features/Library/ViewModel/LibraryViewModel.swift"
OBSERVERS = "Source/Features/Library/ViewModel/Extensions/ObserversLibrary.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
FIXTURE = "Tests/HQ/library/LibraryGenericLifetimeFixtures.swift"
CONTROLS = "Tests/HQ/library/LibraryGenericLifetimeControls.swift"
BASELINE = "daa5d4cba5ef993d005b572252cb6f053c22c259"

def sha(value):
    return hashlib.sha256(value).hexdigest()

def main(args):
    repo = args.repo.resolve()
    out = args.output.resolve(); out.mkdir(parents=True, exist_ok=False)
    stage = out / "sources"; stage.mkdir()
    originals = out / "original-inputs"; originals.mkdir()
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    manifest = {"head": head, "baseline": BASELINE, "inputs": [], "excerpts": [],
                "scope": __doc__, "SQLProviderOrAppAcceptance": False,
                "boundaries": ["generic adapter/provider acquisition", "presentation data types", "native/metadata/cache types link only; not invoked", "public TaskExecutor controls existing runtime jobs without product instrumentation"]}
    cache = {}
    def source(path):
        if path in cache: return cache[path]
        before = subprocess.check_output(["git", "-C", str(repo), "show", BASELINE + ":" + path])
        data = (repo / path).read_bytes()
        if path != PRODUCT and data != before:
            raise RuntimeError("Unreviewed dependency change: " + path)
        (originals / Path(path).name).write_bytes(data)
        manifest["inputs"].append({"path": path, "bytes": len(data), "sha256": sha(data),
                                   "baselineSHA256": sha(before), "identicalToBaseline": data == before})
        cache[path] = data
        return data
    def excerpt(path, text, label, compiled=True):
        whole = source(path).decode()
        if whole.count(text) != 1: raise RuntimeError("Ambiguous excerpt: " + label)
        manifest["excerpts"].append({"path": path, "label": label, "line": whole[:whole.index(text)].count("\n") + 1,
            "bytes": len(text.encode()), "sha256": sha(text.encode()), "verbatim": True, "compiled": compiled})
        return text
    def decl(path, prefix, compiled=True):
        text = source(path).decode()
        starts = list(re.finditer(r"(?m)^    " + re.escape(prefix), text))
        if len(starts) != 1: raise RuntimeError("Expected one original declaration: " + prefix)
        begin = starts[0].start(); end = text.index("\n    }", begin) + len("\n    }")
        return excerpt(path, text[begin:end], prefix, compiled)
    product = source(PRODUCT)
    if sha(product) != args.expected_product_sha: raise RuntimeError("Product identity mismatch")
    text = product.decode()
    header_start = text.index("final class LibraryDataManager: Sendable {")
    header_end = text.index("    private init() {}", header_start) + len("    private init() {}")
    header = excerpt(PRODUCT, text[header_start:header_end], "original owner state/getters/private init")
    perform_start = text.index("    private nonisolated func performDataLoad(")
    perform_end = text.index("    // MARK: - Helpers for loading data", perform_start)
    perform = excerpt(PRODUCT, text[perform_start:perform_end], "complete native owner method region")
    methods = "\n\n".join([
        decl(PRODUCT, "func loadData() async"),
        decl(PRODUCT, "func reloadAllData() async"),
        decl(PRODUCT, "private struct DatabaseCatalogData:"),
        perform,
        decl(PRODUCT, "private static func flattenCategories("),
        decl(PRODUCT, "private static func categoryMapPreservingFirstOccurrence("),
        decl(PRODUCT, "private func applyBundleDownloadMetadataIfNeeded("),
        decl(PRODUCT, "func resetState()"),
    ])
    task_before = "let newTask = Task { [self] in"
    task_after = "let newTask = Task(executorPreference: FixtureExecutorContext.current) { [self] in"
    if methods.count(task_before) != 1:
        raise RuntimeError("Original unstructured owner initializer changed")
    methods = methods.replace(task_before, task_after)
    manifest["testOnlySchedulingAdaptation"] = {
        "original": task_before, "compiled": task_after, "occurrences": 1,
        "reason": "SE-0417 explicitly excludes unstructured Task from preference inheritance. Only its test executor is selected; the original closure body, cancellation, state and await boundaries are unchanged.",
        "productionSourceEdited": False,
        "reference": "https://github.com/swiftlang/swift-evolution/blob/main/proposals/0417-task-executor-preference.md",
    }
    for item in manifest["excerpts"]:
        if item["label"] == "func loadData() async":
            item["compiledVerbatim"] = False
            item["adaptation"] = "testOnlySchedulingAdaptation"
    fetch = decl(PRODUCT, "private func fetchDatabaseCategoriesAndBooks()", compiled=False)
    if "Task.detached(priority: .userInitiated)" not in fetch or "}.value" not in fetch:
        raise RuntimeError("Original asynchronous native fetch lifetime changed")
    manifest["nativeFetchBoundary"] = {
        "originalWitnessSHA256": sha(fetch.encode()),
        "compiled": False,
        "reason": "The original detached database fetch may finish after its awaiting owner is cancelled. The fixture holds only this async return, without running SQL or replacing production fetching.",
    }
    decl(VIEWMODEL, "func refreshLibrary() async", compiled=False)
    source(OBSERVERS)
    coordinator = source(COORDINATOR).decode()
    publication = (
        "        inFlightCancellations.values.forEach { $0() }\n"
        "        inFlightCancellations.removeAll()\n"
        "        generation &+= 1\n"
        "        activeBackendID = targetBackend"
    )
    if coordinator.count(publication) != 2:
        raise RuntimeError("Original backend publication changed")
    manifest["excerpts"].append({"path": COORDINATOR, "label": "original committed backend publication statements",
        "occurrences": 2, "sha256": sha(publication.encode()), "bytes": len(publication.encode()), "verbatim": True, "compiled": True})
    witness = decl(COORDINATOR, "struct ResourceWitness:") + "\n\n" + decl(
        COORDINATOR, "func observeResourceWitness(")
    fixture = (repo / FIXTURE).read_bytes(); controls = (repo / CONTROLS).read_bytes()
    manifest["tests"] = [{"path": path, "bytes": len(data), "sha256": sha(data)}
        for path, data in [(FIXTURE, fixture), (CONTROLS, controls)]]
    harness = fixture.decode()
    for marker, value in [
        ("__ORIGINAL_LIBRARY_HEADER__", header),
        ("__ORIGINAL_LIBRARY_METHODS__", methods),
        ("__ORIGINAL_BACKEND_PUBLICATION__", publication),
        ("__ORIGINAL_RESOURCE_WITNESS__", witness),
    ]:
        if harness.count(marker) != 1: raise RuntimeError("Insertion mismatch: " + marker)
        harness = harness.replace(marker, value)
    if "__ORIGINAL_" in harness: raise RuntimeError("Unexpanded source insertion")
    (stage / "OriginalLibraryGenericLifetime.swift").write_text(harness)
    (stage / Path(CONTROLS).name).write_bytes(controls)
    (stage / Path(MODELS).name).write_bytes(source(MODELS))
    source("Source/LibraryBackend/MaktabahBackendAdapter.swift")
    interface = Path("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/lib/swift/_Concurrency.swiftmodule/arm64e-apple-macos.swiftinterface")
    interface_bytes = interface.read_bytes()
    manifest["originalTaskExecutorAPI"] = {"path": str(interface), "sha256": sha(interface_bytes),
        "publicAPIs": ["TaskExecutor", "Task.detached(executorPreference:)", "UnownedJob.runSynchronously(on:)"]}
    if sha(interface_bytes) != "eae690c16125f9e38a983ae9570b6be61b1fe0125fc44a1afbea665ea8963b19":
        raise RuntimeError("Original Swift TaskExecutor SDK interface changed")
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
              "compileExit": compiled.returncode, "productSHA256": sha(product),
              "toolchain": version.stdout.decode().strip(),
              "PASS": 0, "FAIL": 0, "SKIP": 0, "NOT_RUN": 15}
    rc = compiled.returncode
    if rc == 0:
        try:
            executed = subprocess.run([str(out / "controls")], capture_output=True, timeout=40)
        except subprocess.TimeoutExpired as exc:
            (out / "run.stdout").write_bytes(exc.stdout or b"")
            (out / "run.stderr").write_bytes(exc.stderr or b"")
            result.update(runExit=None, exitCode=124, failureKind="FIXTURE_RUNTIME_TIMEOUT",
                          elapsedSeconds=time.monotonic() - started)
            (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
            print(json.dumps(result))
            return 124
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
    parser.add_argument("--expected-product-sha", required=True)
    sys.exit(main(parser.parse_args()))
