#!/usr/bin/env python3
"""Fresh full-v40 Study composition only; reuse the passed natural-target gate."""
from pathlib import Path
import argparse, datetime, hashlib, importlib.util, json, os, stat, subprocess, sys, tarfile, time, types
ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
HELPER = "Scripts/CI/reader-v40-natural-inspector-catalog.py"
MANIFEST = "docs/hq-integration/wave2-20261127/reader/natural-inspector-targets/TORAH_INSPECTOR_CORE_CANONICAL_BLOBS.json"
HOST = "docs/hq-integration/wave2-20261127/reader/FullV40InspectorNaturalTargets.swift"
TAR = "Tests/HQ/study-layout/full-v40-preparation/full-v40-pinned-review.tar.gz"
PRIOR = "docs/hq-integration/full-v40-original-service-20261130/full-v40-service-catalog-86d319e6-attempt3/RESULT.json"
DB_SHA = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
CORE_COMMIT = "23db0f84e88d9ee9c7053c49de86903fc7bb5785"
CORE_TREE = "39941eb7cebab6cf834c206c4317295b9c30761a"
ZSTD_SHA = "91b46027de259efcb7c77c3fd1c482304912d501edf360d1364c9f346bc80ad7"

def require(value, message):
    if not value:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def bounded(path, maximum):
    require(path.is_file() and not path.is_symlink(), "Require a regular original input: " + str(path))
    require(path.stat().st_size <= maximum, "Input exceeds its complete-file limit")
    data = path.read_bytes()
    require(len(data) <= maximum, "Input grew beyond its limit")
    return data

def bounded_json(path, maximum):
    return json.loads(bounded(path, maximum))

def head():
    return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()

def tracked(path):
    """Use exact tracked bytes even where the isolated checkout is sparse."""
    return subprocess.check_output(["git", "show", "HEAD:" + path], cwd=ROOT, timeout=20)

def write_new(path, data):
    with path.open("xb") as output:
        output.write(data)

