#!/usr/bin/env python3
"""Execute the exact original annotation comparator with its original value and insertion code."""
import argparse
import datetime
import hashlib
import json
import pathlib
import subprocess
import sys

TREE = "Source/Features/Annotations/Database/AnnotationTreeBuilder.swift"
SOURCES = [
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Features/Annotations/Models/AnnotationSortOption.swift",
    "Source/Extensions/RandomAccessCollection+Insertion.swift",
]
BEGIN = "    private func compareAnnotationProperties("
END = "    private func maxCreatedAt("
SHELL_HEAD = """import Foundation

// Declared test shell only: the original comparator reads just sortOption.
// Store, queue, Combine lifecycle and the rest of AnnotationTreeBuilder are not run.
final class OriginalAnnotationComparator {
    var sortOption: AnnotationSortOption
    init(field: AnnotationSortField, ascending: Bool) {
        sortOption = .init(field: field, isAscending: ascending)
    }
    func before(_ left: Annotation, _ right: Annotation) -> Bool {
        compareAnnotationProperties(left, right)
    }

"""
SHELL_TAIL = "}\n"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    parser.add_argument("--label", required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    input_dir = args.output / "inputs"
    input_dir.mkdir()
    original = (args.repo / TREE).read_bytes()
    original_text = original.decode()
    assert original_text.count(BEGIN) == 1
    start = original_text.index(BEGIN)
    end = original_text.index(END, start)
    method = original_text[start:end]
    assert method.rstrip().endswith("}")
    assert method.count("private func ") == 1
    # The method is inserted byte-exactly. No expression, visibility or behavior
    # inside it is replaced; the test shell only holds the original sort option.
    compiled_method = (SHELL_HEAD + method + SHELL_TAIL).encode()
    generated = input_dir / "OriginalAnnotationComparator.swift"
    generated.write_bytes(compiled_method)
    compile_paths = []
    inputs = []
    for relative in SOURCES:
        data = (args.repo / relative).read_bytes()
        destination = input_dir / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        compile_paths.append(str(destination))
        inputs.append({"path": relative, "sha256": sha(data), "bytes": len(data), "kind": "complete-original-file"})
    cases_data = (pathlib.Path(__file__).parent / "Cases.swift").read_bytes()
    cases = input_dir / "Cases.swift"
    cases.write_bytes(cases_data)
    compile_paths += [str(generated), str(cases)]
    inputs += [
        {"path": "OriginalAnnotationComparator.swift", "sha256": sha(compiled_method), "bytes": len(compiled_method), "kind": "exact-original-method-in-declared-shell"},
        {"path": "Tests/AnnotationSortOrder/Cases.swift", "sha256": sha(cases_data), "bytes": len(cases_data), "kind": "test-cases"},
    ]
    executable = args.output / "AnnotationSortOrderCases"
    command = [str(args.swiftc), "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", "-j", "1", "-module-cache-path", str(args.output / "module-cache"),
               *compile_paths, "-o", str(executable)]
    manifest = {
        "label": args.label, "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "compiler": subprocess.check_output([str(args.swiftc), "--version"], text=True).strip(),
        "compiler_sha256": sha(args.swiftc.resolve().read_bytes()), "command": command,
        "source": {"path": TREE, "sha256": sha(original), "bytes": len(original)},
        "extraction": {"begin_marker": BEGIN, "end_marker": END, "method_sha256": sha(method.encode()),
                       "method_bytes": len(method.encode()), "full_source_start_line": original_text[:start].count("\n") + 1,
                       "shell_sha256": sha((SHELL_HEAD + SHELL_TAIL).encode())},
        "inputs": inputs, "runner_sha256": sha(pathlib.Path(__file__).read_bytes()),
        "scope": "Pure original comparator, original full value/sort/insertion files, real sorting/insertion; not full tree/store/Combine/UI/native acceptance.",
    }
    (args.output / "INPUTS.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    compilation = subprocess.run(command, capture_output=True, timeout=90)
    compile_log = compilation.stdout + compilation.stderr
    (args.output / "compile.log").write_bytes(compile_log)
    result = {"label": args.label, "compile_exit": compilation.returncode,
              "inputs_sha256": sha((args.output / "INPUTS.json").read_bytes()),
              "compile_log_sha256": sha(compile_log)}
    if compilation.returncode != 0:
        result["test_state"] = "NOT_RUN"
    else:
        execution = subprocess.run([str(executable)], capture_output=True, timeout=15)
        (args.output / "run.json").write_bytes(execution.stdout)
        (args.output / "run.stderr.log").write_bytes(execution.stderr)
        result.update({"run_exit": execution.returncode, "run_sha256": sha(execution.stdout),
                       "stderr_sha256": sha(execution.stderr), "executable_sha256": sha(executable.read_bytes())})
        try:
            data = json.loads(execution.stdout)
            result.update({"passed": data["passed"], "failed": data["failed"],
                           "failed_checks": [x["name"] for x in data["checks"] if not x["passed"]],
                           "test_state": "EXECUTED_PASS" if data["failed"] == 0 else "EXECUTED_FAIL"})
        except (ValueError, KeyError):
            result["test_state"] = "PROCESS_FAILED_NO_RESULT"
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))
    return compilation.returncode or result.get("run_exit", 1)

if __name__ == "__main__":
    sys.exit(main())
