#!/usr/bin/env python3
"""Compile the original editor identity/preferences/handoff files and run focused checks."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--swiftc", default="swiftc")
parser.add_argument("--output-dir", type=Path)
parser.add_argument("--label", default="identity")
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
relative_sources = [
    "Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorPreferences.swift",
    "Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorAvailability.swift",
    "Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorDraftSwitch.swift",
    "Tests/AnnotationEditorIdentity/IdentityAcceptance.swift",
]
sources = [root / name for name in relative_sources]
report = {
    "scope": "Portable production identity, preferences and asynchronous host handoff",
    "head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
    "toolchain": subprocess.check_output([args.swiftc, "--version"], text=True).strip(),
    "sources_sha256": {
        name: hashlib.sha256(path.read_bytes()).hexdigest()
        for name, path in zip(relative_sources, sources)
    },
    "limitations": [
        "SDK sessions are test boundary objects; no SDK implementation is substituted in production.",
        "This does not establish Apple app, original editor UI, three-app, signing or release acceptance.",
    ],
}
with tempfile.TemporaryDirectory(prefix="otz-annotation-identity-") as temporary:
    binary = Path(temporary) / "IdentityAcceptance"
    compile_command = [args.swiftc, "-swift-version", "6", "-parse-as-library", "-warnings-as-errors",
                       *(str(path) for path in sources), "-o", str(binary)]
    compiled = subprocess.run(compile_command, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=90)
    report["compile_exit_code"] = compiled.returncode
    run_output = ""
    if compiled.returncode == 0:
        ran = subprocess.run([str(binary)], text=True, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, timeout=30)
        report["test_exit_code"] = ran.returncode
        run_output = ran.stdout
    else:
        report["test_exit_code"] = None
    result = compiled.returncode or report["test_exit_code"] or 0
if args.output_dir is not None:
    args.output_dir.mkdir(parents=True, exist_ok=True)
    (args.output_dir / (args.label + ".compile.log")).write_text(compiled.stdout)
    (args.output_dir / (args.label + ".run.log")).write_text(run_output)
    (args.output_dir / (args.label + ".json")).write_text(json.dumps(report, indent=2) + "\n")
print(compiled.stdout, end="")
print(run_output, end="")
print(json.dumps(report, indent=2))
raise SystemExit(result)
