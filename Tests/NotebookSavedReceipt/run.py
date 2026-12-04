#!/usr/bin/env python3
"""Exercise the original saved-note adapter with exact pinned Notebook contract values."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--swiftc", default="swiftc")
parser.add_argument("--notebook-root", required=True, type=Path)
parser.add_argument("--output", required=True, type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
args.output.mkdir(parents=True, exist_ok=False)
sha256 = lambda data: hashlib.sha256(data).hexdigest()
inputs = {}
def source(path):
    data = (root / path).read_bytes()
    inputs[path] = {"sha256": sha256(data), "bytes": len(data)}
    return data.decode()

storage_path = "Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationStorage.swift"
storage = source(storage_path)
saved = storage[storage.index("@MainActor\nprotocol NotebookAnnotationEditorStorage"):
                storage.index("// MARK: - Original unsaved draft / atomic first Save")]
for conformance in [
    "extension AnnotationLocalEditorSession: NotebookAnnotationLocalSession {}\n",
    "extension AnnotationOriginalEditorSourceObservation: NotebookAnnotationSourceOwner {}\n",
]:
    assert saved.count(conformance) == 1
    saved = saved.replace(conformance, "")
(args.output / "OriginalSavedAdapter.swift").write_text("import Foundation\n" + saved)
projection = source("Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationProjection.swift")
assert projection.startswith("#if os(iOS)") and projection.endswith("#endif\n")
projection = projection.split("\n", 1)[1][:-len("#endif\n")].replace("import NotebookKit\n", "")
(args.output / "OriginalProjection.swift").write_text(projection)
models = source("Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift")
body_format = models[models.index("struct AnnotationLocalEditorBodyFormat"):models.index("struct AnnotationLocalEditorSnapshot")]
(args.output / "OriginalBodyFormat.swift").write_text("import Foundation\n" + body_format)

notebook_sources = {
    "Packages/NotebookKit/Sources/NotebookKit/EditorSDK/NotebookEditorStorage.swift": "43ad0583e3c0440a9a72e1ef9d23f5218ce9b020",
    "Packages/NotebookKit/Sources/NotebookKit/EditorSDK/NotebookEditorDraft.swift": "f9b7423f06f2ee04e0b93e1beb61445f8ee66dab",
    "Packages/NotebookKit/Sources/NotebookKit/Markdown/NoteSyntax.swift": "29a745c40278ba15a27be2c52e7842824ab9868f",
}
for path, expected_blob in notebook_sources.items():
    data = (args.notebook_root / path).read_bytes()
    blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
    assert blob == expected_blob, "Original Notebook source differs: " + path
    inputs["notebook:" + path] = {"sha256": sha256(data), "bytes": len(data), "git_blob": blob}
    (args.output / Path(path).name).write_bytes(data)
cases = source("Tests/NotebookSavedReceipt/Cases.swift")
(args.output / "Cases.swift").write_text(cases)
report = {
    "source_head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
    "notebook_ref": "7162a75e0c8d5783959aac69b7e049fea2c61165",
    "inputs": inputs,
    "saved_adapter_section_sha256": sha256(saved.encode()),
    "transformations": [
        "Exact saved adapter and ports; remove only two production concrete-owner conformance lines.",
        "Exact projection body; remove only platform/import guards.",
        "Exact production body-format value and whole original Notebook contract/draft/syntax files.",
        "Host session/domain values are explicit fixture doubles; no original database or native UI is replaced.",
    ],
    "scope": "Original saved-note consumer behavior; no original SQLite, UIKit, full app or release acceptance",
}
(args.output / "INPUTS.json").write_text(json.dumps(report, indent=2) + "\n")
toolchain = subprocess.check_output([args.swiftc, "--version"], text=True)
(args.output / "toolchain.log").write_text(toolchain)
binary = args.output / "saved-receipt-cases"
command = [args.swiftc, "-swift-version", "6", "-parse-as-library", "-warnings-as-errors",
           "-module-cache-path", str(args.output / "module-cache"),
           *map(str, sorted(args.output.glob("*.swift"))), "-o", str(binary)]
started = time.time()
compiled = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
(args.output / "compile.log").write_text(compiled.stdout)
result = {"compile_exit": compiled.returncode, "toolchain": toolchain.strip(), "started_at": started}
output = ""
if compiled.returncode == 0:
    ran = subprocess.run([str(binary)], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
    output = ran.stdout
    (args.output / "cases.log").write_text(output)
    result.update(test_exit=ran.returncode, passed=sum(x.startswith("PASS ") for x in output.splitlines()),
                  failed=sum(x.startswith("FAIL ") for x in output.splitlines()))
result["inputs_unchanged"] = all(sha256((root / path).read_bytes()) == details["sha256"]
                               for path, details in inputs.items() if not path.startswith("notebook:"))
result["elapsed_seconds"] = time.time() - started
(args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
print(compiled.stdout, end="")
print(output, end="")
print(json.dumps(result, indent=2))
raise SystemExit(compiled.returncode or result.get("test_exit", 1))
