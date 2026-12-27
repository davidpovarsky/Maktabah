#!/usr/bin/env python3
"""Exact-source Search/Reader focus component regression. No UIKit or corpus claim."""
import argparse, hashlib, json, pathlib, subprocess, sys, shutil

BASE = "339b0c88b4d5e6977f352cfd1c0ae682a632c6c2"
HERE = pathlib.Path(__file__).resolve().parent
READER = "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift"
SEARCH = "Source/ZayitSearch/UnifiedSearchSessionController.swift"

def digest(data):
    return hashlib.sha256(data).hexdigest()

def only_slice(raw, start, end):
    assert raw.count(start) == 1, start
    start_at = raw.index(start)
    assert raw.count(end) == 1, end
    end_at = raw.index(end)
    assert end_at > start_at
    return raw[start_at:end_at]

def stage(repo, out, variant):
    repo, out = pathlib.Path(repo).resolve(), pathlib.Path(out).resolve()
    out.mkdir(parents=True, exist_ok=False)
    destination = out / variant
    destination.mkdir()
    manifest = {"base": BASE, "variant": variant,
        "scope": "Exact original Search open/resolve methods and Reader initial/typed/internal load methods; real locator/parser/registry methods and request coordinator. Controlled UI, catalog, provider and render boundaries.",
        "inputs": []}
    def raw(path):
        return subprocess.check_output(["git", "show", BASE + ":" + path], cwd=repo) if variant == "baseline" else (repo / path).read_bytes()
    def add(path, name, transform=None, extraction=None):
        original = raw(path)
        data = transform(original) if transform else original
        (destination / name).write_bytes(data)
        manifest["inputs"].append({"source": path, "staged": variant + "/" + name,
            "full_source_sha256": digest(original), "sha256": digest(data), "bytes": len(data),
            "extraction": extraction})
    add(READER, "OriginalReaderMethods.swift",
        lambda b: b"import Foundation\nimport Observation\n\n" + only_slice(b, b"extension ReaderViewModel {", b"    func loadTOC(book:") + b"}\n",
        "Exact complete original extension methods from makeInitialContentRequest through loadBackendContentInternal; explicit imports and closing shell only.")
    add(SEARCH, "OriginalSearchMethods.swift",
        lambda b: b"import Foundation\n\n@MainActor\nextension UnifiedSearchSessionController {\n" + only_slice(b, b"    func openResult(_ item:", b"    func clearResults()" if variant == "baseline" else b"    func showSavedResults(") + b"}\n",
        "Exact complete original openResult and resolveBook methods; explicit extension shell.")
    add("Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift", "ReaderDestinationResolver.swift")
    add("Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift", "ReaderInitialContentRequest.swift")
    add("Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift", "ReaderContentLoadCoordinator.swift")
    add("Source/LibraryBackend/LibraryBackendModels.swift", "OriginalLocatorTypes.swift",
        lambda b: b[:b.index(b"struct LibraryAuthor:")],
        "Exact original prefix through LibraryWork, including LibraryReaderDestination and LibraryReadingUnitPolicy.")
    add("Source/LibraryBackend/LibraryBackendModels.swift", "OriginalBackendError.swift",
        lambda b: b"import Foundation\n\n" + b[b.index(b"enum LibraryBackendError:"):],
        "Exact original LibraryBackendError declaration at file end.")
    add("Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift", "OriginalReaderScrollTarget.swift",
        lambda b: only_slice(b, b"enum ReaderScrollTarget:", b"enum ReaderBackendPagingCoordinator:"),
        "Exact original ReaderScrollTarget enum.")
    add("Source/Sefaria/Domain/SefariaModels.swift", "OriginalSefariaRef.swift",
        lambda b: b"import Foundation\n\n" + b[b.index(b"enum SefariaRef {"):],
        "Exact complete original SefariaRef declaration.")
    if variant == "candidate":
        add("Source/LibraryBackend/LibraryBackendModels.swift", "OriginalSearchHit.swift",
            lambda b: b"import Foundation\n" + only_slice(b, b"struct LibrarySearchHit:", b"struct LibrarySearchPage:"),
            "Complete search hit, including the archive identity used by TextLocator.")
        add("Source/Sefaria/Domain/SefariaNavigationParser.swift", "OriginalNumeral.swift",
            lambda b: b"enum SefariaNavigationParser {\n" + only_slice(b, b"    static func hebrewNumeral(",
                b"    static func schemaTitle(from schema:") + b"}\n",
            "Original Hebrew numeral renderer used by local reference parsing.")
    def registry(b):
        prefix = b[:b.index(b"/// Canonical book IDs shared by backend-specific locators.")]
        old = b"static let shared = LegacyIdentityRegistry()"
        new = b"static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: RegressionStorage.suite)!, persistenceDelay: 3600)"
        assert prefix.count(old) == 1
        return prefix.replace(old, new)
    add("Source/LibraryBackend/LegacyIdentityRegistry.swift", "OriginalLegacyIdentityRegistry.swift", registry,
        "All original LegacyIdentityRegistry methods and lock extension; shared initializer alone injects a process-specific test UserDefaults suite with deferred persistence. Original production preferences are never used.")
    add("Source/Features/Search/Models/SearchResultItem.swift", "SearchResultItem.swift")
    add("Source/Core/SearchEngine/SearchMode.swift", "SearchMode.swift")
    for name in ("Boundaries.swift", "RegressionMain.swift"):
        # Replay the old nonthrowing registry with its original test boundaries.
        data = (subprocess.check_output(["git", "show", "2b12e74c:Tests/HQ/otz-pro02-navigation-20261201/" + name],
                                        cwd=repo) if variant == "baseline" else (HERE / name).read_bytes())
        (destination / name).write_bytes(data)
        manifest["inputs"].append({"source": "Tests/HQ/otz-pro02-navigation-20261201/" + name,
            "staged": variant + "/" + name, "sha256": digest(data), "bytes": len(data),
            "test_boundary": name == "Boundaries.swift"})
    shutil.copyfile(__file__, out / "run.py")
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps({"variant": variant, "path": str(out), "manifest_sha256": digest((out / "INPUTS.json").read_bytes())}))

