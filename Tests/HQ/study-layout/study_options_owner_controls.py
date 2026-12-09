#!/usr/bin/env python3
"""Execute the exact Study options binding with real SwiftUI.Binding.

Reader publication is a declared boundary; this is not rendered/native-app
acceptance. The production Binding method, complete preferences file and
original canonical locator declarations are retained in the evidence.
"""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess

CONTROL = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift"
PREFERENCES = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
FIXTURE = "Tests/HQ/study-layout/StudyOptionsOwnerControls.swift"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--module-cache", type=Path, required=True)
    parser.add_argument("--source-ref")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    out = args.output
    if not out.is_absolute() or out.exists() or out.parent.resolve(strict=True) != out.parent:
        raise RuntimeError("A fresh absolute evidence directory under the owned parent is required")
    out.mkdir()

    def read(relative):
        if args.source_ref:
            return subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + relative])
        return (root / relative).read_bytes()

    sources = {p: read(p) for p in (CONTROL, PREFERENCES, MODELS)}
    control = sources[CONTROL].decode()
    start_marker = "    private func binding<Value>("
    end_marker = "    var body: some View {"
    options_marker = "struct LibraryStudyLayoutOptions: View {"
    if control.count(options_marker) != 1 or control.count(start_marker) != 1:
        raise RuntimeError("Original options binding is missing or ambiguous")
    start = control.index(start_marker, control.index(options_marker))
    end = control.index(end_marker, start)
    method = control[start:end]
    if not method.rstrip().endswith("}"):
        raise RuntimeError("Original complete binding method was not retained")
    models = sources[MODELS].decode()
    identity_marker = "/// A canonical reader destination:"
    if models.count(identity_marker) != 1:
        raise RuntimeError("Original canonical locator declaration boundary changed")
    identity = models[:models.index(identity_marker)]
    fixture_raw = (root / FIXTURE).read_bytes()
    template = fixture_raw.decode()
    marker = "/*__ORIGINAL_BINDING_METHOD__*/"
    if template.count(marker) != 1:
        raise RuntimeError("Original binding insertion point changed")
    fixture = template.replace(marker, method)
    if fixture.replace(method, marker, 1) != template:
        raise RuntimeError("Binding projection is not exactly reversible")
    generated = {
        "CanonicalIdentity.swift": identity.encode(),
        "OriginalPreferences.swift": sources[PREFERENCES],
        "OriginalBindingControls.swift": fixture.encode(),
    }
    for name, raw in generated.items():
        (out / name).write_bytes(raw)
    for relative, raw in sources.items():
        destination = out / "original-source" / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(raw)
    metadata = {
        "source_ref": args.source_ref or subprocess.check_output(
            ["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip(),
        "sources": {p: {"bytes": len(raw), "sha256": sha(raw)} for p, raw in sources.items()},
        "fixture_sha256": sha(fixture_raw),
        "runner_sha256": sha(Path(__file__).read_bytes()),
        "binding_method_sha256": sha(method.encode()),
        "original_binding_body_changed": False,
        "projection_inverse_exact": True,
        "identity_prefix_sha256": sha(identity.encode()),
        "generated": {name: {"bytes": len(raw), "sha256": sha(raw)} for name, raw in generated.items()},
        "native_framework": "SwiftUI.Binding",
        "boundaries": ["Reader publication state and setter receiver"],
        "rendered_options": "NOT_RUN", "full_application_acceptance": False,
    }
    write_json(out / "SOURCE.json", metadata)
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    toolchain = subprocess.run(["xcrun", "swiftc", "--version"], env=env, capture_output=True)
    (out / "toolchain.stdout.log").write_bytes(toolchain.stdout)
    (out / "toolchain.stderr.log").write_bytes(toolchain.stderr)
    if toolchain.returncode:
        raise RuntimeError("Original Apple compiler unavailable")
    compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True, env=env).strip()
    metadata["compiler"] = {"path": compiler, "sha256": sha(Path(compiler).read_bytes())}
    metadata["toolchain_sha256"] = sha(toolchain.stdout + toolchain.stderr)
    write_json(out / "SOURCE.json", metadata)
    executable = out / "StudyOptionsOwnerChecks"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6",
        "-strict-concurrency=complete", "-warnings-as-errors", "-module-cache-path", str(args.module_cache),
        *[str(out / name) for name in generated], "-o", str(executable)]
    write_json(out / "compile-command.json", command)
    start = datetime.datetime.now(datetime.timezone.utc).isoformat()
    compiled = subprocess.run(command, env=env, capture_output=True, timeout=150)
    (out / "compile.stdout.log").write_bytes(compiled.stdout)
    (out / "compile.stderr.log").write_bytes(compiled.stderr)
    if compiled.returncode:
        write_json(out / "RESULT.json", {"status": "COMPILE_FAILED", "compile_returncode": compiled.returncode,
            "cases_executed": 0, "source": metadata, "started_at": start})
        print(compiled.stderr.decode(errors="replace"))
        return compiled.returncode
    executed = subprocess.run([str(executable)], env=env, capture_output=True, timeout=30)
    (out / "runtime.stdout.log").write_bytes(executed.stdout)
    (out / "runtime.stderr.log").write_bytes(executed.stderr)
    result = json.loads(executed.stdout)
    if (executed.returncode == 0) != (result.get("status") == "PASS"):
        raise RuntimeError("Actual process result/status mismatch")
    result.update(compile_returncode=compiled.returncode, runtime_returncode=executed.returncode,
                  started_at=start, finished_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                  executable_sha256=sha(executable.read_bytes()), source=metadata)
    write_json(out / "RESULT.json", result)
    print(json.dumps({k: result[k] for k in ["status", "passed", "failed", "total", "assertions",
                                          "compile_returncode", "runtime_returncode"]}))
    return executed.returncode


if __name__ == "__main__":
    raise SystemExit(main())
