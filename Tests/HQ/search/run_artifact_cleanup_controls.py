#!/usr/bin/env python3
"""Original installer publication with real APFS/FileManager fault fixtures."""
from pathlib import Path
import argparse, hashlib, json, os, stat, subprocess, sys, time

CASES = (
    "successful_replace",
    "successful_initial",
    "activation_open_failure_retains_old",
    "activation_count_failure_retains_old",
    "initial_activation_failure_removes_invalid_final",
    "missing_staging_retains_old",
    "cancel_before_commit_retains_old",
    "cleanup_failure_retains_new",
    "cleanup_failure_recovery_retains_new",
    "previous_cleanup_blocked_next_update_retains_new",
    "previous_cleanup_unblocked_next_update_succeeds",
)

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--expected-product-sha", required=True)
    args = parser.parse_args()
    repo = args.repo.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    product = repo / "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactInstaller.swift"
    fixture = repo / "Tests/HQ/search/ArtifactCleanupFixtures.swift"
    controls = repo / "Tests/HQ/search/ArtifactCleanupControls.swift"
    paths = [product, fixture, controls, Path(__file__).resolve()]
    inputs = [{"path": str(p), "bytes": p.stat().st_size, "sha256": digest(p)} for p in paths]
    assert inputs[0]["sha256"] == args.expected_product_sha
    (out / "SOURCE-INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
    saved = out / "SOURCE-CAPTURE"
    saved.mkdir()
    for source in paths:
        (saved / source.name).write_bytes(source.read_bytes())
    # Whole product bytes remain unchanged. The control trailer shares the
    # compiler file solely to call the original private promotion boundary.
    combined = out / "OriginalInstallerWithControls.swift"
    original = product.read_bytes()
    combined.write_bytes(original + b"\n" + controls.read_bytes())
    assert combined.read_bytes()[:len(original)] == original
    compiler = subprocess.check_output(["/usr/bin/xcrun", "--find", "swiftc"], text=True).strip()
    version = subprocess.check_output([compiler, "--version"], text=True)
    (out / "SWIFT-VERSION.txt").write_text(version)
    binary = out / "ArtifactCleanupControls"
    modules = out / "module-cache"
    modules.mkdir()
    command = [compiler, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-parse-as-library", "-module-cache-path", str(modules),
               str(fixture), str(combined), "-o", str(binary)]
    started = time.monotonic()
    compiled = subprocess.run(command, capture_output=True, timeout=120)
    (out / "compile.stdout").write_bytes(compiled.stdout)
    (out / "compile.stderr").write_bytes(compiled.stderr)
    commands = [{"argv": command, "exit": compiled.returncode}]
    rows, restored = [], []
    if compiled.returncode == 0:
        cases = out / "cases"
        cases.mkdir()
        profile = '(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/validation")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-sdk-82e3b3e5")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-release-82e3b3e5"))'
        for name in CASES:
            owned = cases / name
            argv = ["/usr/bin/sandbox-exec", "-p", profile, str(binary), name, str(owned)]
            result = None
            try:
                result = subprocess.run(argv, capture_output=True, timeout=20)
            finally:
                # A killed assertion process cannot leave an immutable fixture.
                # Only these fresh known marker paths are eligible; no scanning.
                for folder in ("managed-library", "managed-library.previous"):
                    marker = owned / folder / "immutable.marker"
                    if marker.exists():
                        assert marker.is_file() and not marker.is_symlink()
                        flags = marker.stat().st_flags
                        if flags & stat.UF_IMMUTABLE:
                            os.chflags(marker, flags & ~stat.UF_IMMUTABLE)
                        after = marker.stat().st_flags
                        restored.append({"path": str(marker), "beforeFlags": flags, "afterFlags": after})
                        assert after & stat.UF_IMMUTABLE == 0
            (out / (name + ".stdout")).write_bytes(result.stdout)
            (out / (name + ".stderr")).write_bytes(result.stderr)
            commands.append({"argv": argv, "exit": result.returncode})
            parsed = [json.loads(line) for line in result.stdout.decode().splitlines() if line.startswith("{")]
            if len(parsed) != 1 or parsed[0].get("case") != name:
                rows.append({"case": name, "status": "FAIL", "exit": result.returncode,
                             "error": "Missing or ambiguous original control result"})
            else:
                row = parsed[0]
                row["exit"] = result.returncode
                if (row["status"] == "PASS") != (result.returncode == 0):
                    row.update(status="FAIL", error="Exit and control result disagree")
                rows.append(row)
    assert all(digest(p) == entry["sha256"] for p, entry in zip(paths, inputs))
    inventory = []
    if (out / "cases").exists():
        for p in sorted((out / "cases").rglob("*")):
            if p.is_file():
                assert not p.is_symlink()
                inventory.append({"path": p.relative_to(out).as_posix(), "bytes": p.stat().st_size,
                                  "sha256": digest(p), "flags": p.stat().st_flags})
    passed = sum(row["status"] == "PASS" for row in rows)
    failed = len(rows) - passed
    report = {
        "status": "COMPILE_FAILED" if compiled.returncode else ("PASS" if failed == 0 else "FAIL"),
        "compileExit": compiled.returncode, "PASS": passed, "FAIL": failed,
        "NOT_RUN": len(CASES) - len(rows), "SKIP": 0, "cases": rows,
        "elapsedSeconds": time.monotonic() - started, "sourceInputs": inputs,
        "compiler": version, "combinedInputSHA256": digest(combined),
        "wholeOriginalPrefixBytes": len(original), "binarySHA256": digest(binary) if binary.exists() else None,
        "scope": "Complete original installer; real Apple FileManager/APFS publication, rollback and cleanup faults. Explicit engine/extraction/locking boundaries. No Rust, compressed-part, corpus, cross-process lock, UI or application acceptance."
    }
    for filename, data in (("COMMANDS.json", commands), ("RESULT.json", report),
                           ("FIXTURE-FILES.json", inventory), ("FLAG-RESTORATION.json", restored)):
        (out / filename).write_text(json.dumps(data, indent=2) + "\n")
    print(json.dumps(report))
    return 0 if report["status"] == "PASS" else 1

if __name__ == "__main__":
    sys.exit(main())
