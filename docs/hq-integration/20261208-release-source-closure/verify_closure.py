#!/usr/bin/env python3
"""Verify only the bounded Release execution-path closure; never run preparation."""
import argparse
import ast
import hashlib
import json
from pathlib import Path
import runpy
import subprocess

BASE = "df9e95c65eacbbc01dd1370103bcc0c02cad6310"
GUARD = "Scripts/CI/reviewed_current_native15_vendor.py"
DESCRIPTOR = "Scripts/CI/current-sefaria-source-preparer.inputs.json"
DRIVER = "Scripts/CI/prepare-current-sefaria-source.py"
ORIGINAL = "Scripts/CI/prepare-system-phase-source.py"
REVIEW = "Scripts/CI/reviewed-current-native15-vendor.inputs.json"
RESOURCE = "docs/hq-integration/20261208-current-sefaria-build/RESOURCE-OBSERVATION.json"
ADDED = [
    "Scripts/CI/original_editor_split_release_admission.py",
    "Scripts/CI/original-editor-split-release-917570b6.provenance.json",
    "Scripts/CI/original-editor-release-device-917570b6.inputs.json",
    "Scripts/CI/original-editor-hanlin-application-source-split-release-device-917570b6.inputs.json",
    "Scripts/CI/original-editor-split-release-device-917570b6.inputs.json",
    "Scripts/CI/local-application-sdk-release-device-ownership-review-917570b6.json",
    "Scripts/CI/original-editor-split-release-simulator-917570b6.inputs.json",
    "Scripts/CI/original-editor-hanlin-application-source-split-release-simulator-917570b6.inputs.json",
    "Scripts/CI/local-application-sdk-release-simulator-ownership-review-917570b6.json",
    "Scripts/CI/runtime27-original-editor-routes.inputs.json",
    "Scripts/CI/original_expo_pod_inputs.py",
    "Scripts/CI/original-expo-pods.rb",
    "Scripts/CI/original-expo-pod-projection.rb",
]
FUTURE = ADDED[6:9]
PROFILES = [
    "Scripts/CI/reader-full-v32-ui-observation.inputs.json",
    "Scripts/CI/reader-full-v40-ui-observation.inputs.json",
]
METADATA = PROFILES + [
    "Scripts/CI/final-integration-source.inputs.json",
    "Scripts/CI/hq-stage2-focused-apple.inputs.json",
    "Scripts/CI/hq-stage2-otzaria-test-additions.json",
    "Tests/HQ/system-integration/release/phase-source/r5-prepared.json",
]

