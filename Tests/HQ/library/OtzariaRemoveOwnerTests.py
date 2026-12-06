#!/usr/bin/env python3
"""Original removal and managed-install owner, real NSLock/flock/FileManager on private files; install/engine/bookmark boundaries explicit."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import time

BASELINE = "b6d7e15e6e594a9502c04f3cb76c198fc0949249"
PRODUCT = "Source/Otzaria/Search/OtzariaTextSearchViewModel.swift"
SERVICE = "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift"
MANIFEST = "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactManifest.swift"
MODELS = "Source/Otzaria/Search/OtzariaSearchModels.swift"
ACCESS = "Source/Otzaria/Core/OtzariaDatabaseAccessController.swift"
PROFILE = "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift"
INDEX = "Source/Otzaria/Search/OtzariaSearchIndexManager.swift"
BRIDGE = "Source/Otzaria/App/OtzariaAppContainer.swift"
UI = "Source/ZayitSearch/UnifiedSearchWorkspaceView.swift"
STORAGE = "Source/Otzaria/Storage/ITorahSharedContainer.swift"
GROUPS = "Source/Otzaria/Storage/ITorahAppGroupIdentifiers.swift"
COMPONENT = "Source/Otzaria/DataProfiles/OtzariaDataProfile.swift"
PROFILE_STORAGE = "Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift"
FIXTURE = "Tests/HQ/library/OtzariaRemoveOwnerFixtures.swift"
CONTROLS = "Tests/HQ/library/OtzariaRemoveOwnerControls.swift"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def main(args):
    repo = args.repo.resolve()
    out = args.output.resolve(); out.mkdir(parents=True, exist_ok=False)
    originals = out / "original-inputs"; originals.mkdir()
    stage = out / "sources"; stage.mkdir()
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    inputs = {"head": head, "baseline": BASELINE, "scope": __doc__,
              "sourceMode": "baseline-seam-compatibility" if args.baseline_sources else "candidate",
              "providerInstallerEngineOrAppAcceptance": False,
              "originalServiceSingleOwnerAndCancellationWrapper": True,
              "fixtureFilesystemRole": "Fresh tiny non-SQLite fingerprint and private index sentinel files; original clearIndex performs actual FileManager removal under original NSLock/flock",
              "originalStorageLockWholeEnum": True,
              "originalSharedRootOverrideTestHook": True,
              "sourceSelectionBoundary": "Original in-memory publication and observed selection; picker/security scope/bookmark/SQL admission not run",
              "compiledProductScope": "Complete original installManagedArtifactAndWait, removeManagedIndex, clearIndex and storage lock; actual private FS; original readiness helpers and fields",
              "inputs": [], "excerpts": []}
    cache = {}
    def source(path):
        if path in cache: return cache[path]
        original = subprocess.check_output(["git", "-C", str(repo), "show", BASELINE + ":" + path])
        data = original if args.baseline_sources else (repo / path).read_bytes()
        if path not in (PRODUCT, SERVICE, UI) and data != original:
            raise RuntimeError("Unreviewed dependency change: " + path)
        (originals / Path(path).name).write_bytes(data)
        inputs["inputs"].append({"path": path, "bytes": len(data), "sha256": sha(data),
                                 "baselineSHA256": sha(original), "identicalToBaseline": data == original})
        cache[path] = data
        return data
    def excerpt(path, text, label, start=None):
        whole = source(path).decode()
        if start is None:
            if whole.count(text) != 1: raise RuntimeError("Ambiguous original excerpt: " + label)
            start = whole.index(text)
        elif whole[start:start + len(text)] != text:
            raise RuntimeError("Original excerpt position differs: " + label)
        inputs["excerpts"].append({"path": path, "label": label, "bytes": len(text.encode()),
            "sha256": sha(text.encode()), "line": whole[:start].count("\n") + 1, "verbatim": True})
        return text
    def decl(path, prefix, indent=4, include_attribute=None):
        text = source(path).decode()
        pattern = r"(?m)^" + " " * indent + re.escape(prefix)
        matches = list(re.finditer(pattern, text))
        if len(matches) != 1: raise RuntimeError("Expected one original declaration: " + prefix)
        start = matches[0].start()
        ending = "\n" + " " * indent + "}"
        end = text.index(ending, start) + len(ending)
        if include_attribute:
            attribute = " " * indent + include_attribute + "\n"
            if text[start-len(attribute):start] != attribute:
                raise RuntimeError("Original declaration attribute differs")
            start -= len(attribute)
        return excerpt(path, text[start:end], prefix, start)
    def line(path, prefix, indent=4):
        text = source(path).decode()
        values = list(re.finditer(r"(?m)^" + " " * indent + re.escape(prefix) + r"[^\n]*", text))
        if len(values) != 1: raise RuntimeError("Expected original field/getter: " + prefix)
        return excerpt(path, values[0].group(), prefix, values[0].start())

    product = source(PRODUCT)
    if sha(product) != args.expected_product_sha: raise RuntimeError("Product identity mismatch")
    for name, expected in [(SERVICE, args.expected_service_sha), (UI, args.expected_ui_sha)]:
        if sha(source(name)) != expected: raise RuntimeError("Reviewed source identity mismatch: " + name)
    fields = [
        "@Published var isIndexing", "@Published var isInstallingArtifact",
        "@Published var status:", "@Published var errorMessage:", "@Published var indexStatusDetail:",
        "private let repository =", "private let artifactService =",
        "private var searchGeneration:", "private var statusGeneration =",
    ]
    inserted = {
        "__ORIGINAL_VALUE_TYPES__": "\n\n".join([
            decl(SERVICE, "struct OtzariaSearchArtifactProgress:", 0),
            decl(MANIFEST, "enum OtzariaSearchArtifactError:", 0),
            decl(MODELS, "struct OtzariaIndexFingerprint:", 0),
            decl(MODELS, "enum OtzariaSearchIndexStatus:", 0),
        ]),
        "__ORIGINAL_SELECTION_SOURCE__": decl(ACCESS, "enum Source:"),
        "__ORIGINAL_SELECTION_OBSERVATION__": decl(ACCESS, "struct SelectionObservation:"),
        "__ORIGINAL_SELECTION_GETTERS__": line(ACCESS, "var currentURL:") + "\n" + line(ACCESS, "var source:"),
        "__ORIGINAL_OBSERVE_SELECTION__": decl(ACCESS, "func selectionObservation("),
        "__ORIGINAL_PUBLISH_SELECTION__": decl(ACCESS, "private func publishSelection("),
        "__ORIGINAL_BRIDGE_GETTERS__": line(BRIDGE, "var databasePath:") + "\n" + line(BRIDGE, "var databaseURL:"),
        "__ORIGINAL_PRODUCTION_ID__": line(PROFILE, "static let productionID"),
        "__ORIGINAL_FINGERPRINT__": decl(INDEX, "func currentFingerprint("),
        "__ORIGINAL_STORAGE_ERROR__": decl(STORAGE, "enum ITorahSharedContainerError:", 0),
        "__ORIGINAL_APP_GROUP_IDENTIFIERS__": decl(GROUPS, "enum ITorahAppGroupIdentifiers:", 0),
        "__ORIGINAL_DATA_COMPONENT__": decl(COMPONENT, "enum OtzariaDataComponent:", 0),
        "__ORIGINAL_PROFILE_STORAGE__": decl(PROFILE_STORAGE, "enum OtzariaProfileStorage", 0),
        "__ORIGINAL_SHARED_CONTAINER_MEMBERS__": "\n\n".join([
            line(STORAGE, "static let appGroupIdentifier"),
            line(STORAGE, "static let chavrusaTextAppGroupIdentifier"),
            line(STORAGE, "static let otzariaNamespace"),
            decl(STORAGE, "private final class StorageOverrideBox:"),
            line(STORAGE, "private static let overrideBox"),
            decl(STORAGE, "static var sharedRootOverride:"),
            decl(STORAGE, "private final class TestingFlagBox:"),
            line(STORAGE, "private static let realDeviceSimulationBox"),
            decl(STORAGE, "static var simulateRealDeviceMissingContainerForTesting:"),
            decl(STORAGE, "static func resolveSharedRootURL("),
            decl(STORAGE, "static var sharedRootURL:"),
            decl(STORAGE, "static var otzariaRootURL:"),
            decl(STORAGE, "static var downloadsRootURL:"),
        ]),
        "__ORIGINAL_STORAGE_LOCK__": decl(STORAGE, "enum ITorahStorageLock", 0),
        "__ORIGINAL_INDEX_PATHS__": "\n\n".join([
            line(INDEX, "private let sentinelFileName"),
            decl(INDEX, "var indexRootURL:"),
            decl(INDEX, "func indexURL("),
            decl(INDEX, "func buildingIndexURL("),
            decl(INDEX, "func previousIndexURL("),
            decl(INDEX, "func sentinelURL("),
            decl(INDEX, "private func stablePathHash("),
        ]),
        "__ORIGINAL_CLEAR_INDEX__": decl(INDEX, "func clearIndex("),
        "__ORIGINAL_PROGRESS_ALIAS__": line(SERVICE, "typealias ProgressHandler"),
        "__ORIGINAL_SERVICE_INSTALL__": decl(SERVICE, "func install("),
        "__ORIGINAL_REMOVAL_OWNER_FIELD__": "" if args.baseline_sources else line(SERVICE, "private var isRemovingIndex"),
        "__ORIGINAL_SERVICE_REMOVE__": "" if args.baseline_sources else decl(SERVICE, "func removeManagedIndex("),
        "__ORIGINAL_SERVICE_RECOVERY__": decl(SERVICE, "func recoverInterruptedInstallation("),
        "__ORIGINAL_SERVICE_CANCEL__": decl(SERVICE, "func cancel("),
        "__ORIGINAL_VM_FIELDS__": "\n".join(line(PRODUCT, prefix) for prefix in fields),
        "__ORIGINAL_VM_IS_READY__": decl(PRODUCT, "var isReady:"),
        "__ORIGINAL_VM_INVALIDATE_READINESS__": decl(PRODUCT, "func invalidateSourceReadiness("),
        "__ORIGINAL_VM_INSTALL__": decl(PRODUCT, "func installManagedArtifactAndWait(", include_attribute="@discardableResult"),
        "__ORIGINAL_VM_REMOVE__": decl(PRODUCT, "func removeManagedIndex("),
    }
    # Read the actual SearchDataView caller, including both independent buttons.
    caller = source(UI).decode()
    begin = caller.index("struct SearchDataView: View {")
    end = caller.index("\nprivate enum SearchDataInstallError:", begin)
    excerpt(UI, caller[begin:end], "Original SearchDataView actual install/repair/remove caller", begin)
    if 'Button("תקן אינדקס אוצריא") { Task { _ = await otzaria.installManagedArtifactAndWait() } }' not in caller:
        raise RuntimeError("Original actual repair callback differs")
    remove_caller = ('Button("הסר אינדקס אוצריא", role: .destructive) { otzaria.removeManagedIndex() }'
                     if args.baseline_sources else
                     'Task { await otzaria.removeManagedIndex(selection: selection) }')
    if not args.baseline_sources:
        click_start = caller.index('Button("הסר אינדקס אוצריא", role: .destructive) {')
        token_start = caller.index("let selection = OtzariaDatabaseAccessController.shared.selectionObservation()", click_start)
        dispatch_start = caller.index(remove_caller, token_start)
        if dispatch_start - token_start > 240: raise RuntimeError("Click token is not captured before original Task dispatch")
    if remove_caller not in caller:
        raise RuntimeError("Original actual remove callback differs")
    bridge = source(BRIDGE).decode()
    if "final class OtzariaMaktabahBridge: @unchecked Sendable {" not in bridge:
        raise RuntimeError("Actual App bridge, not verification fixture, is required")
    inputs["originalBridgeSource"] = BRIDGE
    inputs["excludedBridgeFixture"] = "Source/ChavrusaText/SystemIntegration/Background/Verification/ProviderSDKBoundary.swift"

    fixture = (repo / FIXTURE).read_bytes()
    controls = (repo / CONTROLS).read_bytes()
    inputs["tests"] = [{"path": path, "bytes": len(data), "sha256": sha(data)}
                       for path, data in [(FIXTURE, fixture), (CONTROLS, controls)]]
    generated = fixture.decode()
    for marker, value in inserted.items():
        if generated.count(marker) != 1: raise RuntimeError("Insertion mismatch: " + marker)
        generated = generated.replace(marker, value)
    if "__ORIGINAL_" in generated: raise RuntimeError("Unexpanded original input")
    (stage / "OriginalRemovalWithRealStorageLock.swift").write_text(generated)
    (stage / Path(CONTROLS).name).write_bytes(controls)
    inputs["generatedBoundarySHA256"] = sha(generated.encode())
    inputs["installMethodSHA256"] = sha(inserted["__ORIGINAL_VM_INSTALL__"].encode())
    inputs["methodSHA256"] = sha(inserted["__ORIGINAL_VM_REMOVE__"].encode())
    inputs["driverSHA256"] = sha(Path(__file__).read_bytes())
    (out / "driver.py").write_bytes(Path(__file__).read_bytes())
    (out / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")

    swiftc = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
    version = subprocess.run([swiftc, "--version"], capture_output=True, timeout=15)
    (out / "swift-version.txt").write_bytes(version.stdout + version.stderr)
    if version.returncode: raise RuntimeError("Original compiler version query failed")
    module_cache = out.parent / "module-cache"; module_cache.mkdir(exist_ok=True)
    command = [swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-parse-as-library", "-module-cache-path", str(module_cache)]
    if not args.baseline_sources: command += ["-D", "REMOVAL_OWNER_CANDIDATE"]
    command += [str(p) for p in sorted(stage.glob("*.swift"))] + ["-o", str(out / "controls")]
    (out / "COMMAND.json").write_text(json.dumps(command, indent=2) + "\n")
    started = time.monotonic()
    compiled = subprocess.run(command, capture_output=True, timeout=180)
    (out / "compile.stdout").write_bytes(compiled.stdout)
    (out / "compile.stderr").write_bytes(compiled.stderr)
    result = {"scope": __doc__, "sourceHEAD": head, "baseline": BASELINE,
              "compileExit": compiled.returncode, "productSHA256": sha(product),
              "toolchain": version.stdout.decode().strip(),
              "PASS": 0, "FAIL": 0, "SKIP": 0, "NOT_RUN": 9}
    code = compiled.returncode
    if code == 0:
        result["binarySHA256"] = sha((out / "controls").read_bytes())
        owned = out / "owned-storage-inputs"; owned.mkdir()
        runtime_command = [str(out / "controls"), str(owned)]
        (out / "RUN-COMMAND.json").write_text(json.dumps(runtime_command, indent=2) + "\n")
        try:
            runtime = subprocess.run(runtime_command, capture_output=True, timeout=40)
        except subprocess.TimeoutExpired as exc:
            (out / "run.stdout").write_bytes(exc.stdout or b"")
            (out / "run.stderr").write_bytes(exc.stderr or b"")
            result.update(runExit=None, exitCode=124, failureKind="FIXTURE_RUNTIME_TIMEOUT",
                          elapsedSeconds=time.monotonic() - started)
            (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
            print(json.dumps(result)); return 124
        (out / "run.stdout").write_bytes(runtime.stdout)
        (out / "run.stderr").write_bytes(runtime.stderr)
        result["runExit"] = runtime.returncode
        if runtime.returncode == 0:
            observations = json.loads(runtime.stdout)
            result.update({k: observations[k] for k in ("PASS", "FAIL", "SKIP", "NOT_RUN")})
            result["runtime"] = observations
            result["additional"] = observations.get("additional", {})
            code = 1 if observations["FAIL"] or observations.get("additional", {}).get("FAIL") else 0
        else:
            code = runtime.returncode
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
    parser.add_argument("--expected-service-sha", required=True)
    parser.add_argument("--expected-ui-sha", required=True)
    parser.add_argument("--baseline-sources", action="store_true")
    sys.exit(main(parser.parse_args()))
