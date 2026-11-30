#!/usr/bin/env python3
"""Run actual Foundation share-input contracts and iOS SDK checks, without app-boundary doubles."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("--source", type=Path, required=True)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
root = args.source.resolve()
out = args.output.resolve()
out.mkdir(parents=True, exist_ok=True)
core = root / "Source/ChavrusaText/SystemIntegration/Share/Core/MaktabahSharedInput.swift"
loader = root / "Source/ChavrusaText/SystemIntegration/Share/Integration/MaktabahExtensionInputLoader.swift"
tests = root / "Tests/HQ/system-integration/share/ShareInputContractTests.swift"
sources = [core, loader, tests]
receipt = {"sources": {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources},
           "integrated_app": "NOT_RUN", "host_app_extension_launch": "NOT_RUN"}
def run(name, command):
    p = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (out / (name + ".log")).write_text(p.stdout, encoding="utf-8")
    receipt[name] = {"exit": p.returncode, "command": command}
    if p.returncode:
        (out / "receipt.json").write_text(json.dumps(receipt, indent=2))
        raise SystemExit(p.stdout[-10000:])
    return p.stdout
sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
receipt["xcode"] = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
receipt["sdk"] = sdk
run("foundation-build", ["xcrun", "swiftc", "-swift-version", "6", str(core), str(tests),
    "-module-cache-path", str(out / "ModuleCache-host"), "-o", str(out / "ShareInputContractTests")])
receipt["contracts"] = run("foundation-run", [str(out / "ShareInputContractTests")]).strip()
run("ios-sdk-typecheck", ["xcrun", "swiftc", "-typecheck", "-application-extension", "-swift-version", "6",
    "-target", "arm64-apple-ios27.0-simulator", "-sdk", sdk, "-module-cache-path", str(out / "ModuleCache-ios"),
    str(core), str(loader)])
(out / "receipt.json").write_text(json.dumps(receipt, indent=2), encoding="utf-8")
print(json.dumps(receipt, indent=2))
