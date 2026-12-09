#!/usr/bin/env python3
"""Compile the complete original migration manager with real Apple SQLite.

The only app boundaries are the owned configured directory, the app-wide
connection owner and progress-only localization. No production SQL, transaction,
cancel, temporary-file, replacement or recovery method is substituted.
"""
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

ZSTD_SHA = "3a40f92afbff0a767a4300e59cee3836e2ae891f27502f33297e90d990c7f790"
WHOLE = [
    "Source/Core/Database/FtsMigrationManager.swift",
    "Source/Core/Database/ArchiveDatabaseTools.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/Core/Database/ZstdDecompressor.swift",
    "Source/Core/Database/ZSTDContextWrapper.swift",
    "Source/Core/Database/ZstdShim.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Tests/FTSMigrationRecovery/FixtureBoundaries.swift",
    "Tests/FTSMigrationRecovery/main.swift",
    "Tests/FTSMigrationRecovery/PublicationCases.swift",
]

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def member(raw, declaration):
    marker = declaration.encode()
    if raw.count(marker) != 1:
        raise ValueError("Original declaration is not unique: " + declaration)
    start = raw.index(marker)
    end = raw.index(b"{", start) + 1
    depth = 1
    while depth and end < len(raw):
        if raw[end] == ord("{"):
            depth += 1
        elif raw[end] == ord("}"):
            depth -= 1
        end += 1
    if depth:
        raise ValueError("Original member is incomplete")
    return raw[start:end], start, end

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--module-cache", type=Path, required=True)
    parser.add_argument("--zstd-archive", type=Path, required=True)
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    output = args.output.resolve()
    cache = args.module_cache.resolve(strict=True)
    zstd = args.zstd_archive.resolve(strict=True)
    if output.exists() or not cache.is_dir():
        raise ValueError("Fresh output and the allocated existing module cache are required")
    if sha(zstd.read_bytes()) != ZSTD_SHA:
        raise ValueError("Original qualified Zstd dependency changed")
    if shutil.disk_usage(root).free < 10 * 1024**3:
        raise RuntimeError("Original bounded FTS component free-capacity condition is not met")
    output.mkdir(parents=True)
    sources = output / "sources"
    sources.mkdir()
    fixture = output / "owned-fixtures"
    fixture.mkdir()
    compiled, inventory = [], []
    for index, name in enumerate(WHOLE):
        raw = (root / name).read_bytes()
        destination = sources / (str(index) + "-" + Path(name).name)
        destination.write_bytes(raw)
        compiled.append(str(destination))
        inventory.append({"path": name, "bytes": len(raw), "sha256": sha(raw), "selection": "WHOLE_FILE"})
    projections = [
        ("Source/Core/TextProcessing/String+TextCleaning.swift", "String", [
            "    func cleaningLineBreaks()", "    func removingHarakat()", "    func stripSpanTags()"]),
        ("Source/Core/Configuration/AppConfig.swift", "AppConfig", [
            "    static func archiveDatabasePath(", "    static func archiveFtsDatabasePath("]),
    ]
    for name, namespace, declarations in projections:
        raw = (root / name).read_bytes()
        members, selections = [], []
        for declaration in declarations:
            selected, start, end = member(raw, declaration)
            members.append(selected)
            selections.append({"declaration": declaration, "start": start, "end": end,
                               "sha256": sha(selected), "bytes": len(selected)})
        if namespace == "AppConfig":
            constants = re.findall(rb"^    static let currentFtsVersion: Int = [0-9]+$", raw, re.M)
            if len(constants) != 1:
                raise ValueError("Original FTS version constant changed")
            members.insert(0, constants[0])
            wrapper = b"import Foundation\nenum AppConfig {\n"
        else:
            wrapper = b"import Foundation\nextension String {\n"
        selected = wrapper + b"\n".join(members) + b"\n}\n"
        destination = sources / ("Original" + namespace + "Members.swift")
        destination.write_bytes(selected)
        compiled.append(str(destination))
        inventory.append({"path": name, "bytes": len(raw), "sha256": sha(raw),
                          "selection": "COMPLETE_ORIGINAL_MEMBERS_NAMESPACE_ONLY", "members": selections,
                          "selected_sha256": sha(selected)})
    env = dict(os.environ, DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",
               SWIFT_MODULECACHE_PATH=str(cache), CLANG_MODULE_CACHE_PATH=str(cache))
    binary = output / "original-migration-recovery"
    command = ["/usr/bin/nice", "-n", "15", "/usr/bin/xcrun", "swiftc", "-j", "1",
               "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-enable-upcoming-feature", "NonisolatedNonsendingByDefault",
               "-target", "arm64-apple-macosx15.8", "-module-cache-path", str(cache),
               *compiled, str(zstd), "-lsqlite3", "-o", str(binary)]
    cache_before = int(subprocess.check_output(["du", "-sk", str(cache)], text=True).split()[0])
    record = {"schema": "otzaria.original-fts-migration-recovery-component/1", "started": now(),
              "source": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
              "working_tree": subprocess.check_output(["git", "status", "--porcelain=v1"], cwd=root, text=True),
              "inputs": inventory, "runner_sha256": sha(Path(__file__).read_bytes()), "command": command,
              "project_swift_context": "Original project Swift6, macOS15.8, approachable-concurrency nonisolated-nonsending context",
              "native_zstd": {"path": str(zstd), "bytes": zstd.stat().st_size, "sha256": ZSTD_SHA},
              "existing_module_cache": str(cache), "cache_before_kib": cache_before,
              "free_before": shutil.disk_usage(root).free,
              "swift": subprocess.check_output(["/usr/bin/xcrun", "swiftc", "--version"], env=env, text=True).strip(),
              "sdk": subprocess.check_output(["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-version"], env=env, text=True).strip(),
              "native_app_or_ui_executions": 0, "unique_user_data_loss_claimed": False}
    with (output / "compile.stdout.log").open("w") as stdout, (output / "compile.stderr.log").open("w") as stderr:
        built = subprocess.run(command, cwd=root, env=env, stdout=stdout, stderr=stderr, timeout=120)
    record["compiler_exit"] = built.returncode
    exit_code = built.returncode
    if exit_code == 0:
        record["binary_sha256"] = sha(binary.read_bytes())
        result_path = output / "native-result.json"
        with (output / "run.stdout.log").open("w") as stdout, (output / "run.stderr.log").open("w") as stderr:
            run = subprocess.run([str(binary), str(fixture), str(result_path)], cwd=root, env=env,
                                 stdout=stdout, stderr=stderr, timeout=35)
        exit_code = run.returncode
        record["runtime_exit"] = exit_code
        if result_path.exists():
            record["native_result"] = json.loads(result_path.read_text())
    record["finished"] = now()
    record["status"] = "PASS" if exit_code == 0 else "FAIL"
    record["cache_after_kib"] = int(subprocess.check_output(["du", "-sk", str(cache)], text=True).split()[0])
    record["cache_growth_kib"] = record["cache_after_kib"] - cache_before
    record["free_after"] = shutil.disk_usage(root).free
    record["all_input_bytes_stable"] = all(sha((root / row["path"]).read_bytes()) == row["sha256"] for row in inventory)
    if not record["all_input_bytes_stable"] or sha(zstd.read_bytes()) != ZSTD_SHA:
        raise RuntimeError("Original input or dependency changed during execution")
    record["evidence"] = {p.relative_to(output).as_posix(): {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
                          for p in sorted(output.rglob("*")) if p.is_file() and p.name != "RESULT.json"}
    (output / "RESULT.json").write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n")
    result = record.get("native_result", {})
    print(json.dumps({"status": record["status"], "compiler_exit": built.returncode,
                      "runtime_exit": record.get("runtime_exit"), "passed": result.get("passed"),
                      "failed": result.get("failed"), "assertions": result.get("assertions"),
                      "cache_growth_kib": record["cache_growth_kib"], "result": str(output / "RESULT.json")}))
    return exit_code

if __name__ == "__main__":
    sys.exit(main())
