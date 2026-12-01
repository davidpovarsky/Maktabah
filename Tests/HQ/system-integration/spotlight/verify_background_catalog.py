#!/usr/bin/env python3
"""Run the original catalog service with explicit portable provider boundaries.

The real Sefaria Hybrid provider and original JSON snapshot store execute with
explicit external-provider fixtures. No Apple SDK, SQLite/network, Core Spotlight,
app or extension runtime is claimed. Original core dependencies are reused;
the unchanged Spotlight reconciliation suite is intentionally not rerun.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import shutil
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--swift", default=shutil.which("swift"), required=shutil.which("swift") is None)
parser.add_argument("--output", type=pathlib.Path, required=True)
parser.add_argument("--scratch-path", type=pathlib.Path, required=True)
parser.add_argument("--suite", choices=["service", "hybrid"], default="service")
args = parser.parse_args()
repo = pathlib.Path(__file__).resolve().parents[4]
swift = pathlib.Path(args.swift).absolute()
swiftc = swift.with_name("swiftc")
output = args.output.resolve()
if output.exists():
    raise SystemExit("Use a new output path to preserve the prior receipt.")
output.mkdir(parents=True)
scratch = args.scratch_path.resolve()
background = repo / "Source/ChavrusaText/SystemIntegration/Background"
test_dir = repo / "Tests/HQ/system-integration/spotlight"
production = [
    repo / "Source/LibraryBackend/LibraryBackendModels.swift",
    repo / "Source/LibraryBackend/LibraryBackendProtocols.swift",
    repo / "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
    repo / "Source/Sefaria/Domain/SefariaModels.swift",
    repo / "Source/Sefaria/Offline/SefariaExportModels.swift",
    repo / "Source/Sefaria/Reading/SefariaHybridCatalogStore.swift",
    repo / "Source/LibraryBackend/LibraryTextSectionWindow.swift",
    repo / "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
    background / "Integration/MaktabahBackgroundLibraryService.swift",
]
fixtures = [test_dir / "BackgroundCatalogProviderBoundary.swift",
            test_dir / ("SefariaCatalogCompletenessAcceptance.swift" if args.suite == "hybrid"
                        else "BackgroundCatalogAcceptance.swift")]
dependencies = sorted((repo / "Source/Otzaria/Actions/Sources").rglob("*"))
dependencies += sorted((background / "Core").glob("*.swift"))
dependencies += [repo / "Source/Otzaria/Actions/Package.swift", background / "Package.swift"]
dependencies = [p for p in dependencies if p.is_file()]
inputs = production + fixtures + dependencies + [pathlib.Path(__file__).resolve()]
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
report = {
    "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "head": subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip(),
    "branch": subprocess.check_output(["git", "-C", str(repo), "branch", "--show-current"], text=True).strip(),
    "compiler": subprocess.check_output([str(swiftc), "--version"], text=True).strip(),
    "scope": "original complete-catalog service and projection, explicit provider/platform fixtures",
    "native_runtime_executed": False,
    "original_external_provider_runtime_executed": False,
    "original_hybrid_provider_included": True,
    "original_json_snapshot_store_included": True,
    "suite": args.suite,
    "spotlight_index_suite_rerun": False,
    "production_sha256": {str(p.relative_to(repo)): digest(p) for p in production},
    "dependency_sha256": {str(p.relative_to(repo)): digest(p) for p in dependencies},
    "fixture_sha256": {str(p.relative_to(repo)): digest(p) for p in fixtures},
    "runner_sha256": digest(pathlib.Path(__file__).resolve()),
    "commands": [],
}
for path in production + fixtures:
    target = output / "inputs" / path.relative_to(repo)
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(path, target)
def run(name, command):
    result = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log = output / (name + ".log")
    log.write_text(result.stdout)
    report["commands"].append({"name": name, "command": command, "exit_code": result.returncode,
                               "log_sha256": digest(log)})
    print(json.dumps({"name": name, "exit_code": result.returncode, "diagnostic": result.stdout[-10000:]}), flush=True)
    if result.returncode:
        raise SystemExit(result.returncode)
    return result.stdout
try:
    run("original-core-build", [str(swift), "build", "--package-path", str(background),
        "--scratch-path", str(scratch), "--target", "MaktabahBackgroundCore", "--jobs", "2"])
    products = [p.parent for p in scratch.glob("out/Products/*/OtzariaActionCore.o")
                if (p.parent / "MaktabahBackgroundCore.o").is_file()]
    if len(products) == 1:
        # Swift Build products (Swift 6.4+): target modules and merged objects.
        modules = products[0]
        objects = [modules / "OtzariaActionCore.o", modules / "MaktabahBackgroundCore.o"]
    else:
        # Existing SwiftPM native build layout.
        found = list(scratch.rglob("Modules/OtzariaActionCore.swiftmodule"))
        if len(found) != 1:
            raise RuntimeError("Expected one exact original Core module.")
        modules = found[0].parent
        build_dir = modules.parent
        objects = sorted((build_dir / "OtzariaActionCore.build").glob("*.o"))
        objects += sorted((build_dir / "MaktabahBackgroundCore.build").glob("*.o"))
    if not objects:
        raise RuntimeError("Original Core object files missing.")
    report["linked_original_objects_sha256"] = {str(p): digest(p) for p in objects}
    executable = output / "background-catalog-contract"
    copied = [output / "inputs" / p.relative_to(repo) for p in production + fixtures]
    run("compile-original-service", [str(swiftc), "-swift-version", "6", "-parse-as-library",
        "-D", "MAKTABAH_EXTENSION", "-I", str(modules), "-o", str(executable)]
        + list(map(str, copied)) + list(map(str, objects)))
    resource_bundles = {p.resolve() for base in [modules, modules.parent]
                        for p in base.glob("OtzariaActionCore_OtzariaActionCore.*") if p.is_dir()}
    if not resource_bundles:
        raise RuntimeError("Original generated Core resource bundle missing.")
    for bundle in resource_bundles:
        shutil.copytree(bundle, output / bundle.name)
    report["original_resource_bundle_sha256"] = {
        str(p.relative_to(bundle.parent)): digest(p)
        for bundle in resource_bundles for p in bundle.rglob("*") if p.is_file()}
    runtime = subprocess.run([str(executable)], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log = output / "catalog-contract.log"
    log.write_text(runtime.stdout)
    report["commands"].append({"name": "catalog-contract", "command": [str(executable)],
                               "exit_code": runtime.returncode, "log_sha256": digest(log)})
    try:
        # Preserve original provider diagnostics in the log; decode its final report.
        report_start = runtime.stdout.rfind("\n{\n") + 1
        report["result"] = json.loads(runtime.stdout[report_start:])
    except json.JSONDecodeError:
        report["unexpected_output"] = runtime.stdout[-10000:]
    report["exit_code"] = runtime.returncode
    print(runtime.stdout, flush=True)
    raise SystemExit(runtime.returncode)
finally:
    changed = [str(p.relative_to(repo)) for p in inputs
               if p.exists() and (p in production and digest(p) != report["production_sha256"][str(p.relative_to(repo))])]
    report["production_changed_during_run"] = changed
    (output / "RESULT.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
