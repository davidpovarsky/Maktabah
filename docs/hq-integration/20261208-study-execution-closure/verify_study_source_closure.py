#!/usr/bin/env python3
"""Bounded original profile-expression controls; no source preparation/native run."""
import argparse
import ast
import hashlib
import json
from pathlib import Path
import runpy
import subprocess

BASE = "fe3c88fef9b85f149abfd436aaebc687e07c466f"
GUARD = "Scripts/CI/reviewed_current_native15_vendor.py"
DESCRIPTOR = "Scripts/CI/current-sefaria-source-preparer.inputs.json"
DRIVER = "Scripts/CI/prepare-current-sefaria-source.py"
ORIGINAL = "Scripts/CI/prepare-system-phase-source.py"
ADDED = ["Scripts/CI/study-layout-native.py", "Scripts/CI/study_layout_gate.py",
         "Scripts/CI/verify-study-layout-release-gate.py"]
PROFILES = ["Scripts/CI/reader-full-v32-ui-observation.inputs.json",
            "Scripts/CI/reader-full-v40-ui-observation.inputs.json"]
METADATA = PROFILES + ["Scripts/CI/final-integration-source.inputs.json",
    "Scripts/CI/hq-stage2-focused-apple.inputs.json", "Scripts/CI/hq-stage2-otzaria-test-additions.json",
    "Tests/HQ/system-integration/release/phase-source/r5-prepared.json"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    root = parser.parse_args().root.resolve(strict=True)
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=root)
    def raw(path, revision="HEAD"):
        return git("show", revision + ":" + path)
    def sha(data):
        return hashlib.sha256(data).hexdigest()
    before, after = raw(GUARD, BASE), raw(GUARD)
    addition = "".join("                " + json.dumps(path) + ",\n" for path in ADDED).encode()
    assert after.count(addition) == 1 and after.replace(addition, b"", 1) == before
    assert len(ADDED) == len(set(ADDED)) == 3
    checks = [{"name": "exact_three_path_inverse_preserves_all_prior_guard_bytes", "passed": True}]

    def expression(data, filename):
        values = [value for node in ast.walk(ast.parse(data)) if isinstance(node, ast.Dict)
                  for key, value in zip(node.keys, node.values)
                  if isinstance(key, ast.Constant) and key.value == "profile_input_paths"]
        assert len(values) == 1
        namespace = {"__file__": str(root / GUARD), "__name__": "_source_path_projection"}
        exec(compile(data, filename, "exec"), namespace)
        return compile(ast.Expression(values[0]), filename + "::profile-paths", "eval"), namespace
    old_code, old_namespace = expression(before, GUARD + "::before")
    code, namespace = expression(after, GUARD)
    projection = {}
    for path in PROFILES:
        original = json.loads(raw(path))["execution_input_paths"]
        old = eval(old_code, dict(old_namespace, original={"profile_input_paths": original}))
        current = eval(code, dict(namespace, original={"profile_input_paths": original}))
        assert not set(ADDED).intersection(old)
        assert [name for name in current if name not in ADDED] == old
        assert len(current) == len(set(current)) == len(old) + 3
        assert set(current) - set(old) == set(ADDED)
        projection[path] = {"original_profile_count": len(original), "prior_projected_count": len(old),
                            "new_projected_count": len(current), "all_prior_ordered_members_retained": True}
    checks.append({"name": "actual_profile_expressions_retain_all_historical_and_previous_13_paths",
                   "passed": True, "profiles": projection})

    driver = runpy.run_path(str(root / DRIVER), run_name="_original_controller_check_only")
    record, derived = driver["checked_controller"](root)
    descriptor, prior = json.loads(raw(DESCRIPTOR)), json.loads(raw(DESCRIPTOR, BASE))
    assert descriptor["guard"] == {"path": GUARD, "sha256": sha(after)}
    assert {k: v for k, v in descriptor.items() if k != "guard"} == {
        k: v for k, v in prior.items() if k != "guard"}
    assert record["inverse"]["exact"] is True and record["native_acceptance"] is False
    assert record["original"]["sha256"] == sha(raw(ORIGINAL))
    assert record["derived"]["sha256"] == sha(derived)
    checks.append({"name": "unchanged_original_controller_authenticates_actual_new_guard_hash",
                   "passed": True, "controller": record})

    for path in [DRIVER, ORIGINAL, *METADATA, "Scripts/CI/reviewed-current-native15-vendor.inputs.json"]:
        assert raw(path) == raw(path, BASE)
    trees = {}
    for path in ["Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests"]:
        trees[path] = git("rev-parse", "HEAD:" + path).decode().strip()
        assert trees[path] == git("rev-parse", BASE + ":" + path).decode().strip()
    checks.append({"name": "product_six_metadata_and_historical_verifiers_unchanged", "passed": True,
                   "product_trees": trees})
    print(json.dumps({"schema": "otzaria.study-local-execution-path-source-controls/1",
        "status": "PASS_SOURCE_ONLY_PENDING_FINAL_SOURCE_FREEZE", "source": git("rev-parse", "HEAD").decode().strip(),
        "base": BASE, "guard_sha256": sha(after), "descriptor_sha256": sha(raw(DESCRIPTOR)),
        "added_paths": ADDED, "checks": checks, "passed": len(checks), "native_runs": 0,
        "final_preparer_executions": 0, "simulator_qualification_claim": False,
        "scope": "EXACT_PATH_EXPRESSION_AND_CONTROLLER_IDENTITY_ONLY",
        "next": "Wait for genuine SDK inputs, combined Study helpers and root frozen source before the one final six-file preparation."
    }, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
