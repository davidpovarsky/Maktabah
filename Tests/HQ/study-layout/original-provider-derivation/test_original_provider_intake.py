#!/usr/bin/env python3
"""Exercise original Study source intake with genuine receipts and private Git mutations.

No recipe, SQLite query, application provider or UI test is replayed. Negative
fixtures commit invalid metadata only in their owned borrowed-object clone so
semantic refusal is tested after real Git/checksum authentication.
"""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tarfile
import time

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def require(value, message):
    if not value:
        raise AssertionError(message)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    repo = args.repo.resolve(strict=True)
    out = args.output.absolute()
    require(not out.exists(), "Preserve the existing control attempt")
    out.mkdir(parents=True)
    expected = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
    require(not subprocess.check_output(["git", "status", "--porcelain"], cwd=repo, text=True).strip(),
            "The actual input checkout must be clean")
    docs = "docs/hq-integration/20261206-original-provider-derivation/"
    config = "Scripts/CI/study-original-provider-derivation.inputs.json"
    raw_manifest = json.loads((repo / docs / "RAW-ARCHIVE-MANIFEST.json").read_text())
    archive = repo / docs / "DERIVATION-RAW.tgz"
    require(archive.stat().st_size == raw_manifest["bytes"] and sha(archive.read_bytes()) == raw_manifest["sha256"],
            "Actual original derivation archive changed")
    inputs = {}
    names = [config, "Scripts/CI/study_layout_source_contract.py",
             "Scripts/CI/study_layout_original_derivation.py",
             str(Path(__file__).resolve().relative_to(repo))]
    bound = json.loads((repo / config).read_text())
    names += [docs + name for name in bound["proofs"]]
    names += ["Tests/HQ/study-layout/original-provider-derivation/" + name for name in bound["producerFiles"]]
    for name in names:
        raw = (repo / name).read_bytes()
        inputs[name] = {"bytes": len(raw), "sha256": sha(raw)}
    (out / "INPUTS.json").write_text(json.dumps({"source": expected, "files": inputs}, indent=2) + "\n")
    pack = out / "original-pack"
    pack.mkdir()
    prefix = "runtime/provider-oracle/source-inputs/extended-final-flat-46ff0188/"
    members = {x["path"]: x for x in raw_manifest["entries"]}
    with tarfile.open(archive, "r:gz") as tf:
        for member in tf.getmembers():
            if not member.name.startswith(prefix):
                continue
            name = member.name[len(prefix):]
            require(member.isfile() and Path(name).name == name, "Unexpected original pack member")
            raw = tf.extractfile(member).read()
            require({"path": member.name, "bytes": len(raw), "sha256": sha(raw)} == members[member.name],
                    "Original generated pack member differs")
            (pack / name).write_bytes(raw)
    partial = pack / "partial-original-provider-cases-extended-native.json"
    require(sha(partial.read_bytes()) == bound["partialSHA256"], "Fresh original partial differs")
    fixture = out / "fixture"
    git_log = []
    env = dict(os.environ)
    env.update(GIT_AUTHOR_NAME="Otzaria intake fixture", GIT_AUTHOR_EMAIL="fixture@example.invalid",
               GIT_COMMITTER_NAME="Otzaria intake fixture", GIT_COMMITTER_EMAIL="fixture@example.invalid",
               GIT_CONFIG_NOSYSTEM="1")
    def git(*cmd):
        result = subprocess.run(["git", *cmd], cwd=fixture, env=env, capture_output=True, text=True, timeout=40)
        git_log.append({"argv": ["git", *cmd], "exit": result.returncode,
                        "stdout": result.stdout, "stderr": result.stderr})
        require(result.returncode == 0, "Owned Git fixture command failed: " + repr(cmd))
        return result.stdout.strip()
    cloned = subprocess.run(["git", "clone", "--shared", "--no-checkout", str(repo), str(fixture)],
                            env=env, capture_output=True, text=True, timeout=45)
    git_log.append({"argv": ["git", "clone", "--shared", "--no-checkout", str(repo), str(fixture)],
                    "exit": cloned.returncode, "stdout": cloned.stdout, "stderr": cloned.stderr})
    require(cloned.returncode == 0, "Could not prepare the isolated actual Git fixture")
    git("sparse-checkout", "set", "--no-cone", "/Scripts/CI/study_layout_source_contract.py",
        "/Scripts/CI/study_layout_original_derivation.py", "/" + config,
        "/Tests/HQ/study-layout/original-provider-derivation/",
        "/docs/hq-integration/20261206-original-provider-derivation/")
    git("checkout", "--detach", expected)
    sys.path.insert(0, str(repo / "Scripts/CI"))
    import study_layout_source_contract as candidate
    baseline_raw = subprocess.check_output(
        ["git", "show", "18dc77317e7b40f8ffdbc53cf20658907390cd9b:Scripts/CI/study_layout_source_contract.py"],
        cwd=repo)
    require(sha(baseline_raw) == "3a720d32d2343276033a429d08ea595dbd4cde1cb8d9f44dc42e5a7f1cdb2a52",
            "The genuine unchanged baseline intake changed")
    baseline_path = out / "original-baseline" / "Scripts/CI/study_layout_source_contract.py"
    baseline_path.parent.mkdir(parents=True)
    baseline_path.write_bytes(baseline_raw)
    spec = importlib.util.spec_from_file_location("original_baseline_source_contract", baseline_path)
    baseline = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(baseline)
    results = []
    def observe(name, call, expected_error=None):
        started = time.monotonic()
        try:
            value = call()
        except Exception as error:
            require(expected_error is not None and expected_error in str(error),
                    name + " failed at an unexpected boundary: " + type(error).__name__ + ": " + str(error))
            results.append({"id": name, "status": "PASS_EXPECTED_REFUSAL",
                            "errorType": type(error).__name__, "error": str(error),
                            "seconds": time.monotonic() - started})
        else:
            require(expected_error is None, name + " unexpectedly admitted an invalid source/proof")
            results.append({"id": name, "status": "PASS", "seconds": time.monotonic() - started})
            return value
    def reset():
        git("reset", "--hard", expected)
        git("sparse-checkout", "reapply")
        require(not git("status", "--porcelain"), "Owned fixture was not clean after reset")
    def write_json(path, value):
        path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    def change_contract(mutator):
        path = fixture / config
        value = json.loads(path.read_text())
        mutator(value)
        write_json(path, value)
    def change_proof(name, mutator):
        path = fixture / docs / name
        value = json.loads(path.read_text())
        mutator(value)
        write_json(path, value)
        change_contract(lambda c: c["proofs"].__setitem__(name,
            {"bytes": path.stat().st_size, "sha256": sha(path.read_bytes())}))
    def change_source(path):
        raw = subprocess.check_output(["git", "show", "HEAD:" + path], cwd=fixture)
        target = fixture / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw + b"\n// Private source-identity refusal fixture.\n")
    def negative(name, mutator, message, commit=True):
        reset()
        mutator()
        if commit:
            git("add", "--sparse", "--all")
            git("commit", "-m", "Private invalid intake fixture: " + name)
        observe(name, lambda: candidate.original_pack(partial, fixture), message)
    started = time.monotonic()
    try:
        git("checkout", "--detach", "46ff01884809489a7f046f8c2c6ee712da23431b")
        historical = observe("historical_exact_source_reuse", lambda: candidate.original_pack(partial, fixture))
        require(len(historical[0]["cases"]) == 2, "Historical provider count changed")
        git("checkout", "--detach", expected)
        observe("unchanged_baseline_rejects_current_provider_source",
                lambda: baseline.original_pack(partial, fixture),
                "Original provider or Study acceptance source changed; rederive")
        admitted = observe("fresh_real_original_receipt_admits_exact_current_source",
                           lambda: candidate.original_pack(partial, fixture))
        require(admitted[0] == historical[0], "Fresh route changed canonical original cases")
        require(admitted[2] == bound["providerObjects"], "Fresh intake did not retain all seven objects")
        negative("unbound_contract_refused", lambda: change_contract(lambda c: c.__setitem__("status", "UNBOUND")),
                 "fresh contract is UNBOUND")
        negative("missing_proof_closure_refused",
                 lambda: change_contract(lambda c: c["proofs"].pop("STAGE-02-CONTEXT.json")),
                 "complete reviewed execution/provenance closure")
        negative("dirty_untouched_digest_cannot_authorize_proof",
                 lambda: (fixture / docs / "DERIVATION-RESULT.json").write_bytes(
                     (fixture / docs / "DERIVATION-RESULT.json").read_bytes() + b"\n"),
                 "Modified committed proof", commit=False)
        negative("pass_string_is_not_execution",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p.__setitem__("status", "PASS")),
                 "Missing actual fresh original derivation")
        negative("source_after_drift_refused",
                 lambda: change_proof("DERIVATION-RESULT.json",
                     lambda p: p["sourceAfter"]["providerObjects"].__setitem__("Source/Otzaria", "0" * 40)),
                 "Missing actual fresh original derivation")
        negative("historical_derived_seed_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p.__setitem__("historicalDerivedInputsCopied", True)),
                 "Missing actual fresh original derivation")
        negative("historical_relabel_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p.__setitem__("historicalProvenanceRelabelled", True)),
                 "Missing actual fresh original derivation")
        negative("optimized_asserts_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p["environment"].__setitem__("pythonOptimize", 1)),
                 "Original assertions or the reviewed execution code changed")
        def mutate_input(p):
            key = next(iter(p["rawInputsAfter"]))
            p["rawInputsAfter"][key]["sha256"] = "0" * 64
        negative("raw_input_after_drift_refused", lambda: change_proof("DERIVATION-RESULT.json", mutate_input),
                 "Original raw input inventory")
        negative("missing_original_stage_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p["stages"].pop()),
                 "All three original stages")
        negative("original_stage_order_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p["stages"].reverse()),
                 "Original producer bytes/order/execution differ")
        negative("failed_stage_cannot_claim_pass",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p["stages"][0].__setitem__("exit", 1)),
                 "Original producer bytes/order/execution differ")
        negative("changed_child_context_refused",
                 lambda: change_proof("STAGE-01-CONTEXT.json", lambda p: p["environment"].__setitem__("assertionsEnabled", False)),
                 "Actual original stage logs/context differ")
        def change_recipe():
            name = "recipes/source-inputs/extended-original/derive_original_extended_oracle.py"
            path = fixture / "Tests/HQ/study-layout/original-provider-derivation" / name
            path.write_bytes(path.read_bytes() + b"\n# Private changed-original fixture.\n")
            change_contract(lambda c: c["producerFiles"].__setitem__(name,
                {"bytes": path.stat().st_size, "sha256": sha(path.read_bytes())}))
        negative("changed_original_recipe_refused", change_recipe, "Original producer bytes/order/execution differ")
        negative("old_paired_handoff_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p["handoff"].__setitem__("newSourceOutput", False)),
                 "original paired handoff")
        negative("changed_original_sealer_output_refused",
                 lambda: change_proof("DERIVATION-RESULT.json", lambda p: p["originalAudit"].__setitem__("sha256", "0" * 64)),
                 "original fresh partial or unchanged sealer audit")
        negative("unclosed_actual_lease_refused",
                 lambda: change_proof("DERIVATION-LEASE-CLOSED.json", lambda p: p.__setitem__("state", "running")),
                 "Original resource admission or actual lease closure")
        negative("insufficient_original_disk_margin_refused",
                 lambda: change_proof("DERIVATION-ADMISSION.json", lambda p: p.__setitem__("free_bytes", p["required_bytes"] - 1)),
                 "Original resource admission or actual lease closure")
        negative("insufficient_original_ram_margin_refused",
                 lambda: change_proof("DERIVATION-ADMISSION.json", lambda p: p.__setitem__("reclaimable_ram_bytes", 0)),
                 "Original resource admission or actual lease closure")
        negative("source_contract_failure_refused",
                 lambda: change_proof("SOURCE-CONTRACT-AUDIT.json", lambda p: p["checks"][0].__setitem__("exactBytesEqual", False)),
                 "Reviewed original source-contract audit")
        negative("actual_input_compatibility_delta_refused",
                 lambda: change_proof("RAW-INPUT-APPLICABILITY.json", lambda p: p.__setitem__("changedRows", [{"bookId": 28}])),
                 "Actual retained input compatibility")
        negative("duplicate_input_witness_cannot_omit_row",
                 lambda: change_proof("RAW-INPUT-APPLICABILITY.json", lambda p: p["rows"].__setitem__(-1, p["rows"][0])),
                 "Original raw witness inventory changed")
        for name, path in [
            ("changed_provider_object_refused", "Source/Otzaria/Core/String+OtzariaText.swift"),
            ("changed_ui_test_object_refused", "Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift"),
            ("changed_observer_object_refused", "Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift"),
        ]:
            negative(name, lambda path=path: change_source(path),
                     "Fresh original derivation belongs to changed provider/test objects")
        reset()
        altered = pack / "otzaria-3276-756-raw.txt"
        original = altered.read_bytes()
        try:
            altered.write_bytes(original + b"\nprivate fixture delta")
            observe("fresh_pack_raw_document_change_refused",
                    lambda: candidate.original_pack(partial, fixture), "Fresh original raw input changed")
        finally:
            altered.write_bytes(original)
        original = partial.read_bytes()
        try:
            partial.write_bytes(original + b"\n")
            observe("partial_canonical_digest_change_refused",
                    lambda: candidate.original_pack(partial, fixture), "Original evidence SHA256 mismatch")
        finally:
            partial.write_bytes(original)
        negative("archive_custody_drift_refused",
                 lambda: change_proof("ORIGINAL-CUSTODY-RECOVERY.json", lambda p: p.__setitem__("archiveSHA256", "0" * 64)),
                 "authenticated original source custody")
        reset()
        require(candidate.original_pack(partial, fixture)[0] == admitted[0],
                "Private refusal controls altered the actual accepted input")
        require(subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip() == expected
                and not subprocess.check_output(["git", "status", "--porcelain"], cwd=repo, text=True).strip(),
                "Actual source changed during controls")
        for name, binding in inputs.items():
            raw = (repo / name).read_bytes()
            require(binding == {"bytes": len(raw), "sha256": sha(raw)}, "Actual input byte changed: " + name)
        status = "PASS_ORIGINAL_INTAKE_AND_REAL_RECEIPT_REFUSAL_CONTROLS"
        error = None
    except BaseException as failure:
        status = "FAILED_INTAKE_CONTROLS_PRESERVED"
        error = {"type": type(failure).__name__, "message": str(failure)}
    report = {"status": status, "source": expected, "seconds": time.monotonic() - started,
              "cases": results, "passed": len(results), "error": error,
              "actualOriginalRecipeReplayed": False, "nativeUIAcceptance": False,
              "boundary": "Actual frozen Git objects, original baseline and real derivation receipt/pack. Invalid metadata is intentionally committed only in the private fixture; no such proof is a production contract."}
    (out / "GIT-COMMANDS.json").write_text(json.dumps(git_log, indent=2) + "\n")
    (out / "RESULT.json").write_text(json.dumps(report, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"status": status, "source": expected, "cases": len(results), "error": error,
                      "seconds": report["seconds"], "nativeUIAcceptance": False}))
    if error:
        raise SystemExit(1)

if __name__ == "__main__":
    main()
