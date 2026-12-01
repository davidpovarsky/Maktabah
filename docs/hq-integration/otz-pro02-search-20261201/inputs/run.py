#!/usr/bin/env python3
"""Stage or execute original Swift resolver regression; no product/UI substitution claims."""
import argparse, hashlib, json, pathlib, subprocess, sys, shutil

BASE = "e4982e89c08ac558dea43d34b2ff733715e50916"
SOURCE = "Source/Features/Search/ViewModel/SearchHitResolver.swift"
MODEL = "Source/Features/Search/Models/SearchResultItem.swift"
MODE = "Source/Core/SearchEngine/SearchMode.swift"
LOCATOR = "Source/LibraryBackend/LibraryBackendModels.swift"
HERE = pathlib.Path(__file__).resolve().parent

def digest(data):
    return hashlib.sha256(data).hexdigest()

def stage(repo, out):
    repo, out = pathlib.Path(repo).resolve(), pathlib.Path(out).resolve()
    out.mkdir(parents=True, exist_ok=False)
    manifest = {"base": BASE, "scope": "Original resolver and result/mode/locator types; held database and text transformation boundaries", "inputs": []}
    for variant in ("baseline", "candidate"):
        destination = out / variant
        destination.mkdir()
        for path, name in ((SOURCE, "SearchHitResolver.swift"), (MODEL, "SearchResultItem.swift"), (MODE, "SearchMode.swift"), (LOCATOR, "OriginalLocatorTypes.swift")):
            raw = subprocess.check_output(["git", "show", BASE + ":" + path], cwd=repo) if variant == "baseline" else (repo / path).read_bytes()
            data = raw
            extraction = None
            if path == LOCATOR:
                marker = b"/// A canonical reader destination:"
                assert data.count(marker) == 1
                data = data[:data.index(marker)]
                assert data.endswith(b"}\n\n")
                extraction = "Exact original prefix through TextLocator; no rewritten declaration"
            (destination / name).write_bytes(data)
            manifest["inputs"].append({"variant": variant, "source": path, "staged": variant + "/" + name, "full_source_sha256": digest(raw), "sha256": digest(data), "bytes": len(data), "extraction": extraction})
        for name in ("Boundaries.swift", "RegressionMain.swift"):
            data = (HERE / name).read_bytes()
            (destination / name).write_bytes(data)
            manifest["inputs"].append({"variant": variant, "source": "Tests/HQ/otz-pro02-search-20261201/" + name, "staged": variant + "/" + name, "sha256": digest(data), "bytes": len(data), "test_boundary": True})
    shutil.copyfile(__file__, out / "run.py")
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps({"staged": str(out), "manifest_sha256": digest((out / "INPUTS.json").read_bytes())}))

def run(inputs, output, compiler):
    inputs, output = pathlib.Path(inputs).resolve(), pathlib.Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    manifest = json.loads((inputs / "INPUTS.json").read_text())
    for entry in manifest["inputs"]:
        data = (inputs / entry["staged"]).read_bytes()
        assert digest(data) == entry["sha256"] and len(data) == entry["bytes"], entry
    version = subprocess.run([compiler, "--version"], text=True, capture_output=True)
    (output / "toolchain.txt").write_text(version.stdout + version.stderr)
    result = {"manifest_sha256": digest((inputs / "INPUTS.json").read_bytes()), "toolchain": version.stdout.strip(), "scope": manifest["scope"], "runs": {}}
    for variant in ("baseline", "candidate"):
        dest = output / variant
        dest.mkdir()
        argv = [compiler, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors", "-parse-as-library",
                "-module-cache-path", str(dest / "ModuleCache")]
        if variant == "candidate":
            argv += ["-D", "CANDIDATE"]
        argv += [str(p) for p in sorted((inputs / variant).glob("*.swift"))]
        argv += ["-o", str(dest / "regression")]
        compile_result = subprocess.run(argv, text=True, capture_output=True, timeout=180)
        (dest / "compile.stdout").write_text(compile_result.stdout)
        (dest / "compile.stderr").write_text(compile_result.stderr)
        row = {"compile_argv": argv, "compile_exit": compile_result.returncode}
        if compile_result.returncode == 0:
            execution = subprocess.run([str(dest / "regression")], text=True, capture_output=True, timeout=45)
            (dest / "run.stdout").write_text(execution.stdout)
            (dest / "run.stderr").write_text(execution.stderr)
            row.update({"run_exit": execution.returncode, "binary_sha256": digest((dest / "regression").read_bytes())})
            output_text = execution.stdout
            if "\nSUMMARY " in output_text:
                checks = json.loads(output_text.split("\nSUMMARY ", 1)[0])
                row["checks"] = checks
                row["passed"] = sum(c["passed"] for c in checks)
                row["failed"] = len(checks) - row["passed"]
        result["runs"][variant] = row
        (output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
        print(json.dumps({"variant": variant, "compile_exit": row["compile_exit"], "run_exit": row.get("run_exit"), "passed": row.get("passed"), "failed": row.get("failed")}))
    candidate = result["runs"]["candidate"]
    baseline = result["runs"]["baseline"]
    if candidate.get("run_exit") != 0 or baseline.get("run_exit") != 1:
        return 1
    return 0

parser = argparse.ArgumentParser()
sub = parser.add_subparsers(dest="command", required=True)
s = sub.add_parser("stage")
s.add_argument("--repo", required=True)
s.add_argument("--out", required=True)
r = sub.add_parser("run")
r.add_argument("--inputs", required=True)
r.add_argument("--output", required=True)
r.add_argument("--swiftc", default="swiftc")
args = parser.parse_args()
if args.command == "stage":
    stage(args.repo, args.out)
else:
    sys.exit(run(args.inputs, args.output, args.swiftc))
