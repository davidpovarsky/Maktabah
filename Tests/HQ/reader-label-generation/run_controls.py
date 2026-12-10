#!/usr/bin/env python3
"""Focused original SwiftUI label lifecycle controls; no UIKit/app acceptance."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import signal
import subprocess
import time

SOURCE = "Source/ChavrusaText/Navigation/ReaderNavigationDisplayPolicy.swift"
COORDINATOR = "Source/LibraryBackend/BackendCoordinator.swift"
PLATFORM = "#if canImport(SwiftUI) && os(iOS)"
APPLE_HOST = "#if canImport(SwiftUI) && os(macOS)"
TASK = "        .task(id: requestKey) {"
PROBE = """        .background(LabelPassiveProbe(fixtureID: viewModel.fixtureID,
            snapshot: LabelSnapshot(key: requestKey,
                title: usesSemanticLabel ? ReaderNavigationDisplayPolicy.title(
                    workTitle: viewModel.currentBook?.book ?? "",
                    navigationUnitTitle: resolved?.key == requestKey ? resolved?.title : nil,
                    explicitSelectionRef: explicitRef) : fallback,
                resolvedKey: resolved?.key)))
"""

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    raw = (args.repo / SOURCE).read_bytes()
    coordinator = (args.repo / COORDINATOR).read_bytes()
    # The host port must retain the actual Combine notification contract.
    contract = coordinator.decode()
    assert "@Published private(set) var generation: UInt64 = 0" in contract
    assert "BackendCoordinator: ObservableObject" in contract
    assert "@Published private(set) var transitionPhase: TransitionPhase = .idle" in contract
    exclusive = contract.split("func withExclusiveResourceUpdate<Result>(", 1)[1].split("func register(", 1)[0]
    assert exclusive.index("transitionPhase = .preparing(") < exclusive.index("generation &+= 1")
    deferred = exclusive.split("defer {", 1)[1]
    assert deferred.index("generation &+= 1") < deferred.index("transitionPhase = .idle")
    text = raw.decode()
    assert text.count(PLATFORM) == 1 and text.count(TASK) == 1
    adapted = text.replace(PLATFORM, APPLE_HOST).replace(TASK, PROBE + TASK)
    assert adapted.replace(PROBE, "").replace(APPLE_HOST, PLATFORM).encode() == raw
    generated = args.out / "ReaderNavigationDisplayPolicy.swift"
    generated.write_text(adapted)
    here = Path(__file__).resolve().parent
    files = []
    for name in ("LabelPorts.swift", "LabelControls.swift"):
        content = (here / name).read_bytes()
        target = args.out / name
        target.write_bytes(content)
        files.append(target)
    inputs = {
        "source": SOURCE, "sourceSHA256": sha(raw),
        "coordinatorContractReference": {"source": COORDINATOR, "sha256": sha(coordinator),
            "compiled": False, "port": "Original Combine ObservableObject/@Published UInt64 and phase interface, original exclusive-update notification order. No actual backend transaction or database acceptance."},
        "generatedSHA256": sha(generated.read_bytes()), "probeRemovalRecoversOriginal": True,
        "ports": "Explicit model/DB/epoch/UIDevice boundaries; original view/policy/task/cancellation/state unchanged.",
        "inputs": {p.name: {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
                   for p in [generated, *files]},
        "driverSHA256": sha(Path(__file__).read_bytes()),
        "host": platform.node(),
        "platformConditionalAdaptation": {"from": PLATFORM, "to": APPLE_HOST},
    }
    write_json(args.out / "INPUTS.json", inputs)
    compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    version = subprocess.check_output([compiler, "--version"], text=True).strip()
    commands = []
    result = {"schema": "otz.reader-label-generation/1", "status": "RUNNING",
              "sourceSHA256": sha(raw), "swiftVersion": version, "commands": commands}
    def run(name, argv, seconds):
        start = time.time()
        with (args.out / (name + ".stdout")).open("wb") as out, (args.out / (name + ".stderr")).open("wb") as err:
            p = subprocess.Popen(argv, stdout=out, stderr=err, start_new_session=True)
            try:
                code = p.wait(timeout=seconds)
            except subprocess.TimeoutExpired:
                # Only this exact spawned process group belongs to this phase.
                try:
                    os.killpg(p.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                try:
                    p.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    try:
                        os.killpg(p.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    p.wait(timeout=5)
                code = 124
        process_rows = subprocess.check_output(
            ["ps", "-axo", "pid=,pgid=,comm="], text=True
        ).splitlines()
        remaining = [row.strip() for row in process_rows
                     if len(row.split(None, 2)) >= 2 and row.split(None, 2)[1] == str(p.pid)]
        commands.append({"name": name, "argv": argv, "returncode": code, "started": start,
                         "processGroup": p.pid, "remainingOwnProcessGroup": remaining,
                         "durationSeconds": time.time() - start})
        write_json(args.out / "COMMANDS.json", commands)
        return code
    binary = args.out / "LabelControls"
    argv = [compiler, "-parse-as-library", "-swift-version", "6",
            "-Xfrontend", "-strict-concurrency=complete", "-sdk", sdk,
            "-target", "arm64-apple-macosx15.0", "-j", "1", "-num-threads", "1",
            "-module-cache-path", str(args.out / "module-cache"), str(generated),
            *map(str, files), "-o", str(binary)]
    code = run("compile", argv, 180)
    if code:
        result.update(status="SETUP_COMPILE_FAILED", exit=code)
    else:
        code = run("runtime", [str(binary)], 30)
        result.update(exit=code, binarySHA256=sha(binary.read_bytes()))
        try:
            report = json.loads((args.out / "runtime.stdout").read_text())
            result.update(report=report, status="PASS" if code == 0 else
                          ("PRODUCT_CONTROLS_FAILED" if code == 1 and not report["setupErrors"]
                           else "SETUP_RUNTIME_FAILED"))
        except (ValueError, KeyError):
            result.update(status="SETUP_RUNTIME_FAILED")
    write_json(args.out / "RESULT.json", result)
    print(json.dumps({"status": result["status"], "exit": code,
                      "sourceSHA256": result["sourceSHA256"],
                      "pass": result.get("report", {}).get("pass"),
                      "fail": result.get("report", {}).get("fail")}))
    return code

if __name__ == "__main__":
    raise SystemExit(main())
