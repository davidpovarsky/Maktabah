#!/usr/bin/env python3
"""Whole original Otzaria VM / Apple Combine pagination source-binding component pair.

Original repository, FFI/index, installer, database, app and UI are explicit
controlled ports. Prior engine150 and legacy updater suites are not replayed.
"""
import argparse, datetime, hashlib, json, os, pathlib, subprocess, sys, time

BASE = "ef56aa2107fa8c240929a89f9aa036d3f4750b14"
TARGET = "Source/Otzaria/Search/OtzariaTextSearchViewModel.swift"
BEFORE = "e7f64f2be16a152e909a855cd3e4afe1d6e60446b58bb1f9361822fa3a1e0332"
AFTER = "ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3"
PRODUCTS = [
    TARGET,
    "Source/Otzaria/Search/OtzariaSearchMode.swift",
    "Source/Otzaria/Search/OtzariaSearchModels.swift",
    "Source/ChavrusaText/SearchContinuation/OriginalSearchPageLedger.swift",
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
]
HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
TESTS = ["Ports.swift", "Controls.swift", "TaskAccess.swift", "CASES.json", "run_native.py"]
OBSERVATION = "Source/Otzaria/Search/OtzariaTantivySearchRepository.swift"
DEVELOPER = pathlib.Path("/Applications/Xcode_27.2.app/Contents/Developer")

def digest(data): return hashlib.sha256(data).hexdigest()
def write_json(path, value): path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
def git(*args): return subprocess.check_output(["git", "-C", str(REPO), *args], timeout=30)
def exact(path, revision): return git("show", revision + ":" + path)

def stage(out):
    out.mkdir(parents=True, exist_ok=False)
    source = git("rev-parse", "HEAD").decode().strip()
    if git("status", "--porcelain", "--untracked-files=all").strip():
        raise RuntimeError("Immutable source checkout is dirty")
    manifest = {
        "source": source, "baseline": BASE, "scope": __doc__, "inputs": [],
        "originalRepositoryExecuted": False, "fullApplicationAccepted": False,
        "compiledWholeProductFiles": PRODUCTS,
        "accessorBoundary": "Append same-file private task/cursor read accessors; no original body or access-level rewrite",
        "ports": ["repository response/observation scheduler", "index/installer/database/profile selection", "clipboard conversions"],
    }
    original = out / "original-inputs"; original.mkdir()
    accessor = (HERE / "TaskAccess.swift").read_bytes()
    for path in PRODUCTS + [OBSERVATION]:
        before = exact(path, BASE); after = exact(path, source)
        if path == TARGET:
            assert digest(before) == BEFORE and digest(after) == AFTER
        elif before != after:
            raise RuntimeError("Unexpected original closure delta: " + path)
        destination = original / path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(after)
        if path == TARGET:
            before_path = original / ("baseline-" + pathlib.Path(path).name)
            before_path.write_bytes(before)
        manifest["inputs"].append({
            "path": path, "candidateGitBlob": git("rev-parse", source + ":" + path).decode().strip(),
            "baselineGitBlob": git("rev-parse", BASE + ":" + path).decode().strip(),
            "candidateSHA256": digest(after), "baselineSHA256": digest(before),
            "candidateBytes": len(after), "baselineBytes": len(before),
            "compiledWhole": path in PRODUCTS, "identical": before == after,
        })
        if path not in PRODUCTS: continue
        for variant, data in [("baseline", before), ("candidate", after)]:
            dest = out / variant; dest.mkdir(exist_ok=True)
            compiled = data + accessor if path == TARGET else data
            (dest / pathlib.Path(path).name).write_bytes(compiled)
    manifest["tests"] = []
    for name in TESTS:
        data = (HERE / name).read_bytes()
        manifest["tests"].append({"path": str(HERE.relative_to(REPO) / name), "sha256": digest(data), "bytes": len(data)})
        (out / name).write_bytes(data)
        if name in ["Ports.swift", "Controls.swift"]:
            for variant in ["baseline", "candidate"]:
                (out / variant / name).write_bytes(data)
    manifest["generated"] = [
        {"path": str(p.relative_to(out)), "sha256": digest(p.read_bytes()), "bytes": p.stat().st_size}
        for variant in ["baseline", "candidate"] for p in sorted((out / variant).glob("*.swift"))
    ]
    write_json(out / "INPUTS.json", manifest)
    return manifest

def fingerprints(root):
    return {str(p.relative_to(root)): digest(p.read_bytes()) for p in sorted(root.rglob("*")) if p.is_file()}

