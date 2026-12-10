#!/usr/bin/env python3
"""Execute original download metadata helpers on owned disposable files.

The full original DTO and download policy files are compiled unchanged. The
complete original helper extension and three original inspection/path methods
are projected verbatim. This does not execute HTTP, extraction, database
activation, installed-library recovery or UI.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

DOWNLOADER = "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloader.swift"
MODELS = "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloadModels.swift"
POLICY = "Source/Otzaria/Bootstrap/OtzariaDownloadPolicy.swift"
FIXTURE = "Tests/HQ/bootstrap-sidecar-recovery/BootstrapSidecarRecoveryControls.swift"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


def between(text, first, following):
    if text.count(first) != 1:
        raise RuntimeError("Original projection start is ambiguous: " + first)
    start = text.index(first)
    stop = text.index(following, start + len(first))
    return text[start:stop]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--source-ref")
    parser.add_argument("--fixture", type=Path)
    parser.add_argument("--module-cache", type=Path)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root, out = args.root.resolve(strict=True), args.output
    if not out.is_absolute() or out.exists() or out.parent.resolve(strict=True) != out.parent:
        raise RuntimeError("Fresh owned output root required")
    if not args.prepare_only:
        cache = args.module_cache
        if cache is None or not cache.is_absolute() or not cache.is_dir() or cache.resolve(strict=True) != cache:
            raise RuntimeError("Existing explicitly allocated component cache required")
        if not args.source_ref:
            raise RuntimeError("Actual execution must bind original Git source")
    out.mkdir()

    def read(path):
        if args.source_ref:
            return subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + path])
        return (root / path).read_bytes()

    sources = {p: read(p) for p in (DOWNLOADER, MODELS, POLICY)}
    original = sources[DOWNLOADER].decode()
    fragments = {
        "/*__ORIGINAL_CONSTANTS__*/": between(original,
            "    static let partFileName =", "    private let sessionConfiguration:"),
        "/*__ORIGINAL_CANCELLATION_FIELD__*/": "    private var cancellationRequested = false",
        "/*__ORIGINAL_EXISTING_PARTIAL_SIZE__*/": between(original,
            "    static func existingPartialSize(workspaceURL:", "    /// Read-only native observation"),
        "/*__ORIGINAL_RESUMABLE_RELEASE__*/": between(original,
            "    static func resumableProductionRelease(workspaceURL:", "\n}\n\nextension OtzariaDatabaseDownloader {"),
        "/*__ORIGINAL_HELPER_EXTENSION__*/": between(original,
            "\nextension OtzariaDatabaseDownloader {", "\nprivate enum OtzariaDownloadRoundOutcome {"),
        "/*__ORIGINAL_MULTIPART_PATH__*/": between(original,
            "    static func multipartPartWorkspace(_ workspaceURL:", "    func removeMultipartWorkspace(workspaceURL:"),
    }
    if original.count(fragments["/*__ORIGINAL_CANCELLATION_FIELD__*/"]) != 1:
        raise RuntimeError("Original cancellation state declaration changed")
    fixture_path = args.fixture or root / FIXTURE
    template = fixture_path.read_bytes()
    generated = template.decode()
    inverse = []
    for marker, fragment in fragments.items():
        if generated.count(marker) != 1:
            raise RuntimeError("Fixture projection marker is ambiguous")
        index = generated.index(marker)
        generated = generated[:index] + fragment + generated[index + len(marker):]
        inverse.append((index, marker, fragment))
    restored = generated
    for index, marker, fragment in reversed(inverse):
        if restored[index:index + len(fragment)] != fragment:
            raise RuntimeError("Projected original bytes changed")
        restored = restored[:index] + marker + restored[index + len(fragment):]
    if restored.encode() != template:
        raise RuntimeError("Whole projection inverse mismatch")

    inputs = out / "inputs"
    inputs.mkdir()
    for path, raw in sources.items():
        (inputs / Path(path).name).write_bytes(raw)
    (inputs / fixture_path.name).write_bytes(template)
    driver = Path(__file__).read_bytes()
    (inputs / Path(__file__).name).write_bytes(driver)
    generated_path = out / "OriginalMetadataRecoveryControls.swift"
    generated_path.write_text(generated)
    models_path = out / "OriginalDownloadModels.swift"
    policy_path = out / "OriginalDownloadPolicy.swift"
    models_path.write_bytes(sources[MODELS])
    policy_path.write_bytes(sources[POLICY])
    metadata = {
        "source_ref": args.source_ref,
        "input_mode": "EXACT_GIT_OBJECTS" if args.source_ref else "LOCAL_PREPARATION_ONLY",
        "sources": {p: {"bytes": len(raw), "sha256": sha(raw)} for p, raw in sources.items()},
        "projections": {marker: {"bytes": len(fragment.encode()), "sha256": sha(fragment.encode())}
                        for marker, fragment in fragments.items()},
        "projection_inverse_exact": True,
        "fixture_sha256": sha(template), "runner_sha256": sha(driver),
        "generated_sha256": sha(generated.encode()),
        "complete_original_compiled_files": [MODELS, POLICY],
        "filesystem": "REAL_FOUNDATION_OWNED_DISPOSABLE_FILES",
        "compile_boundary": "UNUSED_INSTALLATION_MANIFEST_PROFILE_INITIALIZER",
        "prepared_case_count": 18,
        "http_requests": 0, "database_installs": 0, "native_application_acceptance": False,
    }
    write_json(out / "SOURCE.json", metadata)
    if args.prepare_only:
        print(json.dumps({"status": "PREPARED_ONLY", "source": metadata}, sort_keys=True))
        return 0

    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    version = subprocess.run(["xcrun", "swiftc", "--version"], capture_output=True, env=env)
    (out / "toolchain.stdout.log").write_bytes(version.stdout)
    (out / "toolchain.stderr.log").write_bytes(version.stderr)
    if version.returncode:
        raise RuntimeError("Original Apple Swift toolchain unavailable")
    compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True, env=env).strip()
    metadata["compiler"] = {"path": compiler, "sha256": sha(Path(compiler).read_bytes())}
    write_json(out / "SOURCE.json", metadata)
    executable = out / "BootstrapSidecarRecoveryChecks"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6",
               "-strict-concurrency=complete", "-warnings-as-errors", "-module-cache-path", str(args.module_cache),
               str(models_path), str(policy_path), str(generated_path), "-o", str(executable)]
    write_json(out / "compile-command.json", command)
    compiled = subprocess.run(command, capture_output=True, env=env, timeout=45)
    (out / "compile.stdout.log").write_bytes(compiled.stdout)
    (out / "compile.stderr.log").write_bytes(compiled.stderr)
    if compiled.returncode:
        write_json(out / "RESULT.json", {"status": "COMPILE_FAILED", "compile_returncode": compiled.returncode,
                                        "cases_executed": 0, "source": metadata})
        return compiled.returncode
    runtime_command = [str(executable), str(out / "fixture-state")]
    write_json(out / "runtime-command.json", runtime_command)
    result = subprocess.run(runtime_command, capture_output=True, env=env, timeout=15)
    (out / "runtime.stdout.log").write_bytes(result.stdout)
    (out / "runtime.stderr.log").write_bytes(result.stderr)
    data = json.loads(result.stdout)
    if (result.returncode == 0) != (data.get("status") == "PASS") or data.get("total") != 18:
        raise RuntimeError("Actual result/process/case mismatch")
    data.update(source=metadata, compile_returncode=compiled.returncode, runtime_returncode=result.returncode,
                executable_sha256=sha(executable.read_bytes()))
    write_json(out / "RESULT.json", data)
    print(json.dumps({key: data[key] for key in ("status", "passed", "failed", "total", "assertions")}, sort_keys=True))
    return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
