#!/usr/bin/env python3
"""Run a prepared source component on an admitted Apple host, never an app build."""
import argparse
import hashlib
import json
import os
import platform
import re
import signal
import subprocess
import time
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--inputs", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("Apple Foundation/Combine required; no substitute runtime is accepted")
    root = Path(args.inputs).resolve()
    out = Path(args.output).resolve()
    out.mkdir(parents=True, exist_ok=False)
    manifest = json.loads((root / "MANIFEST.json").read_text())
    for name, item in manifest["files"].items():
        if Path(name).name != name:
            raise ValueError("Manifest path must be a direct input")
        raw = (root / name).read_bytes()
        if hashlib.sha256(raw).hexdigest() != item["sha256"] or len(raw) != item["bytes"]:
            raise ValueError("Prepared input changed: " + name)
    phases = []

    def admit(phase):
        # This component's forecast is 512 MiB RAM and 128 MiB new disk.
        # Keep a conservative 2 GiB for the observed archive peer (not an
        # asserted owner allocation), plus 1.5 GiB RAM / 1 GiB disk OS margin.
        def observe(argv):
            return subprocess.run(argv, text=True, capture_output=True, check=True, timeout=10).stdout
        vm = observe(["/usr/bin/vm_stat"])
        page = int(re.search(r"page size of (\d+) bytes", vm).group(1))
        values = {k: int(n) for k, n in re.findall(r"([^\n:]+):\s*(\d+)\.", vm)}
        available = sum(values.get(k, 0) for k in ("Pages free", "Pages inactive", "Pages speculative")) * page
        disk = observe(["/bin/df", "-k", "/System/Volumes/Data"])
        free = int(disk.splitlines()[1].split()[3]) * 1024
        pressure = int(observe(["/usr/sbin/sysctl", "-n", "kern.memorystatus_vm_pressure_level"]).strip())
        processes = observe(["/bin/ps", "-axo", "pid,ppid,pgid,rss,etime,comm"])
        unjoined = [line for line in processes.splitlines()
                    if re.search(r"/(?:swift-frontend|swiftc|clang|xcodebuild)$", line)]
        admission = {"phase": phase, "at_unix": time.time(), "pressure": pressure,
                     "available_estimate_bytes": available, "disk_free_bytes": free,
                     "own_ram_forecast": 512 * 1024**2, "own_new_forecast": 128 * 1024**2,
                     "peer_planning_ram": 2 * 1024**3, "peer_planning_new": 2 * 1024**3,
                     "peer_forecast_verified": False, "peer_basis": "Observed archive peer; conservative reserve",
                     "os_ram_margin": 1536 * 1024**2, "os_disk_margin": 1024**3,
                     "unjoined_compilers": unjoined, "processes": processes, "vm_stat": vm, "df": disk}
        admission["admitted"] = pressure == 1 and available >= 4 * 1024**3 and free >= 3200 * 1024**2 and not unjoined
        (out / (phase + "-ADMISSION.json")).write_text(json.dumps(admission, indent=2) + "\n")
        if not admission["admitted"]:
            raise SystemExit("Current component forecast or foreign-work join does not fit; no phase launched")

    def run(name, command, timeout):
        started = time.monotonic()
        proc = subprocess.Popen(command, cwd=out, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, start_new_session=True)
        timed_out = False
        try:
            stdout, stderr = proc.communicate(timeout=timeout)
            code = proc.returncode
        except subprocess.TimeoutExpired:
            timed_out = True
            # Only this newly created process group is ours. Reap its launcher
            # after bounded termination; never touch a foreign compiler/job.
            try: os.killpg(proc.pid, signal.SIGTERM)
            except ProcessLookupError: pass
            try:
                stdout, stderr = proc.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                try: os.killpg(proc.pid, signal.SIGKILL)
                except ProcessLookupError: pass
                stdout, stderr = proc.communicate(timeout=5)
            code = 124
        (out / (name + ".stdout.log")).write_text(stdout)
        (out / (name + ".stderr.log")).write_text(stderr)
        phases.append({"name": name, "argv": command, "exit_code": code,
                       "owned_process_group": proc.pid, "launcher_reaped": proc.poll() is not None,
                       "timed_out": timed_out,
                       "duration_seconds": round(time.monotonic() - started, 3)})
        (out / "PHASES.json").write_text(json.dumps(phases, indent=2) + "\n")
        if code:
            raise SystemExit(code)
        return stdout

    swiftc = run("toolchain", ["/usr/bin/xcrun", "--find", "swiftc"], 10).strip()
    run("swift-version", [swiftc, "--version"], 10)
    admit("ios-source-parse")
    run("ios-source-parse", ["/usr/bin/xcrun", "--sdk", "iphoneos", "swiftc", "-frontend", "-parse",
                              "-target", "arm64-apple-ios18.0", str(root / "candidate-original.swift")], 30)
    binary = out / "miniapps-lifetime-controls"
    files = [str(root / name) for name in ("UIKitPorts.swift", "Lifetime.swift", "Baseline.swift", "Candidate.swift", "Fixture.swift")]
    admit("compile")
    run("compile", ["/usr/bin/time", "-l", swiftc, "-swift-version", "6", "-target",
                    platform.machine() + "-apple-macos15.0", "-module-cache-path", str(out / "module-cache"),
                    *files, "-o", str(binary)], 60)
    admit("component")
    stdout = run("component", ["/usr/bin/time", "-l", str(binary)], 15)
    result = json.loads(stdout)
    result["manifest_sha256"] = hashlib.sha256((root / "MANIFEST.json").read_bytes()).hexdigest()
    result["source_pins"] = manifest["source_pins"]
    result["execution_host"] = platform.node()
    result["architecture"] = platform.machine()
    result["phases"] = phases
    (out / "RESULT.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"candidate_passed": result["candidate_passed"], "candidate_failed": result["candidate_failed"],
                      "baseline_reproduction_passed": result["baseline_reproduction_passed"],
                      "output": str(out)}))


if __name__ == "__main__":
    main()
