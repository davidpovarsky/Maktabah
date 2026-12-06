#!/usr/bin/env python3
"""Exact original Zayit controller with deterministic asynchronous boundaries."""
from pathlib import Path
import argparse, hashlib, json, os, subprocess, sys, time

CASES = (
    "status_success", "discovery_success", "offline_ready_fallback",
    "unavailable_error", "generic_error", "newer_status_wins",
    "newer_discovery_wins", "superseded_error_skips_fallback",
    "selected_database_changes", "profile_changes",
    "shared_selection_revision_changes", "same_url_new_selection", "selection_round_trip",
    "cancelled_status", "fresh_request_after_cancel", "cancelled_discovery_error",
    "completed_removal_retires_refresh", "missing_database_retires_refresh",
    "terminal_cancel_result_returns_missing",
    "terminal_cancel_returns_repair",
    "terminal_cancel_keeps_ready",
    "terminal_cancel_superseded_keeps_discovery",
    "terminal_cancel_keeps_install_progress",
    "terminal_cancel_retires_old_source",
    "terminal_cancel_retires_old_profile",
    "terminal_cancel_after_removal",
    "terminal_cancel_during_revalidation",
)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def digest(path):
    return sha(path.read_bytes())

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--expected-product-sha", required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    product = repo / "Source/ZayitSearch/ZayitSearchDistribution.swift"
    fixture = repo / "Tests/HQ/search/ZayitRefreshFixtures.swift"
    controls = repo / "Tests/HQ/search/ZayitRefreshControls.swift"
    paths = [product, fixture, controls, Path(__file__).resolve()]
    inputs = [{"path": str(p), "bytes": p.stat().st_size, "sha256": digest(p)} for p in paths]
    assert inputs[0]["sha256"] == args.expected_product_sha
    saved = out / "SOURCE-CAPTURE"
    saved.mkdir()
    for p in paths:
        (saved / p.name).write_bytes(p.read_bytes())
    original = product.read_bytes()
    prefix_end = original.index(b"extension ZayitSearchDistributionError: OtzariaStorageCapacityError")
    controller_start = original.index(b"@MainActor\nfinal class ZayitSearchDataController")
    assert original.count(b"final class ZayitSearchDataController") == 1
    prefix, controller = original[:prefix_end], original[controller_start:]
    extracted = b"import Combine\n" + prefix + controller
    combined = out / "OriginalZayitController.swift"
    combined.write_bytes(extracted)
    extraction = {
        "productSHA256": sha(original), "generatedSHA256": sha(extracted),
        "prefix": {"startByte": 0, "endByte": prefix_end, "sha256": sha(prefix)},
        "completeController": {"startByte": controller_start, "endByte": len(original),
                               "sha256": sha(controller)},
        "onlyAddedCompilerInput": "import Combine\\n",
        "notCompiled": "Artifact validation, storage, network/install service. Explicit boundary fixtures replace those dependencies."
    }
    (out / "SOURCE-INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
    (out / "EXTRACTION.json").write_text(json.dumps(extraction, indent=2) + "\n")
    compiler = subprocess.check_output(["/usr/bin/xcrun", "--find", "swiftc"], text=True).strip()
    version = subprocess.check_output([compiler, "--version"], text=True)
    (out / "SWIFT-VERSION.txt").write_text(version)
    binary = out / "ZayitRefreshControls"
    modules = out / "module-cache"
    modules.mkdir()
    command = [compiler, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-parse-as-library", "-module-cache-path", str(modules),
               str(fixture), str(combined), str(controls), "-o", str(binary)]
    started = time.monotonic()
    compiled = subprocess.run(command, capture_output=True, timeout=150)
    (out / "compile.stdout").write_bytes(compiled.stdout)
    (out / "compile.stderr").write_bytes(compiled.stderr)
    commands = [{"argv": command, "exit": compiled.returncode}]
    rows = []
    if compiled.returncode == 0:
        sandbox = '(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/validation")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-sdk-82e3b3e5")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-release-82e3b3e5"))'
        for name in CASES:
            argv = ["/usr/bin/sandbox-exec", "-p", sandbox, str(binary), name]
            result = subprocess.run(argv, capture_output=True, timeout=15)
            (out / (name + ".stdout")).write_bytes(result.stdout)
            (out / (name + ".stderr")).write_bytes(result.stderr)
            commands.append({"argv": argv, "exit": result.returncode})
            parsed = [json.loads(line) for line in result.stdout.decode().splitlines() if line.startswith("{")]
            if len(parsed) != 1 or parsed[0].get("case") != name:
                rows.append({"case": name, "status": "FAIL", "exit": result.returncode,
                             "error": "Missing or ambiguous controller result"})
            else:
                row = parsed[0]
                row["exit"] = result.returncode
                if (row["status"] == "PASS") != (result.returncode == 0):
                    row.update(status="FAIL", error="Result and process exit disagree")
                rows.append(row)
    assert all(digest(p) == entry["sha256"] for p, entry in zip(paths, inputs))
    passed = sum(row["status"] == "PASS" for row in rows)
    failed = len(rows) - passed
    report = {
        "status": "COMPILE_FAILED" if compiled.returncode else ("PASS" if failed == 0 else "FAIL"),
        "compileExit": compiled.returncode, "PASS": passed, "FAIL": failed,
        "NOT_RUN": len(CASES) - len(rows), "SKIP": 0, "cases": rows,
        "elapsedSeconds": time.monotonic() - started, "sourceInputs": inputs,
        "compiler": version, "extraction": extraction,
        "binarySHA256": digest(binary) if binary.exists() else None,
        "scope": "Exact complete original controller and package state/manifest/errors; native Combine, MainActor and Tasks. Explicit service, selected-source and profile boundaries. No actual network, SQLite, package filesystem, Rust, UI or application acceptance."
    }
    (out / "COMMANDS.json").write_text(json.dumps(commands, indent=2) + "\n")
    (out / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"status": report["status"], "PASS": passed, "FAIL": failed,
                      "NOT_RUN": report["NOT_RUN"], "report": str(out / "RESULT.json")}))
    return 0 if report["status"] == "PASS" else 1

if __name__ == "__main__":
    sys.exit(main())
