#!/usr/bin/env python3
"""Actual Apple SDK typing, with explicitly non-executed source-provider boundaries.

Run on the configured Mac. This does not assert extension linking, signing, UI,
cold engine execution or TestFlight acceptance. --tests also executes the
portable package tests on Darwin, including atomic source-directory migration.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("--output", type=pathlib.Path, required=True)
parser.add_argument("--sdk", default="iphoneos")
parser.add_argument("--target", default="arm64-apple-ios27.0")
parser.add_argument("--tests", action="store_true")
args = parser.parse_args()
repo = pathlib.Path(__file__).resolve().parents[5]
background = repo / "Source/ChavrusaText/SystemIntegration/Background"
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
modules = output / "Modules"
modules.mkdir(exist_ok=True)
bundle = output / "CoreBundleBoundary.swift"
bundle.write_text("import Foundation\nextension Bundle { static var module: Bundle { .main } }\n")
sdk = subprocess.check_output(["xcrun", "--sdk", args.sdk, "--show-sdk-path"], text=True).strip()
base = ["xcrun", "swiftc", "-swift-version", "6", "-target", args.target,
        "-sdk", sdk, "-module-cache-path", str(output / "ModuleCache"), "-I", str(modules)]
core = sorted((repo / "Source/Otzaria/Actions/Sources/OtzariaActionCore").rglob("*.swift"))
background_core = sorted((background / "Core").glob("*.swift"))
production = [
    repo / "Source/LibraryBackend/LibraryBackendModels.swift",
    repo / "Source/LibraryBackend/LibraryBackendProtocols.swift",
    repo / "Source/LibraryBackend/LibraryTextSectionWindow.swift",
    repo / "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
    repo / "Source/Otzaria/Core/OtzariaSecurityScopedBookmarkStore.swift",
    repo / "Source/Sefaria/Offline/SefariaOfflinePaths.swift",
    repo / "Source/SefariaEmbedded/Runtime/SefariaEmbeddedSharedStorage.swift",
    repo / "Source/SefariaEmbedded/Bridge/SefariaRPCModels.swift",
    background / "Integration/MaktabahBackgroundLibraryService.swift",
    *sorted((background / "Intents").glob("*.swift")),
]
commands = [
    ("action-core-sdk", base + ["-parse-as-library", "-emit-module", "-module-name", "OtzariaActionCore",
     "-emit-module-path", str(modules / "OtzariaActionCore.swiftmodule")] + list(map(str, core)) + [str(bundle)]),
    ("background-core-sdk", base + ["-parse-as-library", "-emit-module", "-module-name", "MaktabahBackgroundCore",
     "-emit-module-path", str(modules / "MaktabahBackgroundCore.swiftmodule")] + list(map(str, background_core))),
    ("service-and-intents-sdk", base + ["-typecheck", "-application-extension", "-D", "MAKTABAH_EXTENSION",
     "-module-name", "MaktabahBackgroundSDKCheck", str(background / "Verification/ProviderSDKBoundary.swift")]
     + list(map(str, production))),
]
if args.tests:
    commands.append(("darwin-package-tests", ["xcrun", "swift", "test", "--package-path", str(background),
                     "--scratch-path", str(output / "MacPackageBuild"), "--jobs", "4"]))
report = {
    "sdk": sdk,
    "target": args.target,
    "compiler": subprocess.check_output(["xcrun", "swiftc", "--version"], text=True).strip(),
    "provider_runtime_executed": False,
    "full_extension_built": False,
    "production_sha256": {str(p.relative_to(repo)): hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in core + background_core + production},
    "checks": [],
}
try:
    for name, command in commands:
        result = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        (output / (name + ".log")).write_text(result.stdout)
        report["checks"].append({"name": name, "exit_code": result.returncode})
        print(json.dumps({"name": name, "exit_code": result.returncode, "diagnostic": result.stdout[-12000:]}), flush=True)
        if result.returncode:
            raise SystemExit(result.returncode)
finally:
    (output / "receipt.json").write_text(json.dumps(report, indent=2) + "\n")
