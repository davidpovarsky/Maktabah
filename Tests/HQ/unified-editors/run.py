#!/usr/bin/env python3
"""Run the actual preference and async UI handoff source once, without an app build."""
import argparse
import hashlib
import json
import pathlib
import platform
import shutil
import subprocess
import time


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=pathlib.Path, default=pathlib.Path(__file__).resolve().parents[3])
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    root = args.repo.resolve()
    source_dir = root / "Source/ChavrusaText/Annotations/UnifiedEditors"
    sources = [source_dir / name for name in (
        "AnnotationEditorPreferences.swift", "AnnotationEditorAvailability.swift", "AnnotationEditorDraftSwitch.swift")]
    sources.append(root / "Tests/HQ/unified-editors/Acceptance.swift")
    receipt = {
        "schema": "otzaria.unified-editor-host.acceptance/1",
        "scope": "original host preference and draft handoff source; no native SDK, app UI, storage or release acceptance",
        "sources": {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources},
        "platform": platform.platform(),
        "started": time.time(),
    }
    compiler = shutil.which("swiftc")
    if platform.system() == "Darwin":
        compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    if not compiler:
        receipt.update(status="BLOCKED", reason="Swift compiler unavailable")
        (out / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
        print(json.dumps(receipt))
        return 2
    receipt["compiler"] = subprocess.check_output([compiler, "--version"], text=True).strip()
    binary = out / "acceptance"
    command = [compiler, "-swift-version", "6", "-parse-as-library"]
    if platform.system() == "Darwin":
        command += ["-target", platform.machine() + "-apple-macos14.0"]
    command += [str(p) for p in sources] + ["-o", str(binary)]
    receipt["compile_command"] = command
    compiled = subprocess.run(command, text=True, capture_output=True)
    (out / "compile.log").write_text(compiled.stdout + compiled.stderr)
    receipt["compile_exit"] = compiled.returncode
    if compiled.returncode:
        receipt["status"] = "FAILED_COMPILE"
    else:
        result = subprocess.run([str(binary)], text=True, capture_output=True, timeout=60)
        (out / "acceptance.log").write_text(result.stdout + result.stderr)
        receipt["test_exit"] = result.returncode
        receipt["status"] = "PASS" if result.returncode == 0 else "FAILED_TEST"
        if result.returncode == 0:
            receipt["result"] = json.loads(result.stdout.strip())
    receipt["finished"] = time.time()
    (out / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
