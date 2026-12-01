#!/usr/bin/env python3
"""Run only the new downstream study-receiver checks on original packages.

This is source/contract composition evidence. It does not run original SDK
tests, build an Apple app, navigate an installed app, or claim UI acceptance.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inventory(root):
    result = {}
    for path in sorted(root.rglob("*")):
        if any(part in {".git", ".build", ".swiftpm"} for part in path.relative_to(root).parts):
            continue
        if path.is_symlink():
            raise RuntimeError(f"Unexpected source symlink: {path}")
        if path.is_file():
            result[str(path.relative_to(root))] = {"sha256": digest(path), "bytes": path.stat().st_size}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", type=Path, required=True)
    parser.add_argument("--torah-package", type=Path, required=True)
    parser.add_argument("--torah-manifest", type=Path, required=True)
    parser.add_argument("--swift", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--mapping-only", action="store_true", help="Run only the nine new affected source-identity mapping checks")
    args = parser.parse_args()
    root, torah, evidence = args.repository.resolve(), args.torah_package.resolve(), args.evidence.resolve()
    if evidence.exists():
        raise RuntimeError("Evidence directory already exists")
    manifest = json.loads(args.torah_manifest.read_text())
    if manifest["commit"] != "3df10bfe03daf701a6467cde2c3aa7727e89249a" or manifest["tree"] != "f97749dbcd45f774651a4741f9b75561e9ecae02":
        raise RuntimeError("Wrong original TorahLibraryKit source")
    if inventory(torah) != manifest["files"]:
        raise RuntimeError("Original TorahLibraryKit package differs from exact Git source manifest")
    if digest(torah / "Sources/TorahLibraryKit/Navigation/TorahStudyDeepLink.swift") != "2da182b821eb87af366d3ded91869a5b0cf1005a3f5794f811e38c17698ea5b3":
        raise RuntimeError("Original codec source differs")
    evidence.mkdir(parents=True)
    actions = root / "Source/Otzaria/Actions"
    source_dir = root / "Source/ChavrusaText/UIRoutingHost/Integration/StudyLinks"
    checks = root / "Tests/HQ/hanlin-study-receiver" / ("StudySourceMappingChecks.swift" if args.mapping_only else "StudyLinkChecks.swift")
    original_inputs = {"TorahLibraryKit": inventory(torah), "OtzariaActionCore": inventory(actions)}
    files = [source_dir / "MaktabahStudyLinkRequest.swift", source_dir / "MaktabahStudyLinkResolution.swift", source_dir / "MaktabahOtzariaWorkIdentity.swift", checks]
    original_inputs["consumer"] = {str(path.relative_to(root)): {"sha256": digest(path), "bytes": path.stat().st_size} for path in files}
    env = os.environ.copy()
    env.update(GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0")
    git = ["git", "-C", str(root)]
    head = subprocess.check_output(git + ["rev-parse", "HEAD"], env=env, text=True).strip()
    status = subprocess.check_output(git + ["status", "--porcelain"], env=env, text=True)
    if status:
        raise RuntimeError("Freeze the owned receiver source before running checks")
    version = subprocess.check_output([str(args.swift), "--version"], text=True, timeout=20)
    (evidence / "input-manifest.json").write_text(json.dumps({"source": head, "original_torah_commit": manifest["commit"], "original_torah_tree": manifest["tree"], "inputs": original_inputs}, indent=2) + "\n")
    harness = evidence / "harness"
    sources = harness / "Sources/StudyLinkChecks"
    sources.mkdir(parents=True)
    for path in files:
        shutil.copyfile(path, sources / path.name)
    swift_string = lambda value: json.dumps(str(value))
    (harness / "Package.swift").write_text("""// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "StudyLinkChecks", platforms: [.macOS(.v26), .iOS("27.0")],
    dependencies: [
        .package(name: "TorahLibraryKit", path: %s),
        .package(name: "OtzariaActionCore", path: %s)
    ], targets: [.executableTarget(name: "StudyLinkChecks", dependencies: [
        .product(name: "TorahLibraryKit", package: "TorahLibraryKit"),
        .product(name: "OtzariaActionCore", package: "OtzariaActionCore")
    ])], swiftLanguageModes: [.v6])
""" % (swift_string(torah), swift_string(actions)))
    command = [str(args.swift), "run", "--package-path", str(harness), "--scratch-path", str(evidence / "build"), "--jobs", "4", "StudyLinkChecks"]
    started = time.time()
    with (evidence / "build-and-checks.log").open("w") as log:
        completed = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, env=env, timeout=900)
    unchanged = inventory(torah) == original_inputs["TorahLibraryKit"] and inventory(actions) == original_inputs["OtzariaActionCore"]
    unchanged = unchanged and all(digest(root / path) == info["sha256"] for path, info in original_inputs["consumer"].items())
    log_text = (evidence / "build-and-checks.log").read_text()
    passed = [line[5:] for line in log_text.splitlines() if line.startswith("PASS ")]
    failed = [line[5:] for line in log_text.splitlines() if line.startswith("FAIL ")]
    expected_count = 9 if args.mapping_only else 14
    accepted = completed.returncode == 0 and unchanged and len(passed) == expected_count and not failed
    receipt = {"source": head, "original_torah_commit": manifest["commit"], "original_torah_tree": manifest["tree"], "toolchain": version, "command": command, "exit_code": completed.returncode, "elapsed_seconds": time.time() - started, "inputs_unchanged": unchanged, "passed_cases": passed, "failed_cases": failed, "accepted": accepted, "scope": "New affected source identity mapping checks on original packages only" if args.mapping_only else "New downstream study request and source-resolution adapter checks on original packages only", "mapping_only": args.mapping_only, "native_app_qualified": False, "original_sdk_tests_rerun": False, "input_manifest_sha256": digest(evidence / "input-manifest.json"), "log_sha256": digest(evidence / "build-and-checks.log")}
    (evidence / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({"receipt": str(evidence / "receipt.json"), "receipt_sha256": digest(evidence / "receipt.json"), **receipt}))
    return 0 if accepted else 1


if __name__ == "__main__":
    sys.exit(main())
