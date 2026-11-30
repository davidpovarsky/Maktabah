#!/usr/bin/env python3
"""Bind only the reviewed R1 SDK notice to original source metadata; no SDK/runtime credit."""
from __future__ import annotations
import ast
import copy
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys

ROOT = Path(sys.argv[1]).resolve(strict=True)
SOURCE = "9f796999f9f37ac7604865702f5fc51960a3c965"
COMPONENT = SOURCE
NAME = "system_r1_sdk_notice_6f5bf8e2"
MANIFEST = "Scripts/CI/final-integration-source.inputs.json"
BUILD = "Scripts/CI/hq-stage2-focused-apple.inputs.json"
ADDITIONS = "Scripts/CI/hq-stage2-otzaria-test-additions.json"
PROFILES = [
    "Scripts/CI/reader-full-v32-ui-observation.inputs.json",
    "Scripts/CI/reader-full-v40-ui-observation.inputs.json",
]

def git(*args):
    env = dict(os.environ, GIT_ATTR_NOSYSTEM="1")
    return subprocess.check_output(["git", "-c", "gc.auto=0", "-C", str(ROOT), *args], env=env)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def source_bytes(path):
    return git("show", SOURCE + ":" + path)

def original(path):
    return json.loads(source_bytes(path))

def save(path, value):
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes((json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode())
    return target.read_bytes()

def declarations(path, name):
    node = ast.parse(source_bytes(path))
    for item in node.body:
        if isinstance(item, ast.Assign) and any(isinstance(t, ast.Name) and t.id == name for t in item.targets):
            return ast.literal_eval(item.value)
    raise AssertionError("Missing original declaration: " + name)

def main():
    assert ROOT == Path(r"C:\Users\DAVID\Code\Maktabah-system-r1-sdk-intake-6f5-20261130")
    assert git("rev-parse", "HEAD").decode().strip() == SOURCE
    assert not git("status", "--porcelain")
    assert sha(source_bytes(MANIFEST)) == "6ba897e8449a55aee68ab86acf98127b970ae1ffdbc95c478e28e9b1fc209152"
    assert sha(source_bytes("Scripts/CI/final_integration_source.py")) == "51284c1a43b6c2e1dbf2f82f9c86dcf60939ceda5863c9c4171984be53f85117"
    notice = "Source/ChavrusaText/ThirdPartyNotices/NOTICE.txt"
    assert sha(source_bytes(notice)) == "afc917bd12538ef33fb114f9b303f121259e0c653ffdacb88823cd9ed2956380"
    binding = runpy.run_path(str(ROOT / "Scripts/CI/final_integration_source.py"))
    value, build, additions = original(MANIFEST), original(BUILD), original(ADDITIONS)
    previous = copy.deepcopy(value)
    trees = {name: git("rev-parse", SOURCE + ":" + name).decode().strip() for name in value["product_roots"]}
    changed = git("diff", "--name-only", value["application_source_sha"], SOURCE, "--", *value["product_roots"]).decode().splitlines()
    assert changed == [notice], "Only the separately reviewed SDK source URL may change"
    native_changed = git("diff", "--name-only", value["application_source_sha"], SOURCE,
                         "--", "Maktabah-iOSNativeTests").decode().splitlines()
    assert native_changed == [], "Original native menu tests must remain unchanged"
    for path in native_changed:
        assert binding["source_object"](ROOT, SOURCE, path) == binding["source_object"](ROOT, COMPONENT, path)
    for name in ("Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests"):
        assert value["application_trees"][name] == trees[name], "R1 product source must remain unchanged"
    assert NAME not in value["accepted_components"]
    value["accepted_components"][NAME] = COMPONENT
    rows = {row["path"]: copy.deepcopy(row) for row in value["product_delta"]}
    for row in rows.values():
        if row["adoption"] == "EXPLICIT_REVIEWED_MERGE":
            assert row["path"] not in changed
            row["component_objects"][NAME] = copy.deepcopy(row["after"])
    for path in changed:
        after = binding["source_object"](ROOT, SOURCE, path)
        assert after == binding["source_object"](ROOT, COMPONENT, path)
        rows[path] = {
            "path": path, "before": binding["source_object"](ROOT, value["historical_application_source"], path),
            "after": after, "adoption": "UNCHANGED_COMPONENT_OBJECT", "component": NAME,
            "previous_source_attribution": copy.deepcopy(rows[path]),
        }
    value["product_delta"] = [rows[path] for path in sorted(rows)]
    value["application_source_sha"], value["application_trees"] = SOURCE, trees
    value["previous_source_binding"] = {
        "manifest": MANIFEST, "manifest_source": SOURCE,
        "application_source_sha": previous["application_source_sha"],
        "manifest_object": binding["source_object"](ROOT, SOURCE, MANIFEST),
        "sha256": sha(source_bytes(MANIFEST)),
        "purpose": "Preserve the complete prior source-only binding and accepted component/merge provenance; no historical native credit.",
    }
    old_project_review = copy.deepcopy(additions["final_integrated_project_review"])
    project = "Maktabah.xcodeproj/project.pbxproj"
    project_blob = git("rev-parse", SOURCE + ":" + project).decode().strip()
    patch = git("diff", "--binary", "--full-index", "--no-ext-diff", previous["application_source_sha"], SOURCE, "--", project)
    assert not patch, "R1 project membership must remain unchanged"
    additions["excluded_build_inputs"][project] = project_blob
    additions["final_integrated_project_review"] = {
        "application_source_sha": SOURCE, "reviewed_project_blob": project_blob,
        "native_acceptance": "NOT_CLAIMED", "standalone_engine_tests_not_in_app_target": True,
        "previous_review_preserved": old_project_review,
        "project_delta_from_previous_review": {"bytes": len(patch), "sha256": sha(patch)},
        "source_review_scope": "All original R1 menu code, target memberships and tests remain byte-identical. Only NOTICE names SDK source6f5bf8e2; all previous source reviews are retained. Full three-variant SDK, native, signing and TestFlight acceptance remain required.",
    }
    assert b"Tests/OccurrenceSwift" not in source_bytes(project)
    additions_raw = save(ADDITIONS, additions)
    manifest_raw = save(MANIFEST, value)
    build["application_source_sha"] = SOURCE
    build["application_trees"] = {name: trees[name] for name in value["product_roots"] if name != "Maktabah-iOSUITests"}
    build["otzaria_test_additions_sha256"] = sha(additions_raw)
    build["final_product_source"] = {"manifest": MANIFEST, "sha256": sha(manifest_raw)}
    save(BUILD, build)
    all_paths = set(declarations("Scripts/CI/production-study-v40-ui.py", "FILES"))
    all_paths.update([
        "Scripts/CI/production-study-v40-ui.py", "Scripts/CI/reader-v40-perbook-mode-performance.py",
        "docs/hq-integration/wave2-20261127/reader/FullV40ObservationCatalog.swift",
        "Source/Otzaria/App/OtzariaAppContainer.swift", "Source/Features/Reader/iOS/Toolbar/TOCNodeRow.swift",
    ])
    for profile in PROFILES:
        cfg = original(profile)
        assert len(cfg["execution_input_paths"]) == len(set(cfg["execution_input_paths"]))
        all_paths.update(cfg["execution_input_paths"])
    changed_metadata = {MANIFEST, BUILD, ADDITIONS}
    # A canonical byte checkout is required for raw source pins on Windows.
    # Materialize only registered original inputs. Their Git blobs stay unchanged.
    for path in sorted(all_paths - changed_metadata):
        data = source_bytes(path)
        target = ROOT / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    profile_records = {}
    for path in PROFILES:
        cfg = original(path)
        preserved = {key: copy.deepcopy(item) for key, item in cfg.items()
                     if key not in {"application_source_sha", "application_trees", "input_sha256", "source_status"}}
        cfg["application_source_sha"], cfg["application_trees"] = SOURCE, trees
        cfg["input_sha256"] = {name: sha((ROOT / name).read_bytes()) for name in cfg["execution_input_paths"]}
        cfg["source_status"] = "R1_SDK_NOTICE_SOURCE_FROZEN_SDK_AND_NEW_NATIVE_ACCEPTANCE_REQUIRED"
        assert {key: item for key, item in cfg.items()
                if key not in {"application_source_sha", "application_trees", "input_sha256", "source_status"}} == preserved
        raw = save(path, cfg)
        profile_records[path] = {"bytes": len(raw), "sha256": sha(raw), "execution_input_count": len(cfg["execution_input_paths"])}
    result = {
        "schema": "otzaria.r1.original-source-binding-preparation/1",
        "status": "SOURCE_BOUND_NATIVE_NOT_RUN", "application_source_sha": SOURCE,
        "application_trees": trees, "registered_native_test_tree": git("rev-parse", SOURCE + ":Maktabah-iOSNativeTests").decode().strip(),
        "approved_component_sha": COMPONENT, "review_origin_sha": "cfda7f576b19c4507597c1bd48f36747b3627e81", "changed_product_paths": changed,
        "sdk_source_sha": "6f5bf8e2fa70d3d0508bacda43d0c86cffa1e885", "sdk_run_id": 46522473938,
        "sdk_qualification_granted": False, "canonical_ref_updated": False,
        "original_preparer_sha256": "729f1bad194dca2676bbbe0d9bfa1b6329fb9fefd0bd23cd508bee2c285020e5",
        "executed_preparer_sha256": sha(Path(__file__).read_bytes()),
        "reviewed_native_test_paths": native_changed,
        "build_configuration_source_sha": SOURCE,
        "original_cli_host_adapter": {
            path: binding["source_object"](ROOT, SOURCE, path)
            for path in ("Podfile", "Scripts/Native/react-native-host-config.cjs")
        },
        "complete_product_delta_count": len(value["product_delta"]), "previous_binding_sha256": sha(source_bytes(MANIFEST)),
        "manifest_sha256": sha(manifest_raw), "profiles": profile_records,
        "preserved_contracts": ["all previous accepted components and reviewed merges", "original official corpus assets and counts", "all original selected cases and workloads", "engine/resource/SDK artifact inputs", "all original validators"],
        "native_ui_executed": 0, "performance_acceptance": False, "testflight_uploaded": False,
    }
    save("Tests/HQ/system-integration/release/sdk-intake-6f5/PREPARED.json", result)
    print(json.dumps(result, indent=2))

if __name__ == "__main__":
    main()
