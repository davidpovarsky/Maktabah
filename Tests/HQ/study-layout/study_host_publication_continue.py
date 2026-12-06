#!/usr/bin/env python3
"""Continue only the not-yet-run original selection controls.
The complete failed attempt is retained. Its passed host pair/action controls
are reused only after exact source, command, output and oracle verification.
"""
import argparse
import importlib.util
import json
from pathlib import Path

module_path = Path(__file__).with_name("study_host_publication_checks.py")
spec = importlib.util.spec_from_file_location("original_host_driver", module_path)
d = importlib.util.module_from_spec(spec)
spec.loader.exec_module(d)

def check_raw(path, expected):
    data = path.read_bytes()
    d.require(d.witness(data) == expected, "Retained source or result changed: " + str(path))
    return data

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prior", type=Path, required=True)
    parser.add_argument("--prior-result-sha256", required=True)
    parser.add_argument("--preparation-sha256", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    prior = args.prior.resolve(strict=True)
    output = args.output.resolve()
    d.require(not output.exists(), "Keep every prior attempt")
    packet, old = prior / "packet", prior / "native01"
    raw = (old / "RESULT.json").read_bytes()
    d.require(d.sha(raw) == args.prior_result_sha256, "Wrong retained failed attempt")
    result = json.loads(raw)
    d.require(result["status"] == "FAIL" and result["error"] == "FileNotFoundError(2, 'No such file or directory')",
              "Unexpected prior result")
    preparation = (packet / "PREPARATION.json").read_bytes()
    d.require(d.sha(preparation) == args.preparation_sha256 == result["preparationSHA256"], "Preparation changed")
    prep = json.loads(preparation)
    inputs = packet / "inputs"
    bound = {}
    for relative, expected in prep["productionInputs"].items():
        data = check_raw(inputs / relative, {k: expected[k] for k in ["bytes", "sha256"]})
        d.require(d.blob(data) == expected["gitBlob"], "Original Git blob changed")
        bound[relative] = d.witness(data)
    check_raw(inputs / "OriginalController.swift", prep["portableController"])
    check_raw(inputs / "OriginalHostChecks.swift", prep["generatedFixture"])
    before = {str(p.relative_to(inputs)): d.witness(p.read_bytes()) for p in inputs.rglob("*") if p.is_file()}
    names = flags = None
    reused = {}
    for variant in ["baseline", "candidate"]:
        item = result["variants"][variant]
        check_raw(inputs / variant / d.PRODUCT, prep[variant])
        check_raw(inputs / variant / "OriginalHostBoundary.swift", prep["hostExports"][variant]["generated"])
        for stage in ["compile", "run"]:
            d.require(item[stage]["exitCode"] == 0, "Retained stage did not pass")
            for stream in ["stdout", "stderr"]:
                check_raw(old / variant / (stage + "." + stream), item[stage][stream])
        observation = json.loads(check_raw(old / variant / "OBSERVATION.json", item["observation"]))
        d.require(observation["total"] == 633 and observation["pendingProviderCallbacks"] == 0, "Incomplete old pair")
        check_names = [c["name"] for c in observation["checks"]]
        check_flags = [c["expectedBaselineFailure"] for c in observation["checks"]]
        expected = {c["name"] for c in observation["checks"] if c["expectedBaselineFailure"]}
        failed = {c["name"] for c in observation["checks"] if not c["passed"]}
        if variant == "baseline":
            d.require(expected == failed == set(result["expectedBaselineFailures"]) and len(failed) == 228,
                      "Retained baseline oracle changed")
            names, flags = check_names, check_flags
        else:
            d.require(not failed and check_names == names and check_flags == flags, "Retained candidate differs")
        check_raw(old / variant / "host-publication-checks", item["binary"])
        reused[variant] = {"source": prep[variant], "observation": item["observation"], "checks": item["checks"],
                           "compile": item["compile"], "run": item["run"], "reexecuted": False}
    actions = result["originalMenuControls"]["actions"]
    for stage in ["compile", "run"]:
        d.require(actions[stage]["exitCode"] == 0, "Retained original action stage did not pass")
        for stream in ["stdout", "stderr"]:
            check_raw(old / "original-menu" / ("actions-" + stage + "." + stream), actions[stage][stream])
    check_raw(inputs / "original-menu/actions.swift", prep["originalMenuControls"]["actions"]["generated"])
    check_raw(inputs / "original-menu/selection.swift", prep["originalMenuControls"]["selection"]["generated"])
    action_report = json.loads((old / "original-menu/actions-run.stdout").read_text())
    d.require(action_report["passed"] == 12 and action_report["failed"] == 0 and action_report["assertions"] == 48,
              "Retained original twelve actions did not pass")
    for row in action_report["cases"]:
        d.require(row["status"] == "PASS" and not row["failures"], "Original action assertion failed")
    output.mkdir(parents=True)
    summary = {"status": "NOT_RUN", "startedAt": d.now(), "scope": d.SCOPE,
               "priorResult": {"path": str(old / "RESULT.json"), **d.witness(raw), "status": "FAIL"},
               "originalPreparation": d.witness(preparation), "sourceHead": prep["sourceHead"],
               "reused": reused, "originalMenuControls": {"actions": {"report": action_report,
                 "reexecuted": False, "source": prep["originalMenuControls"]["actions"]}},
               "driver": {"continuation": d.witness(Path(__file__).read_bytes()),
                          "sharedDriver": d.witness(module_path.read_bytes())},
               "nativeUIExecuted": False, "originalProviderExecuted": False}
    try:
        d.execute_original_selection(inputs, output, prep, summary)
        after = {str(p.relative_to(inputs)): d.witness(p.read_bytes()) for p in inputs.rglob("*") if p.is_file()}
        d.require(before == after, "Bound prior source inputs changed during continuation")
        summary["productionInputsUnchangedAfter"] = True
        summary["productionInputs"] = bound
        summary["status"] = "PASS_WHOLE_CONTROLLER_AND_EXACT_HOST_COMPONENT_WITH_ORIGINAL24_MENU_CONTROLS"
    except Exception as error:
        summary["status"] = "FAIL"; summary["error"] = repr(error)
    finally:
        summary["finishedAt"] = d.now()
        d.write_json(output / "RESULT.json", summary)
        print(json.dumps({"status": summary["status"], "error": summary.get("error"),
                          "reusedHostChecks": 633, "reusedActionCases": 12, "newSelectionCases": 12,
                          "result": str(output / "RESULT.json")}))
    return 0 if summary["status"].startswith("PASS_") else 1

if __name__ == "__main__":
    raise SystemExit(main())
