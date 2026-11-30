#!/usr/bin/env python3
"""Source-bound original RPC/cancellation controls; never hosted app acceptance."""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

PRODUCTION = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/Sefaria/Domain/SefariaNavigationParser.swift",
    "Source/Sefaria/Network/SefariaDTOs.swift",
    "Source/Sefaria/Offline/SefariaExportModels.swift",
    "Source/ChavrusaText/Localization/ChavrusaTextLocalizationResolver.swift",
    "Source/ChavrusaText/Localization/TalmudHebrewAddressFormatter.swift",
    "Source/SefariaEmbedded/Bridge/SefariaRPCModels.swift",
    "Source/SefariaEmbedded/Bridge/SefariaJSRPCBridge.swift",
    "Source/SefariaEmbedded/Bridge/SefariaOriginalTextReadControl.swift",
]
TEST_ROOT = "Tests/HQ/system-integration/cancellation"
INPUTS = PRODUCTION + [
    TEST_ROOT + "/OriginalTextReadControlTests.swift",
    TEST_ROOT + "/original-text-controls.mjs",
    TEST_ROOT + "/run-controls.py",
    "Vendor/SefariaMobile/Integration/JS/ChavrusaOriginalTextReadControls.js",
    "Vendor/SefariaMobile/Integration/JS/chavrusaRPCFacade.js",
    "Vendor/SefariaMobile/Integration/JS/ChavrusaRoot.js",
    "Vendor/SefariaMobile/Integration/iOS/ChavrusaSefariaBridgeModule.swift",
    "Vendor/SefariaMobile/Integration/iOS/ChavrusaSefariaBridgeModule.m",
]


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--upstream", type=Path, required=True)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root, upstream, output = args.root.resolve(), args.upstream.resolve(), args.output.resolve()
    head = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    if head != args.source_sha or len(head) != 40:
        raise RuntimeError("Exact frozen source differs")
    if output.exists():
        raise RuntimeError("Distinct evidence directory required")
    files = {}
    for relative in INPUTS:
        raw = (root / relative).read_bytes()
        committed = subprocess.check_output(["git", "-C", str(root), "show", head + ":" + relative])
        if raw != committed:
            raise RuntimeError("Source differs from committed Git bytes: " + relative)
        files[relative] = {"bytes": len(raw), "sha256": sha(raw)}
    api = upstream / "api.js"
    api_sha = sha(api.read_bytes())
    if api_sha != "b834cd3cbac609bcce11cad8d3a98185d36c1a03ff771f39cf5bba2a13356331":
        raise RuntimeError("Pinned original API source differs")
    available = shutil.disk_usage(root).free
    if available < 750 * 1024 * 1024:
        raise RuntimeError("Insufficient headroom for a bounded Foundation-only control compile")
    output.mkdir(parents=True)
    record = {
        "sourceSHA": head, "startedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
        "files": files, "originalAPISHA256": api_sha, "freeBytesBefore": available,
        "nativeHostExecuted": False, "providerContentAcceptance": False,
        "boundary": "Actual original RPC actor and exact upstream text methods; explicit recorded transport, native predicate, cache-miss and local HTTP destination only.",
        "status": "RUNNING",
    }
    started = time.monotonic()
    env = os.environ.copy()
    for name in ["NODE_OPTIONS", "NODE_PATH"]:
        env.pop(name, None)

    def run(label, command, timeout):
        log = output / (label + ".log")
        start = time.monotonic()
        with log.open("wb") as stream:
            result = subprocess.run(command, cwd=root, env=env, stdout=stream,
                                    stderr=subprocess.STDOUT, timeout=timeout)
        record[label] = {
            "command": command, "exitCode": result.returncode,
            "durationSeconds": round(time.monotonic() - start, 3),
            "logSHA256": sha(log.read_bytes()),
        }
        print(label, json.dumps(record[label]), flush=True)
        if result.returncode:
            print("\n".join(log.read_text(errors="replace").splitlines()[-45:]), flush=True)
            raise RuntimeError(label + " failed")
        return log

    try:
        node = shutil.which("node")
        compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
        if not node:
            raise RuntimeError("Original Node toolchain unavailable")
        record["swiftVersion"] = subprocess.check_output([compiler, "--version"], text=True)
        run("javascript", [
            node, str(root / TEST_ROOT / "original-text-controls.mjs"),
            "--root", str(root), "--upstream", str(upstream),
            "--source-sha", head, "--output", str(output / "javascript-results.json"),
        ], 30)
        binary = output / "original-text-rpc-controls"
        run("swiftCompile", [
            compiler, "-j1", "-swift-version", "6", "-strict-concurrency=complete",
            "-parse-as-library", "-module-cache-path", str(output / "ModuleCache.noindex"),
        ] + [str(root / name) for name in PRODUCTION] + [
            str(root / TEST_ROOT / "OriginalTextReadControlTests.swift"), "-o", str(binary),
        ], 120)
        runtime = run("swiftRuntime", [str(binary)], 30)
        native = json.loads(runtime.read_text())
        (output / "swift-results.json").write_text(json.dumps(native, indent=2) + "\n")
        javascript = json.loads((output / "javascript-results.json").read_text())
        if not all(row["passed"] for row in native["tests"] + javascript["tests"]):
            raise RuntimeError("A control case failed")
        record.update(status="PASS_CONTROL_TESTS_NOT_HOSTED_ACCEPTANCE",
                      swiftTests=len(native["tests"]), javascriptTests=len(javascript["tests"]),
                      executableSHA256=sha(binary.read_bytes()))
    except Exception as error:
        record.update(status="FAIL", error=str(error))
        raise
    finally:
        record["sourceInputsUnchanged"] = all(
            sha((root / name).read_bytes()) == item["sha256"] for name, item in files.items())
        record["originalAPIUnchanged"] = sha(api.read_bytes()) == api_sha
        record["finishedAt"] = dt.datetime.now(dt.timezone.utc).isoformat()
        record["durationSeconds"] = round(time.monotonic() - started, 3)
        record["freeBytesAfter"] = shutil.disk_usage(root).free
        (output / "RESULT.json").write_text(json.dumps(record, indent=2) + "\n")
        print(json.dumps(record, indent=2), flush=True)
        if not record["sourceInputsUnchanged"] or not record["originalAPIUnchanged"]:
            raise RuntimeError("Source inputs changed during control execution")


if __name__ == "__main__":
    main()