def run(inputs, output, compiler):
    inputs, output = pathlib.Path(inputs).resolve(), pathlib.Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    manifest = json.loads((inputs / "INPUTS.json").read_text())
    variant = manifest["variant"]
    for entry in manifest["inputs"]:
        data = (inputs / entry["staged"]).read_bytes()
        assert len(data) == entry["bytes"] and digest(data) == entry["sha256"], entry
    result = {"base": BASE, "variant": variant, "scope": manifest["scope"],
              "manifest_sha256": digest((inputs / "INPUTS.json").read_bytes()),
              "runner_sha256": digest(pathlib.Path(__file__).read_bytes())}
    def write_result():
        (output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    def invoke(argv, timeout):
        try:
            p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
            return p.returncode, p.stdout, p.stderr, "completed"
        except subprocess.TimeoutExpired as e:
            decode = lambda x: x.decode(errors="replace") if isinstance(x, bytes) else (x or "")
            return None, decode(e.stdout), decode(e.stderr) + "\nTimeout after " + str(timeout) + " seconds\n", "timeout"
        except OSError as e:
            return None, "", str(e) + "\n", "not_started"
    code, stdout, stderr, status = invoke([compiler, "--version"], 30)
    (output / "toolchain.txt").write_text(stdout + stderr)
    result.update({"toolchain": stdout.strip(), "toolchain_exit": code, "toolchain_status": status})
    write_result()
    if code != 0:
        print(json.dumps({"variant": variant, "toolchain_exit": code, "toolchain_status": status}))
        return 1
    argv = [compiler, "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-parse-as-library", "-module-cache-path", str(output / "ModuleCache")]
    argv += [str(p) for p in sorted((inputs / variant).glob("*.swift"))]
    argv += ["-o", str(output / "regression")]
    code, stdout, stderr, status = invoke(argv, 180)
    (output / "compile.stdout").write_text(stdout)
    (output / "compile.stderr").write_text(stderr)
    result.update({"compile_argv": argv, "compile_exit": code, "compile_status": status})
    write_result()
    if code != 0:
        print(json.dumps({"variant": variant, "compile_exit": code, "compile_status": status}))
        return 1
    code, stdout, stderr, status = invoke([str(output / "regression")], 45)
    (output / "run.stdout").write_text(stdout)
    (output / "run.stderr").write_text(stderr)
    result.update({"run_exit": code, "run_status": status, "binary_sha256": digest((output / "regression").read_bytes())})
    if "\nSUMMARY " in stdout:
        checks = json.loads(stdout.split("\nSUMMARY ", 1)[0])
        result.update({"checks": checks, "passed": sum(c["passed"] for c in checks)})
        result["failed"] = len(checks) - result["passed"]
    write_result()
    print(json.dumps({k: result.get(k) for k in ("variant", "compile_exit", "run_exit", "passed", "failed")}))
    expected = 1 if variant == "baseline" else 0
    return 0 if code == expected and (variant != "baseline" or result.get("failed", 0) > 0) else 1

parser = argparse.ArgumentParser()
commands = parser.add_subparsers(dest="command", required=True)
s = commands.add_parser("stage")
s.add_argument("--repo", required=True)
s.add_argument("--out", required=True)
s.add_argument("--variant", choices=("baseline", "candidate"), required=True)
r = commands.add_parser("run")
r.add_argument("--inputs", required=True)
r.add_argument("--output", required=True)
r.add_argument("--swiftc", required=True)
args = parser.parse_args()
if args.command == "stage":
    stage(args.repo, args.out, args.variant)
else:
    sys.exit(run(args.inputs, args.output, args.swiftc))
