#!/usr/bin/env python3
"""Compare one scoped fetchStudyText cache change with its authentic retained v40 baseline.
The portable component never grants iOS bridge/UI, app, SDK-route or device acceptance.
"""
import argparse
import gzip
import hashlib
import importlib.util
import json
import re
import shutil
import stat
import statistics
import subprocess
import sys
import time
import types
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PRODUCT = "Source/Otzaria/Reading/OtzariaLineSourcesService.swift"
DB_SHA = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
RECEIPT_SHA = "083c758ce2f07590a17e358a1a3eb75d0d8cf5b41c7c6fe435b718d9e9ac7ca3"
PREPARATION_SHA = "eb63bdc215c5a358942d321b5f4a047ed4e049d1421b31f853858e4bb9388640"
BASELINE_SHA = "3b28decbdc582787d6f5b5a9c313e99bb997e9854f96adbf8e005b6d73b0a361"
ORACLES = {
    "book-107-graph.json": "46ff7f92ccb56b15ded6b27751007316bc36bf81e23b8952c9e8cd8eb02dd77d",
    "book-107-texts.json": "34ca31062f7df18a0cf532ec9949504fa982a0c84802b989a74a92112f79273b",
    "book-6-graph.json": "c44e70bbc4227f45e2c0bb0b4acdccffcb13aa7c31e0db629201c8fa07bb6328",
    "book-6-texts.json": "f70590763bd1b608ed88b2eafb2363082f3c5fda735692d02ce7a7f8522d6380",
    "book-1-graph.json": "55199cdf49573a9f64ed71436c90e0de16a026fb0197823a15cda5cd5f9ea374",
    "book-1-texts.json": "50ac6219e36d15247c9b835896dc72d4be0e4e49e1cfb91d87683ede8cb469cd",
}
EXPECTED_OPTIMIZATIONS = {"warm read-only capability reuse", "parallel completed snapshot is reused"}

def require(value, message):
    if not value:
        raise RuntimeError(message)

def now():
    return datetime.now(timezone.utc).isoformat()

def sha(data):
    return hashlib.sha256(data).hexdigest()

def witness(data):
    return {"bytes": len(data), "sha256": sha(data)}

def bounded(path, maximum):
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= maximum,
            "Require bounded actual regular input: " + str(path))
    return path.read_bytes()

def bounded_json(path, maximum):
    return json.loads(bounded(path, maximum))

