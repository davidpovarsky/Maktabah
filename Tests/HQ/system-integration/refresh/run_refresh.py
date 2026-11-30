#!/usr/bin/env python3
"""Focused real Apple SDK and two-process original-store refresh acceptance.

No app build, simulator mutation, replacement provider, CloudKit transport or UI
is involved. The actual complete original SQLite/repository/cache/event/favorite
owners are compiled unchanged. Explicit unexercised presentation/cloud/corpus
boundaries fail if called. Output retains exact source hashes and native logs.
"""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import subprocess


parser = argparse.ArgumentParser()
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("--core-build", type=Path, required=True,
                    help="Existing source-admitted original ActionCore build; never starts another package build.")
args = parser.parse_args()
if platform.system() != "Darwin":
    raise SystemExit("Use the authorized Mac with the actual installed Apple SDK.")
root = Path(__file__).resolve().parents[4]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
signal = "Source/ChavrusaText/SystemIntegration/Writes/Refresh/SharedUserDataChangeSignal.swift"
paths = [
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/Core/CloudKit/SyncPendingStore.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LegacyIdentityRegistry.swift",
    "Source/LibraryBackend/QualifiedLocatorStore.swift",
    "Source/Features/Annotations/Models/AnnotationValueModels.swift",
    "Source/Features/Annotations/Models/AnnotationEvent.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/Features/Annotations/Database/AnnotationStore.swift",
    "Source/ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorStoragePolicy.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalTagBodyProjection.swift",
    "Source/Extensions/Array+Chunked.swift",
    "Source/Extensions/RandomAccessCollection+Insertion.swift",
    *["Source/ChavrusaText/SystemIntegration/Writes/Storage/" + name for name in (
        "MaktabahUserDataFileLease.swift", "MaktabahUserDataStorage.swift",
        "LegacyIdentitySharedDatabase.swift")],
    "Tests/HQ/system-integration/writes/StorageBoundary.swift",
    "Tests/HQ/system-integration/writes/NativeNoteCommitBoundary.swift",
    signal,
    "Tests/HQ/system-integration/refresh/RefreshBoundary.swift",
    "Tests/HQ/system-integration/refresh/SharedUserDataRefreshAcceptance.swift",
]


def run(name, command, timeout=60):
    result = subprocess.run(command, cwd=root, capture_output=True, text=True, timeout=timeout)
    (output / (name + ".stdout.log")).write_text(result.stdout)
    (output / (name + ".stderr.log")).write_text(result.stderr)
    receipt["commands"].append({"name": name, "argv": command, "exitCode": result.returncode})
    if result.returncode:
        receipt["passed"] = False
        (output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
        raise SystemExit(result.stderr or result.stdout or str(result.returncode))
    return result


receipt = {
    "kind": "original-user-data-cross-process-refresh-component",
    "passed": False,
    "nativeAppUIExecuted": 0,
    "cloudKitNetworkExecuted": 0,
    "commands": [],
    "sources": {path: hashlib.sha256((root / path).read_bytes()).hexdigest() for path in paths},
}
receipt["toolchain"] = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
module = next(path for path in args.core_build.rglob("OtzariaActionCore.swiftmodule")
              if "Products" in path.parts or path.parent.name == "Modules")
objects = sorted(args.core_build.glob("**/OtzariaActionCore-t.build/Objects-normal/arm64/*.o"))
if not objects:
    objects = sorted(args.core_build.glob("**/arm64-apple-macosx/debug/OtzariaActionCore.build/*.o"))
if not objects:
    raise SystemExit("Missing existing original ActionCore objects; no replacement contracts or duplicate build.")
module_files = [module] if module.is_file() else sorted(path for path in module.rglob("*") if path.is_file())
receipt["reusedActionCore"] = {
    "build": str(args.core_build.resolve()),
    "artifactsSHA256": {str(path): hashlib.sha256(path.read_bytes()).hexdigest() for path in [*module_files, *objects]},
}
sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
run("extension-sdk", ["xcrun", "swiftc", "-swift-version", "6", "-application-extension",
                       "-sdk", sdk, "-target", "arm64-apple-ios27.0-simulator", "-typecheck", str(root / signal)])
executable = output / "original-refresh-acceptance"
run("compile", ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
                "-D", "MAKTABAH_EXTENSION", "-target", "arm64-apple-macos15.0",
                "-I", str(module.parent), *[str(root / path) for path in paths],
                *map(str, objects), "-o", str(executable)])
result = run("runtime", [str(executable)], timeout=30)
if "PASS 6 cross-process refresh groups;" not in result.stdout:
    raise SystemExit("Missing the six actual component group completions.")
receipt["passed"] = True
receipt["groupsPassed"] = 6
(output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(result.stdout, end="")
print("Receipt:", output / "RESULT.json")
