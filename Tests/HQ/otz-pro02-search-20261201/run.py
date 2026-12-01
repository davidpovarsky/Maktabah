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

def run(inputs, output, compiler, variant, jobs):
    inputs, output = pathlib.Path(inputs).resolve(), pathlib.Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    manifest = json.loads((inputs / "INPUTS.json").read_text())
    for entry in manifest["inputs"]:
        data = (inputs / entry["staged"]).read_bytes()
        assert digest(data) == entry["sha256"] and len(data) == entry["bytes"], entry
    variants = ("baseline", "candidate") if variant == "both" else (variant,)
    result = {"manifest_sha256": digest((inputs / "INPUTS.json").read_bytes()),
              "runner_sha256": digest(pathlib.Path(__file__).read_bytes()),
              "scope": manifest["scope"], "selected_variants": list(variants),
              "compiler_jobs": jobs, "runs": {}}
    def invoke(argv, timeout):
        try:
            completed = subprocess.run(argv, text=True, capture_output=True, timeout=timeout)
            return completed.returncode, completed.stdout, completed.stderr, "completed"
        except subprocess.TimeoutExpired as error:
            decode = lambda value: value.decode(errors="replace") if isinstance(value, bytes) else (value or "")
            return None, decode(error.stdout), decode(error.stderr) + "\nRunner timeout after " + str(timeout) + " seconds\n", "timeout"
        except OSError as error:
            return None, "", str(error) + "\n", "not_started"
    version_exit, version_stdout, version_stderr, version_status = invoke([compiler, "--version"], 30)
    (output / "toolchain.txt").write_text(version_stdout + version_stderr)
    result.update({"toolchain": version_stdout.strip(), "toolchain_exit": version_exit, "toolchain_status": version_status})
    (output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    if version_exit != 0:
        print(json.dumps({"toolchain_status": version_status, "toolchain_exit": version_exit}))
        return 1
    for variant in variants:
        dest = output / variant
        dest.mkdir()
        argv = [compiler, "-j", str(jobs), "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors", "-parse-as-library",
                "-module-cache-path", str(dest / "ModuleCache")]
        if variant == "candidate":
            argv += ["-D", "CANDIDATE"]
        argv += [str(p) for p in sorted((inputs / variant).glob("*.swift"))]
        argv += ["-o", str(dest / "regression")]
        compile_exit, compile_stdout, compile_stderr, compile_status = invoke(argv, 180)
        (dest / "compile.stdout").write_text(compile_stdout)
        (dest / "compile.stderr").write_text(compile_stderr)
        row = {"compile_argv": argv, "compile_exit": compile_exit, "compile_status": compile_status}
        if compile_exit == 0:
            run_exit, run_stdout, run_stderr, run_status = invoke([str(dest / "regression")], 45)
            (dest / "run.stdout").write_text(run_stdout)
            (dest / "run.stderr").write_text(run_stderr)
            row.update({"run_exit": run_exit, "run_status": run_status, "binary_sha256": digest((dest / "regression").read_bytes())})
            output_text = run_stdout
            if "\nSUMMARY " in output_text:
                checks = json.loads(output_text.split("\nSUMMARY ", 1)[0])
                row["checks"] = checks
                row["passed"] = sum(c["passed"] for c in checks)
                row["failed"] = len(checks) - row["passed"]
        result["runs"][variant] = row
        (output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
        print(json.dumps({"variant": variant, "compile_exit": row["compile_exit"], "run_exit": row.get("run_exit"), "passed": row.get("passed"), "failed": row.get("failed")}))
    expected_exit = {"baseline": 1, "candidate": 0}
    return 0 if all(result["runs"][name].get("run_exit") == expected_exit[name] for name in variants) else 1

parser = argparse.ArgumentParser()
sub = parser.add_subparsers(dest="command", required=True)
s = sub.add_parser("stage")
s.add_argument("--repo", required=True)
s.add_argument("--out", required=True)
r = sub.add_parser("run")
r.add_argument("--inputs", required=True)
r.add_argument("--output", required=True)
r.add_argument("--swiftc", default="swiftc")
r.add_argument("--variant", choices=("both", "baseline", "candidate"), default="both",
               help="Run only the requested variant when the other result is already preserved.")
r.add_argument("--jobs", type=int, choices=range(1, 9), default=1,
               help="Maximum Swift compiler driver jobs (default: 1).")
args = parser.parse_args()
if args.command == "stage":
    stage(args.repo, args.out)
else:
    sys.exit(run(args.inputs, args.output, args.swiftc, args.variant, args.jobs))
