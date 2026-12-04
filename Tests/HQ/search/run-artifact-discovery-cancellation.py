#!/usr/bin/env python3
"""Compile the whole original discovery implementation with the Apple SDK.

Usage: python3 Tests/HQ/search/run-artifact-discovery-cancellation.py \
    --source-root /path/to/exact/checkout --output /new/owned/evidence/directory
Only the existing manifestLoader and ancillary logger are controlled in the test.
No network requests, source extraction, corpus reads, app or simulator jobs occur.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import subprocess
import time

SOURCES = [
    "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactReleaseClient.swift",
    "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactPolicy.swift",
    "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactManifest.swift",
    "Source/Otzaria/Search/OtzariaSearchModels.swift",
    "Source/Otzaria/Search/OtzariaSearchMode.swift",
    "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloadModels.swift",
    "Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
    "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
    "Tests/HQ/search/ArtifactDiscoveryCancellationTests.swift",
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("The unchanged original URLSession client requires the Apple SDK.")
    args.output.mkdir(parents=True, exist_ok=False)
    inputs = {}
    for relative in SOURCES:
        data = (args.source_root / relative).read_bytes()
        inputs[relative] = {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    version = subprocess.run(["xcrun", "swiftc", "--version"], check=True,
                             capture_output=True, text=True, timeout=10)
    binary = args.output / "ArtifactDiscoveryCancellationChecks"
    command = ["xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete",
               "-warnings-as-errors", "-module-cache-path", str(args.output / "cache"),
               *[str(args.source_root / source) for source in SOURCES], "-o", str(binary)]
    start = time.monotonic()
    build = subprocess.run(command, capture_output=True, text=True, timeout=35)
    result = {"at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "compiler": version.stdout, "inputs": inputs, "command": command,
              "compileExit": build.returncode, "compileSeconds": time.monotonic() - start,
              "compilerStdout": build.stdout, "compilerStderr": build.stderr}
    code = build.returncode
    if code == 0:
        start = time.monotonic()
        run = subprocess.run([str(binary), "-OtzariaDataProfile", "production"],
                             capture_output=True, text=True, timeout=10)
        result.update(runExit=run.returncode, runSeconds=time.monotonic() - start,
                      runStderr=run.stderr, result=json.loads(run.stdout),
                      binarySHA256=hashlib.sha256(binary.read_bytes()).hexdigest())
        code = run.returncode
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({key: value for key, value in result.items()
                      if key not in ("inputs", "command", "result")} | {
        "summary": {key: value for key, value in result.get("result", {}).items() if key != "checks"},
        "failures": [check for check in result.get("result", {}).get("checks", []) if not check["passed"]]
    }, ensure_ascii=False))
    return code


if __name__ == "__main__":
    raise SystemExit(main())
