#!/usr/bin/env python3
"""Build only new source-anchor checks against exact original production sources.

Creates an isolated temporary SwiftPM harness in an explicitly owned evidence
directory. It neither edits the app/package graphs nor runs existing test suites.
The release coordinator owns the Mac reservation and evidence archival.
"""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone


DIRECT_SOURCES = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaSourceAnchorBridge.swift",
    "Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaSourceAnchorNavigation.swift",
    "Tests/HQ/unified-documents-source/SourceAnchorChecks.swift",
]
PACKAGES = [
    "Source/Otzaria/Actions",
    "Source/Otzaria/UIRouting",
    "Source/ChavrusaText/UIRoutingHost",
]


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def json_bytes(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, indent=2).encode("utf-8") + b"\n"


def select_cases(available, requested):
    if not available or len(set(available)) != len(available):
        raise ValueError("Missing or duplicate source-anchor case declarations")
    if requested is None:
        return list(available)
    if not requested or any(not name or name not in available for name in requested):
        raise ValueError("Unknown or empty source-anchor case selection")
    if len(set(requested)) != len(requested):
        raise ValueError("Duplicate source-anchor case selection")
    selected = set(requested)
    return [name for name in available if name in selected]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--evidence-directory", type=Path, required=True)
    parser.add_argument("--source-sha", help="Exact commit reported by the transfer owner if this is a source archive")
    parser.add_argument("--reuse-receipt", type=Path, help="Reuse a previously accepted identical dependency/toolchain fingerprint")
    parser.add_argument("--case", action="append", dest="cases",
                        help="Run only this exact named case (repeatable); unknown, empty or duplicate selections fail")
    options = parser.parse_args()
    root = options.source_root.resolve(strict=True)
    # Validate selection before compiler/toolchain dispatch. The Swift driver
    # independently validates the same names before executing any case.
    available_cases = re.findall(r'try check\("([^\"]+)"\)',
        (root / "Tests/HQ/unified-documents-source/SourceAnchorChecks.swift").read_text())
    try:
        selected_cases = select_cases(available_cases, options.cases)
    except ValueError as error:
        parser.error(str(error))
    evidence = options.evidence_directory.absolute()
    if not options.evidence_directory.is_absolute():
        parser.error("--evidence-directory must be an absolute, new, owner-assigned directory")
    swift = (subprocess.check_output(["xcrun", "--find", "swift"], text=True).strip()
             if platform.system() == "Darwin" else shutil.which("swift"))
    if not swift:
        parser.error("Swift is unavailable; request the release coordinator's isolated Apple runner")
    version = subprocess.check_output([swift, "--version"], text=True).strip()
    toolchain = {"swift": version, "swift_executable": swift,
                 "platform": platform.platform(), "machine": platform.machine()}
    compiler_options = []
    build_system_options = []
    if platform.system() == "Darwin":
        toolchain["xcode"] = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
        toolchain["macos_sdk"] = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-version"], text=True).strip()
        # The original dependencies declare iOS platforms only. Their implicit
        # macOS deployment target can therefore be lower than this harness's
        # macOS 15 target (original Synchronization.Mutex requires 15). Keep
        # their manifests unchanged and pass the supported
        # compiler target option to EVERY Swift compilation in this one harness.
        machine = platform.machine()
        if machine not in ("arm64", "x86_64"):
            parser.error("Unrecognized native Mac architecture for the macOS 15 focused harness")
        target = machine + "-apple-macosx15.0"
        compiler_options = ["-Xswiftc", "-target", "-Xswiftc", target]
        # Swift 6.4's default swiftbuild backend did not forward these documented
        # flags to iOS-only dependency targets in attempt 2. Select its installed,
        # supported native backend; inspect the actual emitted dependency target.
        # This is a harness command choice, not an original SDK manifest edit.
        build_system_options = ["--build-system", "native"]
        target_info = json.loads(subprocess.check_output([swift, "-print-target-info", "-target", target], text=True))
        toolchain["focused_harness_target"] = target_info["target"]["triple"]
    toolchain["swiftpm_compiler_options"] = compiler_options
    toolchain["swiftpm_build_system_options"] = build_system_options

    inputs = set(DIRECT_SOURCES)
    inputs.add("Tests/HQ/unified-documents-source/run_checks.py")
    for package in PACKAGES:
        inputs.add(package + "/Package.swift")
        source_directory = root / package / "Sources"
        if not source_directory.is_dir():
            parser.error("Missing original package sources: " + str(source_directory))
        for path in source_directory.rglob("*"):
            if path.is_file():
                inputs.add(path.relative_to(root).as_posix())
    hashes = {name: sha256((root / name).read_bytes()) for name in sorted(inputs)}
    fingerprint = sha256(json_bytes({"inputs": hashes, "toolchain": toolchain, "selected_cases": selected_cases}))
    if options.reuse_receipt:
        accepted = json.loads(options.reuse_receipt.read_text())
        if accepted.get("fingerprint") == fingerprint and accepted.get("state") == "passed":
            print(json.dumps({"state": "reused", "fingerprint": fingerprint,
                              "accepted_receipt": str(options.reuse_receipt.resolve())}, sort_keys=True))
            return 0
        parser.error("The supplied receipt is not a passing receipt for these exact inputs/toolchain")

    if evidence.exists():
        parser.error("Evidence directory already exists; preserve it and choose a new owned run path")
    commit = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"], text=True, capture_output=True)
    source_sha = commit.stdout.strip() if commit.returncode == 0 else options.source_sha
    if not source_sha or not re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", source_sha):
        parser.error("An exact Git SHA or --source-sha is required")
    if options.source_sha and source_sha != options.source_sha:
        parser.error("Checked-out SHA does not match --source-sha")
    if commit.returncode == 0:
        tracked = subprocess.run(["git", "-C", str(root), "ls-files", "--error-unmatch", "--", *sorted(inputs)],
                                 text=True, capture_output=True)
        if tracked.returncode != 0:
            parser.error("Every compiled source input must be committed before this Git-bound run")
        status = subprocess.check_output(["git", "-C", str(root), "status", "--porcelain", "--untracked-files=all", "--", *sorted(inputs)], text=True)
        if status.strip():
            parser.error("Freeze tracked source changes before claiming a commit-bound test receipt")

    evidence.mkdir(parents=True, exist_ok=False)
    harness = evidence / "harness"
    sources = harness / "Sources" / "SourceAnchorChecks"
    sources.mkdir(parents=True)
    for name in DIRECT_SOURCES:
        (sources / Path(name).name).symlink_to(root / name)
    # The harness is disposable build infrastructure outside the repo. Original
    # package manifests and real app files are consumed unchanged.
    literals = [json.dumps(str(root / package), ensure_ascii=False) for package in PACKAGES]
    manifest = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "OtzariaSourceAnchorChecks",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: %s),
        .package(path: %s),
        .package(path: %s)
    ],
    targets: [.executableTarget(name: "SourceAnchorChecks", dependencies: [
        .product(name: "OtzariaActionCore", package: "Actions"),
        .product(name: "OtzariaUIRouting", package: "UIRouting"),
        .product(name: "ChavrusaUIRoutingHost", package: "UIRoutingHost")
    ])],
    swiftLanguageModes: [.v6]
)
""" % tuple(literals)
    (harness / "Package.swift").write_text(manifest)
    (evidence / "input-manifest.json").write_bytes(json_bytes({
        "source_sha": source_sha, "fingerprint": fingerprint, "inputs": hashes,
        "toolchain": toolchain, "harness_manifest_sha256": sha256(manifest.encode()),
        "selected_cases": selected_cases, "available_case_count": len(available_cases),
        "owner": "PRO-03-source-anchors", "conversation_id": "conv-7ba26ad237ae4ea2a3d404a853f073cb",
        "scope": "source-anchor projection and native codec composition only",
    }))
    command = [swift, "run", "--verbose", "--package-path", str(harness), "--scratch-path", str(evidence / "build"),
               "--configuration", "debug", *build_system_options, *compiler_options, "SourceAnchorChecks",
               *[argument for name in selected_cases for argument in ("--case", name)]]
    started = datetime.now(timezone.utc).isoformat()
    with (evidence / "build-and-checks.log").open("wb") as log:
        outcome = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT)
    receipt = {
        "owner": "PRO-03-source-anchors", "source_sha": source_sha, "fingerprint": fingerprint,
        "state": "passed" if outcome.returncode == 0 else "failed", "exit_code": outcome.returncode,
        "started_at": started, "finished_at": datetime.now(timezone.utc).isoformat(),
        "log_sha256": sha256((evidence / "build-and-checks.log").read_bytes()),
        "toolchain": toolchain,
        "selected_cases": selected_cases, "available_case_count": len(available_cases),
        "scope": "new source-anchor checks only; no UI, shared SDK, database or release acceptance",
    }
    (evidence / "receipt.json").write_bytes(json_bytes(receipt))
    print(json.dumps(receipt, ensure_ascii=False, sort_keys=True))
    return outcome.returncode


if __name__ == "__main__":
    sys.exit(main())
