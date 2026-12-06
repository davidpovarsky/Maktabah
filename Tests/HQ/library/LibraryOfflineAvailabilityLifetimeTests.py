#!/usr/bin/env python3
"""Whole original offline availability controller with controlled provider returns; no provider/DB/UI/app acceptance."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import time

PRODUCT = "Source/LibraryBackend/LibraryOfflineAvailabilityController.swift"
COORDINATOR = "Source/LibraryBackend/BackendCoordinator.swift"
PROTOCOLS = "Source/LibraryBackend/LibraryBackendProtocols.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
FIXTURE = "Tests/HQ/library/LibraryOfflineAvailabilityLifetimeFixtures.swift"
CONTROLS = "Tests/HQ/library/LibraryOfflineAvailabilityLifetimeControls.swift"
BASELINE = "482aa198780c4c98e5e9c7eb228cb84391c6b6c0"
HELPER = "\nextension LibraryOfflineAvailabilityController {\n    // Test-only private construction/observation; no production method is replaced.\n    static func ownedFixture() -> LibraryOfflineAvailabilityController { .init() }\n    func fixtureScheduledTask() -> Task<Void, Never>? { refreshTask }\n    struct FixtureSnapshot: Codable, Sendable, Equatable {\n        let backend: String?\n        let keys: [String]\n        let supports: Bool\n        let installedA: Bool\n        let installedB: Bool\n        let installedC: Bool\n    }\n    func fixtureSnapshot() -> FixtureSnapshot {\n        let current = BackendCoordinator.shared.activeBackendID\n        return .init(backend: backendID?.rawValue, keys: installedWorkKeys.sorted(),\n                     supports: supportsWorkOfflineManagement,\n                     installedA: isInstalled(workKey: \"A\", backendID: current),\n                     installedB: isInstalled(workKey: \"B\", backendID: current),\n                     installedC: isInstalled(workKey: \"C\", backendID: current))\n    }\n}\n"
WITNESSES = [
    "Source/Features/Library/ViewModel/LibraryViewModel.swift",
    "Source/Features/Library/ViewModel/Extensions/BulkActionLibrary.swift",
    "Source/Features/Library/ViewModel/Extensions/ObserversLibrary.swift",
    "Source/LibraryBackend/OfflineLibraryManagementView.swift",
    "Source/Sefaria/Downloads/SefariaPackageManager.swift",
    "Source/SefariaEmbedded/Adapters/SefariaEmbeddedDownloadAdapter.swift",
]

def sha(data):
    return hashlib.sha256(data).hexdigest()

def main(args):
    repo = args.repo.resolve()
    out = args.output.resolve(); out.mkdir(parents=True, exist_ok=False)
    originals = out / "original-inputs"; originals.mkdir()
    stage = out / "sources"; stage.mkdir()
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    manifest = {"head": head, "baseline": BASELINE, "inputs": [], "excerpts": [],
                "scope": __doc__, "ProviderDatabaseUIOrAppAcceptance": False,
                "boundaries": ["original-protocol provider await return", "coordinator registration container"],
                "testOnlyFactoryAndObservation": HELPER}
    cache = {}
    def source(path):
        if path in cache: return cache[path]
        original = subprocess.check_output(["git", "-C", str(repo), "show", BASELINE + ":" + path])
        data = (repo / path).read_bytes()
        if path != PRODUCT and data != original:
            raise RuntimeError("Unreviewed dependency change: " + path)
        (originals / Path(path).name).write_bytes(data)
        manifest["inputs"].append({"path": path, "bytes": len(data), "sha256": sha(data),
                                  "baselineSHA256": sha(original), "identicalToBaseline": data == original,
                                  "compiled": path not in WITNESSES})
        cache[path] = data
        return data
    def excerpt(path, text, label):
        whole = source(path).decode()
        if whole.count(text) != 1: raise RuntimeError("Ambiguous original excerpt: " + label)
        manifest["excerpts"].append({"path": path, "label": label, "bytes": len(text.encode()),
            "sha256": sha(text.encode()), "line": whole[:whole.index(text)].count("\n") + 1, "verbatim": True})
        return text
    def decl(path, prefix):
        text = source(path).decode()
        starts = list(re.finditer(r"(?m)^    " + re.escape(prefix), text))
        if len(starts) != 1: raise RuntimeError("Expected original declaration: " + prefix)
        start = starts[0].start()
        end = text.index("\n    }", start) + len("\n    }")
        return excerpt(path, text[start:end], prefix)
    product = source(PRODUCT)
    if sha(product) != args.expected_product_sha: raise RuntimeError("Product identity mismatch")
    original_compiled = product + HELPER.encode()
    if not original_compiled.startswith(product): raise RuntimeError("Whole original product not preserved")
    (stage / "OriginalLibraryOfflineAvailabilityController.swift").write_bytes(original_compiled)
    manifest["compiledProduct"] = {"wholeProductVerbatimPrefix": True, "productBytes": len(product),
        "productSHA256": sha(product), "generatedSHA256": sha(original_compiled)}
    protocols = source(PROTOCOLS).decode()
    begin = protocols.index("protocol OfflineWorkProviding: Sendable {")
    end = protocols.index("\n}", begin) + 2
    protocol = excerpt(PROTOCOLS, protocols[begin:end], "original OfflineWorkProviding protocol")
    progress_start = protocols.index("struct OfflineInstallProgress: Sendable {")
    progress_end = protocols.index("\n}", progress_start) + 2
    progress = excerpt(PROTOCOLS, protocols[progress_start:progress_end], "original OfflineInstallProgress value")
    coordinator = source(COORDINATOR).decode()
    publication = (
        "        inFlightCancellations.values.forEach { $0() }\n"
        "        inFlightCancellations.removeAll()\n"
        "        generation &+= 1\n"
        "        activeBackendID = targetBackend"
    )
    if coordinator.count(publication) != 2:
        raise RuntimeError("Original coordinator publication changed")
    manifest["excerpts"].append({"path": COORDINATOR, "label": "original backend publication",
        "occurrences": 2, "verbatim": True, "bytes": len(publication.encode()), "sha256": sha(publication.encode())})
    witness = decl(COORDINATOR, "struct ResourceWitness:") + "\n\n" + decl(COORDINATOR, "func observeResourceWitness(")
    fixture = (repo / FIXTURE).read_bytes()
    controls = (repo / CONTROLS).read_bytes()
    manifest["tests"] = [{"path": p, "bytes": len(b), "sha256": sha(b)}
                         for p, b in [(FIXTURE, fixture), (CONTROLS, controls)]]
    harness = fixture.decode()
    for marker, value in [
        ("__ORIGINAL_OFFLINE_PROTOCOL__", protocol),
        ("__ORIGINAL_OFFLINE_PROGRESS__", progress),
        ("__ORIGINAL_RESOURCE_WITNESS__", witness),
        ("__ORIGINAL_BACKEND_PUBLICATION__", publication),
    ]:
        if harness.count(marker) != 1: raise RuntimeError("Insertion mismatch: " + marker)
        harness = harness.replace(marker, value)
    if "__ORIGINAL_" in harness: raise RuntimeError("Unexpanded original insertion")
    (stage / "OfflineAvailabilityBoundaries.swift").write_text(harness)
    (stage / Path(CONTROLS).name).write_bytes(controls)
    (stage / Path(MODELS).name).write_bytes(source(MODELS))
    for path in WITNESSES: source(path)
    embedded = source(WITNESSES[-1]).decode()
    if 'func installedWorkKeys() async -> Set<String>' not in embedded or 'call(method: "downloads.installed")' not in embedded:
        raise RuntimeError("Original Embedded installed-work async witness changed")
    manifest["generatedBoundarySHA256"] = sha(harness.encode())
    manifest["driverSHA256"] = sha(Path(__file__).read_bytes())
    (out / "driver.py").write_bytes(Path(__file__).read_bytes())
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    swiftc = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
    version = subprocess.run([swiftc, "--version"], capture_output=True, timeout=15)
    (out / "swift-version.txt").write_bytes(version.stdout + version.stderr)
    if version.returncode: raise RuntimeError("Original compiler version query failed")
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
              "PASS": 0, "FAIL": 0, "SKIP": 0, "NOT_RUN": 17}
    code = compiled.returncode
    if code == 0:
        result["binarySHA256"] = sha((out / "controls").read_bytes())
        try:
            executed = subprocess.run([str(out / "controls")], capture_output=True, timeout=40)
        except subprocess.TimeoutExpired as exc:
            (out / "run.stdout").write_bytes(exc.stdout or b"")
            (out / "run.stderr").write_bytes(exc.stderr or b"")
            result.update(runExit=None, exitCode=124, failureKind="FIXTURE_RUNTIME_TIMEOUT",
                          elapsedSeconds=time.monotonic() - started)
            (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
            print(json.dumps(result)); return 124
        (out / "run.stdout").write_bytes(executed.stdout)
        (out / "run.stderr").write_bytes(executed.stderr)
        result["runExit"] = executed.returncode
        if executed.returncode == 0:
            runtime = json.loads(executed.stdout)
            result.update({k: runtime[k] for k in ("PASS", "FAIL", "SKIP", "NOT_RUN")})
            result["runtime"] = runtime
            code = 1 if runtime["FAIL"] else 0
        else: code = executed.returncode
    result["elapsedSeconds"] = time.monotonic() - started
    result["exitCode"] = code
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: result[k] for k in ("compileExit", "PASS", "FAIL", "NOT_RUN", "elapsedSeconds", "exitCode")}))
    return code

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--expected-product-sha", required=True)
    sys.exit(main(parser.parse_args()))