def write_json(path, value):
    write_new(path, (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())

def witness(data):
    return {"bytes": len(data), "sha256": sha(data)}

def identity(path):
    value = path.stat()
    require(stat.S_ISREG(value.st_mode) and not path.is_symlink(), "Database must be the actual regular immutable file")
    return {"device": value.st_dev, "inode": value.st_ino, "bytes": value.st_size,
            "mtimeNs": value.st_mtime_ns, "ctimeNs": value.st_ctime_ns}

def load_helper(path):
    spec = importlib.util.spec_from_file_location("original_v40_natural_catalog", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

def prepare(args, out):
    require(not out.exists(), "Preserve every existing preparation and run")
    out.mkdir(parents=True)
    inputs = out / "inputs"
    inputs.mkdir()
    helper_bytes = tracked(HELPER)
    require(sha(helper_bytes) == "9119a6201cb7d148957cd2d64fba4846ef0bed24afca2ee49f0313743f2b44af",
            "Original canonical Core qualification helper changed")
    write_new(inputs / "original-v40-catalog.py", helper_bytes)
    helper = load_helper(inputs / "original-v40-catalog.py")
    require(helper.CORE_COMMIT == CORE_COMMIT and helper.CORE_TREE == CORE_TREE, "Original Core pin changed")
    manifest_bytes = tracked(MANIFEST)
    require(sha(manifest_bytes) == "970998c728f6096054c0005aa93ef5c23a299c341b48052d47588fdb707f47e4",
            "Original canonical Core manifest changed")
    write_new(inputs / "CORE-MANIFEST.json", manifest_bytes)
    repository = args.core_repository.resolve(strict=True)
    require(subprocess.check_output(["git", "show", "-s", "--format=%T", CORE_COMMIT],
            cwd=repository, text=True, timeout=10).strip() == CORE_TREE, "Canonical original Git tree is unavailable")
    core = inputs / "TorahInspectorCore"
    core.mkdir()
    manifest = json.loads(manifest_bytes)
    for relative in sorted(manifest["sources"]):
        data = subprocess.check_output(["git", "show", CORE_COMMIT + ":" + relative], cwd=repository, timeout=10)
        write_new(core / Path(relative).name, data)
    facade = types.SimpleNamespace(bounded_json=bounded_json, bounded_read=bounded)
    qualified = helper.qualified_core_sources(facade, core, inputs / "CORE-MANIFEST.json")

    production = list(helper.SOURCE_PATHS) + ["Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift"]
    require(len(production) == len(set(production)), "Production inputs must be unique")
    source_bindings = {}
    for relative in production:
        data = tracked(relative)
        if (ROOT / relative).exists():
            require((ROOT / relative).read_bytes() == data, "An active product edit cannot enter this frozen component input")
        write_new(inputs / Path(relative).name, data)
        source_bindings[relative] = witness(data)
    require(source_bindings["Source/Otzaria/Reading/OtzariaLineSourcesService.swift"]["sha256"]
            == "3b28decbdc582787d6f5b5a9c313e99bb997e9854f96adbf8e005b6d73b0a361",
            "Original anchored SQL source changed; retained SQL must be reviewed before execution")
    original_host = tracked(HOST)
    require(sha(original_host) == "d8c92dbfe2c5daac1356da1651b82ba3ec2e8338691f2c40f309edf2f2595bb3",
            "Original standalone host boundary changed")
    marker = b"private struct NaturalTargetError:"
    require(original_host.count(marker) == 1, "Original host boundary must remain exact")
    host_boundary = original_host[:original_host.index(marker)]
    write_new(inputs / "OriginalStudyHostBoundary.swift", host_boundary)
    fixture = bounded(HERE / "StudyV40HydrationChecks.swift", 128 * 1024)
    write_new(inputs / "StudyV40HydrationChecks.swift", fixture)
    tar_bytes = tracked(TAR)
    import io
    with tarfile.open(fileobj=io.BytesIO(tar_bytes), mode="r:gz") as archive:
        selected = ["complete-pinned-workloads.json", "bounded-long-targets/RESULT.json"]
        extracted = {}
        for name in selected:
            member = archive.getmember(name)
            require(member.isfile() and member.size < 8 * 1024 * 1024, "Retain complete bounded regular input members")
            data = archive.extractfile(member).read()
            filename = "complete-pinned-workloads.json" if name == selected[0] else "long-targets.json"
            write_new(inputs / filename, data)
            extracted[name] = witness(data)
    require(extracted["complete-pinned-workloads.json"]["sha256"]
            == "1eb82b9e8fd1b8d3a16ea274181da4f1331ce7b338557b64d6cec13874471fa1",
            "Complete original independent SQL workload changed")
    prior_bytes = tracked(PRIOR)
    prior = json.loads(prior_bytes)
    require(sha(prior_bytes) == "8bf9242bf4949c6e9d97082fc271c98a1091308220aaa95ea9bbd4337a6eabea"
            and prior["status"] == "PASS_ORIGINAL_SWIFT_SERVICE_AND_CORE_STAGED_SOURCE_ONLY",
            "Reuse the actual passed natural-target receipt; do not replace it")
    write_new(inputs / "REUSED-NATURAL-TARGET-RESULT.json", prior_bytes)
    prepared = {"schema": "otzaria.study-v40-hydration/1", "status": "PREPARED_NOT_EXECUTED",
        "at": now(), "head": head(), "productionInputs": source_bindings,
        "helper": witness(helper_bytes), "coreManifest": witness(manifest_bytes),
        "coreRepositoryReadOnly": str(repository), "coreCommit": CORE_COMMIT, "coreTree": CORE_TREE,
        "qualifiedCoreSources": {p.name: witness(p.read_bytes()) for p in qualified},
        "hostBoundary": {"original": HOST, "originalSHA256": sha(original_host), "startByte": 0,
            "endByte": len(host_boundary), **witness(host_boundary),
            "scope": "Exact original database lifetime/category DTO/no-op logging host, no query injection"},
        "fixture": witness(fixture), "driver": witness(Path(__file__).read_bytes()),
        "archive": {"path": TAR, **witness(tar_bytes)}, "extracted": extracted,
        "priorGateReused": {"path": PRIOR, **witness(prior_bytes), "status": prior["status"],
            "scope": prior["scope"], "rerun": False},
        "nativeExecution": False, "originalIOSBridgeExecuted": False, "nativeUIExecuted": False}
    write_json(out / "PREPARATION.json", prepared)
    print(json.dumps({"status": prepared["status"], "out": str(out),
        "productionFiles": len(production), "qualifiedCoreFiles": len(qualified),
        "priorGateReused": prepared["priorGateReused"], "head": prepared["head"]}))

def execute(args, out):
    require((out / "PREPARATION.json").is_file() and not (out / "RESULT.json").exists(),
            "Execute one previously prepared exact packet once")
    prepared = bounded_json(out / "PREPARATION.json", 128 * 1024)
    inputs = out / "inputs"
    record = {"schema": prepared["schema"], "started": now(), "executionHead": head(),
        "preparationSHA256": sha((out / "PREPARATION.json").read_bytes()),
        "scope": "portable original SQLite anchored metadata, static mapper and current Study repository composition",
        "originalIOSBridgeExecuted": False, "nativeUIExecuted": False,
        "physicalDeviceExecuted": False, "performanceAcceptance": False, "priorNaturalGateRerun": False}
    try:
        require(witness(Path(__file__).read_bytes()) == prepared["driver"], "Prepared driver changed")
        require(witness((HERE / "StudyV40HydrationChecks.swift").read_bytes()) == prepared["fixture"], "Prepared fixture changed")
        for relative, expected in prepared["productionInputs"].items():
            require(witness(tracked(relative)) == expected
                    and witness((inputs / Path(relative).name).read_bytes()) == expected,
                    "A prepared product input changed")
            if (ROOT / relative).exists():
                require(witness((ROOT / relative).read_bytes()) == expected, "A live product input changed")
        require(witness((inputs / "StudyV40HydrationChecks.swift").read_bytes()) == prepared["fixture"], "Staged fixture changed")
        require(witness((inputs / "OriginalStudyHostBoundary.swift").read_bytes())
                == {k: prepared["hostBoundary"][k] for k in ["bytes", "sha256"]}, "Original host boundary changed")
        require(witness((inputs / "original-v40-catalog.py").read_bytes()) == prepared["helper"], "Original qualifier changed")
        require(witness((inputs / "CORE-MANIFEST.json").read_bytes()) == prepared["coreManifest"], "Original canonical manifest changed")
        helper = load_helper(inputs / "original-v40-catalog.py")
        facade = types.SimpleNamespace(bounded_json=bounded_json, bounded_read=bounded)
        qualified = helper.qualified_core_sources(facade, inputs / "TorahInspectorCore", inputs / "CORE-MANIFEST.json")
        for original, name in [("complete-pinned-workloads.json", "complete-pinned-workloads.json"),
                              ("bounded-long-targets/RESULT.json", "long-targets.json")]:
            require(witness((inputs / name).read_bytes()) == prepared["extracted"][original], "Original SQL/text witness changed")
        database = args.database.resolve(strict=True)
        before = identity(database)
        require(before["bytes"] == 4355063808, "Require the full original v40 database")
        hash_started = time.monotonic()
        digest = hashlib.sha256()
        with database.open("rb") as handle:
            while block := handle.read(8 * 1024 * 1024):
                digest.update(block)
        require(digest.hexdigest() == DB_SHA and identity(database) == before, "Fresh complete corpus admission failed")
        record["database"] = {"path": str(database), "before": before, "sha256": digest.hexdigest(),
            "freshFullHashSeconds": time.monotonic() - hash_started}
        zstd = args.zstd.resolve(strict=True)
        zstd_witness = witness(bounded(zstd, 8 * 1024 * 1024))
        require(zstd_witness["sha256"] == ZSTD_SHA, "Actual current native ZSTD library changed")
        record["zstd"] = {"path": str(zstd), **zstd_witness, "scope": "actual native component dependency, not app SDK qualification"}
        swift = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
        record["swiftVersion"] = subprocess.check_output([swift, "--version"], text=True).strip()
        record["sdk"] = sdk
        flags = [swift, "-parse-as-library", "-swift-version", "6", "-Xfrontend", "-strict-concurrency=complete",
                 "-O", "-sdk", sdk, "-module-cache-path", str(out / "module-cache")]
        core_library = out / "libTorahInspectorCore.dylib"
        core_command = flags + ["-emit-module", "-emit-library", "-module-name", "TorahInspectorCore",
            *map(str, qualified), "-emit-module-path", str(out / "TorahInspectorCore.swiftmodule"),
            "-Xlinker", "-install_name", "-Xlinker", str(core_library), "-o", str(core_library)]
        binary = out / "study-v40-checks"
        command = flags + ["-I", str(out), "-L", str(out), "-lTorahInspectorCore",
            str(zstd), "-Xlinker", "-rpath", "-Xlinker", str(zstd.parent),
            *[str(inputs / Path(relative).name) for relative in prepared["productionInputs"]],
            str(inputs / "OriginalStudyHostBoundary.swift"), str(inputs / "StudyV40HydrationChecks.swift"), "-o", str(binary)]
        record["commands"] = []
        for label, argv, bound in [("compile-core", core_command, 120), ("compile-component", command, 240)]:
            start = time.monotonic()
            with (out / (label + ".stdout")).open("xb") as so, (out / (label + ".stderr")).open("xb") as se:
                result = subprocess.run(argv, stdout=so, stderr=se, timeout=bound, cwd=ROOT)
            record["commands"].append({"label": label, "argv": argv, "exit": result.returncode, "seconds": time.monotonic() - start})
            require(result.returncode == 0, label + " failed; retain original compiler output")
        uri = database.as_uri() + "?mode=ro&immutable=1"
        argv = ["/usr/bin/time", "-l", str(binary), uri, str(inputs / "complete-pinned-workloads.json"),
                str(inputs / "long-targets.json"), str(out)]
        start = time.monotonic()
        with (out / "run.stdout").open("xb") as so, (out / "run.stderr").open("xb") as se:
            result = subprocess.run(argv, stdout=so, stderr=se, timeout=300, cwd=ROOT)
        record["commands"].append({"label": "run-component", "argv": argv,
            "exit": result.returncode, "seconds": time.monotonic() - start})
        record["database"]["after"] = identity(database)
        require(record["database"]["after"] == before, "Actual corpus identity changed during the component run")
        require(witness(zstd.read_bytes()) == zstd_witness, "Native linked ZSTD changed during execution")
        record["observation"] = bounded_json(out / "OBSERVATION.json", 128 * 1024) if (out / "OBSERVATION.json").exists() else None
        require(result.returncode == 0 and record["observation"] and record["observation"]["status"] == "PASS", "Native component assertions failed")
        record["status"] = "PASS_PORTABLE_ORIGINAL_STUDY_COMPOSITION"
    except Exception as error:
        record["status"] = "FAIL"
        record["error"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        record["productionInputsUnchangedAfter"] = all(witness((inputs / Path(relative).name).read_bytes()) == expected
            for relative, expected in prepared["productionInputs"].items())
        if not record["productionInputsUnchangedAfter"]:
            record["status"] = "FAIL"
            record["sourceIntegrityFailure"] = "A compiled production input changed"
        record["finished"] = now()
        write_json(out / "RESULT.json", record)
    print(json.dumps({k: record.get(k) for k in ["status", "error", "observation", "commands"]}, ensure_ascii=False))
    return 0 if record["status"] == "PASS_PORTABLE_ORIGINAL_STUDY_COMPOSITION" else 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--core-repository", type=Path)
    parser.add_argument("--database", type=Path)
    parser.add_argument("--zstd", type=Path, default=Path("/opt/homebrew/lib/libzstd.dylib"))
    args = parser.parse_args()
    if args.prepare_only:
        require(args.core_repository is not None, "Preparation requires the original Core Git object repository")
        prepare(args, args.output.resolve())
        return 0
    require(args.database is not None, "Execution requires the actual canonical database")
    return execute(args, args.output.resolve())

if __name__ == "__main__":
    sys.dont_write_bytecode = True
    raise SystemExit(main())
