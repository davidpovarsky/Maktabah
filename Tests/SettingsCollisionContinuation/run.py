#!/usr/bin/env python3
"""Whole original SettingsViewModel callback controls with explicit memory-only ports."""
import argparse
import hashlib
import json
import os
import pathlib
import platform
import subprocess
import sys
import time

PRODUCT = "Source/Features/Setting/SettingsViewModel.swift"
WHOLE = [PRODUCT, "Source/Core/Configuration/StorageError.swift",
         "Source/Core/Configuration/AppLogger.swift"]
CONTRACT = ["Source/Core/Configuration/AppConfig.swift",
            "Source/Core/Configuration/SettingsActions.swift",
            "Source/Features/Setting/SettingsView.swift"]
TEST = "Tests/SettingsCollisionContinuation"
INPUTS = WHOLE + CONTRACT + [TEST + "/Cases.swift", TEST + "/ComponentBoundaries.swift", TEST + "/run.py"]
MODES = [
    "direct_success", "direct_failure", "direct_cancel", "nil_collision",
    "keep_success", "overwrite_success", "keep_failure", "overwrite_failure",
    "retry_cancel", "alert_cancel", "no_completion_keep", "no_completion_cancel",
    "repeated_resolution_pending", "completion_reentry", "cancel_reentry",
    "disable_direct", "disable_keep", "disable_overwrite",
    "disable_retry_failure", "disable_cancel", "disable_cloud_failure",
    "enable_success", "enable_failure",
]

def sha(data):
    return hashlib.sha256(data).hexdigest()

def member(text, marker):
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
    raise ValueError("unterminated original declaration")

