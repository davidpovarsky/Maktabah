#!/usr/bin/env python3
"""Compile the complete original result model with exact original dependencies."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

INPUTS = [
    ("Source/Features/Search/Models/SearchResultItem.swift", None),
    ("Source/Features/Search/Models/CopyableResult.swift", b"\nextension CopyableResult {"),
    ("Source/LibraryBackend/LibraryBackendModels.swift", b"\n/// A canonical reader destination:"),
    ("Source/Extensions/NSAttributedString+Archiving.swift", None),
    ("Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift", None),
    ("Tests/SearchResultIdentity/main.swift", None),
]

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    output = args.output.resolve()
    if output.exists():
        raise ValueError("Use a fresh evidence directory")
    if shutil.disk_usage(root).free < 10 * 1024**3:
        raise RuntimeError("Insufficient free capacity for the bounded component compile")
    output.mkdir(parents=True)
    sources = output / "sources"
    sources.mkdir()
    inventory, compiled = [], []
    for index, (name, boundary) in enumerate(INPUTS):
        raw = (root / name).read_bytes()
        selected = raw
        if boundary is not None:
            if raw.count(boundary) != 1:
                raise ValueError("Original declaration boundary changed: " + name)
            selected = raw[:raw.index(boundary)]
        destination = sources / (str(index) + "-" + Path(name).name)
        destination.write_bytes(selected)
        compiled.append(str(destination))
        inventory.append({
            "path": name, "bytes": len(raw), "sha256": sha(raw),
            "selection": "WHOLE_ORIGINAL_FILE" if boundary is None else "EXACT_ORIGINAL_DECLARATION_PREFIX",
            "selected_bytes": len(selected), "selected_sha256": sha(selected),
        })
    cache = root / "build/search-result-identity-module-cache"
    cache.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",
               SWIFT_MODULECACHE_PATH=str(cache), CLANG_MODULE_CACHE_PATH=str(cache))
    binary = output / "identity-checks"
    command = ["/usr/bin/nice", "-n", "15", "/usr/bin/xcrun", "swiftc",
               "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", "-module-cache-path", str(cache),
               *compiled, "-o", str(binary)]
    record = {
        "schema": "otzaria.search-result-identity-component/1",
        "scope": "COMPLETE_ORIGINAL_MODEL_WITH_EXACT_ORIGINAL_DECLARATIONS_NO_APP_ACCEPTANCE",
        "source": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
        "started": now(), "command": command, "inputs": inventory,
        "runner_sha256": sha(Path(__file__).read_bytes()),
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
            run = subprocess.run([str(binary)], env=env, cwd=root, stdout=out, stderr=err, timeout=30)
        code = run.returncode
        record["native_exit_code"] = code
        record["native_result"] = json.loads((output / "run.stdout.json").read_bytes())
    record["finished"] = now()
    record["state"] = "PASS" if code == 0 else "FAILED"
    record["evidence"] = {
        p.name: {"bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
        for p in output.iterdir() if p.is_file() and p.name != "RESULT.json"
    }
    for row in inventory:
        if sha((root / row["path"]).read_bytes()) != row["sha256"]:
            raise RuntimeError("Input changed during component validation")
    (output / "RESULT.json").write_text(json.dumps(record, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"state": record["state"], "compiler_exit_code": build.returncode,
                      "native_exit_code": record.get("native_exit_code"),
                      "result": str(output / "RESULT.json"),
                      "native_result": record.get("native_result")}, sort_keys=True))
    return code

if __name__ == "__main__":
    sys.exit(main())
