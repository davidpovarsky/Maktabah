#!/usr/bin/env python3
"""Build a deterministic, source-pinned capsule without changing product files."""
import argparse
import gzip
import hashlib
import io
import json
import pathlib
import subprocess
import tarfile

REVISION = "c155e91ebc164a2fa1cc962bbef483f7d1a19999"
DIAGNOSIS = "9cd6e1d5e853317c498364fd1751290e91d4933f"
SCOPE = "otz-pro02-lock-qa-20261201"


def fingerprint(data):
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def json_bytes(value):
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()


def git(repo, *args):
    result = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors="replace"))
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--label", default="capsule-27fa-v1")
    args = parser.parse_args()
    assert args.label.startswith("capsule-27fa-") and all(c.isalnum() or c in "-_" for c in args.label)
    owned = pathlib.Path(__file__).resolve().parent
    repo = owned.parents[2]
    inputs = json.loads((owned / "INPUTS.json").read_text())
    assert inputs["source_commit"] == REVISION
    files = {name: (owned / name).read_bytes() for name in [
        "LockProbe.swift", "run_darwin.py", "package_capsule.py", "INPUTS.json",
        "SOURCE-CALLERS.json", "README.md"
    ]}
    for entry in inputs["files"]:
        data = git(repo, "show", REVISION + ":" + entry["path"])
        assert fingerprint(data) == {"bytes": entry["bytes"], "sha256": entry["sha256"]}, entry["path"]
        files["inputs/" + entry["path"]] = data
    storage = files["inputs/Source/Otzaria/Storage/ITorahSharedContainer.swift"]
    lock = storage[storage.index(b"enum ITorahStorageLock {"):]
    assert fingerprint(lock) == inputs["lock_enum"]
    callers = json.loads(files["SOURCE-CALLERS.json"])
    for path, expected in callers["files"].items():
        assert fingerprint(git(repo, "show", REVISION + ":" + path)) == expected, path
    report_root = "docs/hq-integration/otz-pro02-library-20261201/migration-interruption/"
    files["LOCK-CALLGRAPH.md"] = git(repo, "show", DIAGNOSIS + ":" + report_root + "LOCK-CALLGRAPH.md")
    files["CALLS.txt"] = git(repo, "show", DIAGNOSIS + ":" + report_root + "READONLY-DISCOVERY.txt")
    manifest = {"source_commit": REVISION, "diagnosis_commit": DIAGNOSIS,
                "files": {path: fingerprint(data) for path, data in sorted(files.items())}}
    files["CAPSULE-MANIFEST.json"] = json_bytes(manifest)
    base = repo / "build" / SCOPE
    base.mkdir(parents=True, exist_ok=True)
    destination = base / args.label
    archive = base / (args.label + ".tar.gz")
    receipt = base / (args.label + ".receipt.json")
    assert not destination.exists() and not archive.exists() and not receipt.exists()
    destination.mkdir(mode=0o700)
    for relative, data in sorted(files.items()):
        path = destination / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as stream:
            stream.write(data)
    with archive.open("xb") as raw:
        with gzip.GzipFile(fileobj=raw, mode="wb", filename="", mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode="w", format=tarfile.PAX_FORMAT) as bundle:
                for relative, data in sorted(files.items()):
                    item = tarfile.TarInfo("otz-pro02-lock-qa-27fa/" + relative)
                    item.size = len(data)
                    item.mode = 0o644
                    item.mtime = item.uid = item.gid = 0
                    item.uname = item.gname = ""
                    bundle.addfile(item, io.BytesIO(data))
    report = {
        "source_commit": REVISION,
        "preparation_worktree_head": git(repo, "rev-parse", "HEAD").decode().strip(),
        "capsule_directory": str(destination), "archive": str(archive),
        "archive_fingerprint": fingerprint(archive.read_bytes()),
        "capsule_manifest": fingerprint(files["CAPSULE-MANIFEST.json"]),
        "lock_probe": fingerprint(files["LockProbe.swift"]),
        "runner": fingerprint(files["run_darwin.py"]),
        "packer": fingerprint(files["package_capsule.py"]),
        "compiled_input_files": inputs["files"],
        "lock_enum": inputs["lock_enum"],
        "darwin_runtime_executed": False
    }
    receipt.write_bytes(json_bytes(report))
    print(json.dumps(report, ensure_ascii=False))


if __name__ == "__main__":
    main()