def capture(command, out, label, timeout):
    started = time.monotonic()
    try:
        proc = subprocess.run(command, capture_output=True, timeout=timeout)
        result = {"command": [str(x) for x in command], "exit": proc.returncode,
                  "elapsed_seconds": round(time.monotonic() - started, 6)}
        stdout, stderr = proc.stdout, proc.stderr
    except subprocess.TimeoutExpired as error:
        stdout, stderr = error.stdout or b"", error.stderr or b""
        result = {"command": [str(x) for x in command], "exit": None,
                  "elapsed_seconds": round(time.monotonic() - started, 6), "error": "timeout"}
    except OSError as error:
        stdout, stderr = b"", str(error).encode()
        result = {"command": [str(x) for x in command], "exit": None,
                  "elapsed_seconds": round(time.monotonic() - started, 6),
                  "error": type(error).__name__}
    (out / (label + ".stdout")).write_bytes(stdout)
    (out / (label + ".stderr")).write_bytes(stderr)
    result.update(stdout_sha256=sha(stdout), stderr_sha256=sha(stderr),
                  stdout_bytes=len(stdout), stderr_bytes=len(stderr))
    return result, stdout

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    root, out = args.root.resolve(), args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = {}
    for rel in INPUTS:
        data = (root / rel).read_bytes()
        destination = out / "inputs" / rel
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        inputs[rel] = {"sha256": sha(data), "bytes": len(data)}
    original = (out / "inputs" / CONTRACT[0]).read_text()
    resolution = member(original, "    enum MigrationResolution {")
    template = (out / "inputs" / TEST / "ComponentBoundaries.swift").read_text()
    token = "    // ORIGINAL_MIGRATION_RESOLUTION"
    assert template.count(token) == 1
    generated = template.replace(token, resolution)
    boundary = out / "ComponentBoundaries.swift"
    boundary.write_text(generated)
    swift_path = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    # Keep the Swift driver invocation name; resolve only to hash the actual executable.
    swift_binary = pathlib.Path(swift_path).resolve()
    version = subprocess.check_output([swift_path, "--version"], stderr=subprocess.STDOUT, text=True)
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    xcode = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
    manifest = {
        "scope": "Three whole original sources, one verbatim original enum, memory-only external ports; no app/UI/migration/database/CloudKit execution.",
        "inputs": inputs,
        "original_enum": {"path": CONTRACT[0], "marker": "    enum MigrationResolution {",
                          "sha256": sha(resolution.encode()), "bytes": len(resolution.encode())},
        "generated_boundary": {"sha256": sha(generated.encode()), "bytes": len(generated.encode())},
        "toolchain": {"swift_invocation": swift_path, "swift_binary": str(swift_binary),
                      "swift_binary_sha256": sha(swift_binary.read_bytes()),
                      "swift_version": version, "sdk": sdk, "xcode": xcode,
                      "platform": platform.platform(), "hostname": platform.node()},
        "modes": MODES,
    }
    (out / "MANIFEST.json").write_text(json.dumps(manifest, indent=2) + "\n")
    executable = out / "SettingsCollisionContinuationControls"
    cache = root / "module-cache"
    command = ["/usr/bin/nice", "-n", "10", swift_path, "-swift-version", "6", "-j", "1",
               "-parse-as-library", "-module-cache-path", str(cache),
               *[str(out / "inputs" / rel) for rel in WHOLE],
               str(boundary), str(out / "inputs" / TEST / "Cases.swift"),
               "-o", str(executable)]
    compilation, _ = capture(command, out, "compile", 120)
    result = {"compile": compilation, "runs": [], "passed": 0, "failed": 0,
              "setup_errors": [], "case_count": 0}
    names = set()
    combined = []
    if compilation["exit"] == 0:
        for mode in MODES:
            run, stdout = capture([str(executable), mode], out, mode, 30)
            run["mode"] = mode
            try:
                lines = [x for x in stdout.decode().splitlines() if x.startswith("CASES_JSON:")]
                if len(lines) != 1:
                    raise ValueError("expected exactly one CASES_JSON line")
                report = json.loads(lines[0][len("CASES_JSON:"):])
                checks = report["checks"]
                if report["mode"] != mode or not checks:
                    raise ValueError("wrong mode or no checks")
                if any(not isinstance(row.get("passed"), bool) or
                       not isinstance(row.get("name"), str) or not row["name"].startswith(mode + ".")
                       for row in checks):
                    raise ValueError("invalid check")
                counts = (sum(row["passed"] for row in checks), sum(not row["passed"] for row in checks))
                if counts != (report["passed"], report["failed"]):
                    raise ValueError("counts mismatch")
                if run["exit"] != (0 if report["failed"] == 0 else 1):
                    raise ValueError("runtime exit differs from case verdict")
                for row in checks:
                    if row["name"] in names:
                        raise ValueError("duplicate case " + row["name"])
                    names.add(row["name"])
                result["passed"] += report["passed"]
                result["failed"] += report["failed"]
                combined.extend(checks)
                run["cases"] = len(checks)
                run["passed"] = report["passed"]
                run["failed"] = report["failed"]
            except (ValueError, TypeError, KeyError, UnicodeDecodeError) as error:
                result["setup_errors"].append({"mode": mode, "reason": str(error)})
            result["runs"].append(run)
    else:
        result["setup_errors"].append({"phase": "compile", "exit": compilation["exit"]})
    result["case_count"] = len(combined)
    result["inputs_unchanged"] = all(
        sha((root / path).read_bytes()) == value["sha256"] for path, value in inputs.items())
    if not result["inputs_unchanged"]:
        result["setup_errors"].append({"phase": "inputs", "reason": "input changed during run"})
    result["exit"] = 0 if (compilation["exit"] == 0 and len(result["runs"]) == len(MODES)
                           and len(combined) > 0 and result["failed"] == 0
                           and not result["setup_errors"]) else 1
    (out / "CASES.json").write_text(json.dumps(combined, indent=2) + "\n")
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"output": str(out), "compile_exit": compilation["exit"],
                      "passed": result["passed"], "failed": result["failed"],
                      "case_count": result["case_count"], "setup_errors": result["setup_errors"],
                      "exit": result["exit"]}))
    return result["exit"]

if __name__ == "__main__":
    sys.exit(main())
