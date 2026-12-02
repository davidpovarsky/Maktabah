#!/usr/bin/env python3
"""Retain one bounded policy-control execution; never creates native evidence."""
import argparse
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

p = argparse.ArgumentParser()
p.add_argument("--policy", required=True, type=Path)
p.add_argument("--output", required=True, type=Path)
p.add_argument("--baseline", action="store_true")
p.add_argument("--select", action="append")
args = p.parse_args()
args.output.mkdir(parents=True, exist_ok=False)
control = Path(__file__).with_name("test_public_identity_policy.py")
spec = importlib.util.spec_from_file_location("public_identity_controls", control)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
policy_spec = importlib.util.spec_from_file_location("selected_original_policy", args.policy)
module.policy = importlib.util.module_from_spec(policy_spec)
policy_spec.loader.exec_module(module.policy)
names = (["test_numeric_public_source_preserves_original_private_catalog",
          "test_legacy_private_public_contract_is_refused"] if args.baseline else
         unittest.defaultTestLoader.getTestCaseNames(module.OriginalPublicIdentityControls))
if args.select:
    available = set(unittest.defaultTestLoader.getTestCaseNames(module.OriginalPublicIdentityControls))
    if not set(args.select) <= available:
        p.error("Unknown focused control selector")
    names = args.select
inputs = {"policy": str(args.policy), "controls": str(control), "runner": __file__,
          "fixture_helper": str(module.HELPER_PATH),
          "legacy_fixture": str(control.parent / "fixtures/legacy-private-read-input.json")}
before = {key: {"path": path, "sha256": sha(path)} for key, path in inputs.items()}
started = datetime.datetime.now(datetime.timezone.utc).isoformat()
stream = io.StringIO()
suite = unittest.TestSuite(module.OriginalPublicIdentityControls(name) for name in names)
result = unittest.TextTestRunner(stream=stream, verbosity=2).run(suite)
raw_log = stream.getvalue()
(args.output / "controls.log").write_text(raw_log)
unchanged = all(sha(item["path"]) == item["sha256"] for item in before.values())
status = result.wasSuccessful() and unchanged and not result.skipped
document = {"schema": "otz.pro01.original-public-witness-policy/1",
 "started_at": started, "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "status": "PASS" if status else "FAIL", "baseline": args.baseline,
 "tests_run": result.testsRun, "failures": len(result.failures), "errors": len(result.errors),
 "skipped": len(result.skipped), "selectors": names, "inputs": before,
 "inputs_unchanged": unchanged, "log_sha256": sha(args.output / "controls.log"),
 "exit_code": 0 if status else 1, "native_executions": 0,
 "scope": "Actual Python production policy; explicitly synthetic source witness controls. No DB/provider/UIKit/App execution."}
out = (json.dumps(document, ensure_ascii=False, indent=2) + "\n").encode()
(args.output / "RESULT.json").write_bytes(out)
print(json.dumps({"status": document["status"], "tests": result.testsRun,
 "failures": len(result.failures), "errors": len(result.errors),
 "result": str(args.output / "RESULT.json"), "sha256": hashlib.sha256(out).hexdigest()}))
sys.exit(document["exit_code"])
