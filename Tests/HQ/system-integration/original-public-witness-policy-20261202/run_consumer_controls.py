#!/usr/bin/env python3
"""Run the affected final-consumer policy controls and an original portable exporter join."""
import argparse
import copy
import datetime
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import sys
import unittest

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

parser = argparse.ArgumentParser()
parser.add_argument("--witness", type=Path)
parser.add_argument("--mode", choices=("consumers", "join", "all"), default="all")
parser.add_argument("--output", required=True, type=Path)
parser.add_argument("--select", action="append")
args = parser.parse_args()
if args.mode != "consumers" and args.witness is None:
    parser.error("--witness is required for the exporter join")
args.output.mkdir(parents=True, exist_ok=False)
root = Path(__file__).resolve().parents[4]
runtime = root / "Tests/HQ/system-integration/runtime"
sys.path.insert(0, str(runtime))
import runtime_policy as policy
spec = importlib.util.spec_from_file_location("original_consumer_controls", runtime / "test_runtime_policy.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
names = [
 "test_complete_synthetic_contract_only_qualifies_policy",
 "test_read_share_compact_oracle_is_required_and_source_bound",
 "test_compact_oracle_requires_the_exact_unique_focused_original_segment",
 "test_r2_omission_does_not_allow_invalid_present_compact_or_share_omission",
 "test_original_read_action_witnesses_are_mandatory_and_not_relabelled",
 "test_raw_original_records_and_numeric_identity_proofs_cannot_be_substituted",
 "test_public_identity_proof_is_required_when_all_consumers_agree",
 "test_runtime_input_must_carry_exact_original_read_action_witness",
]
if args.select:
    if args.mode == "join" or not set(args.select) <= set(names):
        parser.error("Unknown affected consumer selector")
    names = args.select
paths = {
 "policy": runtime / "runtime_policy.py",
 "consumer_controls": runtime / "test_runtime_policy.py",
 "runner": Path(__file__),
}
if args.mode != "consumers":
    paths["portable_original_export"] = args.witness
if args.mode == "join":
    names = []
before = {key: {"path": str(path), "sha256": sha(path)} for key, path in paths.items()}
started = datetime.datetime.now(datetime.timezone.utc).isoformat()
log = (args.output / "controls.log").open("w", encoding="utf-8", buffering=1)
suite = unittest.TestSuite(module.PhasePolicyControls(name) for name in names)
tests = unittest.TextTestRunner(stream=log, verbosity=2).run(suite)
join = {"status": "NOT_REQUESTED", "nativeExecutions": 0}
if args.mode != "consumers":
    try:
        value = json.loads(args.witness.read_bytes())
        assert value.get("portableFixtureOnly") is True and value.get("nativeExecutions") == 0
        assert policy.validate_read_action_inputs(value, require_compact=True) == value["readActions"]
        raw = json.loads(value["readActions"]["rawWitnessJSON"])
        altered = copy.deepcopy(value)
        bad = json.loads(altered["readActions"]["rawWitnessJSON"])
        bad["identityProofs"][0]["numericRoundTripRoot"] = bad["identityProofs"][0]["publicRoot"]
        bad_text = json.dumps(bad, ensure_ascii=False, sort_keys=True)
        altered["readActions"].update(rawWitnessJSON=bad_text,
            rawWitnessSHA256=hashlib.sha256(bad_text.encode()).hexdigest())
        try:
            policy.validate_read_action_inputs(altered, require_compact=True)
        except ValueError as expected:
            rejection = str(expected)
        else:
            raise AssertionError("Rebound original numeric round-trip record was accepted")
        join = {"status": "PASS", "proof_count": len(raw["identityProofs"]),
                "positive": "Unmodified original portable exporter accepted",
                "negative": rejection, "portableFixtureOnly": True, "nativeExecutions": 0}
    except Exception as error:
        join = {"status": "FAIL", "error": type(error).__name__ + ": " + str(error)}
log.flush()
log.close()
unchanged = all(sha(row["path"]) == row["sha256"] for row in before.values())
passed = tests.wasSuccessful() and not tests.skipped and unchanged and join["status"] in ("PASS", "NOT_REQUESTED")
result = {
 "schema": "otz.pro01.original-public-consumer-controls/1", "mode": args.mode,
 "started_at": started, "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "status": "PASS" if passed else "FAIL", "exit_code": 0 if passed else 1,
 "tests_run": tests.testsRun, "failures": len(tests.failures), "errors": len(tests.errors),
 "skipped": len(tests.skipped), "selectors": names,
 "exporter_join": join, "inputs": before, "inputs_unchanged": unchanged,
 "log_sha256": sha(args.output / "controls.log"), "native_executions": 0,
 "scope": "Actual final-consumer Python policy plus original exporter portable fixture. No Apple/hosted/App execution."
}
data = (json.dumps(result, ensure_ascii=False, indent=2) + "\n").encode()
(args.output / "RESULT.json").write_bytes(data)
print(json.dumps({"result": str(args.output / "RESULT.json"), "sha256": hashlib.sha256(data).hexdigest(),
                 "status": result["status"], "tests": tests.testsRun, "failures": len(tests.failures),
                 "errors": len(tests.errors), "join": join}))
sys.exit(result["exit_code"])