def execute(out):
    out.mkdir(parents=True, exist_ok=False)
    started = time.monotonic()
    result = {"scope": __doc__, "source": git("rev-parse", "HEAD").decode().strip(), "baseline": BASE,
              "status": "preparing", "runs": {}, "source_unchanged": False,
              "fullApplicationAccepted": False, "originalRepositoryExecuted": False}
    def save(): write_json(out / "RESULT.json", result)
    def invoke(argv, dest, label, timeout, env=None):
        write_json(dest / (label + ".command.json"), argv)
        t = time.monotonic()
        try:
            p = subprocess.run(argv, cwd=REPO, capture_output=True, timeout=timeout, env=env)
            (dest / (label + ".stdout")).write_bytes(p.stdout)
            (dest / (label + ".stderr")).write_bytes(p.stderr)
            return {"exit": p.returncode, "seconds": time.monotonic() - t}
        except subprocess.TimeoutExpired as error:
            (dest / (label + ".stdout")).write_bytes(error.stdout or b"")
            (dest / (label + ".stderr")).write_bytes((error.stderr or b"") + b"\nOwned invocation timed out.\n")
            return {"exit": 124, "seconds": time.monotonic() - t, "timeout": True}
    try:
        inputs = out / "inputs"
        manifest = stage(inputs)
        before = fingerprints(inputs)
        result["inputManifestSHA256"] = digest((inputs / "INPUTS.json").read_bytes())
        result["sourceInputsBefore"] = before
        save()
        compiler = DEVELOPER / "Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
        sdk = DEVELOPER / "Platforms/MacOSX.platform/Developer/SDKs/MacOSX27.2.sdk"
        assert compiler.is_file() and sdk.is_dir()
        env = {**os.environ, "DEVELOPER_DIR": str(DEVELOPER)}
        version = subprocess.run([str(compiler), "--version"], capture_output=True, timeout=15, env=env)
        (out / "toolchain.txt").write_bytes(version.stdout + version.stderr)
        assert version.returncode == 0 and b"Apple Swift version 6.4.2" in version.stdout
        result["toolchain"] = version.stdout.decode().strip()
        result["sdk"] = str(sdk)
        result["developerDir"] = str(DEVELOPER)
        oracle = json.loads((inputs / "CASES.json").read_text())
        ids = [c["id"] for c in oracle]
        assert len(ids) == 24 and len(set(ids)) == 24
        for variant in ["baseline", "candidate"]:
            dest = out / variant; dest.mkdir()
            argv = [
                str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
                "-warnings-as-errors", "-parse-as-library", "-D", "DEBUG",
                "-target", "arm64-apple-macos15.0", "-sdk", str(sdk),
                "-module-cache-path", str(out / "module-cache"),
            ] + [str(p) for p in sorted((inputs / variant).glob("*.swift"))] + ["-o", str(dest / "controls")]
            row = {"compile": invoke(argv, dest, "compile", 180, env)}
            result["runs"][variant] = row; save()
            if row["compile"]["exit"] != 0: raise RuntimeError(variant + " compilation failed; runtime not executed")
            row["binarySHA256"] = digest((dest / "controls").read_bytes())
            runtime = dest / "runtime"
            runtime.mkdir()
            row["runtime"] = invoke([str(dest / "controls")], dest, "run", 60,
                                    {**env, "OTZ_PAGE_FIXTURE_ROOT": str(runtime)})
            if row["runtime"]["exit"] != 0:
                save(); raise RuntimeError(variant + " runtime failed")
            checks = json.loads((dest / "run.stdout").read_text())
            assert [c["id"] for c in checks] == ids, "Fixed original case list changed"
            row["cases"] = checks
            row["passed"] = sum(c["passed"] for c in checks)
            row["failed"] = len(checks) - row["passed"]
            row["assertions"] = sum(len(c["checks"]) for c in checks)
            expected = [c[variant + "Pass"] for c in oracle]
            row["matchesFixedOracle"] = [c["passed"] for c in checks] == expected
            save()
            if not row["matchesFixedOracle"]:
                raise RuntimeError(variant + " does not match fixed pre-run oracle; subsequent work held")
        result["status"] = "PASS"
    except Exception as error:
        result["status"] = "FAIL"; result["error"] = repr(error)
    finally:
        if "before" in locals():
            after = fingerprints(inputs)
            result["source_unchanged"] = before == after
            result["sourceInputCount"] = len(before)
            write_json(out / "SOURCE-AFTER.json", after)
            if before != after:
                result["status"] = "FAIL"; result["error"] = "Source input bytes changed during native execution"
        result["elapsedSeconds"] = time.monotonic() - started
        result["finishedUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        save()
    print(json.dumps({k: result.get(k) for k in ["status", "error", "source", "source_unchanged", "sourceInputCount", "elapsedSeconds"]}))
    return 0 if result["status"] == "PASS" else 1

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if args.prepare_only:
        staged = stage(args.output)
        print(json.dumps({"prepared": str(args.output), "source": staged["source"], "inputs": len(staged["inputs"])}))
    else:
        sys.exit(execute(args.output))
