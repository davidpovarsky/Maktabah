#!/usr/bin/env python3
"""Compile-only SDK gate; original native application owners are declarations.

Builds the actual portable UI-routing modules and typechecks the actual router,
projection reader, identity bridge and original reading-unit/resolver policies.
This does not compile the complete original query owner/composition/root view or
prove any hosted scene, actual provider, category visibility or Spotlight tap.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--package-source-root", type=Path, required=True)
parser.add_argument("--core-module", type=Path, required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[5]
sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
modules = root / "ios-router-modules"
modules.mkdir(exist_ok=True)
core = args.core_module.resolve()
core_destination = modules / "OtzariaActionCore.swiftmodule"
if core != core_destination.resolve():
    shutil.copy2(core, core_destination)
common = ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
          "-sdk", sdk, "-target", "arm64-apple-ios27.0-simulator",
          "-I", str(modules), "-module-cache-path", str(root / "module-cache")]
packages = [
    ("OtzariaUIRouting", "Source/Otzaria/UIRouting/Sources/OtzariaUIRouting"),
    ("ChavrusaUIRoutingHost", "Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost"),
]
sources = [root / path for path in (
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
    "Source/LibraryBackend/LibraryCatalogCategoryIdentity.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
    "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryIdentity.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightCatalogProjection.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightProjectionStore.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryStorage.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/Routing/SpotlightCatalogDestination.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/Routing/SpotlightNativeObservationWaiter.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/Routing/MaktabahSpotlightRouter.swift",
    "Tests/HQ/system-integration/spotlight/routing/NativeSpotlightRouterSDKBoundary.swift",
)]
package_sources = [(name, sorted((args.package_source_root / path).rglob("*.swift"))) for name, path in packages]
assert all(files for _, files in package_sources), "Original package sources are missing"
inputs = [core, *sources, *(path for _, files in package_sources for path in files)]
hashes = {str(path): hashlib.sha256(path.read_bytes()).hexdigest() for path in inputs}
for name, files in package_sources:
    subprocess.run([*common, "-emit-module", "-module-name", name, "-emit-module-path",
                    str(modules / (name + ".swiftmodule")), *map(str, files)], check=True, timeout=60)
subprocess.run([*common, "-typecheck", *map(str, sources)], check=True, timeout=60)
assert all(hashlib.sha256(Path(path).read_bytes()).hexdigest() == digest for path, digest in hashes.items())
print(json.dumps({"status": "PASS_COMPILE_ONLY", "sdk": sdk, "sourceSHA256": hashes,
                  "limits": "No complete native owner/composition/root-view or hosted activity/UI acceptance"}, indent=2))
