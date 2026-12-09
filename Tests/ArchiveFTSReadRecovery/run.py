#!/usr/bin/env python3
"""Run the original FTS helper against real SQLite errors and owned WAL fixtures."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ZSTD_SHA256 = "3a40f92afbff0a767a4300e59cee3836e2ae891f27502f33297e90d990c7f790"
WHOLE_FILES = [
    "Source/Core/Database/ArchiveDatabaseTools.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/Core/Database/ZstdDecompressor.swift",
    "Source/Core/Database/ZSTDContextWrapper.swift",
    "Source/Core/Database/ZstdShim.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
]
SUITES = {
    "read-recovery": "Tests/ArchiveFTSReadRecovery/main.swift",
    "text-binding": "Tests/ArchiveFTSTextBinding/main.swift",
    "delete-recovery": "Tests/ArchiveFTSDeleteRecovery/main.swift",
}

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def original_member(raw, declaration):
    marker = declaration.encode()
    if raw.count(marker) != 1:
        raise ValueError("Original declaration is not unique: " + declaration)
    start = raw.index(marker)
    opening = raw.index(b"{", start)
    depth = 1
    end = opening + 1
    while end < len(raw) and depth:
        if raw[end] == ord("{"):
            depth += 1
        elif raw[end] == ord("}"):
            depth -= 1
        end += 1
    if depth:
        raise ValueError("Original declaration is incomplete")
    return raw[start:end], start, end

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--zstd-archive", type=Path, required=True)
    parser.add_argument("--module-cache", type=Path)
    parser.add_argument("--suite", choices=tuple(SUITES), default="read-recovery")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    output = args.output.resolve()
    archive = args.zstd_archive.resolve(strict=True)
    if output.exists():
        raise ValueError("Evidence output must be fresh")
    archive_bytes = archive.read_bytes()
    if sha(archive_bytes) != ZSTD_SHA256:
        raise ValueError("Original qualified Zstd archive changed")
    if shutil.disk_usage(root).free < 10 * 1024**3:
        raise RuntimeError("Insufficient free capacity for a bounded component compile")
    output.mkdir(parents=True)
    sources = output / "sources"
    sources.mkdir()
    inventory, compiled = [], []
    for index, name in enumerate([*WHOLE_FILES, SUITES[args.suite]]):
        raw = (root / name).read_bytes()
        destination = sources / (str(index) + "-" + Path(name).name)
        destination.write_bytes(raw)
        compiled.append(str(destination))
        inventory.append({"path": name, "bytes": len(raw), "sha256": sha(raw),
                          "selection": "WHOLE_ORIGINAL_FILE"})
    name = "Source/Core/TextProcessing/String+TextCleaning.swift"
    raw = (root / name).read_bytes()
    members, selections = [], []
    for declaration in ["    func cleaningLineBreaks()", "    func removingHarakat()", "    func stripSpanTags()"]:
        selected, start, end = original_member(raw, declaration)
        members.append(selected)
        selections.append({"declaration": declaration, "start": start, "end": end,
                           "bytes": len(selected), "sha256": sha(selected)})
    selected = b"import Foundation\nextension String {\n" + b"\n".join(members) + b"\n}\n"
    destination = sources / "OriginalStringCleaningMembers.swift"
    destination.write_bytes(selected)
    compiled.append(str(destination))
    inventory.append({"path": name, "bytes": len(raw), "sha256": sha(raw),
                      "selection": "EXACT_COMPLETE_ORIGINAL_MEMBERS_NAMESPACE_ONLY",
                      "members": selections, "selected_sha256": sha(selected)})
    name = "Source/Core/Configuration/AppConfig.swift"
    raw = (root / name).read_bytes()
    constants = re.findall(rb"^    static let currentFtsVersion: Int = [0-9]+$", raw, re.M)
    if len(constants) != 1:
        raise ValueError("Original FTS version declaration changed")
    selected = b"enum AppConfig {\n" + constants[0] + b"\n}\n"
    destination = sources / "OriginalFTSVersion.swift"
    destination.write_bytes(selected)
    compiled.append(str(destination))
    inventory.append({"path": name, "bytes": len(raw), "sha256": sha(raw),
                      "selection": "EXACT_ORIGINAL_CONSTANT_NAMESPACE_ONLY",
                      "selected_sha256": sha(selected)})
    cache = (args.module_cache or root / "build/fts-module-cache").resolve()
    cache.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",
               SWIFT_MODULECACHE_PATH=str(cache), CLANG_MODULE_CACHE_PATH=str(cache))
    binary = output / "fts-read-recovery-checks"
    command = ["/usr/bin/nice", "-n", "15", "/usr/bin/xcrun", "swiftc",
               "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", "-module-cache-path", str(cache),
               *compiled, str(archive), "-lsqlite3", "-o", str(binary)]
    record = {
        "schema": "otzaria.archive-fts-read-recovery-component/1",
        "scope": "WHOLE_ORIGINAL_FTS_HELPER_REAL_APPLE_SQLITE_AND_ORIGINAL_ZSTD_NO_APP_ACCEPTANCE",
        "suite": args.suite,
        "source": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
        "started": now(), "command": command, "inputs": inventory,
        "runner_sha256": sha(Path(__file__).read_bytes()),
        "original_native_zstd": {"path": str(archive), "bytes": len(archive_bytes), "sha256": ZSTD_SHA256},
        "sdk": subprocess.check_output(["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-version"], env=env, text=True).strip(),
        "swift": subprocess.check_output(["/usr/bin/xcrun", "swiftc", "--version"], env=env, text=True).strip(),
        "state": "RUNNING",
    }
    with (output / "compile.stdout.log").open("w") as out, (output / "compile.stderr.log").open("w") as err:
        build = subprocess.run(command, env=env, cwd=root, stdout=out, stderr=err, timeout=120)
    record["compiler_exit_code"] = build.returncode
    code = build.returncode
    if code == 0:
        record["binary_sha256"] = sha(binary.read_bytes())
        with (output / "run.stdout.json").open("w") as out, (output / "run.stderr.log").open("w") as err:
            run = subprocess.run([str(binary), str(output / "fixtures")], env=env, cwd=root,
                                 stdout=out, stderr=err, timeout=30)
        code = run.returncode
        record["native_exit_code"] = code
        record["native_result"] = json.loads((output / "run.stdout.json").read_bytes())
    record["finished"] = now()
    record["state"] = "PASS" if code == 0 else "FAILED"
    record["evidence"] = {
        p.relative_to(output).as_posix(): {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
        for p in sorted(output.rglob("*")) if p.is_file() and p.name != "RESULT.json"
    }
    for row in inventory:
        if sha((root / row["path"]).read_bytes()) != row["sha256"]:
            raise RuntimeError("Input changed during native component validation")
    if sha(archive.read_bytes()) != ZSTD_SHA256:
        raise RuntimeError("Original native dependency changed during validation")
    (output / "RESULT.json").write_text(json.dumps(record, sort_keys=True, indent=2) + "\n")
    result = record.get("native_result", {})
    print(json.dumps({"state": record["state"], "compiler_exit_code": build.returncode,
                      "native_exit_code": record.get("native_exit_code"),
                      "result": str(output / "RESULT.json"), "passed": result.get("passed"),
                      "failed": result.get("failed")}, sort_keys=True))
    return code

if __name__ == "__main__":
    sys.exit(main())
