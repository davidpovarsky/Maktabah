#!/usr/bin/env python3
"""Native original Search in this book boundary regression; no engine/app acceptance."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import textwrap
import time

CONTROLLER = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
PRESENTATION = "Source/ChavrusaText/Search/UI/GlobalSearchSessionPresentation.swift"
EXECUTION = "Source/Features/Search/ViewModel/Extensions/Search+Execution.swift"
ADAPTER = "Source/LibraryBackend/MaktabahBackendAdapter.swift"
REGISTRY = "Source/LibraryBackend/LegacyIdentityRegistry.swift"
REFS = "Source/Sefaria/Domain/SefariaModels.swift"
SOURCES = [
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/ZayitSearch/UnifiedSearchScope.swift",
    "Source/Otzaria/Search/OtzariaSearchMode.swift",
    "Source/Otzaria/Search/OtzariaSearchModels.swift",
    "Source/Otzaria/Compatibility/OtzariaSearchResultResolver.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
]
FIXTURE = "Tests/HQ/search/GlobalSearchBookScopeFixtures.swift"
CONTROLS = "Tests/HQ/search/GlobalSearchBookScopeControls.swift"

def digest(value):
    return hashlib.sha256(value).hexdigest()

def declaration(source, signature):
    matches = list(re.finditer(r"(?ms)^    " + re.escape(signature) + r" \{.*?^    \}", source))
    if len(matches) != 1:
        raise ValueError("Expected one complete original declaration: " + signature)
    match = matches[0]
    return match.group(), source[:match.start()].count("\n") + 1

def main(args):
    repo = args.repo.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    stage = out / "sources"
    stage.mkdir()
    origin = out / "original-inputs"
    origin.mkdir()
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    baseline = subprocess.check_output(["git", "-C", str(repo), "rev-parse", args.baseline_ref], text=True).strip()
    manifest = {"head": head, "baseline": baseline, "inputs": [], "declarations": [],
                "scope": __doc__, "engineAppDatabaseOrUIAcceptance": False}
    cache = {}
    def source(path):
        if path in cache:
            return cache[path]
        data = (repo / path).read_bytes()
        before = subprocess.check_output(["git", "-C", str(repo), "show", baseline + ":" + path])
        if path != CONTROLLER and data != before:
            raise RuntimeError("Original non-product input changed: " + path)
        (origin / Path(path).name).write_bytes(data)
        manifest["inputs"].append({"path": path, "sha256": digest(data), "bytes": len(data),
                                   "baselineSHA256": digest(before), "identicalToBaseline": data == before})
        cache[path] = data
        return data
    product = source(CONTROLLER)
    if digest(product) != args.expected_controller_sha:
        raise RuntimeError("Controller source mismatch")
    def decls(path, signatures):
        text = source(path).decode()
        result = []
        for signature in signatures:
            body, line = declaration(text, signature)
            manifest["declarations"].append({
                "path": path, "signature": signature, "line": line,
                "sha256": digest(body.encode()), "bytes": len(body.encode()), "verbatim": True})
            result.append(body)
        return "\n\n".join(result)
    controller = decls(CONTROLLER, [
        "func searchInBook(_ item: SearchResultItem)",
        "func resolveBook(from item: SearchResultItem) -> BooksData?",
        "var isSefaria: Bool",
        "var availableScopes: [UnifiedSearchScope]",
        "func runSearch()",
        "private func runSefariaSearch(query: String)",
    ]) + "\n\n" + decls(PRESENTATION, [
        "var supportsSefariaOptions: Bool", "var requestConfiguration: [String]",
        "var resultsAreDirty: Bool", "var optionsValidationMessage: String?",
    ])
    adapter = decls(ADAPTER, [
        "static func searchItem(from hit: LibrarySearchHit) throws -> SearchResultItem",
        "static func resolveBook(for locator: TextLocator, in manager: LibraryDataManager) -> BooksData?",
    ])
    viewmodel = decls(EXECUTION, [
        "func setSelectedBooks(_ bookIds: Set<Int>)",
        "func effectiveBackendSearchOptions() -> LibrarySearchOptions",
    ])
    execution = source(EXECUTION).decode()
    start, start_line = declaration(execution, "func startSearch() async")
    first = start.index("            let requestQuery = query")
    end = start.index("\n\n            backendSearchGeneration", first)
    mapping = start[first:end]
    next_page, next_line = declaration(execution, "func loadNextBackendPage()")
    next_first = next_page.index("        let requestQuery = query")
    next_end = next_page.index("\n        let request = LibrarySearchRequest(", next_first)
    next_mapping = next_page[next_first:next_end]
    if textwrap.dedent(mapping) != textwrap.dedent(next_mapping):
        raise RuntimeError("Initial and continuation scope mappings differ; explicit review required")
    manifest["scopeMapping"] = {
        "path": EXECUTION, "initialLine": start_line + start[:first].count("\n"),
        "initialSHA256": digest(mapping.encode()), "initialBytes": len(mapping.encode()),
        "continuationLine": next_line + next_page[:next_first].count("\n"),
        "continuationSHA256": digest(next_mapping.encode()), "normalizedBodiesEqual": True,
        "initialCompiledVerbatim": True, "continuationExecuted": False,
        "requestCapture": "LibrarySearchRequest constructed at explicit engine dispatch boundary",
    }
    for path in SOURCES:
        data = source(path)
        (stage / Path(path).name).write_bytes(data)
    data = source(REFS)
    marker = b"enum SefariaRef {"
    if data.count(marker) != 1:
        raise RuntimeError("Original SefariaRef is not unique")
    refs = b"import Foundation\n" + data[data.index(marker):]
    (stage / "OriginalSefariaRef.swift").write_bytes(refs)
    manifest["sefariaRefCompiledSHA256"] = digest(refs)
    registry = source(REGISTRY)
    old = b"    static let shared = LegacyIdentityRegistry()\n"
    new = b"    static let shared = LegacyIdentityRegistry(defaults: ScopeFixtureDefaults.make(), persistenceDelay: 3600)\n"
    if registry.count(old) != 1:
        raise RuntimeError("Original shared registry initializer changed")
    compiled_registry = registry.replace(old, new, 1)
    if compiled_registry.replace(new, old, 1) != registry:
        raise RuntimeError("Registry fixture inverse failed")
    (stage / "LegacyIdentityRegistry.swift").write_bytes(compiled_registry)
    manifest["registryWiring"] = {
        "compiledSHA256": digest(compiled_registry),
        "onlyChange": "static shared initializer injects unique owned UserDefaults and 3600s batching delay",
        "originalInitializerAndAllMethodsVerbatim": True, "wholeFileInverse": True,
        "sharedSQLiteBoundary": "unavailable fatalError if invoked",
    }
    fixture = (repo / FIXTURE).read_bytes()
    controls = (repo / CONTROLS).read_bytes()
    manifest["testSources"] = [{"path": path, "sha256": digest(data), "bytes": len(data)}
        for path, data in [(FIXTURE, fixture), (CONTROLS, controls)]]
    harness = fixture.decode()
    for name, replacement in [
        ("__ORIGINAL_ADAPTER_DECLARATIONS__", adapter),
        ("__ORIGINAL_CONTROLLER_DECLARATIONS__", controller),
        ("__ORIGINAL_VIEWMODEL_DECLARATIONS__", viewmodel),
        ("__ORIGINAL_INITIAL_SCOPE_BLOCK__", mapping),
    ]:
        if harness.count(name) != 1:
            raise RuntimeError("Ambiguous fixture insertion " + name)
        harness = harness.replace(name, replacement)
    (stage / "ScopeFixture.swift").write_text(harness)
    (stage / Path(CONTROLS).name).write_bytes(controls)
    manifest["compiledFixtureSHA256"] = digest(harness.encode())
    manifest["driverSHA256"] = digest(Path(__file__).read_bytes())
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    swiftc = Path("/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    version = subprocess.run([str(swiftc), "--version"], capture_output=True, timeout=15)
    (out / "swift-version.txt").write_bytes(version.stdout + version.stderr)
    if version.returncode:
        raise RuntimeError("Native compiler version failed")
    module_cache = out.parent / "module-cache"
    module_cache.mkdir(exist_ok=True)
    argv = [str(swiftc), "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-parse-as-library", "-module-cache-path", str(module_cache)]
    argv += [str(p) for p in sorted(stage.glob("*.swift"))] + ["-o", str(out / "controls")]
    (out / "COMMAND.json").write_text(json.dumps(argv, indent=2) + "\n")
    started = time.monotonic()
    compiled = subprocess.run(argv, capture_output=True, timeout=180)
    (out / "compile.stdout").write_bytes(compiled.stdout)
    (out / "compile.stderr").write_bytes(compiled.stderr)
    result = {"scope": __doc__, "compileExit": compiled.returncode,
              "controllerSHA256": digest(product), "sourceHEAD": head, "baseline": baseline,
              "toolchain": version.stdout.decode().strip(),
              "PASS": 0, "FAIL": 0, "SKIP": 0, "NOT_RUN": 24}
    rc = compiled.returncode
    if rc == 0:
        executed = subprocess.run([str(out / "controls")], capture_output=True, timeout=30)
        (out / "run.stdout").write_bytes(executed.stdout)
        (out / "run.stderr").write_bytes(executed.stderr)
        result["runExit"] = executed.returncode
        result["binarySHA256"] = digest((out / "controls").read_bytes())
        if executed.returncode == 0:
            runtime = json.loads(executed.stdout)
            result.update({k: runtime[k] for k in ("PASS", "FAIL", "SKIP", "NOT_RUN")})
            result["runtime"] = runtime
            rc = 1 if runtime["FAIL"] else 0
        else:
            rc = executed.returncode
    result["elapsedSeconds"] = time.monotonic() - started
    result["exitCode"] = rc
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: result[k] for k in ("compileExit", "PASS", "FAIL", "NOT_RUN", "elapsedSeconds", "exitCode")}))
    return rc

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--baseline-ref", default="4164e16320d9f244875f19dc7652a43c97d86309")
    parser.add_argument("--expected-controller-sha", required=True)
    sys.exit(main(parser.parse_args()))
