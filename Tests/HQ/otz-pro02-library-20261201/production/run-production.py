#!/usr/bin/env python3
"""Run only the new actual full-v40 checks against the complete frozen storage source."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import time

REPO = Path(__file__).resolve().parents[4]
DATA = REPO / "build/production-v40"
OUT = DATA / "validator-run"
PRODUCT = "Source/Otzaria/Storage/ITorahSharedContainer.swift"
EXPECTED_SOURCE = "c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313"
EXPECTED_DATABASE = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
INPUTS = [
    PRODUCT,
    "Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
    "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
    "Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift",
    "Vendor/OtzariaDataProfileTests/AppConfigShim.swift",
    "Tests/HQ/otz-pro02-library-20261201/production/ProductionCompatibility.swift",
]
SWIFTC = "/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc"

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def digest(path):
    with path.open("rb") as f:
        result = hashlib.file_digest(f, "sha256").hexdigest()
    return {"bytes": path.stat().st_size, "sha256": result}

def identity(path):
    s = path.stat()
    return {"bytes": s.st_size, "device": s.st_dev, "inode": str(s.st_ino),
            "mtime_ns": str(s.st_mtime_ns), "ctime_ns": str(s.st_ctime_ns)}

def run_logged(argv, stem, timeout):
    started = time.monotonic()
    with (OUT / (stem + ".stdout.log")).open("xb") as stdout, (OUT / (stem + ".stderr.log")).open("xb") as stderr:
        process = subprocess.Popen(argv, stdout=stdout, stderr=stderr)
        try:
            code = process.wait(timeout=timeout)
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=5)
    return code, time.monotonic() - started

def main():
    assert sys.platform == "linux"
    OUT.mkdir(exist_ok=False)
    started = time.monotonic()
    record = {"schema": "otz-pro02.actual-full-v40-storage-compatibility/1",
              "status": "STARTED_NOT_ACCEPTED", "started_at": now(),
              "host": platform.node(), "platform": platform.platform(),
              "app_installation": False, "native_ui": False,
              "original_installation_manifest_present": False,
              "index_engine_acceptance": False,
              "darwin_crossprocess_locking_executed": False,
              "production_corpus_compatibility": False,
              "whole_source_compiled": True,
              "scope": "Complete c3d storage source with actual original v40 SQLite database"}
    result = 1
    try:
        restore_path = DATA / "public-recovery/RESULT.json"
        restore = json.loads(restore_path.read_text())
        assert restore["status"] == "PASS_ORIGINAL_FULL_V40_RESTORED_HASH_VERIFIED"
        assert restore["database"]["sha256"] == EXPECTED_DATABASE
        database = Path(restore["database"]["path"])
        assert database.resolve() == (DATA / "corpus/seforim.db").resolve()
        record["database_identity_before"] = identity(database)
        assert record["database_identity_before"] == restore["database"]["identity"]
        assert database.stat().st_size == 4355063808
        assert not (database.parent / "seforim-installation.json").exists()
        assert sorted(p.name for p in database.parent.iterdir()) == ["seforim.db"]
        record["database_sha256"] = EXPECTED_DATABASE
        record["database_hash_proof"] = {"path": str(restore_path), **digest(restore_path)}
        record["database_hash_repeated"] = False
        record["inputs"] = {}
        copied = []
        for name in INPUTS:
            source = REPO / name
            record["inputs"][name] = digest(source)
            target = OUT / "inputs" / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(source.read_bytes())
            assert digest(target) == record["inputs"][name]
            copied.append(str(target))
        assert record["inputs"][PRODUCT]["sha256"] == EXPECTED_SOURCE
        record["compiler"] = subprocess.check_output([SWIFTC, "--version"], text=True, timeout=30).strip()
        module = OUT / "sqlite-module"
        module.mkdir()
        modulemap = 'module SQLite3 [system] {\n  header "/usr/include/sqlite3.h"\n  link "sqlite3"\n  export *\n}\n'
        (module / "module.modulemap").write_text(modulemap)
        record["sqlite_header"] = digest(Path("/usr/include/sqlite3.h"))
        library = Path("/usr/lib/x86_64-linux-gnu/libsqlite3.so").resolve(strict=True)
        record["sqlite_library"] = {"path": str(library), **digest(library)}
        binary = OUT / "full-v40-storage-compatibility"
        command = [SWIFTC, "-swift-version", "6", "-j", "1", "-parse-as-library",
                   "-I", str(module), "-module-cache-path", str(OUT / "module-cache"),
                   "-o", str(binary), *copied]
        record["compile_command"] = command
        record["compile_exit"], record["compile_seconds"] = run_logged(command, "compile", 180)
        if record["compile_exit"]:
            raise RuntimeError("Whole original source compile failed; product checks did not execute")
        record["binary"] = digest(binary)
        record["execution_command"] = [str(binary), str(database)]
        record["execution_exit"], record["execution_seconds"] = run_logged(
            record["execution_command"], "execution", 600)
        rows = [json.loads(line) for line in (OUT / "execution.stdout.log").read_text().splitlines() if line.strip()]
        cases = [row for row in rows if "case" in row]
        summaries = [row for row in rows if "passed" in row and "failed" in row]
        expected_cases = {"full_v40_original_source_startup_validation",
                          "full_v40_original_source_full_validation"}
        assert len(cases) == 2 and {row["case"] for row in cases} == expected_cases
        assert len(summaries) == 1 and summaries[0]["skipped"] == 0
        assert summaries[0]["passed"] + summaries[0]["failed"] == 2
        record["cases"] = cases
        record["summary"] = summaries[0]
        record["database_identity_after"] = identity(database)
        assert record["database_identity_after"] == record["database_identity_before"]
        assert sorted(p.name for p in database.parent.iterdir()) == ["seforim.db"]
        for name in INPUTS:
            assert digest(REPO / name) == record["inputs"][name]
        assert digest(binary) == record["binary"]
        if record["execution_exit"] or summaries[0]["failed"]:
            raise RuntimeError("Actual full-v40 storage validation failed")
        record["production_corpus_compatibility"] = True
        record["status"] = "PASS_ACTUAL_FULL_V40_STORAGE_SOURCE_COMPATIBILITY_ONLY"
        result = 0
    except Exception as error:
        record["status"] = "NOT_ACCEPTED"
        record["error"] = type(error).__name__ + ": " + str(error)
    finally:
        record["elapsed_seconds"] = time.monotonic() - started
        record["finished_at"] = now()
        (OUT / "RESULT.json").write_text(json.dumps(record, indent=2, sort_keys=True) + "\n")
        print(json.dumps({k: record.get(k) for k in ["status", "error", "summary", "execution_seconds"]}),
              flush=True)
    return result

if __name__ == "__main__":
    sys.exit(main())
