#!/usr/bin/env python3
"""Real child-termination controls for the existing hosted project transaction.

This executes publication and its actual restore CLI on macOS fixture files.
It never builds or launches Maktabah and confers no native acceptance.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import select
import shutil
import signal
import subprocess
import sys


FILES = ("original-editor-hosted-tests.py", "runtime27_hosted_inputs.py",
         "original_editor_device_signature.py", "original_editor_sdk_routes.py")
CHILD = r'''
import hashlib, json, os, signal, sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root / "Scripts/CI"))
from runtime27_hosted_inputs import publish_projection
project = root / "Maktabah.xcodeproj/project.pbxproj"
evidence = root / "build/projection"
before = project.read_bytes()
altered = before + b"\ncontrolled reviewed test-import projection\n"
(evidence / "project.before.pbxproj").write_bytes(before)
(evidence / "project.projected.pbxproj").write_bytes(altered)
receipt = {"schema": "otzaria.original-editor.hosted-test-import-projection/1",
    "only_changed_object": "F47AEF17D4EACBE870FB9727",
    "backup": "build/projection/project.before.pbxproj",
    "before_project_sha256": hashlib.sha256(before).hexdigest(),
    "after_project_sha256": hashlib.sha256(altered).hexdigest()}
replace = os.replace
def observed_replace(source, destination):
    replace(source, destination)
    if Path(destination) == project:
        print("ACTUAL_PROJECT_REPLACED_BEFORE_RECEIPT", flush=True)
        signal.pause()
os.replace = observed_replace
publish_projection(project, before, altered, evidence / "projection.json", receipt)
'''


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if sys.platform != "darwin" or args.output.exists():
        raise RuntimeError("Use a new owned macOS evidence directory")
    args.output.mkdir(parents=True)
    rows = []
    for death in (signal.SIGTERM, signal.SIGKILL):
        for foreign in (False, True):
            label = signal.Signals(death).name + ("-foreign" if foreign else "-recover")
            root = args.output / label
            scripts = root / "Scripts/CI"
            scripts.mkdir(parents=True)
            for name in FILES:
                shutil.copy2(args.source_root / "Scripts/CI" / name, scripts / name)
            project = root / "Maktabah.xcodeproj/project.pbxproj"
            project.parent.mkdir()
            before = b"controlled original project bytes; no app acceptance\n"
            project.write_bytes(before)
            evidence = root / "build/projection"
            evidence.mkdir(parents=True)
            child = subprocess.Popen([sys.executable, "-c", CHILD, str(root)],
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            try:
                if not select.select([child.stdout], [], [], 10)[0]:
                    raise RuntimeError("Child did not reach the real publication boundary")
                if child.stdout.readline().strip() != "ACTUAL_PROJECT_REPLACED_BEFORE_RECEIPT":
                    raise RuntimeError("Wrong child publication observation")
                os.kill(child.pid, death)
                _, stderr = child.communicate(timeout=10)
                if child.returncode != -death:
                    raise RuntimeError("The owned child was not terminated by the requested signal")
            finally:
                if child.poll() is None:
                    child.kill()
                    child.communicate(timeout=10)
            if (evidence / "projection.json").exists() or not (evidence / "projection.pending.json").is_file():
                raise RuntimeError("Control did not interrupt the pending publication window")
            if project.read_bytes() == before:
                raise RuntimeError("Actual project replacement was not observed")
            if foreign:
                project.write_bytes(b"a subsequent independent writer's exact bytes\n")
            before_restore = project.read_bytes()
            command = [sys.executable, str(scripts / "original-editor-hosted-tests.py"),
                       "restore", "--evidence", "build/projection"]
            restored = subprocess.run(command, cwd=root, capture_output=True, text=True, timeout=30)
            if foreign:
                if restored.returncode == 0 or project.read_bytes() != before_restore:
                    raise RuntimeError("Recovery overwrote an independent writer")
            elif restored.returncode != 0 or project.read_bytes() != before:
                raise RuntimeError("Actual restore CLI did not recover exact original bytes: " + restored.stderr)
            row = {"label": label, "child_returncode": child.returncode, "child_stderr": stderr,
                   "pending_receipt_sha256": digest(evidence / "projection.pending.json"),
                   "restore_command": command, "restore_returncode": restored.returncode,
                   "restore_stdout": restored.stdout, "restore_stderr": restored.stderr,
                   "final_project_sha256": digest(project), "foreign_writer_preserved": foreign,
                   "original_bytes_restored": not foreign}
            (root / "CONTROL.json").write_text(json.dumps(row, indent=2) + "\n")
            rows.append(row)
    result = {"status": "ACTUAL_CHILD_TERMINATION_RECOVERY_CONTROLS_PASS",
              "source_sha256": {name: digest(args.source_root / "Scripts/CI" / name) for name in FILES},
              "driver_sha256": digest(Path(__file__)), "controls": rows,
              "native_acceptance": False, "simulator_execution": False}
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
