#!/usr/bin/env python3
"""Finite Swift/SQLite component check. Requires an existing admitted compiler.

The production extension body and both original database functions are included
verbatim. The iOS compilation wrapper alone is removed so deterministic host
boundaries can execute the original routing on a portable compiler. This is not
UIKit, production-corpus, native UI, full-app build, or release acceptance.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import time

ROOT = Path(__file__).resolve().parent
PINS = {
    "baseline.swift": "b7c90a0c3820f16cb406c9a758deaccba365377a6ce0ff4429ca27c218c04b1a",
    "iOSNavigationManager+OtzariaLinkedSource.swift": "bc9cc817c36d265c604763d54a7a1411dbe96e370afb84816cdc1c062ac74256",
    "OriginalBookResolver.swift": "4f1f8df07cc81217286bbdf49f4333b8fbd7551b7366ed4da18d5611fe2b41e9",
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def execute(command, timeout, log, evidence):
    started = time.monotonic()
    with log.open("w") as stream:
        process = subprocess.Popen(command, stdout=stream, stderr=subprocess.STDOUT,
                                   start_new_session=True)
        timed_out = False
        try:
            status = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGTERM)
            try:
                status = process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                status = process.wait(timeout=2)
    evidence.append({"command": command, "pid": process.pid, "exit": status,
                     "timeout": timed_out, "seconds": round(time.monotonic() - started, 3),
                     "log": str(log), "sha256": digest(log)})
    return status, timed_out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--swiftc", required=True, type=Path)
    parser.add_argument("--sqlite-header", required=True, type=Path)
    parser.add_argument("--sdk", type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if not args.swiftc.is_absolute() or not os.access(args.swiftc, os.X_OK):
        parser.error("Use the absolute path of an existing, approved Swift compiler")
    if not args.sqlite_header.is_file():
        parser.error("Use an existing sqlite3.h; this driver installs nothing")
    for name, expected in PINS.items():
        if digest(ROOT / name) != expected:
            raise RuntimeError("Pinned source differs: " + name)
    args.out.mkdir(parents=True, exist_ok=False)
    sdk_module = args.sdk / "usr/include/SQLite3.modulemap" if args.sdk else None
    module = None
    if not sdk_module or not sdk_module.is_file():
        module = args.out / "SQLite3"
        module.mkdir()
        (module / "module.modulemap").write_text(
            'module SQLite3 [system] { header ' + json.dumps(str(args.sqlite_header.resolve()))
            + ' link "sqlite3" export * }\n')
    fixture = (ROOT / "Fixture.swift").read_text()
    resolver = (ROOT / "OriginalBookResolver.swift").read_text()
    if fixture.count("    // ORIGINAL_BOOK_RESOLVER") != 1:
        raise RuntimeError("Resolver injection boundary changed")
    if fixture.count("// ORIGINAL_LINKED_SOURCE_EXTENSION") != 1:
        raise RuntimeError("Extension injection boundary changed")
    commands = []
    report = {"scope": "Swift/SQLite component with deterministic app boundaries",
              "source_base": "d6de9d1925533d11f1415f16d62af4cf42889778",
              "integrated_base": "3b9b45798795ccfcaac4bb50532a5d9752b01105",
              "preimage_git_blob": "26fed7db27d9e7a2adc884e266111b9835542b31",
              "postimage_git_blob": "e852e51e3d19e424c275c509f59dbaa8378edac3",
              "inputs": {name: digest(ROOT / name) for name in [*PINS, "Fixture.swift", "run_checks.py"]},
              "commands": commands, "result": "INCOMPLETE",
              "sqlite_module": str(sdk_module) if module is None else str(module / "module.modulemap"),
              "app_build": "NOT_RUN", "native": "NOT_RUN", "physical": "NOT_RUN", "testflight": "NOT_RUN"}
    try:
        for label, filename, expected_exit, summary in [
            ("baseline", "baseline.swift", 1, "SUMMARY passed=7 failed=4"),
            ("candidate", "iOSNavigationManager+OtzariaLinkedSource.swift", 0, "SUMMARY passed=11 failed=0"),
        ]:
            original = (ROOT / filename).read_text()
            if original.count("#if os(iOS)\n") != 1 or not original.endswith("#endif\n"):
                raise RuntimeError("Unexpected platform wrapper")
            extension = original.replace("#if os(iOS)\n", "", 1).removesuffix("#endif\n")
            source = fixture.replace("    // ORIGINAL_BOOK_RESOLVER", resolver.rstrip())
            source = source.replace("// ORIGINAL_LINKED_SOURCE_EXTENSION", extension.rstrip())
            generated = args.out / (label + ".swift")
            generated.write_text(source)
            binary = args.out / label
            compile_command = [str(args.swiftc), "-swift-version", "5", "-parse-as-library",
                               "-j", "1",
                               "-module-cache-path", str(args.out / "module-cache"),
                               str(generated), "-o", str(binary), "-lsqlite3"]
            if module:
                compile_command.extend(["-I", str(module)])
            if args.sdk:
                compile_command.extend(["-sdk", str(args.sdk)])
            status, timed_out = execute(compile_command, 45, args.out / (label + "-compile.log"), commands)
            if status or timed_out:
                raise RuntimeError(label + " compilation failed; see original log")
            run_log = args.out / (label + "-run.log")
            status, timed_out = execute([str(binary)], 5, run_log, commands)
            if status != expected_exit or timed_out or summary not in run_log.read_text().splitlines():
                raise RuntimeError(label + " did not satisfy the expected regression result")
        for name, expected in PINS.items():
            if digest(ROOT / name) != expected:
                raise RuntimeError("Source changed during check: " + name)
        report["result"] = "COMPONENT_PASS"
    finally:
        (args.out / "result.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
