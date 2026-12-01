#!/usr/bin/env python3
"""Proposed catalog-only R1 source anchor; requires a real reviewed commit and grants no runtime credit."""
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

assert len(sys.argv) == 3, "Pass the exact R1 root and the actual catalog-only commit"
ROOT = Path(sys.argv[1]).resolve(strict=True)
BASE = "602fe7bf12db12a155e7fcfa51a96622f9d8cb87"
SOURCE = sys.argv[2]
COMPONENT = SOURCE
NAME = "system_r1_catalog_save_error_20261201"
CATALOG = "Source/Localizable.xcstrings"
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
    assert ROOT == Path(r"C:\Users\DAVID\Code\Maktabah-system-r1-hosted-signing-review-20261201")
    assert len(SOURCE) == 40 and all(c in "0123456789abcdef" for c in SOURCE)
    assert git("rev-parse", "HEAD").decode().strip() == SOURCE
    assert not git("status", "--porcelain")
    assert git("rev-list", "--parents", "-n", "1", SOURCE).decode().split() == [SOURCE, BASE], "Require the real single-parent catalog commit directly after the reviewed R1 base"
    assert git("diff", "--name-only", "-z", BASE, SOURCE) == (CATALOG + "\0").encode(), "The complete source commit must change only the approved catalog"
    assert sha(git("show", BASE + ":" + CATALOG)) == "5ced602d732ec9cbe7dd31522c78d4e1078865186b7563d17a3fc1ab99eaee5d"
    assert sha(source_bytes(CATALOG)) == "327d55eb8a311bd23e3e126fab794a18a1057cce18fd699f37289441f5a2e5c4"
    assert len(source_bytes(CATALOG)) == 414195
    assert sha(source_bytes(MANIFEST)) == "be10a9a78704454a2f1248c167b9fa16391c10b8e83b49558fb748a2648842fa"
    assert sha(source_bytes("Scripts/CI/final_integration_source.py")) == "51284c1a43b6c2e1dbf2f82f9c86dcf60939ceda5863c9c4171984be53f85117"
    notice = "Source/ChavrusaText/ThirdPartyNotices/NOTICE.txt"
    assert sha(source_bytes(notice)) == "4c2147419f52f0eea7dea8099b11ba3fef8a27027fcbf9861076219ea7894608"
    binding = runpy.run_path(str(ROOT / "Scripts/CI/final_integration_source.py"))
    value, build, additions = original(MANIFEST), original(BUILD), original(ADDITIONS)
    previous = copy.deepcopy(value)
    assert value["application_source_sha"] == "5a88583daf9f94204f107f1e4ad8e710e29c740e"
    assert not git("diff", "--name-only", value["application_source_sha"], BASE, "--", *value["product_roots"]), "The reviewed evidence-only base must preserve the prior complete product source"
    prior_catalog = next(row for row in value["product_delta"] if row["path"] == CATALOG)
    assert prior_catalog["component"] == "release_completion_retained_source_df87ef96"
    assert prior_catalog["after"] == binding["source_object"](ROOT, BASE, CATALOG)
    assert binding["source_object"](ROOT, SOURCE, CATALOG)["mode"] == prior_catalog["after"]["mode"] == "100644"
    trees = {name: git("rev-parse", SOURCE + ":" + name).decode().strip() for name in value["product_roots"]}
    changed = git("diff", "--name-only", value["application_source_sha"], SOURCE, "--", *value["product_roots"]).decode().splitlines()
    assert changed == [CATALOG], "Only the separately reviewed one-key catalog correction may change"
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
        "source_review_scope": "All original R1 menu code, target memberships, tests and NOTICE remain byte-identical. Only the approved one-key Localizable save-error catalog correction changes product source; its complete earlier attribution and all previous source reviews are retained. Full three-variant SDK, native, signing and TestFlight acceptance remain required.",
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
        cfg["source_status"] = "R1_CATALOG_SOURCE_FROZEN_SDK_AND_NEW_NATIVE_ACCEPTANCE_REQUIRED"
        assert {key: item for key, item in cfg.items()
                if key not in {"application_source_sha", "application_trees", "input_sha256", "source_status"}} == preserved
        raw = save(path, cfg)
        profile_records[path] = {"bytes": len(raw), "sha256": sha(raw), "execution_input_count": len(cfg["execution_input_paths"])}
    result = {
        "schema": "otzaria.r1.catalog-source-binding-preparation/1",
        "status": "SOURCE_BOUND_NATIVE_NOT_RUN", "application_source_sha": SOURCE,
        "application_trees": trees, "registered_native_test_tree": git("rev-parse", SOURCE + ":Maktabah-iOSNativeTests").decode().strip(),
        "approved_component_sha": COMPONENT, "review_origin_sha": BASE, "changed_product_paths": changed,
        "retained_sdk_notice": {"sdk_source_sha": "339c05660c4721bc1349ec1389c586e9593e09e9",
                                "component_sha": "5a88583daf9f94204f107f1e4ad8e710e29c740e",
                                "notice_sha256": sha(source_bytes(notice)), "new_sdk_intake": False},
        "catalog_proposal": {"patch_sha256": "3fc6b7af7a93be8e50cad7ef321685b81ed4a246b16035da8c44250779d001d9",
                             "before_sha256": prior_catalog["after"]["sha256"], "after_sha256": sha(source_bytes(CATALOG)),
                             "added_bytes": 694, "locales": ["ar", "en", "he", "id"],
                             "prior_attribution_preserved": rows[CATALOG]["previous_source_attribution"] == prior_catalog},
        "sdk_qualification_granted": False, "canonical_ref_updated": False,
        "original_preparer_sha256": "8f221763965b340e3328cdda6d1c70abf8ad0b1a63d3e695cf96818f072e37f1",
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
    save("Tests/HQ/system-integration/release/catalog-save-error-20261201/PREPARED.json", result)
    print(json.dumps(result, indent=2))

if __name__ == "__main__":
    main()
