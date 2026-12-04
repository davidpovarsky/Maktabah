#!/usr/bin/env python3
"""Private sequential original zstd 1.5.7 setup; never resolves a package.

Inputs are the exact 74-file snapshot of the application's pinned f8745da6
revision. Its Package.swift declares the four source directories and GNU11.
No optional feature macro is changed. arm64/macOS15, O0/debug information and
PIC are explicit component-build settings, not a claim to reproduce an App
binary. All 31 original C/assembly units are compiled sequentially and archived
once; both Swift phases must bind that same archive and complete source manifest.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

PIN = "f8745da6ff1ad1e7bab384bd1f9d742439278e99"
MANIFEST_SHA = "8c04744f44692769db52d10e88622664e63e28f746eef2e71943ec7bab2198fe"
sha = lambda b: hashlib.sha256(b).hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--snapshot", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--plan-only", action="store_true")
    args = p.parse_args()
    snapshot, out = args.snapshot.resolve(), args.out.resolve()
    raw = (snapshot / "MANIFEST.json").read_bytes()
    assert sha(raw) == MANIFEST_SHA
    manifest = json.loads(raw)
    assert manifest["pin"] == PIN and len(manifest["entries"]) == 74
    root = snapshot / "source"
    for row in manifest["entries"]:
        b = (root / row["path"]).read_bytes()
        assert sha(b) == row["sha256"] and len(b) == row["bytes"]
        assert hashlib.sha1(b"blob " + str(len(b)).encode() + b"\0" + b).hexdigest() == row["blob"]
    sources = manifest["compile_sources"]
    assert len(sources) == 31
    assert sources == [r["path"] for r in manifest["entries"] if Path(r["path"]).suffix in (".c", ".S")]
    assert all(Path(s).parts[1] in ("common", "compress", "decompress", "dictBuilder") for s in sources)
    for name in ("clang", "ar"):
        assert sha(Path(manifest["tools"][name]["path"]).read_bytes()) == manifest["tools"][name]["sha256"]
    clang = manifest["tools"]["clang"]["path"]
    archive_tool = manifest["tools"]["ar"]["path"]
    archive = out / "libzstd-original-1.5.7.a"
    commands, objects = [], []
    for i, source in enumerate(sources):
        obj = out / "objects" / (f"{i:02d}-" + Path(source).name + ".o")
        objects.append(str(obj))
        flags = ["-std=gnu11"] if source.endswith(".c") else []
        command = [clang, "-target", "arm64-apple-macos15.0", "-isysroot", manifest["sdk"],
                   "-O0", "-g", "-fPIC", *flags, "-I", str(root / "lib"), "-c", str(root / source), "-o", str(obj)]
        commands.append({"label": f"compile-{i:02d}", "source": source, "argv": command, "timeout_seconds": 45})
    commands.append({"label": "archive", "argv": [archive_tool, "rcs", str(archive), *objects], "timeout_seconds": 30})
    plan = {"pin": PIN, "source_manifest_sha256": MANIFEST_SHA, "snapshot": str(snapshot),
            "out": str(out), "commands": commands, "total_budget_seconds": 240,
            "parallelism": 1, "feature_defines_added": [], "source_transformations": [],
            "compiler_settings": "Original GNU11 and lib include root; explicit arm64/macOS15 O0 debug/PIC component build; original .S preprocessor guard retained.",
            "limits": __doc__}
    if args.plan_only:
        print(json.dumps(plan, indent=2))
        return 0
    out.mkdir(parents=True, exist_ok=False)
    (out / "objects").mkdir()
    (out / "PLAN.json").write_text(json.dumps(plan, indent=2) + "\n")
    (out / "builder.py").write_bytes(Path(__file__).read_bytes())
    started = time.monotonic()
    results = []
    for step in commands:
        remaining = 240 - (time.monotonic() - started)
        if remaining <= 0:
            results.append({"label": step["label"], "exit": 124, "not_started": "Total dependency budget exhausted"})
            break
        record = dict(step)
        try:
            p = subprocess.run(step["argv"], capture_output=True, timeout=min(step["timeout_seconds"], remaining))
            stdout, stderr, code = p.stdout, p.stderr, p.returncode
        except subprocess.TimeoutExpired as error:
            stdout, stderr, code = error.stdout or b"", error.stderr or b"", 124
            record["timed_out"] = True
        except OSError as error:
            stdout, stderr, code = b"", repr(error).encode(), 125
            record["spawn_error"] = repr(error)
        (out / (step["label"] + ".stdout")).write_bytes(stdout)
        (out / (step["label"] + ".stderr")).write_bytes(stderr)
        record.update(exit=code, stdout_sha256=sha(stdout), stderr_sha256=sha(stderr))
        results.append(record)
        if code != 0:
            break
    inputs_unchanged = all(sha((root / r["path"]).read_bytes()) == r["sha256"] for r in manifest["entries"])
    success = len(results) == len(commands) and all(r["exit"] == 0 for r in results) and inputs_unchanged and archive.is_file()
    result = {"pin": PIN, "source_manifest_sha256": MANIFEST_SHA, "commands": results,
              "source_inputs_unchanged_after": inputs_unchanged, "elapsed_seconds": time.monotonic() - started,
              "archive": str(archive), "archive_sha256": sha(archive.read_bytes()) if archive.is_file() else None,
              "archive_bytes": archive.stat().st_size if archive.is_file() else None,
              "objects": {str(Path(s).relative_to(out)): sha(Path(s).read_bytes()) for s in objects if Path(s).is_file()},
              "builder_sha256": sha(Path(__file__).read_bytes()), "exit": 0 if success else 1}
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: v for k, v in result.items() if k not in ("commands", "objects")}, indent=2))
    return result["exit"]


if __name__ == "__main__":
    raise SystemExit(main())