def write_new(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as handle:
        handle.write(data)

def write_json(path, value):
    write_new(path, (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode())

def head():
    return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True, timeout=10).strip()

def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def index_bindings(paths):
    raw = subprocess.check_output(["git", "ls-files", "--stage", "-z", "--", *paths], cwd=ROOT, timeout=10)
    result = {}
    for item in raw.split(b"\0"):
        if item:
            metadata, relative = item.split(b"\t", 1)
            mode, digest, stage = metadata.decode().split()
            require(stage == "0" and mode == "100644", "Only original ordinary tracked source inputs are allowed")
            result[relative.decode()] = digest
    require(set(result) == set(paths), "A production input is missing or conflicted")
    return result

def identity(path):
    value = path.stat()
    require(stat.S_ISREG(value.st_mode) and not path.is_symlink(), "Corpus must be the original regular file")
    return {"device": value.st_dev, "inode": value.st_ino, "bytes": value.st_size,
            "mtimeNs": value.st_mtime_ns, "ctimeNs": value.st_ctime_ns}

def qualify(inputs):
    path = inputs / "original-v40-catalog.py"
    require(sha(bounded(path, 128 * 1024)) == "9119a6201cb7d148957cd2d64fba4846ef0bed24afca2ee49f0313743f2b44af",
            "The unchanged original Core qualifier is required")
    manifest = inputs / "CORE-MANIFEST.json"
    require(sha(bounded(manifest, 32 * 1024)) == "970998c728f6096054c0005aa93ef5c23a299c341b48052d47588fdb707f47e4",
            "Original Core source manifest changed")
    spec = importlib.util.spec_from_file_location("retained_original_core_qualifier", path)
    helper = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(helper)
    require(helper.CORE_COMMIT == "23db0f84e88d9ee9c7053c49de86903fc7bb5785"
            and helper.CORE_TREE == "39941eb7cebab6cf834c206c4317295b9c30761a", "Original Core pin changed")
    return helper.qualified_core_sources(types.SimpleNamespace(bounded_json=bounded_json, bounded_read=bounded),
                                        inputs / "TorahInspectorCore", manifest)

def prepare(args):
    out = args.output.resolve()
    prior = args.reused_native.resolve(strict=True)
    require(not out.exists(), "Every original preparation and native attempt must be retained")
    out.mkdir(parents=True)
    inputs = out / "inputs"
    inputs.mkdir()
    receipt_bytes = bounded(prior / "RESULT.json", 128 * 1024)
    original_preparation_bytes = bounded(prior / "PREPARATION.json", 128 * 1024)
    require(sha(receipt_bytes) == RECEIPT_SHA and sha(original_preparation_bytes) == PREPARATION_SHA,
            "Reuse the published successful authentic v40 input and result packet")
    receipt = json.loads(receipt_bytes)
    original = json.loads(original_preparation_bytes)
    require(receipt["status"] == "PASS_PORTABLE_ORIGINAL_STUDY_COMPOSITION"
            and receipt["productionInputsUnchangedAfter"]
            and receipt["database"]["sha256"] == DB_SHA
            and receipt["database"]["before"] == receipt["database"]["after"], "Retained v40 pass cannot be replaced")
    write_new(inputs / "REUSED-V40-RESULT.json", receipt_bytes)
    write_new(inputs / "REUSED-V40-PREPARATION.json", original_preparation_bytes)
    production = original["productionInputs"]
    require(len(production) == 22 and PRODUCT in production, "Reuse the complete original component source composition")
    actual_index = index_bindings(list(production))
    common = {}
    for relative, expected in production.items():
        data = bounded(prior / "inputs" / Path(relative).name, 128 * 1024)
        require(witness(data) == expected, "Retained production bytes changed: " + relative)
        if relative == PRODUCT:
            require(sha(data) == BASELINE_SHA, "Require authentic pre-cache production baseline")
            write_new(inputs / "baseline" / Path(relative).name, data)
            continue
        require(actual_index[relative] == git_blob(data), "Current source differs from retained complete component: " + relative)
        if (ROOT / relative).exists():
            require((ROOT / relative).read_bytes() == data, "An active unrelated product edit is excluded")
        write_new(inputs / "common" / Path(relative).name, data)
        common[relative] = expected
    candidate = bounded(ROOT / PRODUCT, 128 * 1024)
    require(sha(candidate) != BASELINE_SHA, "The measured product gap must actually be changed")
    write_new(inputs / "candidate" / Path(PRODUCT).name, candidate)
    for name, expected in [
        ("OriginalStudyHostBoundary.swift", {k: original["hostBoundary"][k] for k in ["bytes", "sha256"]}),
        ("original-v40-catalog.py", original["helper"]),
        ("CORE-MANIFEST.json", original["coreManifest"]),
    ]:
        data = bounded(prior / "inputs" / name, 128 * 1024)
        require(witness(data) == expected, "Original host/qualification source changed")
        write_new(inputs / name, data)
    for name, expected in original["qualifiedCoreSources"].items():
        data = bounded(prior / "inputs/TorahInspectorCore" / name, 128 * 1024)
        require(witness(data) == expected, "Original Core source changed")
        write_new(inputs / "TorahInspectorCore" / name, data)
    qualified = qualify(inputs)
    require(len(qualified) == 8, "Reuse all and only the original eight Core sources")

    # Extract request inputs and complete hashes only from previously passed original outputs.
    # No graph/provider execution and no newly generated candidate oracle are involved.
    oracle_bindings, workloads = {}, []
    for book, links, requests in [(107, 100, 99), (6, 500, 456), (1, 2006, 1860)]:
        values = {}
        for kind in ["graph", "texts"]:
            name = f"book-{book}-{kind}.json"
            data = bounded(prior / name, 4 * 1024 * 1024)
            require(sha(data) == ORACLES[name], "Complete original graph/text oracle changed")
            oracle_bindings[name] = witness(data)
            values[kind] = json.loads(data)
        graph, texts = values["graph"]["links"], values["texts"]
        require(len(graph) == len(texts) == links, "Original full graph/text count changed")
        selected, seen = [], {}
        for ordinal, (link, text) in enumerate(zip(graph, texts)):
            require(link["ordinal"] == text["ordinal"] == ordinal and link["id"] == text["linkID"],
                    "Original graph/text identity changed")
            locators = tuple(link["targetLocators"])
            require(locators == tuple(segment["locator"] for segment in text["segments"]) and locators,
                    "Complete original target span changed")
            parsed = [re.fullmatch(r"otzaria\|book:(\d+)\|line:(\d+)", locator) for locator in locators]
            require(all(parsed), "Original locator cannot be replaced with a fabricated identifier")
            books = [int(value.group(1)) for value in parsed]
            lines = [int(value.group(2)) for value in parsed]
            require(len(set(books)) == 1 and lines == sorted(set(lines)), "Original fetchStudyText request semantics changed")
            record = {"bookID": books[0], "lineIndices": lines, "expected": text["segments"]}
            if locators in seen:
                require(seen[locators] == record, "Duplicate source target carries a different original oracle")
                continue
            seen[locators] = record
            selected.append(record)
        require(len(selected) == requests, "Original repository physical request set changed")
        workloads.append({"bookID": book, "completeGraphLinks": links, "requests": selected})
    write_json(inputs / "complete-target-inputs.json", {"workloads": workloads})
    fixture = bounded(HERE / "StudyTextCapabilitiesChecks.swift", 128 * 1024)
    write_new(inputs / "StudyTextCapabilitiesChecks.swift", fixture)
    prepared = {
        "schema": "otzaria.study-text-capabilities-delta/1", "status": "PREPARED_NOT_EXECUTED", "at": now(),
        "preparationHead": head(), "reusedNative": str(prior), "reusedReceipt": witness(receipt_bytes),
        "reusedPreparation": witness(original_preparation_bytes), "productionOrder": list(production),
        "commonProduction": common, "baseline": production[PRODUCT], "candidate": witness(candidate),
        "hostBoundary": original["hostBoundary"], "qualifiedCoreSources": original["qualifiedCoreSources"],
        "fixture": witness(fixture), "driver": witness(Path(__file__).read_bytes()),
        "requestInput": witness((inputs / "complete-target-inputs.json").read_bytes()),
        "oracleBindings": oracle_bindings, "fullGraphCounts": [100, 500, 2006], "uniqueRequestCounts": [99, 456, 1860],
        "originalFullV40GateRerun": False, "nativeExecution": False, "nativeUIExecuted": False,
        "originalIOSBridgeExecuted": False, "performanceAcceptance": False,
    }
    write_json(out / "PREPARATION.json", prepared)
    print(json.dumps({"status": prepared["status"], "output": str(out), "source": prepared["candidate"],
                      "completeRequests": sum(prepared["uniqueRequestCounts"]), "nativeExecution": False}))

def execute(args):
    out = args.output.resolve(strict=True)
    require(not (out / "RESULT.json").exists() and not (out / "commands.json").exists(), "Retain each native attempt exactly once")
    prepared = bounded_json(out / "PREPARATION.json", 256 * 1024)
    inputs = out / "inputs"
    receipt = bounded_json(inputs / "REUSED-V40-RESULT.json", 128 * 1024)
    record = {
        "schema": prepared["schema"], "started": now(), "executionHead": head(),
        "preparationSHA256": sha((out / "PREPARATION.json").read_bytes()),
        "scope": "portable original fetchStudyText with complete retained v40 target oracle and actual SQLite lifecycle controls",
        "originalFullV40GateRerun": False, "originalIOSBridgeExecuted": False, "nativeUIExecuted": False,
        "physicalDeviceExecuted": False, "performanceAcceptance": False, "commands": [],
    }
    def run(label, argv, bound, directory):
        started = time.monotonic()
        directory.mkdir(parents=True, exist_ok=True)
        with (directory / (label + ".stdout")).open("xb") as so, (directory / (label + ".stderr")).open("xb") as se:
            result = subprocess.run(argv, cwd=ROOT, stdout=so, stderr=se, timeout=bound)
        item = {"label": label, "argv": argv, "exit": result.returncode, "seconds": time.monotonic() - started}
        record["commands"].append(item)
        write_json(out / ("command-" + str(len(record["commands"])) + ".json"), item)
        require(result.returncode == 0, label + " failed; preserve actual compiler/runtime output")
    before = None
    try:
        require(witness(Path(__file__).read_bytes()) == prepared["driver"], "Prepared driver changed")
        require(witness((HERE / "StudyTextCapabilitiesChecks.swift").read_bytes()) == prepared["fixture"]
                and witness((inputs / "StudyTextCapabilitiesChecks.swift").read_bytes()) == prepared["fixture"], "Prepared fixture changed")
        require(witness((ROOT / PRODUCT).read_bytes()) == prepared["candidate"]
                and witness((inputs / "candidate" / Path(PRODUCT).name).read_bytes()) == prepared["candidate"],
                "Prepared product candidate changed")
        require(witness((inputs / "baseline" / Path(PRODUCT).name).read_bytes()) == prepared["baseline"]
                and prepared["baseline"]["sha256"] == BASELINE_SHA, "Authentic baseline changed")
        actual_index = index_bindings(list(prepared["commonProduction"]))
        for relative, expected in prepared["commonProduction"].items():
            data = bounded(inputs / "common" / Path(relative).name, 128 * 1024)
            require(witness(data) == expected and actual_index[relative] == git_blob(data), "Unchanged production bytes changed")
            if (ROOT / relative).exists():
                require((ROOT / relative).read_bytes() == data, "Unrelated product edit entered this isolated delta")
        require(sha((inputs / "REUSED-V40-RESULT.json").read_bytes()) == RECEIPT_SHA
                and sha((inputs / "REUSED-V40-PREPARATION.json").read_bytes()) == PREPARATION_SHA, "Original successful receipt changed")
        require(witness((inputs / "complete-target-inputs.json").read_bytes()) == prepared["requestInput"], "Complete target input changed")
        require(witness((inputs / "OriginalStudyHostBoundary.swift").read_bytes())
                == {k: prepared["hostBoundary"][k] for k in ["bytes", "sha256"]}, "Original host boundary changed")
        qualified = qualify(inputs)
        database = args.database.resolve(strict=True)
        before = identity(database)
        require(before == receipt["database"]["before"] == receipt["database"]["after"]
                and receipt["database"]["sha256"] == DB_SHA, "Original stat-bound full-corpus hash cannot be reused")
        record["database"] = {"path": str(database), "before": before, "sha256": DB_SHA,
                              "reusedFullHashReceiptSHA256": RECEIPT_SHA,
                              "reusedFreshHashAt": receipt["started"], "freshFullHashThisRun": False}
        zstd = args.zstd.resolve(strict=True)
        require(witness(bounded(zstd, 8 * 1024 * 1024)) == {k: receipt["zstd"][k] for k in ["bytes", "sha256"]},
                "Original actual native ZSTD library changed")
        record["zstd"] = {"path": str(zstd), **witness(zstd.read_bytes())}
        swift = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True, timeout=10).strip()
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True, timeout=10).strip()
        version = subprocess.check_output([swift, "--version"], text=True, timeout=10).strip()
        require(version == receipt["swiftVersion"] and sdk == receipt["sdk"], "Reuse the same original native toolchain")
        record["swiftVersion"], record["sdk"] = version, sdk
        flags = [swift, "-parse-as-library", "-swift-version", "6", "-Xfrontend", "-strict-concurrency=complete",
                 "-O", "-sdk", sdk, "-module-cache-path", str(out / "module-cache")]
        core_library = out / "libTorahInspectorCore.dylib"
        run("compile-core", flags + ["-emit-module", "-emit-library", "-module-name", "TorahInspectorCore",
             *map(str, qualified), "-emit-module-path", str(out / "TorahInspectorCore.swiftmodule"),
             "-Xlinker", "-install_name", "-Xlinker", str(core_library), "-o", str(core_library)], 120, out)
        observations = {}
        for variant in ["baseline", "candidate"]:
            directory = out / variant
            directory.mkdir()
            binary = directory / "study-capabilities"
            product_paths = [inputs / variant / Path(relative).name if relative == PRODUCT
                             else inputs / "common" / Path(relative).name for relative in prepared["productionOrder"]]
            command = flags + ["-I", str(out), "-L", str(out), "-lTorahInspectorCore", str(zstd),
                "-Xlinker", "-rpath", "-Xlinker", str(zstd.parent), *map(str, product_paths),
                str(inputs / "OriginalStudyHostBoundary.swift"), str(inputs / "StudyTextCapabilitiesChecks.swift"),
                "-o", str(binary)]
            run(variant + "-compile", command, 240, directory)
            command = ["/usr/bin/time", "-l", str(binary), str(inputs / "complete-target-inputs.json"),
                       database.as_uri() + "?mode=ro&immutable=1", str(directory)]
            run(variant + "-native", command, 180, directory)
            observation = bounded_json(directory / "OBSERVATION.json", 256 * 1024)
            require(observation["status"] == "OBSERVED", "Native fixture did not finish all actual controls")
            controls = observation["controls"]
            require(len(controls) >= 18 and len({x["name"] for x in controls}) == len(controls), "Native controls missing or duplicated")
            failed = {x["name"] for x in controls if not x["passed"]}
            optimization = {x["name"] for x in controls if x["optimization"]}
            require(optimization == EXPECTED_OPTIMIZATIONS, "Do not weaken or relabel native controls")
            require(failed == (EXPECTED_OPTIMIZATIONS if variant == "baseline" else set()),
                    "Baseline/candidate actual controls differ from the required diagnosis")
            require(len(observation["samples"]) == 3 and all(x["requests"] == 2415 for x in observation["samples"]),
                    "Complete real target requests must execute for every matched sample")
            observations[variant] = observation
            record[variant] = observation
            require(identity(database) == before, "Original corpus identity drifted during the paired component")
        baseline, candidate = observations["baseline"], observations["candidate"]
        baseline_proof = bounded(out / "baseline/TEXT-PROOF.json", 8 * 1024 * 1024)
        candidate_proof = bounded(out / "candidate/TEXT-PROOF.json", 8 * 1024 * 1024)
        require(baseline_proof == candidate_proof, "Complete actual baseline/candidate text proof differs")
        for observation in [baseline, candidate]:
            require(all(x["completeTextProofSHA256"] == sha(baseline_proof) for x in observation["samples"]),
                    "Complete original proof changed between matched native samples")
        require(all(x["schemaInventories"] == 2415 for x in baseline["samples"])
                and all(x["schemaInventories"] == 1 for x in candidate["samples"]),
                "Measured per-request capability reconstruction gap is not resolved")
        record["completeTextProof"] = witness(baseline_proof)
        record["measured"] = {
            "baselineMedianSeconds": baseline["medianSeconds"], "candidateMedianSeconds": candidate["medianSeconds"],
            "ratio": baseline["medianSeconds"] / candidate["medianSeconds"],
            "baselineStatements": [x["statementExecutions"] for x in baseline["samples"]],
            "candidateStatements": [x["statementExecutions"] for x in candidate["samples"]],
            "baselineInventories": [x["schemaInventories"] for x in baseline["samples"]],
            "candidateInventories": [x["schemaInventories"] for x in candidate["samples"]],
            "scope": "actual original API + decoder + full hash oracle check; three sequential samples per variant; no device UI budget",
        }
        record["status"] = "PASS_PORTABLE_ORIGINAL_STUDY_TEXT_CACHE_DELTA"
    except Exception as error:
        record["status"] = "FAIL"
        record["error"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        if before is not None:
            record["database"]["after"] = identity(args.database.resolve(strict=True))
            if record["database"]["after"] != before:
                record["status"] = "FAIL"
                record["corpusIntegrityFailure"] = True
        record["productUnchangedAfter"] = witness((ROOT / PRODUCT).read_bytes()) == prepared["candidate"]
        record["commonProductionUnchangedAfter"] = all(witness((inputs / "common" / Path(relative).name).read_bytes()) == expected
            for relative, expected in prepared["commonProduction"].items())
        record["fixtureUnchangedAfter"] = witness((inputs / "StudyTextCapabilitiesChecks.swift").read_bytes()) == prepared["fixture"]
        if not all(record[key] for key in ["productUnchangedAfter", "commonProductionUnchangedAfter", "fixtureUnchangedAfter"]):
            record["status"] = "FAIL"
            record["sourceIntegrityFailure"] = True
        record["finished"] = now()
        write_json(out / "RESULT.json", record)
    print(json.dumps({key: record.get(key) for key in ["status", "error", "measured", "completeTextProof", "commands"]},
                     ensure_ascii=False))
    return 0 if record["status"] == "PASS_PORTABLE_ORIGINAL_STUDY_TEXT_CACHE_DELTA" else 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--reused-native", type=Path)
    parser.add_argument("--database", type=Path)
    parser.add_argument("--zstd", type=Path, default=Path("/opt/homebrew/lib/libzstd.dylib"))
    args = parser.parse_args()
    if args.prepare_only:
        require(args.reused_native is not None, "Preparation requires the authentic retained v40 pass")
        prepare(args)
        return 0
    require(args.database is not None, "Native execution requires the same actual immutable corpus")
    return execute(args)

if __name__ == "__main__":
    sys.dont_write_bytecode = True
    raise SystemExit(main())
