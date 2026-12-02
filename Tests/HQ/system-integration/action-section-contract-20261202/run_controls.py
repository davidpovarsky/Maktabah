#!/usr/bin/env python3
"""Focused original Core public-port controls; reuse both original and candidate modules."""
import argparse, datetime, hashlib, json, pathlib, shutil, subprocess, sys

PRODUCTION = "Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionExecutor.swift"
ORIGINAL_SHA = "68c395ff948c5734a3f5f3fc21030b86ecc6092be0841f3e0ef69b1cf9f3701a"
CANDIDATE_SHA = "68524bf1f9cc8d2326af32b29a9ed6f7d0d9681070b01b4be46c62b5df2a7be7"

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--source", type=pathlib.Path, required=True)
    p.add_argument("--core-build", type=pathlib.Path, required=True)
    p.add_argument("--baseline-products", type=pathlib.Path, required=True)
    p.add_argument("--baseline-receipt", type=pathlib.Path, required=True)
    p.add_argument("--output", type=pathlib.Path, required=True)
    p.add_argument("--only", action="append", default=[])
    a = p.parse_args()
    root, out = a.source.resolve(), a.output.resolve()
    assert not out.exists(), "Existing attempt must be reconciled, never overwritten."
    assert sha(root / PRODUCTION) == CANDIDATE_SHA
    original = json.loads(a.baseline_receipt.read_text())
    built = json.loads((a.core_build / "RESULT.json").read_text())
    manifest = json.loads((a.core_build / "SOURCE-MANIFEST.json").read_text())
    assert built["exit_code"] == 0 and built["sources_unchanged"] and built["source_sha256"] == CANDIDATE_SHA
    assert sha(a.core_build / "SOURCE-MANIFEST.json") == built["source_manifest_sha256"]
    baseline_sources = {k: v for k, v in original["dependency_sha256"].items() if k.startswith("Source/Otzaria/Actions/")}
    assert set(manifest) == set(baseline_sources)
    assert baseline_sources[PRODUCTION] == ORIGINAL_SHA
    assert {k for k in manifest if manifest[k] != baseline_sources[k]} == {PRODUCTION}
    assert all(sha(root / k) == v for k, v in manifest.items())
    baseline_object = a.baseline_products / "OtzariaActionCore.o"
    assert original["linked_original_objects_sha256"][str(baseline_object)] == sha(baseline_object)
    candidate_products = pathlib.Path(built["products_directory"])
    assert built["object_sha256"] == sha(candidate_products / "OtzariaActionCore.o")
    assert all(sha(candidate_products / k) == v for k, v in built["artifacts"].items())
    out.mkdir(parents=True)
    inputs = out / "inputs"; inputs.mkdir()
    support = [
        "Source/LibraryBackend/LibraryBackendModels.swift",
        "Source/LibraryBackend/LibraryTextSectionWindow.swift",
        "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
    ]
    assert sha(root / support[1]) == "91544eb636cf643eb975734aa186f2e476d9a4055aab2915aa48f7d5d46ee591"
    fixture = pathlib.Path(__file__).with_name("ActionSectionContractFixtures.swift")
    sources = []
    input_hashes = {}
    for source in [root / k for k in support] + [fixture]:
        target = inputs / source.name
        shutil.copyfile(source, target)
        sources.append(str(target))
        input_hashes[str(source)] = sha(source)
    swiftc = "/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc"
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    commands, results = [], {}
    for name, products in [("baseline", a.baseline_products), ("candidate", candidate_products)]:
        variant = out / name; variant.mkdir()
        bundle = products / "OtzariaActionCore_OtzariaActionCore.bundle"
        shutil.copytree(bundle, variant / bundle.name)
        executable = variant / "section-contract-controls"
        command = [swiftc, "-swift-version", "6", "-parse-as-library",
                   "-module-cache-path", str(variant / "ModuleCache"), "-I", str(products),
                   "-o", str(executable), *sources, str(products / "OtzariaActionCore.o")]
        with (variant / "compile.log").open("wb") as log:
            compiled = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=90)
        commands.append({"name": name + "-compile-controls", "command": command,
                         "exit_code": compiled.returncode, "log_sha256": sha(variant / "compile.log")})
        if compiled.returncode:
            results[name] = {"compile_failed": True}
            continue
        completed = subprocess.run([str(executable), *a.only], capture_output=True, timeout=90)
        (variant / "stdout.json").write_bytes(completed.stdout)
        (variant / "stderr.log").write_bytes(completed.stderr)
        commands.append({"name": name + "-execute-controls", "command": [str(executable), *a.only],
                         "exit_code": completed.returncode, "stdout_sha256": sha(variant / "stdout.json"),
                         "stderr_sha256": sha(variant / "stderr.log")})
        results[name] = json.loads(completed.stdout)
        results[name]["exit_code"] = completed.returncode
    expected_failures = {
        "focused middle suffix below requested maximum",
        "focused final suffix below requested maximum",
        "Sefaria focused suffix preserves canonical identities",
        "Embedded focused suffix preserves canonical identities",
    }
    if a.only:
        assert len(a.only) == len(set(a.only))
        expected_failures &= set(a.only)
    expected_count = len(a.only) if a.only else 24
    actual_failures = {r["name"] for r in results.get("baseline", {}).get("controls", []) if r["status"] == "FAIL"}
    good = (actual_failures == expected_failures
            and results.get("baseline", {}).get("passed") == expected_count - len(expected_failures)
            and results.get("candidate", {}).get("passed") == expected_count
            and results.get("candidate", {}).get("failed") == 0)
    unchanged = all(sha(root / k) == v for k, v in manifest.items()) and all(sha(pathlib.Path(k)) == v for k, v in input_hashes.items())
    receipt = {
        "started_at": started, "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "status": "PASS" if good and unchanged else "FAIL",
        "source_sha256": CANDIDATE_SHA, "baseline_source_sha256": ORIGINAL_SHA,
        "baseline_receipt": str(a.baseline_receipt), "baseline_receipt_sha256": sha(a.baseline_receipt),
        "baseline_object_sha256": sha(baseline_object), "candidate_object_sha256": sha(candidate_products / "OtzariaActionCore.o"),
        "core_build_receipt": str(a.core_build / "RESULT.json"), "core_build_receipt_sha256": sha(a.core_build / "RESULT.json"),
        "source_manifest_sha256": built["source_manifest_sha256"], "only_core_source_change": PRODUCTION,
        "compiled_inputs_sha256": input_hashes, "runner_sha256": sha(pathlib.Path(__file__)),
        "commands": commands, "results": results, "sources_unchanged": unchanged, "selected_controls": a.only,
        "native_executions": 0, "core_builds_in_this_run": 0,
        "scope": "Complete original Core execute, original full models/Window/identity bridge; provider/authority fixture ports. Actual SQLite provider retest is separately owned by menus_spotlight."
    }
    (out / "RESULT.json").write_text(json.dumps(receipt, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
    print(json.dumps(receipt, ensure_ascii=False))
    return 0 if good and unchanged else 1

if __name__ == "__main__":
    sys.exit(main())
