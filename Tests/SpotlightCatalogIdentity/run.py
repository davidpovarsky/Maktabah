#!/usr/bin/env python3
"""Compile complete original Spotlight production files on macOS; no packages."""
import argparse, datetime, hashlib, json, os, pathlib, platform, subprocess, sys, time

PRODUCTS = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryIdentity.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightCatalogProjection.swift",
]
CASE = "Tests/SpotlightCatalogIdentity/Cases.swift"
def sha(data): return hashlib.sha256(data).hexdigest()
def blob(data): return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=pathlib.Path, required=True)
    parser.add_argument("--evidence-dir", type=pathlib.Path, required=True)
    parser.add_argument("--base", required=True)
    parser.add_argument("--compare-baseline", type=pathlib.Path)
    args = parser.parse_args()
    if sys.platform != "darwin":
        raise SystemExit("This control requires actual Apple Foundation/CryptoKit; no substitute framework is provided.")
    out = args.evidence_dir.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"; inputs.mkdir()
    records = []
    for name in PRODUCTS + [CASE]:
        data = (args.source_root / name).read_bytes()
        target = inputs / pathlib.Path(name).name
        target.write_bytes(data)
        records.append({"path": name, "bytes": len(data), "sha256": sha(data), "gitBlob": blob(data)})
    (out / "INPUTS.json").write_text(json.dumps({"base": args.base, "files": records}, indent=2) + "\n")
    swift = subprocess.check_output(["/usr/bin/xcrun", "--find", "swiftc"], text=True).strip()
    sdk = subprocess.check_output(["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    version = subprocess.check_output([swift, "--version"], text=True)
    (out / "toolchain.txt").write_text(version + "sdk=" + sdk + "\n")
    command = [swift, "-swift-version", "6", "-warnings-as-errors", "-parse-as-library",
               "-target", platform.machine() + "-apple-macos15.0", "-sdk", sdk,
               "-module-cache-path", str(out.parent / "module-cache"),
               *[str(inputs / pathlib.Path(item).name) for item in PRODUCTS + [CASE]],
               "-o", str(out / "acceptance")]
    result = {"base": args.base, "startedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "scope": "original complete Spotlight projection/identity/models/display policy; no OS or app run",
              "command": command, "nativeOSRuntimeExecuted": False,
              "host": {"system": platform.system(), "machine": platform.machine(), "release": platform.release()},
              "inputManifestSHA256": sha((out / "INPUTS.json").read_bytes())}
    (out / "STARTED.json").write_text(json.dumps(result, indent=2) + "\n")
    started = time.monotonic()
    try:
        compiled = subprocess.run(command, capture_output=True, text=True, timeout=60)
        (out / "compile.log").write_text(compiled.stdout + compiled.stderr)
        result["compileExit"] = compiled.returncode
        result["compileSeconds"] = round(time.monotonic() - started, 3)
        if compiled.returncode == 0:
            runtime = subprocess.run([str(out / "acceptance")], capture_output=True, text=True, timeout=15)
            (out / "cases.json").write_text(runtime.stdout)
            (out / "runtime.stderr").write_text(runtime.stderr)
            result["runtimeExit"] = runtime.returncode
            checks = json.loads(runtime.stdout)
            result["passed"] = checks["passed"]; result["failed"] = checks["failed"]
            if args.compare_baseline:
                baseline = json.loads((args.compare_baseline / "cases.json").read_text())
                baseline_inputs = json.loads((args.compare_baseline / "INPUTS.json").read_text())
                actual = {item["path"]: item["sha256"] for item in records}
                before = {item["path"]: item["sha256"] for item in baseline_inputs["files"]}
                changed = [path for path in actual if actual[path] != before[path]]
                result["onlyChangedTestInput"] = changed
                result["unchangedEncodedProjection"] = baseline["unchangedProjection"] == checks["unchangedProjection"]
                if changed != [PRODUCTS[2]] or not result["unchangedEncodedProjection"]:
                    raise RuntimeError("baseline/fixed input or encoded-projection boundary changed")
            result["finishedAt"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    except Exception as error:
        result["controllerError"] = str(error)
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    return 0 if result.get("compileExit") == 0 and result.get("runtimeExit") == 0 and not result.get("controllerError") else 1
if __name__ == "__main__": raise SystemExit(main())
