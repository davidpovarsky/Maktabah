#!/usr/bin/env python3
"""Restore immutable retained-editor packets without changing their accepted inputs.

Only source bytes and metadata are materialized. This helper never starts a
compiler or runs a component suite. Pass the restored directory to the unchanged
original driver with its existing --inputs argument and normal native admission.
"""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat

def digest(data):
    return hashlib.sha256(data).hexdigest()

def relative_file(root, raw):
    part = Path(raw)
    if part.is_absolute() or not part.parts or any(p in (".", "..") for p in part.parts):
        raise ValueError("Non-relative input path")
    path = root / part
    current = root
    for item in part.parts:
        current = current / item
        if current.is_symlink():
            raise ValueError("Input symlink is not permitted")
    return path

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--inputs", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    source = args.inputs.resolve(strict=True)
    target = args.output.absolute()
    if target.exists() or target.is_symlink():
        raise FileExistsError(target)
    manifest = source / "INPUTS.json"
    if manifest.is_symlink():
        raise ValueError("Manifest symlink is not permitted")
    manifest_bytes = manifest.read_bytes()
    packet = json.loads(manifest_bytes)
    planned = []
    seen = set()
    for item in packet["files"]:
        raw = item["path"]
        if raw in seen:
            raise ValueError("Duplicate input")
        seen.add(raw)
        original = relative_file(source, raw)
        carrier = original if original.is_file() else relative_file(source, raw + ".gz")
        if not carrier.is_file():
            raise FileNotFoundError(original)
        if carrier == original:
            data = carrier.read_bytes()
        else:
            with gzip.open(carrier, "rb") as stream:
                data = stream.read(item["bytes"] + 1)
        if len(data) != item["bytes"] or digest(data) != item["sha256"]:
            raise ValueError("Accepted input mismatch: " + raw)
        planned.append((raw, data, stat.S_IMODE(carrier.stat().st_mode)))
    target.mkdir(parents=True, exist_ok=False)
    for raw, data, mode in planned:
        destination = relative_file(target, raw)
        destination.parent.mkdir(parents=True, exist_ok=True)
        with destination.open("xb") as stream:
            stream.write(data)
        os.chmod(destination, mode)
        if destination.read_bytes() != data:
            raise ValueError("Readback mismatch: " + raw)
    with (target / "INPUTS.json").open("xb") as stream:
        stream.write(manifest_bytes)
    shutil.copystat(manifest, target / "INPUTS.json", follow_symlinks=False)
    print(json.dumps({"status": "RESTORED_EXACT_INPUTS", "inputs": str(source),
        "output": str(target), "files": len(planned),
        "bytes": sum(len(data) for _, data, _ in planned),
        "originalManifestSHA256": digest(manifest_bytes),
        "compilerInvoked": False, "testsReplayed": False}))

if __name__ == "__main__":
    main()
