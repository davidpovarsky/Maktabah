#!/usr/bin/env python3
"""Bind one explicitly reviewed OTZ candidate to the unchanged source gates.

This preparation changes metadata only. It never grants an SDK, native runtime,
provider, performance, signing, distribution, or physical-device acceptance.
"""
from __future__ import annotations

import argparse
import ast
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOTS = ["Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests"]
MANIFEST = "Scripts/CI/final-integration-source.inputs.json"
BUILD = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
ADDITIONS = "Scripts/CI/hq-stage2-otzaria-test-additions.json"
VALIDATOR = "Scripts/CI/final_integration_source.py"
PROJECT = "Maktabah.xcodeproj/project.pbxproj"
PROFILES = ["Scripts/CI/reader-full-v32-ui-observation.inputs.json",
            "Scripts/CI/reader-full-v40-ui-observation.inputs.json"]
OUTPUT_ROOT = "Tests/HQ/otz-pro03-integration/source-binding-20261201"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--review", type=Path, required=True)
    parser.add_argument("--review-sha256", required=True)
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    os.environ["GIT_ATTR_NOSYSTEM"] = "1"

    def git(*arguments):
        return subprocess.check_output(["git", "-c", "gc.auto=0", "-C", str(root), *arguments], timeout=90)

    def text(*arguments):
        return git(*arguments).decode().strip()

    def relative(name):
        path = Path(name)
        require(isinstance(name, str) and path.as_posix() == name and not path.is_absolute()
                and ".." not in path.parts and "\\" not in name, "Invalid declared path: " + str(name))
        require(not any((root / Path(*path.parts[:i])).is_symlink()
                        for i in range(1, len(path.parts) + 1)), "Aliased declared path: " + name)
        return root / path

    def save(name, value):
        target = relative(name)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(encoded(value))
        return target.read_bytes()

    raw_review = args.review.read_bytes()
    require(re.fullmatch(r"[a-f0-9]{64}", args.review_sha256) is not None
            and sha(raw_review) == args.review_sha256, "Review bytes are not frozen")
    review = json.loads(raw_review)
    require(review["schema"] == "otzaria.pro03.reviewed-source-transition/1"
            and review["scope"] == "SOURCE_IDENTITY_ONLY_REQUIRES_NEW_NATIVE_ACCEPTANCE"
            and review["product_roots"] == ROOTS, "Unexpected review scope")
    source = review["application_source_sha"]
    require(re.fullmatch(r"[a-f0-9]{40}", source) is not None
            and text("rev-parse", "HEAD") == source, "Preparation requires the exact reviewed candidate HEAD")
    require(not git("diff", "--name-only") and not git("diff", "--cached", "--name-only"),
            "Tracked source or index changed before metadata preparation")

    def source_bytes(name):
        return git("show", source + ":" + name)

    def original(name):
        return json.loads(source_bytes(name))

    for name, expected in review["unchanged_admission_inputs"].items():
        require(sha(source_bytes(name)) == expected, "Original admission input differs: " + name)
    validator_bytes = source_bytes(VALIDATOR)
    require(sha(validator_bytes) == review["validator_sha256"], "Original validator changed")
    namespace = {"__name__": "original_frozen_source_validator", "__file__": str(root / VALIDATOR)}
    exec(compile(validator_bytes, str(root / VALIDATOR), "exec"), namespace)
    source_object = namespace["source_object"]
    value, build, additions = original(MANIFEST), original(BUILD), original(ADDITIONS)
    namespace["verify_shape"](value)
    previous = copy.deepcopy(value)
    prior_source = previous["application_source_sha"]
    require(prior_source == review["previous_application_source_sha"], "Previous source binding differs")
    require(sha(source_bytes(MANIFEST)) == review["previous_manifest_sha256"], "Previous manifest differs")
    trees = {name: text("rev-parse", source + ":" + name) for name in ROOTS}
    require(trees == review["application_trees"], "Reviewed product trees changed")
    for name, expected in review["preserved_trees"].items():
        require(previous["application_trees"][name] == trees[name] == expected,
                "Unreviewed change to preserved tree: " + name)

    components = review["added_components"]
    require(components and not (set(components) & set(value["accepted_components"])),
            "Accepted historical components must not be replaced")
    for name, revision in components.items():
        require(re.fullmatch(r"[a-f0-9]{40}", revision) is not None, "Unfrozen component: " + name)
        subprocess.run(["git", "-C", str(root), "merge-base", "--is-ancestor", revision, source],
                       check=True, timeout=90)
    changes = git("diff", "--name-only", prior_source, source, "--", *ROOTS).decode().splitlines()
    declared = review["product_changes"]
    require([row["path"] for row in declared] == changes == sorted(set(changes)),
            "Complete product transition differs from the explicit review")
    for row in declared:
        path = row["path"]
        require(row["component"] in components and row["reason"].strip(), "Unowned product change: " + path)
        require(row["before"] == source_object(root, prior_source, path)
                and row["after"] == source_object(root, source, path)
                == source_object(root, components[row["component"]], path),
                "Reviewed before/after/component object differs: " + path)
        patch = git("diff", "--binary", "--full-index", "--no-ext-diff", prior_source, source, "--", path)
        require(row["patch"] == {"bytes": len(patch), "sha256": sha(patch)}, "Reviewed patch differs: " + path)

    native_changes = git("diff", "--name-only", prior_source, source,
                         "--", "Maktabah-iOSNativeTests").decode().splitlines()
    require([row["path"] for row in review["native_test_changes"]] == native_changes,
            "Native-test transition differs from the explicit review")
    for row in review["native_test_changes"]:
        require(row["before"] == source_object(root, prior_source, row["path"])
                and row["after"] == source_object(root, source, row["path"])
                == source_object(root, components[row["component"]], row["path"]),
                "Native-test object differs: " + row["path"])
    require(text("rev-parse", source + ":Maktabah-iOSNativeTests") == review["native_test_tree"],
            "Native-test tree differs")

    value["accepted_components"].update(components)
    rows = {row["path"]: copy.deepcopy(row) for row in value["product_delta"]}
    for row in rows.values():
        require(row["after"] == source_object(root, prior_source, row["path"]),
                "Previous integrated object was not bound to its declared source")
        if row["adoption"] == "EXPLICIT_REVIEWED_MERGE":
            for name, revision in components.items():
                row["component_objects"][name] = source_object(root, revision, row["path"])
    for row in declared:
        path = row["path"]
        rows[path] = {"path": path,
                      "before": source_object(root, value["historical_application_source"], path),
                      "after": copy.deepcopy(row["after"]),
                      "adoption": "UNCHANGED_COMPONENT_OBJECT", "component": row["component"]}
    actual_delta = git("diff", "--name-only", value["historical_application_source"], source,
                       "--", *ROOTS).decode().splitlines()
    require(sorted(rows) == actual_delta, "Historical complete product delta has an undeclared addition or removal")
    value["product_delta"] = [rows[path] for path in sorted(rows)]
    value["application_source_sha"], value["application_trees"] = source, trees
    value["previous_source_binding"] = {
        "manifest": MANIFEST, "manifest_source": source, "application_source_sha": prior_source,
        "manifest_object": source_object(root, source, MANIFEST), "sha256": sha(source_bytes(MANIFEST)),
        "purpose": "Preserve every prior accepted component, reviewed merge and historical receipt; this new binding grants source identity only.",
    }
    namespace["verify_shape"](value)
    namespace["verify_rows"](root, value)

    project_blob = text("rev-parse", source + ":" + PROJECT)
    project_patch = git("diff", "--binary", "--full-index", "--no-ext-diff", prior_source, source, "--", PROJECT)
    require(not project_patch and b"Tests/OccurrenceSwift" not in source_bytes(PROJECT),
            "App project or standalone engine-test membership changed")
    old_project_review = copy.deepcopy(additions["final_integrated_project_review"])
    additions["excluded_build_inputs"][PROJECT] = project_blob
    additions["final_integrated_project_review"] = {
        "application_source_sha": source, "reviewed_project_blob": project_blob,
        "native_acceptance": "NOT_CLAIMED", "standalone_engine_tests_not_in_app_target": True,
        "previous_review_preserved": old_project_review,
        "project_delta_from_previous_review": {"bytes": 0, "sha256": sha(project_patch)},
        "source_review_scope": "The combined OTZ source keeps the original app project and engine-test exclusion byte-identical. Original MiniApps, Study and System XCTest changes are explicitly recorded; no native acceptance is transferred.",
    }
    namespace["verify_additions"](json.loads(git("show", value["integration_base"] + ":" + ADDITIONS)),
                                  additions, project_blob)
    additions_raw = save(ADDITIONS, additions)
    manifest_raw = save(MANIFEST, value)
    build["application_source_sha"] = source
    build["application_trees"] = {name: trees[name] for name in ROOTS if name != "Maktabah-iOSUITests"}
    build["otzaria_test_additions_sha256"] = sha(additions_raw)
    build["final_product_source"] = {"manifest": MANIFEST, "sha256": sha(manifest_raw)}
    save(BUILD, build)

    registered = set()
    for path in PROFILES:
        cfg = original(path)
        require(len(cfg["execution_input_paths"]) == len(set(cfg["execution_input_paths"])),
                "Duplicate observation input")
        registered.update(cfg["execution_input_paths"])
    module = ast.parse(source_bytes("Scripts/CI/production-study-v40-ui.py"))
    files = [node for node in module.body if isinstance(node, ast.Assign)
             and any(isinstance(target, ast.Name) and target.id == "FILES" for target in node.targets)]
    require(len(files) == 1, "Original Study input declaration missing")
    registered.update(ast.literal_eval(files[0].value))
    registered.update([VALIDATOR, "Scripts/CI/production-study-v40-ui.py",
                       "Scripts/CI/reader-v40-perbook-mode-performance.py",
                       "docs/hq-integration/wave2-20261127/reader/FullV40ObservationCatalog.swift",
                       "Source/Otzaria/App/OtzariaAppContainer.swift",
                       "Source/Features/Reader/iOS/Toolbar/TOCNodeRow.swift"])
    materialized = []
    for name in sorted(registered - {MANIFEST, BUILD, ADDITIONS}):
        target = relative(name)
        raw = source_bytes(name)
        entry = source_object(root, source, name)
        require(entry and entry["kind"] == "blob" and entry["mode"] in ("100644", "100755"),
                "Registered input is not an original regular source file: " + name)
        if target.exists():
            require(target.is_file() and target.read_bytes() == raw, "Existing registered input differs: " + name)
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
            target.chmod(0o755 if entry["mode"] == "100755" else 0o644)
            materialized.append({"path": name, "object": entry})
    profiles = {}
    for path in PROFILES:
        cfg = original(path)
        preserved = {key: copy.deepcopy(item) for key, item in cfg.items()
                     if key not in {"application_source_sha", "application_trees", "input_sha256"}}
        cfg["application_source_sha"], cfg["application_trees"] = source, trees
        cfg["input_sha256"] = {name: sha(relative(name).read_bytes()) for name in cfg["execution_input_paths"]}
        require({key: item for key, item in cfg.items()
                 if key not in {"application_source_sha", "application_trees", "input_sha256"}} == preserved,
                "Original selectors, corpus, workloads, lineage or acceptance status changed")
        raw = save(path, cfg)
        profiles[path] = {"bytes": len(raw), "sha256": sha(raw), "input_count": len(cfg["execution_input_paths"])}

    metadata = [MANIFEST, BUILD, ADDITIONS, *PROFILES]
    require(sorted(git("diff", "--name-only").decode().splitlines()) == sorted(metadata),
            "Preparation changed a tracked path outside the five reviewed metadata files")
    result = {
        "schema": "otzaria.pro03.combined-source-preparation/1", "status": "SOURCE_BOUND_NATIVE_NOT_RUN",
        "application_source_sha": source, "application_trees": trees,
        "native_test_tree": review["native_test_tree"], "review_sha256": args.review_sha256,
        "preparer_sha256": sha(Path(__file__).read_bytes()), "original_validator_sha256": sha(validator_bytes),
        "previous_manifest_sha256": sha(source_bytes(MANIFEST)), "manifest_sha256": sha(manifest_raw),
        "accepted_components_preserved": len(previous["accepted_components"]),
        "added_components": components, "complete_product_delta_count": len(value["product_delta"]),
        "reviewed_product_changes": changes, "reviewed_native_test_changes": native_changes,
        "profiles": profiles, "materialized_original_inputs": materialized,
        "metadata": {name: {"bytes": len(relative(name).read_bytes()), "sha256": sha(relative(name).read_bytes())}
                     for name in metadata},
        "native_ui_executed": 0, "provider_live_executed": 0, "sdk_admission_granted": False,
        "performance_acceptance": False, "physical_device_executed": 0, "testflight_uploaded": False,
        "next_gate": "Commit metadata with identical product trees, then run the original committed-byte source verifier and separately admit the genuine SDK/build/runtime routes.",
    }
    save(OUTPUT_ROOT + "/PREPARED.json", result)
    print(json.dumps({key: item for key, item in result.items() if key != "materialized_original_inputs"}, indent=2))


if __name__ == "__main__":
    main()
