#!/usr/bin/env python3
"""Compile the exact original Search results mount and generation getter.

SwiftUI View construction is real. Session publication, rows, engine entry and
Reader navigation are explicit ports; no rendered UI or full app is claimed.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

MOUNT = "Source/Features/Search/iOS/SearchModeView.swift"
CONTROLLER = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
FIXTURE = "Tests/HQ/search-result-action-ownership/SearchResultActionOwnerControls.swift"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--module-cache", type=Path, required=True)
    parser.add_argument("--source-ref")
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root, out, cache = args.root.resolve(strict=True), args.output, args.module_cache
    if not out.is_absolute() or out.exists() or out.parent.resolve(strict=True) != out.parent:
        raise RuntimeError("Fresh evidence root under the owned parent required")
    if not cache.is_absolute() or not cache.is_dir() or cache.resolve(strict=True) != cache:
        raise RuntimeError("Existing explicitly owned private cache required")
    out.mkdir()

    def read(path):
        if args.source_ref:
            return subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + path])
        return (root / path).read_bytes()

    sources = {path: read(path) for path in (MOUNT, CONTROLLER)}
    mount = sources[MOUNT].decode()
    start = "    private func searchResultsView(session: UnifiedSearchSessionController) -> some View {"
    end = "    @ViewBuilder\n    private func ftsMigrationBanner()"
    if mount.count(start) != 1 or mount.count(end) != 1:
        raise RuntimeError("Original complete results mount boundary changed")
    method = mount[mount.index(start):mount.index(end)]
    getter = "    var nativeContinuationGeneration: Int { searchGeneration }"
    controller = sources[CONTROLLER].decode()
    if controller.count(getter) != 1:
        raise RuntimeError("Original generation getter changed")
    template = (root / FIXTURE).read_bytes()
    generated = template.decode()
    projections = []
    for marker, fragment in [("/*__ORIGINAL_RESULTS_MOUNT__*/", method),
                             ("/*__ORIGINAL_GENERATION_GETTER__*/", getter)]:
        if generated.count(marker) != 1:
            raise RuntimeError("Original fixture projection boundary changed")
        position = generated.index(marker)
        generated = generated[:position] + fragment + generated[position + len(marker):]
        projections.append((marker, fragment, position))
    restored = generated
    for marker, fragment, position in reversed(projections):
        if restored[position:position + len(fragment)] != fragment:
            raise RuntimeError("Original projection bytes changed")
        restored = restored[:position] + marker + restored[position + len(fragment):]
    if restored.encode() != template:
        raise RuntimeError("Projection inverse failed")
    compiled_source = out / "OriginalResultActionControls.swift"
    compiled_source.write_text(generated)
    inputs = out / "inputs"
    inputs.mkdir()
    for path, raw in sources.items():
        (inputs / Path(path).name).write_bytes(raw)
    (inputs / Path(FIXTURE).name).write_bytes(template)
    runner = Path(__file__).read_bytes()
    (inputs / Path(__file__).name).write_bytes(runner)
    metadata = {
        "source_ref": args.source_ref or subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip(),
        "sources": {path: {"sha256": sha(raw), "bytes": len(raw)} for path, raw in sources.items()},
        "mount_method_sha256": sha(method.encode()), "generation_getter_sha256": sha(getter.encode()),
        "fixture_sha256": sha(template), "runner_sha256": sha(runner),
        "compiled_source_sha256": sha(generated.encode()), "projection_inverse_exact": True,
        "native_framework": "SwiftUI.View construction and accessibility modifier",
        "boundaries": ["Session publication", "result rows receiver", "engine entry", "Reader navigation"],
        "rendered_ui": "NOT_RUN", "full_application_acceptance": False,
    }
    write_json(out / "SOURCE.json", metadata)
    if args.prepare_only:
        print(json.dumps({"status": "PREPARED_ONLY", "source": metadata}))
        return 0
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    toolchain = subprocess.run(["xcrun", "swiftc", "--version"], capture_output=True, env=env)
    (out / "toolchain.stdout.log").write_bytes(toolchain.stdout)
    (out / "toolchain.stderr.log").write_bytes(toolchain.stderr)
    if toolchain.returncode:
        raise RuntimeError("Original Apple compiler unavailable")
    compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True, env=env).strip()
    metadata["compiler"] = {"path": compiler, "sha256": sha(Path(compiler).read_bytes())}
    write_json(out / "SOURCE.json", metadata)
    executable = out / "SearchResultActionOwnerChecks"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6",
               "-strict-concurrency=complete", "-warnings-as-errors", "-module-cache-path", str(cache),
               str(compiled_source), "-o", str(executable)]
    write_json(out / "compile-command.json", command)
    compiled = subprocess.run(command, capture_output=True, env=env, timeout=150)
    (out / "compile.stdout.log").write_bytes(compiled.stdout)
    (out / "compile.stderr.log").write_bytes(compiled.stderr)
    if compiled.returncode:
        write_json(out / "RESULT.json", {"status": "COMPILE_FAILED", "compile_returncode": compiled.returncode,
                                        "cases_executed": 0, "source": metadata})
        return compiled.returncode
    run = subprocess.run([str(executable)], capture_output=True, env=env, timeout=30)
    (out / "runtime.stdout.log").write_bytes(run.stdout)
    (out / "runtime.stderr.log").write_bytes(run.stderr)
    result = json.loads(run.stdout)
    if (run.returncode == 0) != (result.get("status") == "PASS"):
        raise RuntimeError("Process/status mismatch")
    result.update(source=metadata, compile_returncode=compiled.returncode,
                  runtime_returncode=run.returncode, executable_sha256=sha(executable.read_bytes()))
    write_json(out / "RESULT.json", result)
    print(json.dumps({key: result[key] for key in ("status", "passed", "failed", "total", "assertions")}))
    return run.returncode


if __name__ == "__main__":
    raise SystemExit(main())