def sha(raw):
    return hashlib.sha256(raw).hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    def git(*values):
        return subprocess.check_output(["git", *values], cwd=root)
    source = git("rev-parse", "HEAD").decode().strip()
    def raw(path, revision=source):
        return git("show", revision + ":" + path)

    checks = []
    before, after = raw(GUARD, BASE), raw(GUARD)
    addition = "".join("                " + json.dumps(path) + ",\n" for path in ADDED).encode()
    assert after.count(addition) == 1
    assert after.replace(addition, b"", 1) == before
    assert len(ADDED) == len(set(ADDED)) == 13
    for path in [ORIGINAL, DRIVER, REVIEW, RESOURCE]:
        assert raw(path) == raw(path, BASE)
    checks.append({
        "name": "exact_13_path_guard_inverse_and_historical_predicates_unchanged",
        "passed": True,
        "before_guard_sha256": sha(before), "after_guard_sha256": sha(after),
    })

    # Evaluate only the actual production profile-path expression. The prior
    # original profile is real committed data; no Vendor/SDK gate is invoked.
    tree = ast.parse(after)
    values = [
        value
        for node in ast.walk(tree) if isinstance(node, ast.Dict)
        for key, value in zip(node.keys, node.values)
        if isinstance(key, ast.Constant) and key.value == "profile_input_paths"
    ]
    assert len(values) == 1
    namespace = runpy.run_path(str(root / GUARD), run_name="_release_path_expression")
    projection_results = {}
    for name in PROFILES:
        old = json.loads(raw(name))["execution_input_paths"]
        assert not set(ADDED).intersection(old)
        context = dict(namespace, original={"profile_input_paths": old})
        projected = eval(compile(ast.Expression(values[0]), GUARD + "::profile-paths", "eval"), context)
        assert projected == old + ADDED
        assert len(projected) == len(set(projected))
        projection_results[name] = {"previous_count": len(old), "projected_count": len(projected)}
    checks.append({
        "name": "actual_profile_expression_preserves_both_original_ordered_closures",
        "passed": True, "profiles": projection_results, "added_paths": ADDED,
    })

    driver = runpy.run_path(str(root / DRIVER), run_name="_release_controller_read_only")
    # This is the real original committed-file/controller check. The driver
    # main() and Preparation.prepare() are deliberately never called.
    record, derived = driver["checked_controller"](root)
    descriptor = json.loads(raw(DESCRIPTOR))
    prior = json.loads(raw(DESCRIPTOR, BASE))
    assert {k: v for k, v in descriptor.items() if k != "guard"} == {
        k: v for k, v in prior.items() if k != "guard"
    }
    assert descriptor["guard"] == {"path": GUARD, "sha256": sha(after)}
    assert record["native_acceptance"] is False
    assert record["inverse"]["exact"] is True
    assert record["original"]["sha256"] == sha(raw(ORIGINAL))
    assert record["derived"]["sha256"] == sha(derived)
    checks.append({
        "name": "real_committed_controller_check_accepts_current_guard_digest",
        "passed": True, "record": record,
    })

    original = runpy.run_path(str(root / ORIGINAL), run_name="_original_source_loader_only")
    # Exercise only the unchanged original raw() source loader. Bypass no
    # acceptance predicate: no Preparation instance is initialized or admitted.
    loader = object.__new__(original["Preparation"])
    loader.root, loader.source = root, source
    missing = []
    for path in FUTURE:
        try:
            loader.raw(path)
        except subprocess.CalledProcessError as error:
            assert error.returncode != 0
            missing.append(path)
        else:
            raise AssertionError("Unexpected Simulator input; inspect genuine qualification before changing this control")
    assert missing == FUTURE
    checks.append({
        "name": "unchanged_original_source_loader_rejects_all_uncreated_simulator_inputs",
        "passed": True, "uncreated_not_qualified_paths": missing,
    })

    for path in METADATA:
        assert raw(path) == raw(path, BASE)
    trees = {}
    for path in ["Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests"]:
        old, current = git("rev-parse", BASE + ":" + path), git("rev-parse", source + ":" + path)
        assert old == current
        trees[path] = current.decode().strip()
    actual = {path: sha(raw(path)) for path in ADDED if path not in FUTURE}
    assert actual["Scripts/CI/original_expo_pod_inputs.py"] == "0811d564fa6027d5d0482f14add72bb2dd9c297002b5d41cb69f020a32ac4b68"
    assert actual["Scripts/CI/original-editor-split-release-device-917570b6.inputs.json"] == "aa36da5942113f847d7675580b489f5ad0fb77a6961979cb17707ee0445989f5"
    assert sha(raw("Scripts/CI/original_editor_application_ownership.py")) == "f4c555a25c824da2006c08715e1edd4779df1eedd569b0dcf6ee8965eb6775d3"
    checks.append({
        "name": "actual_published_inputs_bound_product_and_six_metadata_files_unchanged",
        "passed": True, "actual_path_sha256": actual, "unchanged_product_trees": trees,
    })

    print(json.dumps({
        "schema": "otzaria.release-execution-path-source-controls/1",
        "status": "PASS_SOURCE_ONLY_PENDING_GENUINE_SIMULATOR",
        "source": source, "base": BASE, "passed": len(checks), "checks": checks,
        "native_runs": 0, "final_preparer_executions": 0, "fake_simulator_receipts": 0,
        "scope": "BOUNDED_PATH_PROJECTION_CONTROLLER_CUSTODY_AND_ABSENT_INPUT_REFUSAL_ONLY",
        "next": "Wait for authentic Simulator inputs and root frozen combined SHA before one final metadata preparation.",
    }, sort_keys=True, indent=2))

if __name__ == "__main__":
    main()
